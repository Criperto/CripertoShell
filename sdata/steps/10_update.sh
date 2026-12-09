#!/usr/bin/env bash
# CripertoOS step 10 — Motor de actualización modular (CripertoShell, Hyprland, dots, paquetes)
# Sourced by setup.sh
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_upd_read_state_var() {
    local key="$1"
    local default_val="${2:-}"
    if [[ -r "$REPOS_STATE_FILE" ]]; then
        local v=""
        v="$(awk -F'=' -v k="$key" '$1 == k { print substr($0, index($0, "=") + 1); exit }' "$REPOS_STATE_FILE" 2>/dev/null || true)"
        if [[ -n "$v" ]]; then
            printf '%s\n' "$v"
            return 0
        fi
    fi
    printf '%s\n' "$default_val"
}

_upd_resolve_repo_vars() {
    UPD_OS_REPO="${OS_REPO}"
    UPD_OS_BRANCH="$(_read_repo_branch "$SCRIPT_DIR" "BUNDLE_OS_BRANCH")"
    [[ -n "$UPD_OS_BRANCH" ]] || UPD_OS_BRANCH="$(_upd_read_state_var "OS_BRANCH" "$REPO_BRANCH")"
    [[ "${_REPO_BRANCH_EXPLICIT:-0}" -eq 1 ]] && UPD_OS_BRANCH="$REPO_BRANCH"

    UPD_QS_REPO="$(_upd_read_state_var "QS_REPO" "$QUICKSHELL_REPO")"
    [[ "$QUICKSHELL_REPO" != "https://github.com/Criperto/Quickshell-config.git" ]] && UPD_QS_REPO="$QUICKSHELL_REPO"
    UPD_QS_BRANCH="$(_upd_read_state_var "QS_BRANCH" "$REPO_BRANCH")"
    if [[ -d "$XDG_CONFIG_HOME/quickshell/.git" ]]; then
        local live_qs_b=""
        live_qs_b="$(git -C "$XDG_CONFIG_HOME/quickshell" symbolic-ref --short HEAD 2>/dev/null || true)"
        [[ -n "$live_qs_b" ]] && UPD_QS_BRANCH="$live_qs_b"
    fi
    if _quickshell_branch_explicit; then
        UPD_QS_BRANCH="$(_quickshell_target_branch)"
    fi

    UPD_HYPR_REPO="$(_upd_read_state_var "HYPR_REPO" "$HYPRLAND_REPO")"
    [[ "$HYPRLAND_REPO" != "https://github.com/Criperto/Hyprland-config.git" ]] && UPD_HYPR_REPO="$HYPRLAND_REPO"
    UPD_HYPR_BRANCH="$(_upd_read_state_var "HYPR_BRANCH" "$REPO_BRANCH")"
    if [[ -d "$XDG_CONFIG_HOME/hypr/.git" ]]; then
        local live_h_b=""
        live_h_b="$(git -C "$XDG_CONFIG_HOME/hypr" symbolic-ref --short HEAD 2>/dev/null || true)"
        [[ -n "$live_h_b" ]] && UPD_HYPR_BRANCH="$live_h_b"
    fi
    if _hyprland_branch_explicit; then
        UPD_HYPR_BRANCH="$(_hyprland_target_branch)"
    fi
}

_upd_is_reload_startup_suppressed() {
    local rdir="${XDG_RUNTIME_DIR:-/tmp}"
    local flag="$rdir/cripertoshell-skip-update-check"
    [[ -f "$flag" ]] || return 1
    local now ts age
    now="$(date +%s 2>/dev/null || echo 0)"
    ts="$(cat "$flag" 2>/dev/null || echo 0)"
    [[ "$ts" =~ ^[0-9]+$ ]] || ts=0
    age=$((now - ts))
    rm -f "$flag" 2>/dev/null || true
    (( age >= 0 && age <= 30 ))
}

_upd_json_escape() {
    local s="${1:-}"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    s="${s//$'\n'/\\n}"
    s="${s//$'\r'/}"
    s="${s//$'\t'/\\t}"
    printf '%s' "$s"
}

_upd_json_array() {
    local out="["
    local first=1 item
    for item in "$@"; do
        [[ -n "$item" ]] || continue
        [[ "$first" -eq 1 ]] || out+=","
        out+="\"$(_upd_json_escape "$item")\""
        first=0
    done
    out+="]"
    printf '%s' "$out"
}

# _upd_probe_repo <url> <branch> <live_dir> <cache_dir> <state_commit> -> global _PROBE_*
_upd_probe_repo() {
    local url="$1"
    local branch="$2"
    local live_dir="$3"
    local cache_dir="$4"
    local state_commit="$5"

    _PROBE_LOCAL=""
    _PROBE_REMOTE=""
    _PROBE_BEHIND=0
    _PROBE_IS_GIT=0
    _PROBE_DIRTY=0
    _PROBE_OFFLINE=0
    _PROBE_STATUS="installed"

    local probe_dir=""
    if [[ -d "$live_dir/.git" ]]; then
        probe_dir="$live_dir"
        _PROBE_IS_GIT=1
        _PROBE_LOCAL="$(git -C "$live_dir" rev-parse HEAD 2>/dev/null || true)"
        if [[ -n "$(git -C "$live_dir" status --porcelain 2>/dev/null || true)" ]]; then
            _PROBE_DIRTY=1
        fi
    elif [[ -d "$cache_dir/.git" ]]; then
        probe_dir="$cache_dir"
        _PROBE_LOCAL="$state_commit"
    else
        _PROBE_LOCAL="$state_commit"
    fi

    if ! command -v git >/dev/null 2>&1; then
        _PROBE_OFFLINE=1
        _PROBE_STATUS="offline"
        return 0
    fi

    if [[ -n "$probe_dir" ]]; then
        if timeout 8 env GIT_TERMINAL_PROMPT=0 git -C "$probe_dir" fetch --quiet "$url" "$branch" 2>/dev/null; then
            _PROBE_REMOTE="$(git -C "$probe_dir" rev-parse FETCH_HEAD 2>/dev/null || true)"
            if [[ -n "$_PROBE_LOCAL" && -n "$_PROBE_REMOTE" ]]; then
                if [[ "$_PROBE_LOCAL" == "$_PROBE_REMOTE" ]]; then
                    _PROBE_BEHIND=0
                    _PROBE_STATUS="up_to_date"
                else
                    local cnt=""
                    cnt="$(git -C "$probe_dir" rev-list --count "${_PROBE_LOCAL}..FETCH_HEAD" 2>/dev/null || true)"
                    if [[ "$cnt" =~ ^[0-9]+$ && "$cnt" -gt 0 ]]; then
                        _PROBE_BEHIND="$cnt"
                    elif [[ "$_PROBE_IS_GIT" -eq 0 ]]; then
                        # En instalación limpia cuyo commit base no figura en caché shallow: marcar actualización disponible
                        _PROBE_BEHIND=1
                    else
                        local rev_cnt=""
                        rev_cnt="$(git -C "$probe_dir" rev-list --count "${_PROBE_REMOTE}..HEAD" 2>/dev/null || true)"
                        if [[ "$rev_cnt" =~ ^[0-9]+$ && "$rev_cnt" -gt 0 ]]; then
                            _PROBE_BEHIND=0
                            _PROBE_STATUS="up_to_date"
                        else
                            _PROBE_BEHIND=1
                        fi
                    fi
                    [[ "$_PROBE_BEHIND" -gt 0 ]] && _PROBE_STATUS="updates_available"
                fi
            elif [[ -n "$_PROBE_REMOTE" ]]; then
                _PROBE_BEHIND=1
                _PROBE_STATUS="updates_available"
            fi
        else
            if timeout 5 env GIT_TERMINAL_PROMPT=0 git ls-remote --heads "$url" >/dev/null 2>&1; then
                _PROBE_OFFLINE=0
                _PROBE_STATUS="up_to_date"
            else
                _PROBE_OFFLINE=1
                _PROBE_STATUS="offline"
            fi
        fi
        return 0
    fi

    local ls_out=""
    if ls_out="$(timeout 8 env GIT_TERMINAL_PROMPT=0 git ls-remote "$url" "refs/heads/$branch" 2>/dev/null || true)" && [[ -n "$ls_out" ]]; then
        _PROBE_REMOTE="$(awk '{print $1; exit}' <<<"$ls_out")"
        if [[ -n "$_PROBE_LOCAL" && "$_PROBE_LOCAL" == "$_PROBE_REMOTE" ]]; then
            _PROBE_BEHIND=0
            _PROBE_STATUS="up_to_date"
        elif [[ -n "$_PROBE_REMOTE" ]]; then
            _PROBE_BEHIND=1
            _PROBE_STATUS="updates_available"
        fi
    else
        _PROBE_OFFLINE=1
        _PROBE_STATUS="offline"
    fi
}

