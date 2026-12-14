#!/usr/bin/env bash
# CripertoOS step 10 — Motor de actualización modular (CripertoShell, Hyprland, dots, paquetes, ramas)
# Sourced by setup.sh
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_upd_is_criperto_installed() {
    if [[ -f "$CRIPERTO_STATE_DIR/installing" && ! -f "$CRIPERTO_STATE_DIR/initialized" ]]; then
        return 1
    fi
    [[ -f "$XDG_CONFIG_HOME/quickshell/CripertoShell/shell.qml" ]] || return 1
    if [[ -d "$XDG_CONFIG_HOME/hypr" \
        || -f "$CRIPERTO_STATE_DIR/manifest.tsv" \
        || -f "$CRIPERTO_STATE_DIR/repos-state.env" \
        || -x "$SYS_LOCAL_BIN/criperto-user-init" ]]; then
        return 0
    fi
    return 1
}

_upd_read_updates_conf_var() {
    local key="$1"
    local default_val="${2:-}"
    local conf="$XDG_CONFIG_HOME/cripertoshell/updates.conf"
    if [[ -r "$conf" ]]; then
        local v=""
        v="$(awk -F'=' -v k="$key" '
            /^[[:space:]]*#/ { next }
            {
                lhs = $1
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", lhs)
                if (lhs == k) {
                    val = substr($0, index($0, "=") + 1)
                    gsub(/^[[:space:]]+|[[:space:]]+$/, "", val)
                    print val
                    exit
                }
            }
        ' "$conf" 2>/dev/null | tr -d '\r' || true)"
        if [[ -n "$v" ]]; then
            printf '%s\n' "$v"
            return 0
        fi
    fi
    printf '%s\n' "$default_val"
}

_upd_load_updates_conf_defaults() {
    local inc_dots inst_pkgs sys_wide custom_br ch_br os_br qs_br hy_br
    inc_dots="$(_upd_read_updates_conf_var "includeOptionalDots" "false")"
    inst_pkgs="$(_upd_read_updates_conf_var "installMissingPackages" "true")"
    sys_wide="$(_upd_read_updates_conf_var "syncSystemWide" "true")"
    custom_br="$(_upd_read_updates_conf_var "customBranchesMode" "false")"
    ch_br="$(_upd_read_updates_conf_var "channelBranch" "")"
    os_br="$(_upd_read_updates_conf_var "osBranchOverride" "")"
    qs_br="$(_upd_read_updates_conf_var "qsBranchOverride" "")"
    hy_br="$(_upd_read_updates_conf_var "hyprBranchOverride" "")"

    if [[ "${_UPDATE_DOTS_EXPLICIT:-0}" -eq 0 && "$UPDATE_DOTS" == "ask" ]]; then
        if [[ "${inc_dots,,}" == "true" ]]; then
            UPDATE_DOTS="all"
        else
            UPDATE_DOTS="none"
        fi
    fi
    if [[ "${_CONFLICT_POLICY_EXPLICIT:-0}" -eq 0 && "$CONFLICT_POLICY" == "ask" ]]; then
        if [[ "$AUTO_YES" -eq 1 || ! -t 0 ]]; then
            CONFLICT_POLICY="new"
        fi
    fi
    if [[ "${_SKIP_PKGS_EXPLICIT:-0}" -eq 0 && "${inst_pkgs,,}" == "false" ]]; then
        SKIP_PKGS=1
    fi
    if [[ "${_NO_SYSWIDE_EXPLICIT:-0}" -eq 0 && "${sys_wide,,}" == "false" ]]; then
        NO_SYSTEM_WIDE=1
    fi
    if [[ -z "${CHANNEL_BRANCH:-}" && "${_REPO_BRANCH_EXPLICIT:-0}" -eq 0 && -z "${OS_BRANCH:-}" && -z "${QUICKSHELL_BRANCH:-}" && -z "${HYPRLAND_BRANCH:-}" ]]; then
        if [[ "${custom_br,,}" == "true" ]]; then
            [[ -n "$os_br" ]] && OS_BRANCH="$os_br"
            [[ -n "$qs_br" ]] && QUICKSHELL_BRANCH="$qs_br"
            [[ -n "$hy_br" ]] && HYPRLAND_BRANCH="$hy_br"
        elif [[ -n "$ch_br" ]]; then
            CHANNEL_BRANCH="$ch_br"
        fi
    fi
}

_upd_read_state_var() {
    local key="$1"
    local default_val="${2:-}"
    if [[ -r "$REPOS_STATE_FILE" ]]; then
        local v=""
        v="$(awk -F'=' -v k="$key" '$1 == k { print substr($0, index($0, "=") + 1); exit }' "$REPOS_STATE_FILE" 2>/dev/null | tr -d '\r' || true)"
        if [[ -n "$v" ]]; then
            printf '%s\n' "$v"
            return 0
        fi
    fi
    printf '%s\n' "$default_val"
}

_upd_sanitize_branch() {
    local candidate="${1:-}"
    local fallback="${2:-main}"
    if _is_valid_branch_name "$candidate"; then
        printf '%s\n' "$candidate"
    elif _is_valid_branch_name "$fallback"; then
        printf '%s\n' "$fallback"
    else
        printf 'main\n'
    fi
}