_upd_dots_base_hash() {
    local rel="$1"
    [[ -r "$DOTS_HASHES_FILE" ]] || return 0
    awk -F'\t' -v r="$rel" '$1 == r { print $2; exit }' "$DOTS_HASHES_FILE" 2>/dev/null || true
}

_upd_tier_matches() {
    local tier="$1"
    local rel="$2"
    local filter="$3"
    case "$filter" in
        all) return 0 ;;
        none|"") return 1 ;;
        infra) [[ "$tier" == "infra" ]] && return 0 || return 1 ;;
    esac
    local tok
    IFS=',' read -r -a _toks <<< "$filter"
    for tok in "${_toks[@]}"; do
        tok="${tok#"${tok%%[![:space:]]*}"}"
        tok="${tok%"${tok##*[![:space:]]}"}"
        [[ -n "$tok" ]] || continue
        if [[ "$tok" == "$tier" || "$tok" == "$rel" || "$rel" == "$tok"/* || "$rel" == ".config/$tok"/* ]]; then
            return 0
        fi
    done
    return 1
}

_upd_scan_dots() {
    DOTS_SCAN_OUTDATED=()
    DOTS_SCAN_CONFLICTS=()
    DOTS_SCAN_STATES=() # rel\taction(new|safe|conflict)\ttier\tupstream_tmp

    [[ -d "$HOME_SRC" ]] || return 0
    local src rel dst tier tmp_up up_sha loc_sha base_sha
    while IFS= read -r -d '' src; do
        rel="${src#"$HOME_SRC/"}"
        case "$rel" in
            .config/quickshell/*|.config/hypr/*|.local/bin/*) continue ;;
        esac
        dst="$(_dot_resolve_target_path "$rel")"
        tier="$(_dot_classify_tier "$rel")"
        tmp_up="$(mktemp)"
        _dot_render_upstream_file "$src" "$tmp_up"
        up_sha="$(sha256sum "$tmp_up" 2>/dev/null | awk '{print $1}')"
        rm -f "$tmp_up"

        if [[ ! -e "$dst" ]]; then
            DOTS_SCAN_OUTDATED+=("$rel")
            DOTS_SCAN_STATES+=("$rel"$'\t'"new"$'\t'"$tier")
            continue
        fi

        loc_sha="$(sha256sum "$dst" 2>/dev/null | awk '{print $1}')"
        if [[ "$loc_sha" == "$up_sha" ]]; then
            continue
        fi

        base_sha="$(_upd_dots_base_hash "$rel")"
        if [[ -n "$base_sha" && "$loc_sha" == "$base_sha" ]]; then
            DOTS_SCAN_OUTDATED+=("$rel")
            DOTS_SCAN_STATES+=("$rel"$'\t'"safe"$'\t'"$tier")
        else
            DOTS_SCAN_OUTDATED+=("$rel")
            DOTS_SCAN_CONFLICTS+=("$rel")
            DOTS_SCAN_STATES+=("$rel"$'\t'"conflict"$'\t'"$tier")
        fi
    done < <(find "$HOME_SRC" -type f -print0 | LC_ALL=C sort -z)
}

_upd_scan_new_packages() {
    UPD_NEW_PACMAN=()
    UPD_NEW_AUR=()
    UPD_NOTES_MISSING=0
    UPD_NOTES_CUR_VER=""
    UPD_NOTES_REM_VER=""

    [[ "$SKIP_PKGS" -eq 0 && -f "$PAQUETES_FILE" ]] || return 0
    command -v pacman >/dev/null 2>&1 || return 0

    local qs_spec
    qs_spec="$(_resolve_quickshell_pkg_spec)"
    local -a _all=() _inst=() _repo=() _aur=()
    _classify_missing_packages "$qs_spec" _all _inst _repo _aur || true
    UPD_NEW_PACMAN=("${_repo[@]}")
    UPD_NEW_AUR=("${_aur[@]}")

    # Solo reportar criperto-notes si aún NO está instalado (usuario actualiza existentes vía pacman -Syu)
    if [[ "${SKIP_NOTES:-0}" -eq 0 ]] && ! pacman -Qq criperto-notes >/dev/null 2>&1 && ! command -v criperto-notes >/dev/null 2>&1; then
        UPD_NOTES_MISSING=1
        if [[ "${NOTES_PKG_MODE:-bin}" != "git" ]]; then
            _fetch_criperto_notes_release || true
            UPD_NOTES_REM_VER="${NOTES_REMOTE_TAG:-}"
        fi
    elif pacman -Qq criperto-notes >/dev/null 2>&1; then
        UPD_NOTES_CUR_VER="$(pacman -Q criperto-notes 2>/dev/null | awk '{print $2}' | cut -d- -f1 || true)"
    fi
}

phase_check_updates() {
    if [[ "$STARTUP_CHECK" -eq 1 ]] && _upd_is_reload_startup_suppressed; then
        if [[ "$CHECK_JSON" -eq 1 ]]; then
            printf '{"skippedReload":true,"hasUpdates":false,"totalUpdatesCount":0}\n'
        fi
        return 0
    fi

    _upd_resolve_repo_vars

    local os_cache="$XDG_CACHE_HOME/criperto-repos/CripertoShell"
    local qs_cache="$XDG_CACHE_HOME/criperto-repos/Quickshell-config"
    local hypr_cache="$XDG_CACHE_HOME/criperto-repos/Hyprland-config"

    local os_state_commit qs_state_commit hypr_state_commit
    os_state_commit="$(_upd_read_state_var "OS_COMMIT" "$(_read_repo_commit "$SCRIPT_DIR" "BUNDLE_OS_COMMIT")")"
    qs_state_commit="$(_upd_read_state_var "QS_COMMIT" "$(_read_repo_commit "$SCRIPT_DIR/dots/.config/quickshell" "BUNDLE_QS_COMMIT")")"
    hypr_state_commit="$(_upd_read_state_var "HYPR_COMMIT" "$(_read_repo_commit "$SCRIPT_DIR/dots/.config/hypr" "BUNDLE_HYPR_COMMIT")")"

    _upd_probe_repo "$UPD_OS_REPO" "$UPD_OS_BRANCH" "$SCRIPT_DIR" "$os_cache" "$os_state_commit"
    local os_loc="$_PROBE_LOCAL" os_rem="$_PROBE_REMOTE" os_beh="$_PROBE_BEHIND" os_off="$_PROBE_OFFLINE" os_st="$_PROBE_STATUS"

    _upd_probe_repo "$UPD_QS_REPO" "$UPD_QS_BRANCH" "$XDG_CONFIG_HOME/quickshell" "$qs_cache" "$qs_state_commit"
    local qs_loc="$_PROBE_LOCAL" qs_rem="$_PROBE_REMOTE" qs_beh="$_PROBE_BEHIND" qs_git="$_PROBE_IS_GIT" qs_dirty="$_PROBE_DIRTY" qs_off="$_PROBE_OFFLINE" qs_st="$_PROBE_STATUS"

    _upd_probe_repo "$UPD_HYPR_REPO" "$UPD_HYPR_BRANCH" "$XDG_CONFIG_HOME/hypr" "$hypr_cache" "$hypr_state_commit"
    local hy_loc="$_PROBE_LOCAL" hy_rem="$_PROBE_REMOTE" hy_beh="$_PROBE_BEHIND" hy_git="$_PROBE_IS_GIT" hy_dirty="$_PROBE_DIRTY" hy_off="$_PROBE_OFFLINE" hy_st="$_PROBE_STATUS"

    local hy_overrides=0
    if [[ -d "$XDG_CONFIG_HOME/hypr/local" ]]; then
        hy_overrides="$(find "$XDG_CONFIG_HOME/hypr/local" -maxdepth 1 -type f -name '*.local.lua' 2>/dev/null | wc -l || echo 0)"
    fi

    _upd_scan_dots
    _upd_scan_new_packages

    local any_offline=0
    [[ "$os_off" -eq 1 && "$qs_off" -eq 1 && "$hy_off" -eq 1 ]] && any_offline=1

    local pkg_total=$(( ${#UPD_NEW_PACMAN[@]} + ${#UPD_NEW_AUR[@]} + UPD_NOTES_MISSING ))
    local total_updates=$(( os_beh + qs_beh + hy_beh + pkg_total ))
    local has_updates="false"
    [[ "$total_updates" -gt 0 ]] && has_updates="true"

    local checked_at
    checked_at="$(date -Iseconds 2>/dev/null || date)"

    if [[ "$CHECK_JSON" -eq 1 ]]; then
        local json_dots json_pac json_aur
        json_dots="$(_upd_json_array "${DOTS_SCAN_OUTDATED[@]}")"
        json_pac="$(_upd_json_array "${UPD_NEW_PACMAN[@]}")"
        json_aur="$(_upd_json_array "${UPD_NEW_AUR[@]}")"

        printf '{'
        printf '"skippedReload":false,'
        printf '"hasUpdates":%s,' "$has_updates"
        printf '"totalUpdatesCount":%d,' "$total_updates"
        printf '"checkedAt":"%s",' "$(_upd_json_escape "$checked_at")"
        printf '"offline":%s,' "$([[ "$any_offline" -eq 1 ]] && echo true || echo false)"
        printf '"os":{"branch":"%s","localCommit":"%s","remoteCommit":"%s","behind":%d,"status":"%s"},' \
            "$(_upd_json_escape "$UPD_OS_BRANCH")" "$(_upd_json_escape "$os_loc")" "$(_upd_json_escape "$os_rem")" "$os_beh" "$os_st"
        printf '"quickshell":{"branch":"%s","localCommit":"%s","remoteCommit":"%s","behind":%d,"isGitDev":%s,"dirty":%s,"status":"%s"},' \
            "$(_upd_json_escape "$UPD_QS_BRANCH")" "$(_upd_json_escape "$qs_loc")" "$(_upd_json_escape "$qs_rem")" "$qs_beh" \
            "$([[ "$qs_git" -eq 1 ]] && echo true || echo false)" "$([[ "$qs_dirty" -eq 1 ]] && echo true || echo false)" "$qs_st"
        printf '"hyprland":{"branch":"%s","localCommit":"%s","remoteCommit":"%s","behind":%d,"isGitDev":%s,"dirty":%s,"localOverrides":%d,"status":"%s"},' \
            "$(_upd_json_escape "$UPD_HYPR_BRANCH")" "$(_upd_json_escape "$hy_loc")" "$(_upd_json_escape "$hy_rem")" "$hy_beh" \
            "$([[ "$hy_git" -eq 1 ]] && echo true || echo false)" "$([[ "$hy_dirty" -eq 1 ]] && echo true || echo false)" "$hy_overrides" "$hy_st"
        printf '"dots":{"outdatedCount":%d,"conflictCount":%d,"changedFiles":%s},' \
            "${#DOTS_SCAN_OUTDATED[@]}" "${#DOTS_SCAN_CONFLICTS[@]}" "$json_dots"
        printf '"packages":{"missingPacman":%s,"missingAur":%s,"notesLocalVersion":"%s","notesRemoteVersion":"%s","notesUpdateAvailable":%s}' \
            "$json_pac" "$json_aur" "$(_upd_json_escape "$UPD_NOTES_CUR_VER")" "$(_upd_json_escape "$UPD_NOTES_REM_VER")" \
            "$([[ "$UPD_NOTES_MISSING" -eq 1 ]] && echo true || echo false)"
        printf '}\n'
        return 0
    fi

    log_step "$(_m "Estado de actualizaciones CripertoOS" "CripertoOS update status")"
    printf "  CripertoOS     (%s): %s (%d)\n" "$UPD_OS_BRANCH" "$os_st" "$os_beh"
    printf "  CripertoShell  (%s): %s (%d)\n" "$UPD_QS_BRANCH" "$qs_st" "$qs_beh"
    printf "  Hyprland       (%s): %s (%d) | local/*.local.lua: %d\n" "$UPD_HYPR_BRANCH" "$hy_st" "$hy_beh" "$hy_overrides"
    printf "  OS/dots/*.conf: %d (%d %s)\n" "${#DOTS_SCAN_OUTDATED[@]}" "${#DOTS_SCAN_CONFLICTS[@]}" "$(_m "modificados en local" "modified locally")"
    printf "  Pacman (%d): %s\n" "${#UPD_NEW_PACMAN[@]}" "${UPD_NEW_PACMAN[*]:-—}"
    printf "  AUR (%d):    %s\n" "${#UPD_NEW_AUR[@]}" "${UPD_NEW_AUR[*]:-—}"
    if [[ "$UPD_NOTES_MISSING" -eq 1 ]]; then
        printf "  GitHub / [criperto]: criperto-notes (%s)\n" "${UPD_NOTES_REM_VER:-latest}"
    fi
}

_upd_prune_backups() {
    [[ -d "$UPDATE_BACKUPS_DIR" ]] || return 0
    local -a dirs=()
    while IFS= read -r d; do
        [[ -n "$d" ]] && dirs+=("$d")
    done < <(find "$UPDATE_BACKUPS_DIR" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | LC_ALL=C sort)
    local total="${#dirs[@]}"
    if (( total > 5 )); then
        local excess=$(( total - 5 ))
        local i
        for (( i = 0; i < excess; i++ )); do
            rm -rf "${dirs[$i]}"
        done
    fi
}

_upd_fetch_mirror_repo() {
    local url="$1"
    local branch="$2"
    local cache_dir="$3"
    local label="$4"

    command -v git >/dev/null 2>&1 || return 1
    mkdir -p "$(dirname "$cache_dir")"
    if [[ -d "$cache_dir/.git" ]]; then
        local cur_url cur_b
        cur_url="$(git -C "$cache_dir" remote get-url origin 2>/dev/null || true)"
        cur_b="$(git -C "$cache_dir" symbolic-ref --short HEAD 2>/dev/null || true)"
        if [[ "$cur_url" == "$url" && "$cur_b" == "$branch" ]]; then
            log_info "$(_m "Actualizando espejo local de $label ($branch)..." "Updating local mirror for $label ($branch)...")"
            if GIT_TERMINAL_PROMPT=0 git -C "$cache_dir" pull --ff-only origin "$branch" 2>/dev/null; then
                return 0
            fi
        fi
    fi

    rm -rf "$cache_dir"
    log_info "$(_m "Descargando $label ($url, rama: $branch)..." "Fetching $label ($url, branch: $branch)...")"
    GIT_TERMINAL_PROMPT=0 git clone --depth=1 --branch "$branch" "$url" "$cache_dir"
}

_upd_sync_hypr_clean_from_source() {
    local src_root="$1"
    local dst="$XDG_CONFIG_HOME/hypr"
    local bak_dir="$2"

    [[ -d "$src_root" && -f "$src_root/hyprland.lua" ]] || return 1

    mkdir -p "$bak_dir/hypr" "$dst"
    local item
    for item in hyprland.lua defaults conf scripts LICENSE README.md .gitignore; do
        if [[ -e "$dst/$item" ]]; then
            cp -a "$dst/$item" "$bak_dir/hypr/" 2>/dev/null || true
        fi
    done

    local new_manifest
    new_manifest="$(mktemp)"
    if [[ -d "$src_root/.git" ]]; then
        git -C "$src_root" ls-files 2>/dev/null \
            | grep -E '^(hyprland\.lua|defaults/|conf/|scripts/|LICENSE|README\.md|\.gitignore)' \
            | LC_ALL=C sort -u > "$new_manifest"
    else
        (
            cd "$src_root" && find . -maxdepth 4 -type f \
                \( -path './hyprland.lua' -o -path './defaults/*' -o -path './conf/*' -o -path './scripts/*' -o -path './LICENSE' -o -path './README.md' -o -path './.gitignore' \) \
                | sed 's|^\./||' | LC_ALL=C sort -u
        ) > "$new_manifest"
    fi

    # Limpiar archivos rastreados anteriormente que fueron eliminados upstream (sin tocar local/ ni hyprsunset.conf)
    if [[ -r "$HYPR_TRACKED_FILE" ]]; then
        local old_rel
        while IFS= read -r old_rel; do
            [[ -n "$old_rel" ]] || continue
            case "$old_rel" in
                local/*|*.local.lua|hyprsunset.conf) continue ;;
            esac
            if ! grep -Fxq "$old_rel" "$new_manifest" && [[ -e "$dst/$old_rel" && ! -L "$dst/$old_rel" ]]; then
                rm -f "$dst/$old_rel"
            fi
        done < "$HYPR_TRACKED_FILE"
    fi

    # Sobrescribir scripts/ completamente desde upstream (conservando symlink dinámico scripts/wallpaper.sh si apuntaba a CripertoShell)
    if [[ -d "$src_root/scripts" ]]; then
        local wp_lnk=""
        [[ -L "$dst/scripts/wallpaper.sh" ]] && wp_lnk="$(readlink "$dst/scripts/wallpaper.sh" || true)"
        rm -rf "$dst/scripts"
        mkdir -p "$dst/scripts"
        cp -a --no-preserve=ownership "$src_root/scripts/." "$dst/scripts/"
        find "$dst/scripts" -type f -name '*.sh' -exec chmod +x {} + 2>/dev/null || true
        if [[ -n "$wp_lnk" && ! -e "$dst/scripts/wallpaper.sh" ]]; then
            ln -sfn "$wp_lnk" "$dst/scripts/wallpaper.sh"
        fi
    fi

    # Actualizar hyprland.lua, defaults/, conf/ y archivos raíz del repo (nunca local/ ni hyprsunset.conf)
    local top
    for top in defaults conf; do
        if [[ -d "$src_root/$top" ]]; then
            mkdir -p "$dst/$top"
            cp -a --no-preserve=ownership "$src_root/$top/." "$dst/$top/"
        fi
    done
    for top in hyprland.lua LICENSE README.md .gitignore; do
        if [[ -f "$src_root/$top" ]]; then
            cp -af --no-preserve=ownership "$src_root/$top" "$dst/$top"
        fi
    done

    mkdir -p "$dst/local"
    if [[ ! -f "$dst/hyprsunset.conf" && -f "$dst/defaults/hyprsunset.conf" ]]; then
        cp -a --no-preserve=ownership "$dst/defaults/hyprsunset.conf" "$dst/hyprsunset.conf"
    fi

    mv -f "$new_manifest" "$HYPR_TRACKED_FILE"
    _DEPLOYED_HYPR_COMMIT="$(_read_repo_commit "$src_root" "BUNDLE_HYPR_COMMIT")"
}

_upd_reapply_user_preferences() {
    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local cfg_dir="$XDG_CONFIG_HOME/cripertoshell"
    [[ -d "$qs_dir" ]] || return 0

    if [[ -f "$cfg_dir/font.conf" && -x "$qs_dir/scripts/settings/apply-system-font.sh" ]]; then
        local f_fam f_sz m_fam m_sz
        f_fam="$(awk -F'=' '/^[[:space:]]*systemFontFamily[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/font.conf" 2>/dev/null | xargs || true)"
        f_sz="$(awk -F'=' '/^[[:space:]]*systemFontSize[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/font.conf" 2>/dev/null | xargs || true)"
        m_fam="$(awk -F'=' '/^[[:space:]]*systemMonospaceFontFamily[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/font.conf" 2>/dev/null | xargs || true)"
        m_sz="$(awk -F'=' '/^[[:space:]]*systemMonospaceFontSize[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/font.conf" 2>/dev/null | xargs || true)"
        if [[ -n "$f_fam" && -n "$f_sz" && -n "$m_fam" && -n "$m_sz" ]]; then
            "$qs_dir/scripts/settings/apply-system-font.sh" "$f_fam" "$f_sz" "$m_fam" "$m_sz" >/dev/null 2>&1 || true
        fi
    fi

    if [[ -f "$cfg_dir/icontheme.conf" ]]; then
        local a_th c_th c_sz
        a_th="$(awk -F'=' '/^[[:space:]]*appTheme[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/icontheme.conf" 2>/dev/null | xargs || true)"
        c_th="$(awk -F'=' '/^[[:space:]]*cursorTheme[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/icontheme.conf" 2>/dev/null | xargs || true)"
        c_sz="$(awk -F'=' '/^[[:space:]]*cursorSize[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/icontheme.conf" 2>/dev/null | xargs || true)"
        if [[ -n "$a_th" && -x "$qs_dir/scripts/settings/apply-icon-theme.sh" ]]; then
            "$qs_dir/scripts/settings/apply-icon-theme.sh" "$a_th" >/dev/null 2>&1 || true
        fi
        if [[ -n "$c_th" && -n "$c_sz" && -x "$qs_dir/scripts/settings/apply-cursor-theme.sh" ]]; then
            "$qs_dir/scripts/settings/apply-cursor-theme.sh" "$c_th" "$c_sz" >/dev/null 2>&1 || true
        fi
    fi

    if [[ -x "$qs_dir/scripts/theme/apply-window-opacity.sh" ]]; then
        "$qs_dir/scripts/theme/apply-window-opacity.sh" >/dev/null 2>&1 || true
    fi

    if [[ -s "$XDG_CACHE_HOME/qs-wallpaper/current" && -x "$qs_dir/scripts/runtime/wallpaper.sh" ]]; then
        local cur_wp
        cur_wp="$(head -n1 "$XDG_CACHE_HOME/qs-wallpaper/current" 2>/dev/null | tr -d '\r' || true)"
        if [[ -n "$cur_wp" && -f "$cur_wp" ]]; then
            "$qs_dir/scripts/runtime/wallpaper.sh" --theme-only -q "$cur_wp" >/dev/null 2>&1 || true
        fi
    fi
}

_upd_apply_optional_dots() {
    local bak_dir="$1"
    local filter="$UPDATE_DOTS"

    _upd_scan_dots
    if [[ "${#DOTS_SCAN_OUTDATED[@]}" -eq 0 ]]; then
        log_ok "$(_m "Otros dotfiles en ~/.config ya están al día" "Other ~/.config dotfiles are already up to date")"
        return 0
    fi

    if [[ "$filter" == "ask" ]]; then
        if [[ "$AUTO_YES" -eq 1 || ! -t 0 ]]; then
            log_info "$(_m "Otros dotfiles opcionales omitidos por defecto (${#DOTS_SCAN_OUTDATED[@]} con novedades; pasá --update-dots=infra|all)" "Optional dotfiles skipped by default (${#DOTS_SCAN_OUTDATED[@]} outdated; pass --update-dots=infra|all)")"
            return 0
        fi
        printf "\n  ${C_BLU}%s${C_RST}\n" "$(_m "Otros .confs opcionales (OS/dots) con novedades (${#DOTS_SCAN_OUTDATED[@]} archivo(s), ${#DOTS_SCAN_CONFLICTS[@]} editado(s) en local):" "Optional .confs (OS/dots) with updates (${#DOTS_SCAN_OUTDATED[@]} file(s), ${#DOTS_SCAN_CONFLICTS[@]} edited locally):")"
        printf "    n) %s\n" "$(_m "Omitir (default — mantiene todos tus .confs actuales)" "Skip (default — keeps all your current .confs)")"
        printf "    i) %s\n" "$(_m "Solo infraestructura (uwsm, matugen, Kvantum, qt5ct/qt6ct qss, portales)" "Infrastructure only (uwsm, matugen, Kvantum, qt5ct/qt6ct qss, portals)")"
        printf "    a) %s\n" "$(_m "Todos los opcionales (con protección 3-way de cambios locales)" "All optional dotfiles (with 3-way protection for local edits)")"
        local ans=""
        read -r -p "  $(_m "Elegí [n/i/a] (default: n):" "Select [n/i/a] (default: n):") " ans || true
        case "${ans,,}" in
            i|infra) filter="infra" ;;
            a|all)   filter="all" ;;
            *)       filter="none" ;;
        esac
    fi

    if [[ "$filter" == "none" ]]; then
        log_info "$(_m "Actualización opcional de OS/dots omitida" "Optional OS/dots update skipped")"
        return 0
    fi

    local applied_count=0 kept_count=0 uwsm_changed=0 appearance_changed=0
    local entry rel state tier src dst tmp_up policy_choice ans
    for entry in "${DOTS_SCAN_STATES[@]}"; do
        IFS=$'\t' read -r rel state tier <<< "$entry"
        _upd_tier_matches "$tier" "$rel" "$filter" || continue

        src="$HOME_SRC/$rel"
        dst="$(_dot_resolve_target_path "$rel")"
        [[ -f "$src" ]] || continue
        tmp_up="$(mktemp)"
        _dot_render_upstream_file "$src" "$tmp_up"

        local do_write=0
        if [[ "$state" == "new" || "$state" == "safe" ]]; then
            do_write=1
        else
            # Conflicto: usuario editó el archivo tras instalar (ej: portals.conf, kitty.conf)
            policy_choice="$CONFLICT_POLICY"
            if [[ "$policy_choice" == "ask" ]]; then
                if [[ "$AUTO_YES" -eq 1 || ! -t 0 ]]; then
                    policy_choice="new"
                else
                    while true; do
                        printf "\n  ${C_YLW}[%s]${C_RST} %s\n" "$(_m "Modificado localmente" "Locally modified")" "$dst"
                        printf "    k) %s\n" "$(_m "Mantener el mío y guardar novedad como .criperto-new (recomendado)" "Keep mine and save upstream as .criperto-new (recommended)")"
                        printf "    d) %s\n" "$(_m "Ver diferencias (diff -u)" "Show diff (diff -u)")"
                        printf "    r) %s\n" "$(_m "Reemplazar (hace respaldo en update-backups/)" "Replace (saves backup in update-backups/)")"
                        read -r -p "  $(_m "Opción [k/d/r] (default: k):" "Choice [k/d/r] (default: k):") " ans || { policy_choice="new"; break; }
                        case "${ans,,}" in
                            d|diff)
                                diff -u "$dst" "$tmp_up" | head -n 60 || true
                                ;;
                            r|replace)
                                policy_choice="backup-overwrite"
                                break
                                ;;
                            ""|k|keep|new)
                                policy_choice="new"
                                break
                                ;;
                        esac
                    done
                fi
            fi

            case "$policy_choice" in
                backup-overwrite)
                    do_write=1
                    ;;
                keep)
                    kept_count=$((kept_count + 1))
                    ;;
                *)
                    mkdir -p "$(dirname "$dst")"
                    cp -f "$tmp_up" "${dst}.criperto-new"
                    kept_count=$((kept_count + 1))
                    log_info "$(_m "Conservado local:" "Preserved local:") $dst → ${dst}.criperto-new"
                    ;;
            esac
        fi

        if [[ "$do_write" -eq 1 ]]; then
            if [[ -e "$dst" ]]; then
                mkdir -p "$bak_dir/dots/$(dirname "$rel")"
                cp -a "$dst" "$bak_dir/dots/$rel" 2>/dev/null || true
            fi
            mkdir -p "$(dirname "$dst")"
            cp -f "$tmp_up" "$dst"
            applied_count=$((applied_count + 1))
            [[ "$rel" == .config/uwsm/* ]] && uwsm_changed=1
            [[ "$tier" == "terminals" || "$tier" == "appearance" || "$rel" == .config/matugen/* ]] && appearance_changed=1
        fi
        rm -f "$tmp_up"
    done

    _record_dots_hashes
    if [[ "$uwsm_changed" -eq 1 ]] && command -v systemctl >/dev/null 2>&1; then
        systemctl --user daemon-reload >/dev/null 2>&1 || true
    fi
    if [[ "$appearance_changed" -eq 1 ]]; then
        _upd_reapply_user_preferences
    fi
    log_ok "$(_m "Dotfiles opcionales procesados → aplicados: $applied_count | protegidos locales: $kept_count" "Optional dotfiles processed → applied: $applied_count | local edits preserved: $kept_count")"
}

_upd_init_sudo_askpass_preferred() {
    if [[ -n "${PRIV_MODE:-}" ]]; then
        return 0
    fi
    local qs_askpass="$XDG_CONFIG_HOME/quickshell/CripertoShell/modules/polkit/asksudo"
    if [[ -n "${WAYLAND_DISPLAY:-}" && -x "$qs_askpass" ]] && command -v qs >/dev/null 2>&1 \
        && qs -c CripertoShell ipc show 2>/dev/null | grep -qi "asksudo"; then
        export SUDO_ASKPASS="$qs_askpass"
        if sudo -A -v 2>/dev/null; then
            PRIV_MODE="sudo-askpass"
            _start_sudo_keepalive
            return 0
        fi
        unset SUDO_ASKPASS
    fi
    # Fallback automático vía _detect_sudo_askpass o sudo interactivo normal en terminal
    _init_privilege_escalation
}

_upd_install_missing_packages() {
    if [[ "$SKIP_PKGS" -eq 1 ]]; then
        log_info "$(_m "Comprobación de paquetes nuevos omitida (--skip-pkgs)" "New package check skipped (--skip-pkgs)")"
        return 0
    fi

    _upd_scan_new_packages
    local total_missing=$(( ${#UPD_NEW_PACMAN[@]} + ${#UPD_NEW_AUR[@]} + UPD_NOTES_MISSING ))
    if [[ "$total_missing" -eq 0 ]]; then
        log_ok "$(_m "No hay paquetes nuevos faltantes en packages.txt" "No new missing packages in packages.txt")"
        return 0
    fi

    printf "\n  ${C_BLU}%s${C_RST}\n" "$(_m "Paquetes nuevos faltantes detectados (no modifica paquetes ya instalados):" "New missing packages detected (already installed packages untouched):")"
    printf "    ${C_BLU}Pacman (%d):${C_RST} %s\n" "${#UPD_NEW_PACMAN[@]}" "${UPD_NEW_PACMAN[*]:-—}"
    printf "    ${C_YLW}AUR / paru (%d):${C_RST} %s\n" "${#UPD_NEW_AUR[@]}" "${UPD_NEW_AUR[*]:-—}"
    if [[ "$UPD_NOTES_MISSING" -eq 1 ]]; then
        printf "    ${C_GRN}criperto-notes:${C_RST} %s\n" "${UPD_NOTES_REM_VER:-GitHub / [criperto]}"
    fi

    if ! confirm "$(_m "¿Instalar estos paquetes nuevos ahora?" "Install these new packages now?")" "Y"; then
        log_info "$(_m "Instalación de paquetes nuevos omitida por el usuario" "New package installation skipped by user")"
        return 0
    fi

    _upd_init_sudo_askpass_preferred || return 1

    if [[ "${#UPD_NEW_PACMAN[@]}" -gt 0 ]]; then
        _sudo pacman -Sy --needed --noconfirm "${UPD_NEW_PACMAN[@]}" || \
            _sudo pacman -S --needed "${UPD_NEW_PACMAN[@]}" || \
            log_warn "$(_m "Algunos paquetes de pacman no se pudieron instalar" "Some pacman packages failed to install")"
    fi

    if [[ "${#UPD_NEW_AUR[@]}" -gt 0 ]]; then
        if ! _ensure_paru; then
            log_warn "$(_m "'paru' no disponible; omitiendo paquetes AUR nuevos: ${UPD_NEW_AUR[*]}" "'paru' unavailable; skipping new AUR packages: ${UPD_NEW_AUR[*]}")"
        else
            _paru_exec -S --needed --noconfirm --skipreview --noprovides "${UPD_NEW_AUR[@]}" || \
                log_warn "$(_m "Algunos paquetes AUR no se pudieron instalar" "Some AUR packages failed to install")"
        fi
    fi

    if [[ "$UPD_NOTES_MISSING" -eq 1 ]]; then
        _install_criperto_notes
    fi
}

_upd_sync_system_layer_if_possible() {
    if [[ "$NO_SYSTEM_WIDE" -eq 1 ]]; then
        log_info "$(_m "Sincronización global /etc/skel omitida (--no-system-wide)" "System-wide /etc/skel sync skipped (--no-system-wide)")"
        return 0
    fi
    if ! _user_can_sudo && [[ "$EUID" -ne 0 ]]; then
        log_info "$(_m "Usuario sin sudo; omitiendo /etc/skel y $SYS_LOCAL_BIN" "Non-sudo user; skipping /etc/skel and $SYS_LOCAL_BIN")"
        return 0
    fi
    if [[ -z "${PRIV_MODE:-}" && "$EUID" -ne 0 ]]; then
        if ! sudo -n true 2>/dev/null; then
            if ! confirm "$(_m "¿Sincronizar /etc/skel y $SYS_LOCAL_BIN?" "Sync /etc/skel and $SYS_LOCAL_BIN?")" "Y"; then
                return 0
            fi
            _upd_init_sudo_askpass_preferred || return 0
        fi
    fi

    _install_system_layer
    local stage_dir
    stage_dir="$(mktemp -d)"
    _stage_skel_tree "$stage_dir"
    _install_etc_skel "$stage_dir"
    rm -rf "$stage_dir"
}

phase_update() {
    _upd_resolve_repo_vars
    log_step "$(_m "Actualización CripertoOS (CripertoShell + Hyprland + Dotfiles)" "CripertoOS Update (CripertoShell + Hyprland + Dotfiles)")"

    # Paso 0: auto-actualizar CripertoOS (git limpio o copia OS.zip vía caché espejo)
    if [[ "$SKIP_OS_SELF_UPDATE" -eq 0 ]]; then
        if [[ -d "$SCRIPT_DIR/.git" ]]; then
            if [[ -z "$(git -C "$SCRIPT_DIR" status --porcelain 2>/dev/null || true)" ]]; then
                local before_os_sha after_os_sha
                before_os_sha="$(git -C "$SCRIPT_DIR" rev-parse HEAD 2>/dev/null || true)"
                if GIT_TERMINAL_PROMPT=0 git -C "$SCRIPT_DIR" pull --ff-only origin "$UPD_OS_BRANCH" >/dev/null 2>&1; then
                    after_os_sha="$(git -C "$SCRIPT_DIR" rev-parse HEAD 2>/dev/null || true)"
                    if [[ -n "$before_os_sha" && "$before_os_sha" != "$after_os_sha" ]]; then
                        log_ok "$(_m "CripertoOS actualizado ($before_os_sha -> $after_os_sha); relanzando..." "CripertoOS updated ($before_os_sha -> $after_os_sha); restarting...")"
                        exec bash "$SCRIPT_DIR/setup.sh" "${_ORIG_ARGS[@]}" --skip-os-self-update
                    fi
                fi
            else
                log_warn "$(_m "CripertoOS en $SCRIPT_DIR tiene cambios sin commitear; se usa el estado local." "CripertoOS at $SCRIPT_DIR has uncommitted changes; keeping current checkout.")"
            fi
        else
            local cur_os_sha os_rem_sha os_cache="$XDG_CACHE_HOME/criperto-repos/CripertoShell"
            cur_os_sha="$(_upd_read_state_var "OS_COMMIT" "$(_read_repo_commit "$SCRIPT_DIR" "BUNDLE_OS_COMMIT")")"
            os_rem_sha="$(timeout 6 env GIT_TERMINAL_PROMPT=0 git ls-remote "$UPD_OS_REPO" "refs/heads/$UPD_OS_BRANCH" 2>/dev/null | awk '{print $1; exit}' || true)"
            if [[ -n "$os_rem_sha" && "$os_rem_sha" != "$cur_os_sha" ]]; then
                if _upd_fetch_mirror_repo "$UPD_OS_REPO" "$UPD_OS_BRANCH" "$os_cache" "CripertoOS"; then
                    mkdir -p "$CRIPERTO_STATE_DIR"
                    printf '%s\n' "$os_cache" > "$CRIPERTO_STATE_DIR/installer-dir"
                    log_ok "$(_m "CripertoOS actualizado ($UPD_OS_BRANCH); relanzando..." "CripertoOS updated ($UPD_OS_BRANCH); restarting...")"
                    exec bash "$os_cache/setup.sh" "${_ORIG_ARGS[@]}" --skip-os-self-update
                fi
            fi
        fi
    fi

    # Paso 1: respaldo incremental antes de aplicar cambios
    local bak_ts bak_dir
    bak_ts="$(date +%Y%m%d_%H%M%S)"
    bak_dir="$UPDATE_BACKUPS_DIR/$bak_ts"
    mkdir -p "$bak_dir"

    # Paso 2: CripertoShell (~/.config/quickshell) manteniendo ~/.config/cripertoshell/*.conf
    log_step "$(_m "Paso 1/4: Actualizando CripertoShell (conservando ~/.config/cripertoshell/*.conf)" "Step 1/4: Updating CripertoShell (preserving ~/.config/cripertoshell/*.conf)")"
    local qs_root="$XDG_CONFIG_HOME/quickshell"
    local qs_dir="$qs_root/CripertoShell"
    if [[ -d "$qs_dir" ]]; then
        mkdir -p "$bak_dir/quickshell"
        cp -a "$qs_dir" "$bak_dir/quickshell/CripertoShell" 2>/dev/null || true
    fi

    if [[ -d "$qs_root/.git" ]]; then
        QUICKSHELL_BRANCH="$UPD_QS_BRANCH" _sync_existing_git_checkout "$qs_root" "Quickshell-config" "$UPD_QS_BRANCH" 1
    else
        local qs_cache="$XDG_CACHE_HOME/criperto-repos/Quickshell-config"
        local qs_local_fallback=""
        qs_local_fallback="$(_find_local_repo_fallback "quickshell" 2>/dev/null || true)"
        if _upd_fetch_mirror_repo "$UPD_QS_REPO" "$UPD_QS_BRANCH" "$qs_cache" "Quickshell-config"; then
            _extract_cripertoshell_only "$qs_cache" "$qs_root"
            _DEPLOYED_QS_COMMIT="$(_read_repo_commit "$qs_cache")"
            log_ok "$(_m "CripertoShell actualizado desde $UPD_QS_BRANCH" "CripertoShell updated from $UPD_QS_BRANCH")"
        elif [[ -n "$qs_local_fallback" ]] && _extract_cripertoshell_only "$qs_local_fallback" "$qs_root"; then
            _DEPLOYED_QS_COMMIT="$(_read_repo_commit "$qs_local_fallback" "BUNDLE_QS_COMMIT")"
            log_ok "$(_m "CripertoShell actualizado desde origen local ($qs_local_fallback)" "CripertoShell updated from local source ($qs_local_fallback)")"
        else
            log_warn "$(_m "No se pudo descargar actualización de Quickshell-config; se conserva instalación actual." "Could not fetch Quickshell-config update; keeping current install.")"
        fi
    fi

    mkdir -p "$XDG_CONFIG_HOME/cripertoshell"
    if [[ -x "$qs_dir/scripts/setup/post-update.sh" ]]; then
        "$qs_dir/scripts/setup/post-update.sh" --refresh-themes "$qs_dir" "$XDG_CONFIG_HOME/cripertoshell" >/dev/null || true
    fi

    # Paso 3: Hyprland (defaults/, conf/, hyprland.lua + sobrescritura de scripts/; conserva local/*.local.lua)
    log_step "$(_m "Paso 2/4: Actualizando Hyprland (defaults/, conf/ y scripts/; local/*.local.lua intactos)" "Step 2/4: Updating Hyprland (defaults/, conf/ & scripts/; local/*.local.lua untouched)")"
    local hypr_dir="$XDG_CONFIG_HOME/hypr"
    if [[ -d "$hypr_dir/.git" ]]; then
        mkdir -p "$bak_dir/hypr"
        for item in hyprland.lua defaults conf scripts; do
            [[ -e "$hypr_dir/$item" ]] && cp -a "$hypr_dir/$item" "$bak_dir/hypr/" 2>/dev/null || true
        done
        HYPRLAND_BRANCH="$UPD_HYPR_BRANCH" _sync_existing_git_checkout "$hypr_dir" "Hyprland-config" "$UPD_HYPR_BRANCH" 1
        [[ -d "$hypr_dir/scripts" ]] && find "$hypr_dir/scripts" -type f -name '*.sh' -exec chmod +x {} + 2>/dev/null || true
    else
        local hypr_cache="$XDG_CACHE_HOME/criperto-repos/Hyprland-config"
        local hypr_local_fallback=""
        hypr_local_fallback="$(_find_local_repo_fallback "hypr" 2>/dev/null || true)"
        if _upd_fetch_mirror_repo "$UPD_HYPR_REPO" "$UPD_HYPR_BRANCH" "$hypr_cache" "Hyprland-config"; then
            _upd_sync_hypr_clean_from_source "$hypr_cache" "$bak_dir"
            log_ok "$(_m "Hyprland base y scripts/ actualizados desde $UPD_HYPR_BRANCH (local/*.local.lua conservados)" "Hyprland base & scripts/ updated from $UPD_HYPR_BRANCH (local/*.local.lua kept)")"
        elif [[ -n "$hypr_local_fallback" ]]; then
            _upd_sync_hypr_clean_from_source "$hypr_local_fallback" "$bak_dir"
            log_ok "$(_m "Hyprland actualizado desde origen local ($hypr_local_fallback)" "Hyprland updated from local source ($hypr_local_fallback)")"
        else
            log_warn "$(_m "No se pudo descargar actualización de Hyprland-config; se conserva estado actual." "Could not fetch Hyprland-config update; keeping current state.")"
        fi
    fi

    # Paso 4: Otros .confs opcionales (OS/dots) + Paquetes nuevos faltantes
    log_step "$(_m "Paso 3/4: Otros dotfiles opcionales y paquetes nuevos" "Step 3/4: Optional dotfiles & new packages")"
    _upd_apply_optional_dots "$bak_dir"
    _upd_install_missing_packages

    # Paso 5: Symlinks, estado, /etc/skel y recarga en vivo (con guardia lockscreen)
    log_step "$(_m "Paso 4/4: Symlinks, capa compartida y recarga en vivo" "Step 4/4: Symlinks, shared layer & live reload")"
    _DEPLOYED_QS_BRANCH="$UPD_QS_BRANCH"
    _DEPLOYED_HYPR_BRANCH="$UPD_HYPR_BRANCH"
    _fix_symlinks
    _write_repos_state
    _upd_sync_system_layer_if_possible
    _upd_prune_backups

    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
        hyprctl reload >/dev/null 2>&1 || true
        log_ok "$(_m "Hyprland recargado (hyprctl reload)" "Hyprland reloaded (hyprctl reload)")"
    fi

    if [[ -x "$qs_dir/scripts/cli/qs-reload" ]] && command -v qs >/dev/null 2>&1 && qs -c CripertoShell ipc show >/dev/null 2>&1; then
        local lock_st
        lock_st="$(qs -c CripertoShell ipc call lockscreen isLocked 2>/dev/null || true)"
        if [[ "$lock_st" == *"true"* ]]; then
            log_warn "$(_m "Pantalla bloqueada: recarga de Quickshell diferida hasta desbloquear." "Screen locked: Quickshell reload deferred until unlock.")"
        else
            "$qs_dir/scripts/cli/qs-reload" || true
        fi
    fi

    log_ok "$(_m "Actualización completada. Respaldo en $bak_dir" "Update completed. Backup saved to $bak_dir")"
}

phase_update_rollback() {
    log_step "$(_m "Rollback de última actualización" "Rolling back last update")"
    local latest=""
    if [[ -d "$UPDATE_BACKUPS_DIR" ]]; then
        latest="$(find "$UPDATE_BACKUPS_DIR" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | LC_ALL=C sort | tail -n1 || true)"
    fi
    if [[ -z "$latest" || ! -d "$latest" ]]; then
        log_fail "$(_m "No se encontró ningún respaldo previo en $UPDATE_BACKUPS_DIR" "No previous update backup found in $UPDATE_BACKUPS_DIR")"
        return 1
    fi

    if [[ -d "$latest/quickshell/CripertoShell" && ! -d "$XDG_CONFIG_HOME/quickshell/.git" ]]; then
        rm -rf "$XDG_CONFIG_HOME/quickshell/CripertoShell"
        cp -a "$latest/quickshell/CripertoShell" "$XDG_CONFIG_HOME/quickshell/CripertoShell"
        log_ok "$(_m "Restaurado CripertoShell desde $latest" "Restored CripertoShell from $latest")"
    fi

    if [[ -d "$latest/hypr" && ! -d "$XDG_CONFIG_HOME/hypr/.git" ]]; then
        local item
        for item in hyprland.lua defaults conf scripts; do
            if [[ -e "$latest/hypr/$item" ]]; then
                rm -rf "$XDG_CONFIG_HOME/hypr/$item"
                cp -a "$latest/hypr/$item" "$XDG_CONFIG_HOME/hypr/$item"
            fi
        done
        log_ok "$(_m "Restaurado Hyprland base/scripts desde $latest" "Restored Hyprland base/scripts from $latest")"
    fi

    if [[ -d "$latest/dots" ]]; then
        local bfile rel dst
        while IFS= read -r -d '' bfile; do
            rel="${bfile#"$latest/dots/"}"
            dst="$(_dot_resolve_target_path "$rel")"
            mkdir -p "$(dirname "$dst")"
            cp -a "$bfile" "$dst"
        done < <(find "$latest/dots" -type f -print0)
        _record_dots_hashes
        log_ok "$(_m "Restaurados dotfiles modificados desde $latest" "Restored modified dotfiles from $latest")"
    fi

    _fix_symlinks
    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
        hyprctl reload >/dev/null 2>&1 || true
    fi
    log_ok "$(_m "Rollback completado ($latest)" "Rollback completed ($latest)")"
}