_upd_resolve_repo_vars() {
    # Cargar QS_PKG_MODE / NOTES_PKG_MODE persistidos cuando corremos --check-updates / --update
    if [[ -z "${QS_PKG_MODE:-}" ]]; then
        QS_PKG_MODE="$(_upd_read_state_var "QS_PKG_MODE" "")"
        if [[ -z "$QS_PKG_MODE" ]] && command -v pacman >/dev/null 2>&1 && pacman -Qq quickshell-git >/dev/null 2>&1; then
            QS_PKG_MODE="git"
        fi
        [[ -n "$QS_PKG_MODE" ]] || QS_PKG_MODE="bin"
    fi
    if [[ -z "${NOTES_PKG_MODE:-}" ]]; then
        NOTES_PKG_MODE="$(_upd_read_state_var "NOTES_PKG_MODE" "bin")"
    fi

    UPD_OS_REPO="${OS_REPO}"
    UPD_OS_ACTIVE_BRANCH="$(_read_repo_branch "$SCRIPT_DIR" "BUNDLE_OS_BRANCH")"
    [[ -n "$UPD_OS_ACTIVE_BRANCH" ]] || UPD_OS_ACTIVE_BRANCH="$(_upd_read_state_var "OS_BRANCH" "$REPO_BRANCH")"
    UPD_OS_ACTIVE_BRANCH="$(_upd_sanitize_branch "$UPD_OS_ACTIVE_BRANCH" "main")"

    UPD_QS_REPO="$(_upd_read_state_var "QS_REPO" "$QUICKSHELL_REPO")"
    [[ "$QUICKSHELL_REPO" != "https://github.com/Criperto/Quickshell-config.git" ]] && UPD_QS_REPO="$QUICKSHELL_REPO"
    UPD_QS_ACTIVE_BRANCH="$(_upd_read_state_var "QS_BRANCH" "$REPO_BRANCH")"
    if [[ -d "$XDG_CONFIG_HOME/quickshell/.git" ]]; then
        local live_qs_b=""
        live_qs_b="$(git -C "$XDG_CONFIG_HOME/quickshell" symbolic-ref --short HEAD 2>/dev/null || true)"
        [[ -n "$live_qs_b" ]] && UPD_QS_ACTIVE_BRANCH="$live_qs_b"
    fi
    UPD_QS_ACTIVE_BRANCH="$(_upd_sanitize_branch "$UPD_QS_ACTIVE_BRANCH" "main")"

    UPD_HYPR_REPO="$(_upd_read_state_var "HYPR_REPO" "$HYPRLAND_REPO")"
    [[ "$HYPRLAND_REPO" != "https://github.com/Criperto/Hyprland-config.git" ]] && UPD_HYPR_REPO="$HYPRLAND_REPO"
    UPD_HYPR_ACTIVE_BRANCH="$(_upd_read_state_var "HYPR_BRANCH" "$REPO_BRANCH")"
    if [[ -d "$XDG_CONFIG_HOME/hypr/.git" ]]; then
        local live_h_b=""
        live_h_b="$(git -C "$XDG_CONFIG_HOME/hypr" symbolic-ref --short HEAD 2>/dev/null || true)"
        [[ -n "$live_h_b" ]] && UPD_HYPR_ACTIVE_BRANCH="$live_h_b"
    fi
    UPD_HYPR_ACTIVE_BRANCH="$(_upd_sanitize_branch "$UPD_HYPR_ACTIVE_BRANCH" "main")"

    local chan=""
    chan="$(_upd_sanitize_branch "${CHANNEL_BRANCH:-}" "")"
    if [[ -n "${CHANNEL_BRANCH:-}" && "$chan" == "${CHANNEL_BRANCH:-}" ]] \
        && ! _os_branch_explicit && ! _quickshell_branch_explicit && ! _hyprland_branch_explicit; then
        # Modo canal unificado (--channel): los repos con esa rama la usan; el resto sigue en main.
        # Solo si ninguno de los 3 repos tiene la rama, los 3 reportan branch_not_found.
        local has_os=0 has_qs=0 has_hy=0
        if command -v git >/dev/null 2>&1; then
            local tdir
            tdir="$(mktemp -d)"
            (timeout 6 env GIT_TERMINAL_PROMPT=0 git ls-remote --heads "$UPD_OS_REPO" "$chan" 2>/dev/null | grep -q . && echo 1 > "$tdir/os" || echo 0 > "$tdir/os") &
            local p1=$!
            (timeout 6 env GIT_TERMINAL_PROMPT=0 git ls-remote --heads "$UPD_QS_REPO" "$chan" 2>/dev/null | grep -q . && echo 1 > "$tdir/qs" || echo 0 > "$tdir/qs") &
            local p2=$!
            (timeout 6 env GIT_TERMINAL_PROMPT=0 git ls-remote --heads "$UPD_HYPR_REPO" "$chan" 2>/dev/null | grep -q . && echo 1 > "$tdir/hy" || echo 0 > "$tdir/hy") &
            local p3=$!
            wait "$p1" "$p2" "$p3" 2>/dev/null || true
            has_os="$(cat "$tdir/os" 2>/dev/null || echo 0)"
            has_qs="$(cat "$tdir/qs" 2>/dev/null || echo 0)"
            has_hy="$(cat "$tdir/hy" 2>/dev/null || echo 0)"
            rm -rf "$tdir"
        fi
        if [[ "$has_os" -eq 0 && "$has_qs" -eq 0 && "$has_hy" -eq 0 ]]; then
            UPD_OS_BRANCH="$chan"
            UPD_QS_BRANCH="$chan"
            UPD_HYPR_BRANCH="$chan"
        else
            UPD_OS_BRANCH=$([[ "$has_os" -eq 1 ]] && echo "$chan" || echo "main")
            UPD_QS_BRANCH=$([[ "$has_qs" -eq 1 ]] && echo "$chan" || echo "main")
            UPD_HYPR_BRANCH=$([[ "$has_hy" -eq 1 ]] && echo "$chan" || echo "main")
        fi
        return 0
    fi

    UPD_OS_BRANCH="$UPD_OS_ACTIVE_BRANCH"
    if _os_branch_explicit; then
        UPD_OS_BRANCH="$(_upd_sanitize_branch "$(_os_target_branch)" "$UPD_OS_ACTIVE_BRANCH")"
    fi

    UPD_QS_BRANCH="$UPD_QS_ACTIVE_BRANCH"
    if _quickshell_branch_explicit; then
        UPD_QS_BRANCH="$(_upd_sanitize_branch "$(_quickshell_target_branch)" "$UPD_QS_ACTIVE_BRANCH")"
    fi

    UPD_HYPR_BRANCH="$UPD_HYPR_ACTIVE_BRANCH"
    if _hyprland_branch_explicit; then
        UPD_HYPR_BRANCH="$(_upd_sanitize_branch "$(_hyprland_target_branch)" "$UPD_HYPR_ACTIVE_BRANCH")"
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

# _upd_probe_repo <url> <target_branch> <active_branch> <live_dir> <cache_dir> <state_commit> -> global _PROBE_*
_upd_probe_repo() {
    local url="$1"
    local branch="$2"
    local active_branch="$3"
    local live_dir="$4"
    local cache_dir="$5"
    local state_commit="$6"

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
        _PROBE_STATUS="missing_git"
        return 0
    fi

    if ! _is_valid_branch_name "$branch"; then
        _PROBE_STATUS="branch_not_found"
        return 0
    fi

    local switching_branch=0
    [[ -n "$active_branch" && "$active_branch" != "$branch" ]] && switching_branch=1

    if [[ -n "$probe_dir" ]]; then
        if timeout 8 env GIT_TERMINAL_PROMPT=0 git -C "$probe_dir" fetch --quiet "$url" "refs/heads/$branch" 2>/dev/null; then
            _PROBE_REMOTE="$(git -C "$probe_dir" rev-parse FETCH_HEAD 2>/dev/null || true)"
            if [[ -n "$_PROBE_LOCAL" && -n "$_PROBE_REMOTE" ]]; then
                if [[ "$_PROBE_LOCAL" == "$_PROBE_REMOTE" ]]; then
                    if [[ "$switching_branch" -eq 1 ]]; then
                        _PROBE_BEHIND=1
                        _PROBE_STATUS="branch_switch"
                    else
                        _PROBE_BEHIND=0
                        _PROBE_STATUS="up_to_date"
                    fi
                else
                    local cnt=""
                    cnt="$(git -C "$probe_dir" rev-list --count "${_PROBE_LOCAL}..FETCH_HEAD" 2>/dev/null || true)"
                    if [[ "$cnt" =~ ^[0-9]+$ && "$cnt" -gt 0 ]]; then
                        _PROBE_BEHIND="$cnt"
                        _PROBE_STATUS=$([[ "$switching_branch" -eq 1 ]] && echo "branch_switch" || echo "updates_available")
                    elif [[ "$switching_branch" -eq 1 || "$_PROBE_IS_GIT" -eq 0 ]]; then
                        _PROBE_BEHIND=1
                        _PROBE_STATUS=$([[ "$switching_branch" -eq 1 ]] && echo "branch_switch" || echo "updates_available")
                    else
                        local rev_cnt=""
                        rev_cnt="$(git -C "$probe_dir" rev-list --count "${_PROBE_REMOTE}..HEAD" 2>/dev/null || true)"
                        if [[ "$rev_cnt" =~ ^[0-9]+$ && "$rev_cnt" -gt 0 ]]; then
                            _PROBE_BEHIND=0
                            _PROBE_STATUS="up_to_date"
                        else
                            _PROBE_BEHIND=1
                            _PROBE_STATUS="updates_available"
                        fi
                    fi
                fi
            elif [[ -n "$_PROBE_REMOTE" ]]; then
                _PROBE_BEHIND=1
                _PROBE_STATUS=$([[ "$switching_branch" -eq 1 ]] && echo "branch_switch" || echo "updates_available")
            fi
            return 0
        fi
        # Si git fetch falló (caché corrupto, rama eliminada o sin internet), caer a ls-remote limpio
    fi

    local ls_out=""
    if ls_out="$(timeout 8 env GIT_TERMINAL_PROMPT=0 git ls-remote "$url" "refs/heads/$branch" 2>/dev/null)"; then
        if [[ -n "$ls_out" ]]; then
            _PROBE_REMOTE="$(awk '{print $1; exit}' <<<"$ls_out")"
            if [[ -n "$_PROBE_LOCAL" && "$_PROBE_LOCAL" == "$_PROBE_REMOTE" && "$switching_branch" -eq 0 ]]; then
                _PROBE_BEHIND=0
                _PROBE_STATUS="up_to_date"
            elif [[ -n "$_PROBE_REMOTE" ]]; then
                _PROBE_BEHIND=1
                _PROBE_STATUS=$([[ "$switching_branch" -eq 1 ]] && echo "branch_switch" || echo "updates_available")
            fi
        else
            # ls-remote salió 0 pero la rama no existe en el remoto
            _PROBE_OFFLINE=0
            _PROBE_BEHIND=0
            _PROBE_STATUS="branch_not_found"
        fi
    else
        _PROBE_OFFLINE=1
        _PROBE_STATUS="offline"
    fi
}

_upd_check_local_integrity() {
    UPD_BROKEN_FILES=()
    UPD_LUA_ERRORS=()
    UPD_MISSING_BINS=()
    UPD_REPAIR_PKGS=()
    UPD_DEPS_META_STATUS="$(_quickshell_deps_meta_status 2>/dev/null || echo "unavailable")"

    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local hypr_dir="$XDG_CONFIG_HOME/hypr"
    local f

    for f in \
        "$qs_dir/shell.qml" \
        "$qs_dir/qmldir" \
        "$qs_dir/Singletons/Theme.qml" \
        "$qs_dir/Singletons/UpdateState.qml" \
        "$hypr_dir/hyprland.lua" \
        "$hypr_dir/defaults/env.lua" \
        "$hypr_dir/defaults/input.lua"
    do
        if [[ ! -s "$f" ]]; then
            UPD_BROKEN_FILES+=("${f#"$XDG_CONFIG_HOME/"}")
        fi
    done

    if command -v luac >/dev/null 2>&1 || command -v luajit >/dev/null 2>&1; then
        if [[ -f "$hypr_dir/hyprland.lua" ]] && ! _lua_syntax_check "$hypr_dir/hyprland.lua" >/dev/null 2>&1; then
            UPD_LUA_ERRORS+=("hypr/hyprland.lua")
        fi
        if [[ -d "$hypr_dir/local" ]]; then
            local lf
            while IFS= read -r -d '' lf; do
                if ! _lua_syntax_check "$lf" >/dev/null 2>&1; then
                    UPD_LUA_ERRORS+=("hypr/local/$(basename "$lf")")
                fi
            done < <(find "$hypr_dir/local" -maxdepth 1 -type f -name '*.local.lua' -print0 2>/dev/null | LC_ALL=C sort -z)
        fi
    fi

    # Detectar binarios críticos faltantes en disco aunque pacman DB los crea instalados
    local qs_repair_pkg="quickshell"
    [[ "${QS_PKG_MODE:-bin}" == "git" ]] && qs_repair_pkg="aur/quickshell-git"

    local pair cmd pkg
    for pair in \
        "qs:$qs_repair_pkg" \
        "hyprctl:hyprland" \
        "matugen:matugen" \
        "git:git" \
        "curl:curl" \
        "jq:jq" \
        "grim:grim" \
        "wl-copy:wl-clipboard"
    do
        cmd="${pair%%:*}"
        pkg="${pair#*:}"
        if ! command -v "$cmd" >/dev/null 2>&1; then
            UPD_MISSING_BINS+=("$cmd")
            if command -v pacman >/dev/null 2>&1 && pacman -Qq "${pkg#*/}" >/dev/null 2>&1; then
                # Pacman cree que está instalado pero el binario desapareció: marcar para reinstalación forzada
                UPD_REPAIR_PKGS+=("${pkg#*/}")
            fi
        fi
    done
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
    DOTS_SCAN_STATES=() # rel\taction(new|safe|conflict)\ttier

    [[ -d "$HOME_SRC" ]] || return 0
    local src rel dst tier tmp_up up_sha loc_sha base_sha
    while IFS= read -r -d '' src; do
        rel="${src#"$HOME_SRC/"}"
        case "$rel" in
            .config/quickshell/*|.config/hypr/*|.local/bin/*) continue ;;
        esac
        _is_runtime_theme_artifact "$rel" && continue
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

    # Sumar paquetes cuyos binarios críticos fueron borrados manualmente del disco
    local rp exists
    for rp in "${UPD_REPAIR_PKGS[@]:-}"; do
        [[ -n "$rp" ]] || continue
        exists=0
        local p
        for p in "${UPD_NEW_PACMAN[@]:-}"; do
            [[ "${p#*/}" == "$rp" ]] && { exists=1; break; }
        done
        if [[ "$exists" -eq 0 ]]; then
            UPD_NEW_PACMAN+=("$rp")
        fi
    done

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

_upd_github_merged_pr_shas() {
    local url="$1"
    local slug=""
    if [[ "$url" =~ github\.com[:/]([^/]+/[^/.]+)(\.git)?$ ]]; then
        slug="${BASH_REMATCH[1]}"
    fi
    [[ -n "$slug" ]] || return 0

    local cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/criperto-os"
    local cache_file="$cache_dir/pr-${slug//\//_}.json"
    local api_json=""
    local now_s mtime_s
    now_s="$(date +%s 2>/dev/null || echo 0)"
    if [[ -r "$cache_file" ]]; then
        mtime_s="$(stat -c %Y "$cache_file" 2>/dev/null || echo 0)"
        if (( now_s > 0 && mtime_s > 0 && (now_s - mtime_s) < 900 )); then
            api_json="$(<"$cache_file")"
        fi
    fi

    if [[ -z "$api_json" ]] && command -v curl >/dev/null 2>&1; then
        api_json="$(curl -fsSL --connect-timeout 2 --max-time 4 \
            "https://api.github.com/repos/${slug}/pulls?state=closed&per_page=25" 2>/dev/null || true)"
        if [[ -n "$api_json" ]]; then
            mkdir -p "$cache_dir"
            printf '%s\n' "$api_json" > "$cache_file" 2>/dev/null || true
        fi
    fi
    [[ -n "$api_json" ]] || return 0

    if command -v jq >/dev/null 2>&1; then
        jq -r '.[]? | select(.merged_at != null) | .head.sha // empty' <<<"$api_json" 2>/dev/null || true
    fi
}

# _upd_fetch_repo_active_branches <key> <url> <out_lines_file> <rc_file>
# Devuelve solo "main" + ramas activas NO mergeadas y recientes (ordenadas por último commit descendente),
# filtrando ramas ya integradas por merge/squash y ramas obsoletas (>30 días sin actividad previas a main).
_upd_fetch_repo_active_branches() {
    local key="$1"
    local url="$2"
    local out_file="$3"
    local rc_file="$4"

    local meta_root="$XDG_CACHE_HOME/criperto-repos/.branches-meta"
    local meta_dir="$meta_root/${key}.git"
    mkdir -p "$meta_root"

    local synced=0
    if [[ -d "$meta_dir/objects" ]]; then
        local cur_url=""
        cur_url="$(git -C "$meta_dir" config --get remote.origin.url 2>/dev/null || true)"
        if [[ "$cur_url" == "$url" ]]; then
            if timeout 8 env GIT_TERMINAL_PROMPT=0 git -C "$meta_dir" fetch --quiet --prune origin '+refs/heads/*:refs/heads/*' 2>/dev/null; then
                synced=1
            fi
        fi
    fi

    if [[ "$synced" -eq 0 ]]; then
        rm -rf "$meta_dir"
        if timeout 10 env GIT_TERMINAL_PROMPT=0 git clone --bare --quiet --filter=tree:0 "$url" "$meta_dir" 2>/dev/null; then
            synced=1
        fi
    fi

    if [[ "$synced" -eq 0 && ! -d "$meta_dir/objects" ]]; then
        printf 'main\t0\n' > "$out_file"
        echo 1 > "$rc_file"
        return 0
    fi

    local base_ref="refs/heads/main"
    if ! git -C "$meta_dir" show-ref --verify --quiet "$base_ref"; then
        base_ref="refs/heads/master"
    fi

    local main_unix=0
    if git -C "$meta_dir" show-ref --verify --quiet "$base_ref"; then
        main_unix="$(git -C "$meta_dir" log -1 --format='%ct' "$base_ref" 2>/dev/null || echo 0)"
        [[ "$main_unix" =~ ^[0-9]+$ ]] || main_unix=0
        printf '%s\t%s\n' "${base_ref#refs/heads/}" "$main_unix" > "$out_file"
    else
        printf 'main\t0\n' > "$out_file"
        echo $([[ "$synced" -eq 1 ]] && echo 0 || echo 1) > "$rc_file"
        return 0
    fi

    local merged_shas=""
    merged_shas="$(_upd_github_merged_pr_shas "$url" || true)"

    local now_unix stale_cutoff
    now_unix="$(date +%s 2>/dev/null || echo "$main_unix")"
    stale_cutoff=$(( now_unix - 30 * 86400 ))

    local line bname bsha bunix
    while IFS=$'\t' read -r bname bsha bunix; do
        [[ -n "$bname" ]] || continue
        [[ "$bname" == "main" || "$bname" == "master" ]] && continue
        [[ "$bunix" =~ ^[0-9]+$ ]] || bunix=0

        # Ocultar ramas cuyo HEAD coincide con una PR recién squash-mergeada
        if [[ -n "$merged_shas" && -n "$bsha" ]] && grep -Fxq "$bsha" <<<"$merged_shas"; then
            continue
        fi

        # Ocultar ramas obsoletas (>30 días sin commits y previas al último commit de main)
        if (( bunix < stale_cutoff && bunix < main_unix )); then
            continue
        fi

        printf '%s\t%s\n' "$bname" "$bunix" >> "$out_file"
    done < <(git -C "$meta_dir" for-each-ref --no-merged="$base_ref" --sort=-committerdate refs/heads \
        --format='%(refname:short)%09%(objectname)%09%(committerdate:unix)' 2>/dev/null || true)

    echo $([[ "$synced" -eq 1 ]] && echo 0 || echo 1) > "$rc_file"
}

_upd_prioritize_main_branches() {
    local -n _arr_ref="$1"
    shift
    _arr_ref=()

    local combined
    combined="$(mktemp)"
    cat "$@" > "$combined" 2>/dev/null || true

    local has_main=0 b ts
    local -A seen=()
    local -a sorted_rest=()

    if awk -F'\t' '$1 == "main" { found=1; exit } END { exit !found }' "$combined" 2>/dev/null; then
        has_main=1
        _arr_ref+=("main")
        seen["main"]=1
    fi

    while IFS=$'\t' read -r ts b; do
        [[ -n "$b" ]] || continue
        if [[ -n "${seen[$b]:-}" ]]; then
            continue
        fi
        seen["$b"]=1
        sorted_rest+=("$b")
    done < <(awk -F'\t' 'NF >= 1 && $1 != "" { t = ($2 + 0); if (t > best[$1]) best[$1] = t } END { for (k in best) printf "%d\t%s\n", best[k], k }' "$combined" \
        | LC_ALL=C sort -t$'\t' -k1,1nr -k2,2)

    rm -f "$combined"
    for b in "${sorted_rest[@]:-}"; do
        [[ -n "$b" ]] && _arr_ref+=("$b")
    done
    [[ "$has_main" -eq 0 && "${#_arr_ref[@]}" -eq 0 ]] && _arr_ref+=("main")
    return 0
}

phase_list_branches() {
    _upd_resolve_repo_vars
    if ! command -v git >/dev/null 2>&1; then
        if [[ "$CHECK_JSON" -eq 1 ]]; then
            printf '{"offline":true,"error":"git not installed","os":["main"],"quickshell":["main"],"hyprland":["main"],"common":["main"]}\n'
        else
            log_warn "$(_m "git no está instalado; no se pueden listar ramas remotas" "git is not installed; cannot list remote branches")"
        fi
        return 0
    fi

    local tmp_dir
    tmp_dir="$(mktemp -d)"
    _upd_fetch_repo_active_branches "os" "$UPD_OS_REPO" "$tmp_dir/os.tsv" "$tmp_dir/os.rc" &
    local p1=$!
    _upd_fetch_repo_active_branches "qs" "$UPD_QS_REPO" "$tmp_dir/qs.tsv" "$tmp_dir/qs.rc" &
    local p2=$!
    _upd_fetch_repo_active_branches "hypr" "$UPD_HYPR_REPO" "$tmp_dir/hypr.tsv" "$tmp_dir/hypr.rc" &
    local p3=$!
    wait "$p1" "$p2" "$p3" 2>/dev/null || true

    local rc_os rc_qs rc_hy offline=0
    rc_os="$(cat "$tmp_dir/os.rc" 2>/dev/null || echo 1)"
    rc_qs="$(cat "$tmp_dir/qs.rc" 2>/dev/null || echo 1)"
    rc_hy="$(cat "$tmp_dir/hypr.rc" 2>/dev/null || echo 1)"
    [[ "$rc_os" -ne 0 && "$rc_qs" -ne 0 && "$rc_hy" -ne 0 ]] && offline=1

    local -a br_os=() br_qs=() br_hy=() br_common=()
    _upd_prioritize_main_branches br_os "$tmp_dir/os.tsv"
    _upd_prioritize_main_branches br_qs "$tmp_dir/qs.tsv"
    _upd_prioritize_main_branches br_hy "$tmp_dir/hypr.tsv"
    _upd_prioritize_main_branches br_common "$tmp_dir/os.tsv" "$tmp_dir/qs.tsv" "$tmp_dir/hypr.tsv"
    rm -rf "$tmp_dir"

    if [[ "$CHECK_JSON" -eq 1 ]]; then
        printf '{"offline":%s,"os":%s,"quickshell":%s,"hyprland":%s,"common":%s}\n' \
            "$([[ "$offline" -eq 1 ]] && echo true || echo false)" \
            "$(_upd_json_array "${br_os[@]:-}")" \
            "$(_upd_json_array "${br_qs[@]:-}")" \
            "$(_upd_json_array "${br_hy[@]:-}")" \
            "$(_upd_json_array "${br_common[@]:-}")"
        return 0
    fi

    log_step "$(_m "Ramas activas recientes disponibles" "Recent active branches available")"
    printf "  CripertoOS:    %s\n" "${br_os[*]:-—}"
    printf "  CripertoShell: %s\n" "${br_qs[*]:-—}"
    printf "  Hyprland:      %s\n" "${br_hy[*]:-—}"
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

    local tmp_probe
    tmp_probe="$(mktemp -d)"
    _register_temp_path "$tmp_probe"

    (
        _upd_probe_repo "$UPD_OS_REPO" "$UPD_OS_BRANCH" "$UPD_OS_ACTIVE_BRANCH" "$SCRIPT_DIR" "$os_cache" "$os_state_commit"
        printf '%s\t%s\t%s\t%s\t%s\n' "$_PROBE_LOCAL" "$_PROBE_REMOTE" "$_PROBE_BEHIND" "$_PROBE_OFFLINE" "$_PROBE_STATUS" > "$tmp_probe/os.tsv"
    ) &
    local p_os=$!
    (
        _upd_probe_repo "$UPD_QS_REPO" "$UPD_QS_BRANCH" "$UPD_QS_ACTIVE_BRANCH" "$XDG_CONFIG_HOME/quickshell" "$qs_cache" "$qs_state_commit"
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$_PROBE_LOCAL" "$_PROBE_REMOTE" "$_PROBE_BEHIND" "$_PROBE_IS_GIT" "$_PROBE_DIRTY" "$_PROBE_OFFLINE" "$_PROBE_STATUS" > "$tmp_probe/qs.tsv"
    ) &
    local p_qs=$!
    (
        _upd_probe_repo "$UPD_HYPR_REPO" "$UPD_HYPR_BRANCH" "$UPD_HYPR_ACTIVE_BRANCH" "$XDG_CONFIG_HOME/hypr" "$hypr_cache" "$hypr_state_commit"
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$_PROBE_LOCAL" "$_PROBE_REMOTE" "$_PROBE_BEHIND" "$_PROBE_IS_GIT" "$_PROBE_DIRTY" "$_PROBE_OFFLINE" "$_PROBE_STATUS" > "$tmp_probe/hy.tsv"
    ) &
    local p_hy=$!
    wait "$p_os" "$p_qs" "$p_hy" 2>/dev/null || true

    local os_loc="" os_rem="" os_beh=0 os_off=0 os_st="installed"
    [[ -r "$tmp_probe/os.tsv" ]] && IFS=$'\t' read -r os_loc os_rem os_beh os_off os_st < "$tmp_probe/os.tsv"
    local qs_loc="" qs_rem="" qs_beh=0 qs_git=0 qs_dirty=0 qs_off=0 qs_st="installed"
    [[ -r "$tmp_probe/qs.tsv" ]] && IFS=$'\t' read -r qs_loc qs_rem qs_beh qs_git qs_dirty qs_off qs_st < "$tmp_probe/qs.tsv"
    local hy_loc="" hy_rem="" hy_beh=0 hy_git=0 hy_dirty=0 hy_off=0 hy_st="installed"
    [[ -r "$tmp_probe/hy.tsv" ]] && IFS=$'\t' read -r hy_loc hy_rem hy_beh hy_git hy_dirty hy_off hy_st < "$tmp_probe/hy.tsv"
    rm -rf "$tmp_probe"

    local hy_overrides=0
    if [[ -d "$XDG_CONFIG_HOME/hypr/local" ]]; then
        hy_overrides="$(find "$XDG_CONFIG_HOME/hypr/local" -maxdepth 1 -type f -name '*.local.lua' 2>/dev/null | wc -l || echo 0)"
    fi

    _upd_check_local_integrity
    _upd_scan_dots
    _upd_scan_new_packages

    local any_offline=0
    [[ "$os_off" -eq 1 && "$qs_off" -eq 1 && "$hy_off" -eq 1 ]] && any_offline=1

    local pkg_total=$(( ${#UPD_NEW_PACMAN[@]} + ${#UPD_NEW_AUR[@]} + UPD_NOTES_MISSING ))
    local broken_total="${#UPD_BROKEN_FILES[@]}"
    local dots_pending=0
    if [[ "$(_upd_read_updates_conf_var "includeOptionalDots" "false")" == "true" ]]; then
        dots_pending="${#DOTS_SCAN_OUTDATED[@]}"
    fi
    local total_updates=$(( os_beh + qs_beh + hy_beh + pkg_total + broken_total + dots_pending ))
    local has_updates="false"
    [[ "$total_updates" -gt 0 ]] && has_updates="true"

    local checked_at latest_bak="" has_rollback="false" last_backup_at=""
    checked_at="$(date -Iseconds 2>/dev/null || date)"
    if [[ -d "$UPDATE_BACKUPS_DIR" ]]; then
        latest_bak="$(find "$UPDATE_BACKUPS_DIR" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | LC_ALL=C sort | tail -n1 || true)"
        if [[ -n "$latest_bak" && -d "$latest_bak" ]]; then
            if [[ ! -d "$XDG_CONFIG_HOME/quickshell/.git" && -d "$latest_bak/quickshell/CripertoShell" ]] \
                || [[ ! -d "$XDG_CONFIG_HOME/hypr/.git" && -d "$latest_bak/hypr" ]] \
                || [[ -d "$latest_bak/dots" ]]; then
                has_rollback="true"
                last_backup_at="$(basename "$latest_bak")"
            fi
        fi
    fi

    if [[ "$CHECK_JSON" -eq 1 ]]; then
        local json_dots json_pac json_aur json_broken json_lua json_bins
        json_dots="$(_upd_json_array "${DOTS_SCAN_OUTDATED[@]:-}")"
        json_pac="$(_upd_json_array "${UPD_NEW_PACMAN[@]:-}")"
        json_aur="$(_upd_json_array "${UPD_NEW_AUR[@]:-}")"
        json_broken="$(_upd_json_array "${UPD_BROKEN_FILES[@]:-}")"
        json_lua="$(_upd_json_array "${UPD_LUA_ERRORS[@]:-}")"
        json_bins="$(_upd_json_array "${UPD_MISSING_BINS[@]:-}")"

        printf '{'
        printf '"skippedReload":false,'
        printf '"hasUpdates":%s,' "$has_updates"
        printf '"totalUpdatesCount":%d,' "$total_updates"
        printf '"checkedAt":"%s",' "$(_upd_json_escape "$checked_at")"
        printf '"hasRollback":%s,' "$has_rollback"
        printf '"lastBackupAt":"%s",' "$(_upd_json_escape "$last_backup_at")"
        printf '"offline":%s,' "$([[ "$any_offline" -eq 1 ]] && echo true || echo false)"
        printf '"os":{"branch":"%s","activeBranch":"%s","localCommit":"%s","remoteCommit":"%s","behind":%d,"status":"%s"},' \
            "$(_upd_json_escape "$UPD_OS_BRANCH")" "$(_upd_json_escape "$UPD_OS_ACTIVE_BRANCH")" "$(_upd_json_escape "$os_loc")" "$(_upd_json_escape "$os_rem")" "$os_beh" "$os_st"
        printf '"quickshell":{"branch":"%s","activeBranch":"%s","localCommit":"%s","remoteCommit":"%s","behind":%d,"isGitDev":%s,"dirty":%s,"status":"%s"},' \
            "$(_upd_json_escape "$UPD_QS_BRANCH")" "$(_upd_json_escape "$UPD_QS_ACTIVE_BRANCH")" "$(_upd_json_escape "$qs_loc")" "$(_upd_json_escape "$qs_rem")" "$qs_beh" \
            "$([[ "$qs_git" -eq 1 ]] && echo true || echo false)" "$([[ "$qs_dirty" -eq 1 ]] && echo true || echo false)" "$qs_st"
        printf '"hyprland":{"branch":"%s","activeBranch":"%s","localCommit":"%s","remoteCommit":"%s","behind":%d,"isGitDev":%s,"dirty":%s,"localOverrides":%d,"status":"%s"},' \
            "$(_upd_json_escape "$UPD_HYPR_BRANCH")" "$(_upd_json_escape "$UPD_HYPR_ACTIVE_BRANCH")" "$(_upd_json_escape "$hy_loc")" "$(_upd_json_escape "$hy_rem")" "$hy_beh" \
            "$([[ "$hy_git" -eq 1 ]] && echo true || echo false)" "$([[ "$hy_dirty" -eq 1 ]] && echo true || echo false)" "$hy_overrides" "$hy_st"
        printf '"dots":{"outdatedCount":%d,"conflictCount":%d,"changedFiles":%s},' \
            "${#DOTS_SCAN_OUTDATED[@]}" "${#DOTS_SCAN_CONFLICTS[@]}" "$json_dots"
        printf '"packages":{"missingPacman":%s,"missingAur":%s,"notesLocalVersion":"%s","notesRemoteVersion":"%s","notesUpdateAvailable":%s},' \
            "$json_pac" "$json_aur" "$(_upd_json_escape "$UPD_NOTES_CUR_VER")" "$(_upd_json_escape "$UPD_NOTES_REM_VER")" \
            "$([[ "$UPD_NOTES_MISSING" -eq 1 ]] && echo true || echo false)"
        printf '"integrity":{"brokenFiles":%s,"luaErrors":%s,"missingBins":%s,"depsMetaStatus":"%s"}' \
            "$json_broken" "$json_lua" "$json_bins" "$(_upd_json_escape "$UPD_DEPS_META_STATUS")"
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
    printf "  quickshell-deps: %s\n" "$UPD_DEPS_META_STATUS"
    if [[ "${#UPD_BROKEN_FILES[@]}" -gt 0 ]]; then
        printf "  ${C_RED}%s:${C_RST} %s\n" "$(_m "Archivos base dañados/faltantes" "Missing/damaged core files")" "${UPD_BROKEN_FILES[*]}"
    fi
    if [[ "${#UPD_LUA_ERRORS[@]}" -gt 0 ]]; then
        printf "  ${C_YLW}%s:${C_RST} %s\n" "$(_m "Errores de sintaxis Lua" "Lua syntax errors")" "${UPD_LUA_ERRORS[*]}"
    fi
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
    _is_valid_branch_name "$branch" || return 1
    mkdir -p "$(dirname "$cache_dir")"
    if [[ -d "$cache_dir/.git" ]]; then
        local cur_url cur_b
        cur_url="$(git -C "$cache_dir" remote get-url origin 2>/dev/null || true)"
        cur_b="$(git -C "$cache_dir" symbolic-ref --short HEAD 2>/dev/null || true)"
        if [[ "$cur_url" == "$url" ]]; then
            log_info "$(_m "Actualizando espejo local de $label ($branch)..." "Updating local mirror for $label ($branch)...")"
            if [[ "$cur_b" == "$branch" ]] \
                && GIT_TERMINAL_PROMPT=0 git -C "$cache_dir" fetch --depth=1 origin "refs/heads/$branch" 2>/dev/null \
                && git -C "$cache_dir" reset --hard FETCH_HEAD >/dev/null 2>&1; then
                return 0
            elif GIT_TERMINAL_PROMPT=0 git -C "$cache_dir" fetch --depth=1 origin "refs/heads/$branch" 2>/dev/null \
                && git -C "$cache_dir" checkout -B "$branch" FETCH_HEAD >/dev/null 2>&1; then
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
    for item in "${HYPR_MANAGED_ROOT_FILES[@]}" defaults conf scripts; do
        if [[ -e "$dst/$item" ]]; then
            chmod -R u+w "$dst/$item" 2>/dev/null || true
            cp -a "$dst/$item" "$bak_dir/hypr/" 2>/dev/null || true
        fi
    done

    local new_manifest tracked_re
    new_manifest="$(mktemp)"
    tracked_re="$(_hypr_tracked_regex)"
    if [[ -d "$src_root/.git" ]]; then
        git -C "$src_root" ls-files 2>/dev/null \
            | grep -E "$tracked_re" \
            | LC_ALL=C sort -u > "$new_manifest"
    else
        (
            cd "$src_root" && find . -maxdepth 4 -type f \
                | sed 's|^\./||' | grep -E "$tracked_re" | LC_ALL=C sort -u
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

    # Reemplazar limpiamente defaults/ y conf/ (sanea archivos rotos o extraños dejados por error; nunca toca local/ ni hyprsunset.conf)
    local top
    for top in defaults conf; do
        if [[ -d "$src_root/$top" ]]; then
            local saved_hs=""
            if [[ "$top" == "conf" && -f "$dst/conf/hyprsunset.conf" && ! -f "$dst/hyprsunset.conf" ]]; then
                saved_hs="$(mktemp)"
                cp -a "$dst/conf/hyprsunset.conf" "$saved_hs" 2>/dev/null || true
            fi
            local stage_sub="$dst/.${top}.staging.$$"
            rm -rf "$stage_sub"
            mkdir -p "$stage_sub"
            cp -a --no-preserve=ownership "$src_root/$top/." "$stage_sub/"
            rm -rf "$dst/$top"
            mv "$stage_sub" "$dst/$top"
            if [[ -n "$saved_hs" && -f "$saved_hs" ]]; then
                cp -a "$saved_hs" "$dst/hyprsunset.conf" 2>/dev/null || true
                rm -f "$saved_hs"
            fi
        fi
    done

    for top in "${HYPR_MANAGED_ROOT_FILES[@]}"; do
        if [[ -f "$src_root/$top" ]]; then
            rm -f "$dst/$top" 2>/dev/null || true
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

_upd_validate_hypr_lua() {
    command -v luac >/dev/null 2>&1 || command -v luajit >/dev/null 2>&1 || return 0
    local hypr_dir="$XDG_CONFIG_HOME/hypr"
    if [[ -f "$hypr_dir/hyprland.lua" ]]; then
        local err
        if ! err="$(_lua_syntax_check "$hypr_dir/hyprland.lua" 2>&1)"; then
            log_warn "$(_m "Error de sintaxis en hyprland.lua:" "Syntax error in hyprland.lua:") $err"
        fi
    fi
    if [[ -d "$hypr_dir/local" ]]; then
        local lf err
        while IFS= read -r -d '' lf; do
            if ! err="$(_lua_syntax_check "$lf" 2>&1)"; then
                log_warn "$(_m "Error de sintaxis en tu override local (se conservará intacto, pero Hyprland usará defaults hasta corregirlo):" "Syntax error in your local override (kept untouched, Hyprland will fall back to defaults until fixed):") $err"
            fi
        done < <(find "$hypr_dir/local" -maxdepth 1 -type f -name '*.local.lua' -print0 2>/dev/null | LC_ALL=C sort -z)
    fi
}

_upd_reapply_user_preferences() {
    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local cfg_dir="$XDG_CONFIG_HOME/cripertoshell"
    [[ -d "$qs_dir" ]] || return 0

    if [[ -f "$cfg_dir/font.conf" && -f "$qs_dir/scripts/settings/apply-system-font.sh" ]]; then
        local f_fam f_sz m_fam m_sz
        f_fam="$(awk -F'=' '/^[[:space:]]*systemFontFamily[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/font.conf" 2>/dev/null | xargs || true)"
        f_sz="$(awk -F'=' '/^[[:space:]]*systemFontSize[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/font.conf" 2>/dev/null | xargs || true)"
        m_fam="$(awk -F'=' '/^[[:space:]]*systemMonospaceFontFamily[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/font.conf" 2>/dev/null | xargs || true)"
        m_sz="$(awk -F'=' '/^[[:space:]]*systemMonospaceFontSize[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/font.conf" 2>/dev/null | xargs || true)"
        if [[ -n "$f_fam" && -n "$f_sz" && -n "$m_fam" && -n "$m_sz" ]]; then
            bash "$qs_dir/scripts/settings/apply-system-font.sh" "$f_fam" "$f_sz" "$m_fam" "$m_sz" >/dev/null 2>&1 || true
        fi
    fi

    if [[ -f "$cfg_dir/icontheme.conf" ]]; then
        local a_th c_th c_sz
        a_th="$(awk -F'=' '/^[[:space:]]*appTheme[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/icontheme.conf" 2>/dev/null | xargs || true)"
        c_th="$(awk -F'=' '/^[[:space:]]*cursorTheme[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/icontheme.conf" 2>/dev/null | xargs || true)"
        c_sz="$(awk -F'=' '/^[[:space:]]*cursorSize[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$cfg_dir/icontheme.conf" 2>/dev/null | xargs || true)"
        if [[ -n "$a_th" && -f "$qs_dir/scripts/settings/apply-icon-theme.sh" ]]; then
            bash "$qs_dir/scripts/settings/apply-icon-theme.sh" "$a_th" >/dev/null 2>&1 || true
        fi
        if [[ -n "$c_th" && -n "$c_sz" && -f "$qs_dir/scripts/settings/apply-cursor-theme.sh" ]]; then
            bash "$qs_dir/scripts/settings/apply-cursor-theme.sh" "$c_th" "$c_sz" >/dev/null 2>&1 || true
        fi
    fi

    if [[ -f "$qs_dir/scripts/theme/apply-window-opacity.sh" ]]; then
        bash "$qs_dir/scripts/theme/apply-window-opacity.sh" >/dev/null 2>&1 || true
    fi

    if [[ -s "$XDG_CACHE_HOME/qs-wallpaper/current" && -f "$qs_dir/scripts/runtime/wallpaper.sh" ]]; then
        local cur_wp
        cur_wp="$(head -n1 "$XDG_CACHE_HOME/qs-wallpaper/current" 2>/dev/null | tr -d '\r' || true)"
        if [[ -n "$cur_wp" && -f "$cur_wp" ]]; then
            bash "$qs_dir/scripts/runtime/wallpaper.sh" --theme-only -q "$cur_wp" >/dev/null 2>&1 || true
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
    local written_list
    written_list="$(mktemp)"
    _register_temp_path "$written_list"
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
            else
                mkdir -p "$bak_dir/state"
                printf '%s\n' "$rel" >> "$bak_dir/state/new-dots.list"
            fi
            mkdir -p "$(dirname "$dst")"
            chmod u+w "$dst" 2>/dev/null || true
            cp -f "$tmp_up" "$dst"
            printf '%s\n' "$rel" >> "$written_list"
            applied_count=$((applied_count + 1))
            [[ "$rel" == .config/uwsm/* ]] && uwsm_changed=1
            [[ "$tier" == "terminals" || "$tier" == "appearance" || "$rel" == .config/matugen/* ]] && appearance_changed=1
        fi
        rm -f "$tmp_up"
    done

    _record_dots_hashes "$written_list"
    rm -f "$written_list"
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

_upd_preflight_tools() {
    command -v pacman >/dev/null 2>&1 || return 0
    local -a missing_core=()
    command -v git >/dev/null 2>&1 || missing_core+=("git")
    command -v curl >/dev/null 2>&1 || missing_core+=("curl")
    command -v tar >/dev/null 2>&1 || missing_core+=("tar")
    [[ "${#missing_core[@]}" -eq 0 ]] && return 0

    log_warn "$(_m "Faltan herramientas básicas para actualizar: ${missing_core[*]}" "Missing core tools required to update: ${missing_core[*]}")"
    if confirm "$(_m "¿Instalar herramientas base faltantes (${missing_core[*]}) ahora?" "Install missing core tools (${missing_core[*]}) now?")" "Y"; then
        _upd_init_sudo_askpass_preferred || return 1
        _sudo pacman -S --needed --noconfirm "${missing_core[@]}" || \
            log_warn "$(_m "No se pudieron instalar ${missing_core[*]}; intentá 'sudo pacman -Syu ${missing_core[*]}'" "Could not install ${missing_core[*]}; try 'sudo pacman -Syu ${missing_core[*]}'")"
    fi
}

_upd_install_missing_packages() {
    if [[ "$SKIP_PKGS" -eq 1 ]]; then
        log_info "$(_m "Comprobación de paquetes faltantes omitida (--skip-pkgs)" "Missing package check skipped (--skip-pkgs)")"
        return 0
    fi

    _upd_check_local_integrity
    _upd_scan_new_packages
    local total_missing=$(( ${#UPD_NEW_PACMAN[@]} + ${#UPD_NEW_AUR[@]} + UPD_NOTES_MISSING ))
    local meta_status="$UPD_DEPS_META_STATUS"

    if [[ "$total_missing" -eq 0 ]]; then
        log_ok "$(_m "Todos los paquetes requeridos de packages.txt están instalados" "All required packages in packages.txt are installed")"
        if [[ "$meta_status" == "missing" || "$meta_status" == "outdated" || "$REPAIR_MODE" -eq 1 ]]; then
            log_info "$(_m "Sincronizando meta-paquete quickshell-deps para proteger dependencias contra borrado de huérfanos..." "Syncing quickshell-deps meta-package to protect dependencies from orphan removal...")"
            if _upd_init_sudo_askpass_preferred; then
                _sync_quickshell_deps_metapackage
            fi
        fi
        return 0
    fi

    printf "\n  ${C_BLU}%s${C_RST}\n" "$(_m "Paquetes faltantes o nuevos detectados (no actualiza paquetes ya instalados):" "Missing or new packages detected (already installed packages untouched):")"
    printf "    ${C_BLU}Pacman (%d):${C_RST} %s\n" "${#UPD_NEW_PACMAN[@]}" "${UPD_NEW_PACMAN[*]:-—}"
    printf "    ${C_YLW}AUR / paru (%d):${C_RST} %s\n" "${#UPD_NEW_AUR[@]}" "${UPD_NEW_AUR[*]:-—}"
    if [[ "$UPD_NOTES_MISSING" -eq 1 ]]; then
        printf "    ${C_GRN}criperto-notes:${C_RST} %s\n" "${UPD_NOTES_REM_VER:-GitHub / [criperto]}"
    fi

    if ! confirm "$(_m "¿Instalar estos paquetes ahora?" "Install these packages now?")" "Y"; then
        log_info "$(_m "Instalación de paquetes omitida por el usuario" "Package installation skipped by user")"
        return 0
    fi

    _upd_init_sudo_askpass_preferred || return 1

    # Primero reparar paquetes cuyos binarios en disco fueron borrados (sin --needed para restaurar archivos)
    if [[ "${#UPD_REPAIR_PKGS[@]}" -gt 0 ]]; then
        log_info "$(_m "Reinstalando paquetes con binarios faltantes en disco: ${UPD_REPAIR_PKGS[*]}" "Reinstalling packages with missing binaries on disk: ${UPD_REPAIR_PKGS[*]}")"
        _sudo pacman -S --noconfirm "${UPD_REPAIR_PKGS[@]}" || \
            log_warn "$(_m "No se pudieron reinstalar paquetes dañados con la DB local actual" "Could not reinstall broken packages with current local DB")"
    fi

    # Nunca usar 'pacman -Sy <pkg>' (actualización parcial peligrosa en Arch Linux).
    # Intentar primero 'pacman -S --needed' con la DB actual; si falla por mirrors desactualizados,
    # ofrecer 'pacman -Syu --needed' completo y seguro.
    if [[ "${#UPD_NEW_PACMAN[@]}" -gt 0 ]]; then
        if ! _sudo pacman -S --needed --noconfirm "${UPD_NEW_PACMAN[@]}"; then
            log_warn "$(_m "La base local de pacman parece desactualizada (evitamos 'pacman -Sy' parcial para no romper librerías en Arch)." "Local pacman DB appears outdated (avoiding unsafe partial 'pacman -Sy' on Arch).")"
            if confirm "$(_m "¿Ejecutar actualización segura completa 'pacman -Syu --needed' e instalar estos paquetes?" "Run safe full upgrade 'pacman -Syu --needed' and install these packages?")" "Y"; then
                _sudo pacman -Syu --needed "${UPD_NEW_PACMAN[@]}" || \
                    log_warn "$(_m "Algunos paquetes de pacman no se pudieron instalar" "Some pacman packages failed to install")"
            fi
        fi
    fi

    if [[ "${#UPD_NEW_AUR[@]}" -gt 0 ]]; then
        if ! _ensure_paru; then
            log_warn "$(_m "'paru' no disponible; omitiendo paquetes AUR: ${UPD_NEW_AUR[*]}" "'paru' unavailable; skipping AUR packages: ${UPD_NEW_AUR[*]}")"
        else
            _paru_exec -S --needed --noconfirm --skipreview --noprovides "${UPD_NEW_AUR[@]}" || \
                log_warn "$(_m "Algunos paquetes AUR no se pudieron instalar" "Some AUR packages failed to install")"
        fi
    fi

    if [[ "$UPD_NOTES_MISSING" -eq 1 ]]; then
        _install_criperto_notes
    fi

    # Sincronizar meta-paquete quickshell-deps para proteger todas las dependencias instaladas contra limpieza de huérfanos
    _sync_quickshell_deps_metapackage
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
    local lock_file="${XDG_RUNTIME_DIR:-/tmp}/criperto-update.lock"
    exec 9>"$lock_file"
    if ! flock -n 9; then
        log_fail "$(_m "Ya hay otra instancia de criperto-update en ejecución ($lock_file)." "Another criperto-update instance is already running ($lock_file).")"
        return 1
    fi

    _upd_resolve_repo_vars
    if [[ "$REPAIR_MODE" -eq 1 ]]; then
        log_step "$(_m "Reparación y actualización CripertoOS (CripertoShell + Hyprland + Dotfiles)" "CripertoOS Repair & Update (CripertoShell + Hyprland + Dotfiles)")"
    else
        log_step "$(_m "Actualización CripertoOS (CripertoShell + Hyprland + Dotfiles)" "CripertoOS Update (CripertoShell + Hyprland + Dotfiles)")"
    fi

    _upd_preflight_tools || true

    # Paso 0: auto-actualizar CripertoOS (soporta cambio de rama limpio sin romper checkout dev)
    if [[ "$SKIP_OS_SELF_UPDATE" -eq 0 && "$SKIP_CLONE" -eq 0 ]]; then
        local os_cache="$XDG_CACHE_HOME/criperto-repos/CripertoShell"
        local -a reexec_args=()
        reexec_args=(
            --update
            --skip-os-self-update
            "--update-dots=$UPDATE_DOTS"
            "--conflict-policy=$CONFLICT_POLICY"
        )
        [[ "$AUTO_YES" -eq 1 ]] && reexec_args+=(-y)
        [[ "$REPAIR_MODE" -eq 1 ]] && reexec_args+=(--repair)
        [[ "$SKIP_PKGS" -eq 1 ]] && reexec_args+=(--skip-pkgs)
        [[ "$SKIP_NOTES" -eq 1 ]] && reexec_args+=(--skip-notes)
        [[ "$SKIP_SERVICES" -eq 1 ]] && reexec_args+=(--skip-services)
        [[ "$NO_SYSTEM_WIDE" -eq 1 ]] && reexec_args+=(--no-system-wide)
        [[ "$NO_TUI" -eq 1 ]] && reexec_args+=(--no-tui)
        [[ "${TUI_MOUSE:-1}" -eq 0 ]] && reexec_args+=(--no-mouse)
        [[ "$NO_CAFFEINE" -eq 1 ]] && reexec_args+=(--no-caffeine)
        [[ "${USE_LOCAL_REPOS:-0}" -eq 1 ]] && reexec_args+=(--local)
        [[ "${QS_PKG_MODE:-}" == "bin" ]] && reexec_args+=(--qs-bin)
        [[ "${QS_PKG_MODE:-}" == "git" ]] && reexec_args+=(--qs-git)
        [[ "${NOTES_PKG_MODE:-}" == "bin" ]] && reexec_args+=(--notes-bin)
        [[ "${NOTES_PKG_MODE:-}" == "git" ]] && reexec_args+=(--notes-git)
        [[ "${DO_PACMAN_SYU:-}" == "1" ]] && reexec_args+=(--syu)
        [[ "${DO_PACMAN_SYU:-}" == "0" ]] && reexec_args+=(--no-syu)
        [[ "$PAUSE_ON_EXIT" -eq 1 || "${TUI_ACTIVE:-0}" -eq 1 ]] && reexec_args+=(--pause-on-exit)
        [[ -n "${CHANNEL_BRANCH:-}" ]] && reexec_args+=("--channel=$CHANNEL_BRANCH")
        [[ -n "${OS_BRANCH:-}" ]] && reexec_args+=("--os-branch=$OS_BRANCH")
        [[ -n "${QUICKSHELL_BRANCH:-}" ]] && reexec_args+=("--qs-branch=$QUICKSHELL_BRANCH")
        [[ -n "${HYPRLAND_BRANCH:-}" ]] && reexec_args+=("--hypr-branch=$HYPRLAND_BRANCH")
        [[ "${_REPO_BRANCH_EXPLICIT:-0}" -eq 1 ]] && reexec_args+=("--branch=$REPO_BRANCH")
        [[ -n "${TUI_LANG:-}" ]] && reexec_args+=("--lang=$TUI_LANG")

        if [[ -d "$SCRIPT_DIR/.git" && "$UPD_OS_BRANCH" == "$UPD_OS_ACTIVE_BRANCH" ]]; then
            if [[ -z "$(git -C "$SCRIPT_DIR" status --porcelain 2>/dev/null || true)" ]]; then
                local before_os_sha after_os_sha
                before_os_sha="$(git -C "$SCRIPT_DIR" rev-parse HEAD 2>/dev/null || true)"
                if GIT_TERMINAL_PROMPT=0 git -C "$SCRIPT_DIR" pull --ff-only origin "$UPD_OS_BRANCH" >/dev/null 2>&1; then
                    after_os_sha="$(git -C "$SCRIPT_DIR" rev-parse HEAD 2>/dev/null || true)"
                    if [[ -n "$before_os_sha" && "$before_os_sha" != "$after_os_sha" ]]; then
                        log_ok "$(_m "CripertoOS actualizado ($before_os_sha -> $after_os_sha); relanzando..." "CripertoOS updated ($before_os_sha -> $after_os_sha); restarting...")"
                        if [[ "${TUI_ACTIVE:-0}" -eq 1 ]] && declare -F _tui_finish_exec_surface >/dev/null 2>&1; then
                            _tui_finish_exec_surface
                            _tui_cleanup || true
                        fi
                        exec bash "$SCRIPT_DIR/setup.sh" "${reexec_args[@]}"
                    fi
                else
                    log_warn "$(_m "No se pudo hacer pull --ff-only de CripertoOS ($SCRIPT_DIR); se continúa con la versión local." "Could not fast-forward pull CripertoOS ($SCRIPT_DIR); continuing with local version.")"
                fi
            else
                log_warn "$(_m "CripertoOS en $SCRIPT_DIR tiene cambios sin commitear; se usa el estado local." "CripertoOS at $SCRIPT_DIR has uncommitted changes; keeping current checkout.")"
            fi
        else
            local cur_os_sha bundle_os_sha os_rem_sha need_os_fetch=0
            bundle_os_sha="$(_read_repo_commit "$SCRIPT_DIR" "BUNDLE_OS_COMMIT")"
            cur_os_sha="$(_upd_read_state_var "OS_COMMIT" "$bundle_os_sha")"
            os_rem_sha="$(timeout 6 env GIT_TERMINAL_PROMPT=0 git ls-remote "$UPD_OS_REPO" "refs/heads/$UPD_OS_BRANCH" 2>/dev/null | awk '{print $1; exit}' || true)"
            # Si ya ejecutamos exactamente el commit remoto desde OS.zip, no re-descargar
            if [[ -n "$os_rem_sha" && "$os_rem_sha" != "$bundle_os_sha" && ( "$os_rem_sha" != "$cur_os_sha" || "$UPD_OS_BRANCH" != "$UPD_OS_ACTIVE_BRANCH" ) ]]; then
                need_os_fetch=1
            fi
            if [[ "$need_os_fetch" -eq 1 ]]; then
                # Clonar primero en staging separado para no pisar $os_cache si es nuestro propio $SCRIPT_DIR en ejecución
                local os_stage="${os_cache}.stage.$$"
                local os_old="${os_cache}.old.$$"
                rm -rf "$os_stage" "$os_old"
                if _upd_fetch_mirror_repo "$UPD_OS_REPO" "$UPD_OS_BRANCH" "$os_stage" "CripertoOS" && [[ -f "$os_stage/setup.sh" ]]; then
                    mkdir -p "$CRIPERTO_STATE_DIR"
                    [[ -e "$os_cache" ]] && mv "$os_cache" "$os_old" 2>/dev/null || true
                    if mv "$os_stage" "$os_cache"; then
                        rm -rf "$os_old" 2>/dev/null || true
                        printf '%s\n' "$os_cache" > "$CRIPERTO_STATE_DIR/installer-dir"
                        log_ok "$(_m "CripertoOS actualizado a rama $UPD_OS_BRANCH; relanzando..." "CripertoOS updated to branch $UPD_OS_BRANCH; restarting...")"
                        if [[ "${TUI_ACTIVE:-0}" -eq 1 ]] && declare -F _tui_finish_exec_surface >/dev/null 2>&1; then
                            _tui_finish_exec_surface
                            _tui_cleanup || true
                        fi
                        exec bash "$os_cache/setup.sh" "${reexec_args[@]}"
                    else
                        [[ -e "$os_old" ]] && mv "$os_old" "$os_cache" 2>/dev/null || true
                        rm -rf "$os_stage" 2>/dev/null || true
                    fi
                else
                    rm -rf "$os_stage" 2>/dev/null || true
                fi
            fi
        fi
    fi

    # Paso 1: respaldo incremental antes de aplicar cambios (incluye snapshot de estado)
    local bak_ts bak_dir
    bak_ts="$(date +%Y%m%d_%H%M%S)"
    bak_dir="$UPDATE_BACKUPS_DIR/$bak_ts"
    mkdir -p "$bak_dir/state"
    [[ -f "$REPOS_STATE_FILE" ]] && cp -a "$REPOS_STATE_FILE" "$bak_dir/state/repos-state.env" 2>/dev/null || true
    [[ -f "$HYPR_TRACKED_FILE" ]] && cp -a "$HYPR_TRACKED_FILE" "$bak_dir/state/hypr-tracked.manifest" 2>/dev/null || true
    [[ -f "$DOTS_HASHES_FILE" ]] && cp -a "$DOTS_HASHES_FILE" "$bak_dir/state/dots-hashes.tsv" 2>/dev/null || true
    : > "$bak_dir/state/git-revs.env"
    if [[ -d "$XDG_CONFIG_HOME/quickshell/.git" ]]; then
        printf 'QS_PREV_HEAD=%s\nQS_PREV_BRANCH=%s\n' \
            "$(git -C "$XDG_CONFIG_HOME/quickshell" rev-parse HEAD 2>/dev/null || true)" \
            "$(git -C "$XDG_CONFIG_HOME/quickshell" symbolic-ref --short HEAD 2>/dev/null || true)" >> "$bak_dir/state/git-revs.env"
    fi
    if [[ -d "$XDG_CONFIG_HOME/hypr/.git" ]]; then
        printf 'HYPR_PREV_HEAD=%s\nHYPR_PREV_BRANCH=%s\n' \
            "$(git -C "$XDG_CONFIG_HOME/hypr" rev-parse HEAD 2>/dev/null || true)" \
            "$(git -C "$XDG_CONFIG_HOME/hypr" symbolic-ref --short HEAD 2>/dev/null || true)" >> "$bak_dir/state/git-revs.env"
    fi

    # Paso 2: CripertoShell (~/.config/quickshell) manteniendo ~/.config/cripertoshell/*.conf
    log_step "$(_m "Paso 1/4: Actualizando CripertoShell ($UPD_QS_BRANCH — conserva ~/.config/cripertoshell/*.conf)" "Step 1/4: Updating CripertoShell ($UPD_QS_BRANCH — preserves ~/.config/cripertoshell/*.conf)")"
    local qs_root="$XDG_CONFIG_HOME/quickshell"
    local qs_dir="$qs_root/CripertoShell"
    if [[ ! -d "$qs_root/.git" && -d "$qs_dir" ]]; then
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
            _extract_cripertoshell_only "$qs_cache" "$qs_root" 0
            _DEPLOYED_QS_COMMIT="$(_read_repo_commit "$qs_cache")"
            log_ok "$(_m "CripertoShell actualizado desde $UPD_QS_BRANCH" "CripertoShell updated from $UPD_QS_BRANCH")"
        elif [[ -n "$qs_local_fallback" ]] && _extract_cripertoshell_only "$qs_local_fallback" "$qs_root" 0; then
            _DEPLOYED_QS_COMMIT="$(_read_repo_commit "$qs_local_fallback" "BUNDLE_QS_COMMIT")"
            log_ok "$(_m "CripertoShell actualizado desde origen local ($qs_local_fallback)" "CripertoShell updated from local source ($qs_local_fallback)")"
        else
            log_warn "$(_m "No se pudo descargar actualización de Quickshell-config ($UPD_QS_BRANCH); se conserva instalación actual." "Could not fetch Quickshell-config update ($UPD_QS_BRANCH); keeping current install.")"
        fi
    fi

    mkdir -p "$XDG_CONFIG_HOME/cripertoshell"
    if [[ -f "$qs_dir/scripts/setup/post-update.sh" ]]; then
        _snapshot_path ".config/cripertoshell" "$XDG_CONFIG_HOME/cripertoshell"
        chmod +x "$qs_dir/scripts/setup/post-update.sh" 2>/dev/null || true
        log_info "$(_m "Sincronizando enlaces, temas GTK/Qt y qs-helper (post-update)..." "Syncing symlinks, GTK/Qt themes & qs-helper (post-update)...")"
        local -a post_args=("$qs_dir" "$XDG_CONFIG_HOME/cripertoshell")
        [[ "${REPAIR_MODE:-0}" -eq 1 ]] && post_args=("--refresh-themes" "${post_args[@]}")
        bash "$qs_dir/scripts/setup/post-update.sh" "${post_args[@]}" || true
    fi

    # Limpiar restos antiguos de temas con ownership distinto si existen en cola
    local theme_cleanup_q="$CRIPERTO_STATE_DIR/pending-theme-cleanup"
    if [[ -s "$theme_cleanup_q" ]]; then
        local remain_lines=() tr
        while IFS= read -r tr; do
            [[ -n "$tr" && -e "$tr" ]] || continue
            chmod -R u+rwX "$tr" 2>/dev/null || true
            rm -rf "$tr" 2>/dev/null || true
            if [[ -e "$tr" ]]; then
                if _user_can_sudo && _upd_init_sudo_askpass_preferred; then
                    _sudo rm -rf "$tr" 2>/dev/null || true
                fi
            fi
            [[ -e "$tr" ]] && remain_lines+=("$tr")
        done < "$theme_cleanup_q"
        if [[ "${#remain_lines[@]}" -gt 0 ]]; then
            printf '%s\n' "${remain_lines[@]}" > "$theme_cleanup_q"
            log_warn "$(_m "Quedaron residuos de tema con otro dueño; podés limpiarlos con: sudo rm -rf ${remain_lines[*]}" "Leftover theme directories with foreign ownership; clean up with: sudo rm -rf ${remain_lines[*]}")"
        else
            rm -f "$theme_cleanup_q"
        fi
    fi

    # Paso 3: Hyprland (defaults/, conf/, hyprland.lua + sobrescritura de scripts/; conserva local/*.local.lua)
    log_step "$(_m "Paso 2/4: Actualizando Hyprland ($UPD_HYPR_BRANCH — local/*.local.lua intactos)" "Step 2/4: Updating Hyprland ($UPD_HYPR_BRANCH — local/*.local.lua untouched)")"
    local hypr_dir="$XDG_CONFIG_HOME/hypr"
    if [[ -d "$hypr_dir/.git" ]]; then
        mkdir -p "$bak_dir/hypr"
        for item in "${HYPR_MANAGED_ROOT_FILES[@]}" defaults conf scripts; do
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
            log_warn "$(_m "No se pudo descargar actualización de Hyprland-config ($UPD_HYPR_BRANCH); se conserva estado actual." "Could not fetch Hyprland-config update ($UPD_HYPR_BRANCH); keeping current state.")"
        fi
    fi
    _upd_validate_hypr_lua

    # Paso 4: Otros .confs opcionales (OS/dots) + Paquetes faltantes/nuevos + quickshell-deps
    log_step "$(_m "Paso 3/4: Otros dotfiles opcionales, paquetes y protección de dependencias" "Step 3/4: Optional dotfiles, packages & dependency protection")"
    _upd_apply_optional_dots "$bak_dir"
    _upd_install_missing_packages

    # Paso 5: Symlinks, estado, /etc/skel y recarga en vivo (con guardia lockscreen)
    log_step "$(_m "Paso 4/4: Symlinks, capa compartida y recarga en vivo" "Step 4/4: Symlinks, shared layer & live reload")"
    _DEPLOYED_OS_BRANCH="$UPD_OS_BRANCH"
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

    if [[ -f "$qs_dir/scripts/cli/qs-reload" ]] && command -v qs >/dev/null 2>&1 && qs -c CripertoShell ipc show >/dev/null 2>&1; then
        local lock_st
        lock_st="$(qs -c CripertoShell ipc call lockscreen isLocked 2>/dev/null || true)"
        if [[ "$lock_st" == *"true"* ]]; then
            log_warn "$(_m "Pantalla bloqueada: recarga de Quickshell diferida hasta desbloquear." "Screen locked: Quickshell reload deferred until unlock.")"
        else
            chmod +x "$qs_dir/scripts/cli/qs-reload" 2>/dev/null || true
            if ! bash "$qs_dir/scripts/cli/qs-reload"; then
                log_warn "$(_m "qs-reload falló; escalando a qs-reload --restart..." "qs-reload failed; escalating to qs-reload --restart...")"
                if ! bash "$qs_dir/scripts/cli/qs-reload" --restart; then
                    log_warn "$(_m "No se pudo reiniciar CripertoShell automáticamente; ejecutá 'qs-reload --restart' manualmente." "Could not restart CripertoShell automatically; run 'qs-reload --restart' manually.")"
                fi
            fi
        fi
    fi

    log_ok "$(_m "Actualización completada. Respaldo en $bak_dir" "Update completed. Backup saved to $bak_dir")"
}

phase_update_rollback() {
    local target_ts="${1:-}"
    local lock_file="${XDG_RUNTIME_DIR:-/tmp}/criperto-update.lock"
    exec 9>"$lock_file"
    if ! flock -n 9; then
        log_fail "$(_m "Ya hay otra instancia de criperto-update en ejecución ($lock_file)." "Another criperto-update instance is already running ($lock_file).")"
        return 1
    fi

    log_step "$(_m "Rollback de última actualización" "Rolling back last update")"
    local latest=""
    if [[ -n "$target_ts" ]]; then
        latest="$UPDATE_BACKUPS_DIR/$target_ts"
    elif [[ -d "$UPDATE_BACKUPS_DIR" ]]; then
        latest="$(find "$UPDATE_BACKUPS_DIR" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | LC_ALL=C sort | tail -n1 || true)"
    fi
    if [[ -z "$latest" || ! -d "$latest" ]]; then
        log_fail "$(_m "No se encontró el respaldo en $UPDATE_BACKUPS_DIR${target_ts:+/$target_ts}" "Update backup not found in $UPDATE_BACKUPS_DIR${target_ts:+/$target_ts}")"
        return 1
    fi

    if [[ -d "$latest/quickshell/CripertoShell" && ! -d "$XDG_CONFIG_HOME/quickshell/.git" ]]; then
        chmod -R u+w "$XDG_CONFIG_HOME/quickshell/CripertoShell" 2>/dev/null || true
        rm -rf "$XDG_CONFIG_HOME/quickshell/CripertoShell"
        cp -a "$latest/quickshell/CripertoShell" "$XDG_CONFIG_HOME/quickshell/CripertoShell"
        log_ok "$(_m "Restaurado CripertoShell desde $latest" "Restored CripertoShell from $latest")"
    fi

    if [[ -d "$latest/hypr" && ! -d "$XDG_CONFIG_HOME/hypr/.git" ]]; then
        local item
        for item in "${HYPR_MANAGED_ROOT_FILES[@]}" defaults conf scripts; do
            if [[ -e "$latest/hypr/$item" ]]; then
                chmod -R u+w "$XDG_CONFIG_HOME/hypr/$item" 2>/dev/null || true
                rm -rf "$XDG_CONFIG_HOME/hypr/$item"
                cp -a "$latest/hypr/$item" "$XDG_CONFIG_HOME/hypr/$item"
            fi
        done
        log_ok "$(_m "Restaurado Hyprland base/scripts desde $latest" "Restored Hyprland base/scripts from $latest")"
    fi

    if [[ -r "$latest/state/git-revs.env" ]]; then
        local qs_prev_h="" qs_prev_b="" hy_prev_h="" hy_prev_b=""
        qs_prev_h="$(awk -F'=' '/^QS_PREV_HEAD=/{print $2; exit}' "$latest/state/git-revs.env" 2>/dev/null || true)"
        qs_prev_b="$(awk -F'=' '/^QS_PREV_BRANCH=/{print $2; exit}' "$latest/state/git-revs.env" 2>/dev/null || true)"
        hy_prev_h="$(awk -F'=' '/^HYPR_PREV_HEAD=/{print $2; exit}' "$latest/state/git-revs.env" 2>/dev/null || true)"
        hy_prev_b="$(awk -F'=' '/^HYPR_PREV_BRANCH=/{print $2; exit}' "$latest/state/git-revs.env" 2>/dev/null || true)"
        if [[ -d "$XDG_CONFIG_HOME/quickshell/.git" && -n "$qs_prev_h" && -z "$(git -C "$XDG_CONFIG_HOME/quickshell" status --porcelain 2>/dev/null || true)" ]]; then
            if [[ -n "$qs_prev_b" ]]; then
                git -C "$XDG_CONFIG_HOME/quickshell" checkout -B "$qs_prev_b" "$qs_prev_h" >/dev/null 2>&1 || true
            else
                git -C "$XDG_CONFIG_HOME/quickshell" checkout "$qs_prev_h" >/dev/null 2>&1 || true
            fi
            log_ok "$(_m "Restaurado repo git CripertoShell a $qs_prev_h" "Restored CripertoShell git repo to $qs_prev_h")"
        fi
        if [[ -d "$XDG_CONFIG_HOME/hypr/.git" && -n "$hy_prev_h" && -z "$(git -C "$XDG_CONFIG_HOME/hypr" status --porcelain 2>/dev/null || true)" ]]; then
            if [[ -n "$hy_prev_b" ]]; then
                git -C "$XDG_CONFIG_HOME/hypr" checkout -B "$hy_prev_b" "$hy_prev_h" >/dev/null 2>&1 || true
            else
                git -C "$XDG_CONFIG_HOME/hypr" checkout "$hy_prev_h" >/dev/null 2>&1 || true
            fi
            log_ok "$(_m "Restaurado repo git Hyprland a $hy_prev_h" "Restored Hyprland git repo to $hy_prev_h")"
        fi
    fi

    if [[ -r "$latest/state/new-dots.list" ]]; then
        local new_rel new_dst
        while IFS= read -r new_rel; do
            [[ -n "$new_rel" ]] || continue
            new_dst="$(_dot_resolve_target_path "$new_rel")"
            rm -f "$new_dst" 2>/dev/null || true
        done < "$latest/state/new-dots.list"
        log_ok "$(_m "Eliminados dotfiles nuevos creados durante la actualización" "Removed new dotfiles created during the update")"
    fi

    if [[ -d "$latest/dots" ]]; then
        local bfile rel dst
        while IFS= read -r -d '' bfile; do
            rel="${bfile#"$latest/dots/"}"
            dst="$(_dot_resolve_target_path "$rel")"
            mkdir -p "$(dirname "$dst")"
            chmod u+w "$dst" 2>/dev/null || true
            cp -a "$bfile" "$dst"
        done < <(find "$latest/dots" -type f -print0)
        log_ok "$(_m "Restaurados dotfiles modificados desde $latest" "Restored modified dotfiles from $latest")"
    fi

    if [[ -f "$latest/state/dots-hashes.tsv" ]]; then
        mkdir -p "$CRIPERTO_STATE_DIR"
        cp -a "$latest/state/dots-hashes.tsv" "$DOTS_HASHES_FILE" 2>/dev/null || true
    elif [[ -d "$latest/dots" ]]; then
        _record_dots_hashes
    fi
    if [[ -f "$latest/state/repos-state.env" ]]; then
        mkdir -p "$CRIPERTO_STATE_DIR"
        cp -a "$latest/state/repos-state.env" "$REPOS_STATE_FILE" 2>/dev/null || true
    fi
    if [[ -f "$latest/state/hypr-tracked.manifest" ]]; then
        mkdir -p "$CRIPERTO_STATE_DIR"
        cp -a "$latest/state/hypr-tracked.manifest" "$HYPR_TRACKED_FILE" 2>/dev/null || true
    fi

    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    if [[ -f "$qs_dir/scripts/setup/post-update.sh" ]]; then
        chmod +x "$qs_dir/scripts/setup/post-update.sh" 2>/dev/null || true
        bash "$qs_dir/scripts/setup/post-update.sh" --refresh-themes "$qs_dir" "$XDG_CONFIG_HOME/cripertoshell" >/dev/null 2>&1 || true
    fi

    _fix_symlinks
    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
        hyprctl reload >/dev/null 2>&1 || true
    fi
    if [[ -f "$qs_dir/scripts/cli/qs-reload" ]] && command -v qs >/dev/null 2>&1 && qs -c CripertoShell ipc show >/dev/null 2>&1; then
        local lock_st
        lock_st="$(qs -c CripertoShell ipc call lockscreen isLocked 2>/dev/null || true)"
        if [[ "$lock_st" != *"true"* ]]; then
            chmod +x "$qs_dir/scripts/cli/qs-reload" 2>/dev/null || true
            if ! bash "$qs_dir/scripts/cli/qs-reload"; then
                log_warn "$(_m "qs-reload falló tras rollback; escalando a qs-reload --restart..." "qs-reload failed after rollback; escalating to qs-reload --restart...")"
                bash "$qs_dir/scripts/cli/qs-reload" --restart || \
                    log_warn "$(_m "No se pudo reiniciar CripertoShell; ejecutá 'qs-reload --restart' manualmente." "Could not restart CripertoShell; run 'qs-reload --restart' manually.")"
            fi
        fi
    fi
    log_ok "$(_m "Rollback completado ($latest)" "Rollback completed ($latest)")"
}
