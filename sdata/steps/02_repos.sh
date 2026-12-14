#!/usr/bin/env bash
# CripertoOS step 02 — Quickshell-config y Hyprland-config (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_is_valid_branch_name() {
    local b="${1:-}"
    [[ -n "$b" && "$b" != -* && "$b" != *..* && "$b" != *" "* && "$b" != *$'\n'* && "$b" != *$'\r'* ]] || return 1
    if command -v git >/dev/null 2>&1; then
        git check-ref-format --branch "$b" >/dev/null 2>&1 || return 1
    else
        [[ "$b" =~ ^[A-Za-z0-9._/-]+$ ]] || return 1
    fi
    return 0
}

_os_target_branch() {
    printf '%s\n' "${OS_BRANCH:-$REPO_BRANCH}"
}

_os_branch_explicit() {
    [[ -n "${OS_BRANCH:-}" || "${_REPO_BRANCH_EXPLICIT:-0}" -eq 1 ]]
}

_quickshell_target_branch() {
    printf '%s\n' "${QUICKSHELL_BRANCH:-$REPO_BRANCH}"
}

_hyprland_target_branch() {
    printf '%s\n' "${HYPRLAND_BRANCH:-$REPO_BRANCH}"
}

_quickshell_branch_explicit() {
    [[ -n "${QUICKSHELL_BRANCH:-}" || "${_REPO_BRANCH_EXPLICIT:-0}" -eq 1 ]]
}

_hyprland_branch_explicit() {
    [[ -n "${HYPRLAND_BRANCH:-}" || "${_REPO_BRANCH_EXPLICIT:-0}" -eq 1 ]]
}

_is_valid_local_repo() {
    local name="$1"
    local dir="$2"
    [[ -d "$dir" ]] || return 1
    case "$name" in
        quickshell)
            [[ -f "$dir/CripertoShell/shell.qml" || -f "$dir/shell.qml" ]]
            ;;
        hypr)
            [[ -f "$dir/hyprland.lua" || -f "$dir/hyprland.conf" ]]
            ;;
        *)
            return 0
            ;;
    esac
}

_find_local_repo_fallback() {
    local name="$1"
    local -a candidates=("$HOME_SRC/.config/$name" "$SCRIPT_DIR/$name")
    case "$name" in
        quickshell)
            candidates+=("$SCRIPT_DIR/Quickshell-config")
            [[ "${USE_LOCAL_REPOS:-0}" -eq 1 ]] && candidates+=("$SCRIPT_DIR/../Quickshell-config")
            ;;
        hypr)
            candidates+=("$SCRIPT_DIR/Hyprland-config")
            [[ "${USE_LOCAL_REPOS:-0}" -eq 1 ]] && candidates+=("$SCRIPT_DIR/../Hyprland-config")
            ;;
    esac
    local cand
    for cand in "${candidates[@]}"; do
        if _is_valid_local_repo "$name" "$cand"; then
            printf '%s\n' "$cand"
            return 0
        fi
    done
    return 1
}

_sync_existing_git_checkout() {
    local dest="$1"
    local label="$2"
    local branch="$3"
    local explicit="${4:-0}"

    if [[ "$SKIP_CLONE" -eq 1 ]]; then
        log_info "$(_m "$label (.git local) omitido por --skip-clone" "$label (.git local) skipped by --skip-clone")"
        return 0
    fi
    if [[ -n "$(git -C "$dest" status --porcelain 2>/dev/null || true)" ]]; then
        if [[ "${UPDATE_MODE:-0}" -eq 1 && "${AUTO_YES:-0}" -eq 0 && -t 0 ]]; then
            printf "\n  ${C_YLW}[%s]${C_RST} %s (%s)\n" \
                "$(_m "Cambios locales detectados" "Local changes detected")" "$label" "$dest"
            git -C "$dest" status --short 2>/dev/null | head -n 15 | sed 's/^/    /'
            printf "    k) %s\n" "$(_m "Conservar mis cambios y omitir este repo (default)" "Keep my changes and skip this repo (default)")"
            printf "    s) %s\n" "$(_m "Guardar en git stash y actualizar/cambiar a %s" "Save to git stash and update/switch to %s" | sed "s|%s|$branch|")"
            printf "    r) %s\n" "$(_m "Restablecer limpio desde origin/%s (respaldo ya guardado)" "Reset clean to origin/%s (backup already saved)" | sed "s|%s|$branch|")"
            local g_ans=""
            read -r -p "  $(_m "Opción [k/s/r] (default: k):" "Choice [k/s/r] (default: k):") " g_ans || g_ans="k"
            case "${g_ans,,}" in
                s|stash)
                    if git -C "$dest" stash push -u -m "criperto-update-$(date +%Y%m%d_%H%M%S)" >/dev/null 2>&1; then
                        log_ok "$(_m "Cambios locales guardados en git stash ($label)" "Local changes saved to git stash ($label)")"
                    else
                        log_warn "$(_m "No se pudo crear git stash en $dest; se omite por seguridad." "Could not create git stash in $dest; skipping for safety.")"
                        return 0
                    fi
                    ;;
                r|reset)
                    if GIT_TERMINAL_PROMPT=0 git -C "$dest" fetch origin "$branch" 2>/dev/null \
                        && git -C "$dest" checkout -B "$branch" FETCH_HEAD >/dev/null 2>&1 \
                        && git -C "$dest" reset --hard FETCH_HEAD >/dev/null 2>&1; then
                        log_ok "$(_m "$label restablecido limpio a origin/$branch" "$label reset clean to origin/$branch")"
                    else
                        log_warn "$(_m "No se pudo restablecer $dest a origin/$branch; se conserva estado actual." "Could not reset $dest to origin/$branch; keeping current state.")"
                    fi
                    return 0
                    ;;
                *)
                    log_info "$(_m "$label conservado con cambios locales ($dest)" "$label kept with local changes ($dest)")"
                    return 0
                    ;;
            esac
        else
            log_warn "$(_m "$label tiene cambios locales sin commitear en $dest; se conserva tal cual (sin overwrite)." "$label has uncommitted local changes in $dest; kept as-is (no overwrite).")"
            return 0
        fi
    fi

    local cur_branch=""
    cur_branch="$(git -C "$dest" symbolic-ref --short HEAD 2>/dev/null || true)"
    if [[ "$explicit" -eq 1 && "$cur_branch" != "$branch" ]]; then
        log_info "$(_m "Cambiando $label ($dest) a origin/$branch..." "Switching $label ($dest) to origin/$branch...")"
        if GIT_TERMINAL_PROMPT=0 git -C "$dest" fetch origin "$branch" 2>/dev/null \
            && GIT_TERMINAL_PROMPT=0 git -C "$dest" checkout -B "$branch" FETCH_HEAD >/dev/null 2>&1; then
            log_ok "$(_m "$label actualizado a rama $branch" "$label updated to branch $branch")"
        else
            log_warn "$(_m "No se pudo cambiar $dest a origin/$branch; se conserva estado actual ($cur_branch)." "Could not switch $dest to origin/$branch; keeping current state ($cur_branch).")"
        fi
        return 0
    fi

    if [[ "$explicit" -eq 0 && -n "$cur_branch" && "$cur_branch" != "$branch" ]]; then
        log_ok "$(_m "$label ya está en local ($dest, rama: $cur_branch); se conserva." "$label already present locally ($dest, branch: $cur_branch); kept as-is.")"
        return 0
    fi

    log_info "$(_m "Actualizando $label ($dest) desde origin/$branch..." "Updating $label ($dest) from origin/$branch...")"
    if GIT_TERMINAL_PROMPT=0 git -C "$dest" pull --ff-only origin "$branch" 2>/dev/null; then
        log_ok "$(_m "$label actualizado (rama: $branch)" "$label updated (branch: $branch)")"
    else
        log_warn "$(_m "No se pudo hacer pull fast-forward en $dest; se conserva estado actual." "Could not fast-forward pull in $dest; keeping current state.")"
    fi
    return 0
}

_deploy_local_repo_copy() {
    local src="$1"
    local dest="$2"
    local name="$3"
    local stage="${dest}.staging.$$"

    rm -rf "$stage"
    mkdir -p "$stage"
    if [[ "$name" == "hypr" ]]; then
        tar -C "$src" \
            --exclude='.git' \
            --exclude='./local' \
            --exclude='./local/**' \
            --exclude='*.local.lua' \
            --exclude='./hyprsunset.conf' \
            --exclude='./conf/hyprsunset.conf' \
            --exclude='./user_settings.lua' \
            --exclude='./monitors.lua' \
            --exclude='./workspaces.lua' \
            --exclude='./monitors.conf' \
            --exclude='./workspaces.conf' \
            -cf - . | tar -C "$stage" --no-same-owner -xf -
    else
        tar -C "$src" --exclude='.git' -cf - . | tar -C "$stage" --no-same-owner -xf -
    fi

    mkdir -p "$(dirname "$dest")"
    if [[ -e "$dest" ]]; then
        local bak="${dest}.bak.$(date +%Y%m%d_%H%M%S)"
        log_warn "$(_m "$dest existe sin .git; respaldando en $bak" "$dest exists without .git; backing up to $bak")"
        mv "$dest" "$bak"
    fi
    mv "$stage" "$dest"
}

_extract_cripertoshell_only() {
    local src_root="$1"
    local qs_root="$2"
    local run_post="${3:-0}"
    local src_shell=""

    if [[ -f "$src_root/CripertoShell/shell.qml" ]]; then
        src_shell="$src_root/CripertoShell"
    elif [[ -f "$src_root/shell.qml" ]]; then
        src_shell="$src_root"
    else
        return 1
    fi

    local stage_qs="${qs_root}.staging.$$"
    rm -rf "$stage_qs"
    mkdir -p "$stage_qs/CripertoShell"
    tar -C "$src_shell" --exclude='.git' -cf - . | tar -C "$stage_qs/CripertoShell" --no-same-owner -xf -

    mkdir -p "$qs_root"
    # Migrar datos editables heredados (presets/lockscreens, game_overlay/side.conf) antes de reemplazar CripertoShell
    if [[ -d "$qs_root/CripertoShell/presets/lockscreens" || -f "$qs_root/CripertoShell/modules/game_overlay/side.conf" ]]; then
        local mig_script=""
        if [[ -f "$stage_qs/CripertoShell/scripts/migrations/001_migrate_userdata.sh" ]]; then
            mig_script="$stage_qs/CripertoShell/scripts/migrations/001_migrate_userdata.sh"
        elif [[ -f "$qs_root/CripertoShell/scripts/migrations/001_migrate_userdata.sh" ]]; then
            mig_script="$qs_root/CripertoShell/scripts/migrations/001_migrate_userdata.sh"
        fi
        if [[ -n "$mig_script" ]]; then
            _snapshot_path ".config/cripertoshell" "$XDG_CONFIG_HOME/cripertoshell"
            chmod +x "$mig_script" 2>/dev/null || true
            "$mig_script" "$qs_root/CripertoShell" "$XDG_CONFIG_HOME/cripertoshell" >/dev/null 2>&1 || true
        fi
    fi

    # Asegurar permisos de escritura si el usuario dejó archivos solo lectura dentro de CripertoShell
    [[ -d "$qs_root/CripertoShell" ]] && chmod -R u+w "$qs_root/CripertoShell" 2>/dev/null || true

    # Limpiar cualquier archivo raíz ajeno a CripertoShell (AGENTS.md, test/, LICENSE, Designs/, .git, etc.)
    (
        shopt -s dotglob nullglob
        for item in "$qs_root/"*; do
            local base
            base="$(basename "$item")"
            [[ "$base" == "CripertoShell" || "$base" == .CripertoShell.old.* ]] && continue
            chmod -R u+w "$item" 2>/dev/null || true
            rm -rf "$item"
        done
    )

    # Reemplazo atómico con rollback automático en caso de error de mv
    local old_qs="$qs_root/.CripertoShell.old.$$"
    rm -rf "$old_qs"
    if [[ -e "$qs_root/CripertoShell" || -L "$qs_root/CripertoShell" ]]; then
        mv "$qs_root/CripertoShell" "$old_qs"
    fi
    if mv "$stage_qs/CripertoShell" "$qs_root/CripertoShell"; then
        rm -rf "$old_qs" "$stage_qs"
    else
        log_fail "$(_m "Error al intercambiar CripertoShell; revirtiendo versión anterior..." "Failed swapping CripertoShell; restoring previous version...")"
        [[ -e "$old_qs" ]] && mv "$old_qs" "$qs_root/CripertoShell" || true
        rm -rf "$stage_qs"
        return 1
    fi

    if [[ "$run_post" -eq 1 && -f "$qs_root/CripertoShell/scripts/setup/post-update.sh" ]]; then
        _snapshot_path ".config/cripertoshell" "$XDG_CONFIG_HOME/cripertoshell"
        chmod +x "$qs_root/CripertoShell/scripts/setup/post-update.sh" 2>/dev/null || true
        bash "$qs_root/CripertoShell/scripts/setup/post-update.sh" "$qs_root/CripertoShell" "$XDG_CONFIG_HOME/cripertoshell" >/dev/null 2>&1 || true
    fi
    return 0
}

_deploy_quickshell_clean() {
    local url="$1"
    local dest="$2"
    local branch explicit=0 local_fallback=""
    branch="$(_quickshell_target_branch)"
    _quickshell_branch_explicit && explicit=1
    local_fallback="$(_find_local_repo_fallback "quickshell" 2>/dev/null || true)"

    # Proteger workspace de desarrollo cuando ~/.config/quickshell ya es un repo Git
    if [[ -d "$dest/.git" ]]; then
        _sync_existing_git_checkout "$dest" "Quickshell-config" "$branch" "$explicit"
        return 0
    fi

    _snapshot_path ".config/quickshell" "$dest"

    if [[ "$SKIP_CLONE" -eq 1 ]]; then
        if [[ -n "$local_fallback" ]] && _extract_cripertoshell_only "$local_fallback" "$dest" 0; then
            _DEPLOYED_QS_COMMIT="$(_read_repo_commit "$local_fallback" "BUNDLE_QS_COMMIT")"
            _DEPLOYED_QS_BRANCH="$(_read_repo_branch "$local_fallback" "BUNDLE_QS_BRANCH")"
            log_ok "$(_m "CripertoShell instalado limpio desde copia local ($local_fallback)" "CripertoShell installed cleanly from local copy ($local_fallback)")"
        elif [[ -f "$dest/CripertoShell/shell.qml" ]]; then
            log_info "$(_m "Quickshell-config omitido por --skip-clone" "Quickshell-config skipped by --skip-clone")"
        else
            log_fail "$(_m "No se encontró CripertoShell local con --skip-clone" "Local CripertoShell not found with --skip-clone")"
            return 1
        fi
        return 0
    fi

    # Chequear silenciosamente si ya está en local primero (si no se forzó otra rama)
    if [[ "$explicit" -eq 0 && -n "$local_fallback" ]] && _extract_cripertoshell_only "$local_fallback" "$dest" 0; then
        _DEPLOYED_QS_COMMIT="$(_read_repo_commit "$local_fallback" "BUNDLE_QS_COMMIT")"
        _DEPLOYED_QS_BRANCH="$(_read_repo_branch "$local_fallback" "BUNDLE_QS_BRANCH")"
        log_ok "$(_m "CripertoShell desplegado limpio desde copia local ($local_fallback)" "CripertoShell cleanly deployed from local copy ($local_fallback)")"
        return 0
    fi

    local repo_cache="$XDG_CACHE_HOME/criperto-repos/Quickshell-config"
    local fetched=0
    if command -v git >/dev/null 2>&1; then
        mkdir -p "$(dirname "$repo_cache")"
        if [[ -d "$repo_cache/.git" ]]; then
            local cache_url cache_branch
            cache_url="$(git -C "$repo_cache" remote get-url origin 2>/dev/null || true)"
            cache_branch="$(git -C "$repo_cache" symbolic-ref --short HEAD 2>/dev/null || true)"
            if [[ "$cache_url" == "$url" && "$cache_branch" == "$branch" ]]; then
                log_info "$(_m "Actualizando caché Quickshell-config ($repo_cache, rama: $branch)..." "Updating Quickshell-config cache ($repo_cache, branch: $branch)...")"
                if GIT_TERMINAL_PROMPT=0 git -C "$repo_cache" pull --ff-only origin "$branch" 2>/dev/null; then
                    fetched=1
                fi
            fi
        fi
        if [[ "$fetched" -eq 0 ]]; then
            rm -rf "$repo_cache"
            log_info "$(_m "Clonando Quickshell-config ($url, rama: $branch) en caché para extraer solo CripertoShell/..." "Cloning Quickshell-config ($url, branch: $branch) into cache to extract CripertoShell/ only...")"
            if GIT_TERMINAL_PROMPT=0 git clone --depth=1 --branch "$branch" "$url" "$repo_cache"; then
                fetched=1
            fi
        fi
    fi

    if [[ "$fetched" -eq 1 ]] && _extract_cripertoshell_only "$repo_cache" "$dest" 0; then
        _DEPLOYED_QS_COMMIT="$(_read_repo_commit "$repo_cache")"
        _DEPLOYED_QS_BRANCH="$branch"
        log_ok "$(_m "CripertoShell desplegado limpio en $dest/CripertoShell (rama: $branch)" "CripertoShell cleanly deployed to $dest/CripertoShell (branch: $branch)")"
        return 0
    fi

    if [[ "$explicit" -eq 0 && -n "$local_fallback" ]] && _extract_cripertoshell_only "$local_fallback" "$dest" 0; then
        _DEPLOYED_QS_COMMIT="$(_read_repo_commit "$local_fallback" "BUNDLE_QS_COMMIT")"
        _DEPLOYED_QS_BRANCH="$(_read_repo_branch "$local_fallback" "BUNDLE_QS_BRANCH")"
        log_ok "$(_m "CripertoShell desplegado limpio desde paquete local ($local_fallback)" "CripertoShell cleanly deployed from local bundle ($local_fallback)")"
        return 0
    fi

    log_fail "$(_m "No se pudo clonar Quickshell-config (rama: $branch) ni desplegar CripertoShell" "Could not clone Quickshell-config (branch: $branch) or deploy CripertoShell")"
    return 1
}

_hypr_tracked_regex() {
    local root_regex="" rf esc_rf
    for rf in "${HYPR_MANAGED_ROOT_FILES[@]}"; do
        esc_rf="${rf//./\\.}"
        root_regex+="${root_regex:+|}${esc_rf}"
    done
    printf '^(%s|defaults/|conf/|scripts/)\n' "$root_regex"
}

_record_hypr_tracked_files() {
    local src_root="$1"
    local tracked_re
    tracked_re="$(_hypr_tracked_regex)"
    mkdir -p "$CRIPERTO_STATE_DIR"
    if [[ -d "$src_root/.git" ]]; then
        git -C "$src_root" ls-files 2>/dev/null \
            | grep -E "$tracked_re" \
            | LC_ALL=C sort -u > "$HYPR_TRACKED_FILE" || true
    elif [[ -d "$src_root" ]]; then
        (
            cd "$src_root" && find . -maxdepth 4 -type f \
                | sed 's|^\./||' | grep -E "$tracked_re" | LC_ALL=C sort -u
        ) > "$HYPR_TRACKED_FILE" 2>/dev/null || true
    fi
}

_read_repo_commit() {
    local dir="$1"
    local bundle_key="${2:-}"
    if [[ -d "$dir/.git" ]]; then
        git -C "$dir" rev-parse HEAD 2>/dev/null || true
        return 0
    fi
    if [[ -n "$bundle_key" && -r "$SCRIPT_DIR/.criperto-bundle-revs.env" ]]; then
        awk -F'=' -v k="$bundle_key" '$1 == k { print $2; exit }' "$SCRIPT_DIR/.criperto-bundle-revs.env" 2>/dev/null || true
    fi
}

_read_repo_branch() {
    local dir="$1"
    local bundle_key="${2:-}"
    if [[ -d "$dir/.git" ]]; then
        git -C "$dir" symbolic-ref --short HEAD 2>/dev/null || true
        return 0
    fi
    if [[ -n "$bundle_key" && -r "$SCRIPT_DIR/.criperto-bundle-revs.env" ]]; then
        awk -F'=' -v k="$bundle_key" '$1 == k { print $2; exit }' "$SCRIPT_DIR/.criperto-bundle-revs.env" 2>/dev/null || true
    fi
}

_write_repos_state() {
    local qs_dir="$XDG_CONFIG_HOME/quickshell"
    local hypr_dir="$XDG_CONFIG_HOME/hypr"
    local qs_cache="$XDG_CACHE_HOME/criperto-repos/Quickshell-config"
    local hypr_cache="$XDG_CACHE_HOME/criperto-repos/Hyprland-config"

    local os_branch os_commit qs_branch qs_commit qs_mode hypr_branch hypr_commit hypr_mode
    if _os_branch_explicit; then
        os_branch="$(_os_target_branch)"
    elif [[ -n "${_DEPLOYED_OS_BRANCH:-}" ]]; then
        os_branch="$_DEPLOYED_OS_BRANCH"
    else
        os_branch="$(_read_repo_branch "$SCRIPT_DIR" "BUNDLE_OS_BRANCH")"
    fi
    [[ -n "$os_branch" ]] || os_branch="${REPO_BRANCH:-main}"
    os_commit="${_DEPLOYED_OS_COMMIT:-$(_read_repo_commit "$SCRIPT_DIR" "BUNDLE_OS_COMMIT")}"

    qs_branch=""
    if _quickshell_branch_explicit; then
        qs_branch="$(_quickshell_target_branch)"
    elif [[ -d "$qs_dir/.git" ]]; then
        qs_branch="$(_read_repo_branch "$qs_dir")"
    elif [[ -n "${_DEPLOYED_QS_BRANCH:-}" ]]; then
        qs_branch="$_DEPLOYED_QS_BRANCH"
    elif [[ -r "$REPOS_STATE_FILE" ]]; then
        qs_branch="$(awk -F'=' '/^QS_BRANCH=/{print $2; exit}' "$REPOS_STATE_FILE" 2>/dev/null || true)"
    fi
    [[ -n "$qs_branch" ]] || qs_branch="$(_read_repo_branch "$qs_cache" "BUNDLE_QS_BRANCH")"
    [[ -n "$qs_branch" ]] || qs_branch="$(_quickshell_target_branch)"

    if [[ -d "$qs_dir/.git" ]]; then
        qs_mode="git"
        qs_commit="$(_read_repo_commit "$qs_dir")"
    else
        qs_mode="clean"
        qs_commit="${_DEPLOYED_QS_COMMIT:-$(_read_repo_commit "$qs_cache" "BUNDLE_QS_COMMIT")}"
        if [[ -z "$qs_commit" && -r "$REPOS_STATE_FILE" ]]; then
            qs_commit="$(awk -F'=' '/^QS_COMMIT=/{print $2; exit}' "$REPOS_STATE_FILE" 2>/dev/null || true)"
        fi
    fi

    hypr_branch=""
    if _hyprland_branch_explicit; then
        hypr_branch="$(_hyprland_target_branch)"
    elif [[ -d "$hypr_dir/.git" ]]; then
        hypr_branch="$(_read_repo_branch "$hypr_dir")"
    elif [[ -n "${_DEPLOYED_HYPR_BRANCH:-}" ]]; then
        hypr_branch="$_DEPLOYED_HYPR_BRANCH"
    elif [[ -r "$REPOS_STATE_FILE" ]]; then
        hypr_branch="$(awk -F'=' '/^HYPR_BRANCH=/{print $2; exit}' "$REPOS_STATE_FILE" 2>/dev/null || true)"
    fi
    [[ -n "$hypr_branch" ]] || hypr_branch="$(_read_repo_branch "$hypr_cache" "BUNDLE_HYPR_BRANCH")"
    [[ -n "$hypr_branch" ]] || hypr_branch="$(_hyprland_target_branch)"

    if [[ -d "$hypr_dir/.git" ]]; then
        hypr_mode="git"
        hypr_commit="$(_read_repo_commit "$hypr_dir")"
    else
        hypr_mode="clean"
        hypr_commit="${_DEPLOYED_HYPR_COMMIT:-$(_read_repo_commit "$hypr_cache" "BUNDLE_HYPR_COMMIT")}"
        if [[ -z "$hypr_commit" && -r "$REPOS_STATE_FILE" ]]; then
            hypr_commit="$(awk -F'=' '/^HYPR_COMMIT=/{print $2; exit}' "$REPOS_STATE_FILE" 2>/dev/null || true)"
        fi
    fi

    local qs_pkg_mode="" notes_pkg_mode=""
    qs_pkg_mode="${QS_PKG_MODE:-}"
    if [[ -z "$qs_pkg_mode" && -r "$REPOS_STATE_FILE" ]]; then
        qs_pkg_mode="$(awk -F'=' '/^QS_PKG_MODE=/{print $2; exit}' "$REPOS_STATE_FILE" 2>/dev/null || true)"
    fi
    if [[ -z "$qs_pkg_mode" ]] && command -v pacman >/dev/null 2>&1 && pacman -Qq quickshell-git >/dev/null 2>&1; then
        qs_pkg_mode="git"
    fi
    [[ -n "$qs_pkg_mode" ]] || qs_pkg_mode="bin"

    notes_pkg_mode="${NOTES_PKG_MODE:-}"
    if [[ -z "$notes_pkg_mode" && -r "$REPOS_STATE_FILE" ]]; then
        notes_pkg_mode="$(awk -F'=' '/^NOTES_PKG_MODE=/{print $2; exit}' "$REPOS_STATE_FILE" 2>/dev/null || true)"
    fi
    [[ -n "$notes_pkg_mode" ]] || notes_pkg_mode="bin"

    mkdir -p "$CRIPERTO_STATE_DIR"
    cat > "$REPOS_STATE_FILE" <<EOF
OS_REPO=$OS_REPO
OS_BRANCH=$os_branch
OS_COMMIT=$os_commit
QS_REPO=$QUICKSHELL_REPO
QS_BRANCH=$qs_branch
QS_COMMIT=$qs_commit
QS_DEPLOY_MODE=$qs_mode
QS_PKG_MODE=$qs_pkg_mode
HYPR_REPO=$HYPRLAND_REPO
HYPR_BRANCH=$hypr_branch
HYPR_COMMIT=$hypr_commit
HYPR_DEPLOY_MODE=$hypr_mode
NOTES_PKG_MODE=$notes_pkg_mode
EOF
}

_sync_repo() {
    local url="$1"
    local dest="$2"
    local label="$3"
    local name="$4"
    local branch explicit=0 local_fallback=""
    branch="$(_hyprland_target_branch)"
    _hyprland_branch_explicit && explicit=1
    local_fallback="$(_find_local_repo_fallback "$name" 2>/dev/null || true)"

    if [[ -d "$dest/.git" ]]; then
        _sync_existing_git_checkout "$dest" "$label" "$branch" "$explicit"
        return 0
    fi

    if [[ "$SKIP_CLONE" -eq 1 ]]; then
        if [[ ! -d "$dest" && -n "$local_fallback" ]]; then
            _snapshot_path ".config/$name" "$dest"
            _deploy_local_repo_copy "$local_fallback" "$dest" "$name"
            log_ok "$(_m "$label instalado desde copia local incluida ($local_fallback)" "$label installed from bundled local copy ($local_fallback)")"
        else
            log_info "$(_m "$label omitido por --skip-clone" "$label skipped by --skip-clone")"
        fi
        return 0
    fi

    _snapshot_path ".config/$name" "$dest"

    # Chequear silenciosamente si ya está en local primero (si no se forzó otra rama)
    if [[ "$explicit" -eq 0 && -n "$local_fallback" ]]; then
        _deploy_local_repo_copy "$local_fallback" "$dest" "$name"
        [[ "$name" == "hypr" ]] && {
            _DEPLOYED_HYPR_COMMIT="$(_read_repo_commit "$local_fallback" "BUNDLE_HYPR_COMMIT")"
            _DEPLOYED_HYPR_BRANCH="$(_read_repo_branch "$local_fallback" "BUNDLE_HYPR_BRANCH")"
            _record_hypr_tracked_files "$local_fallback"
        }
        log_ok "$(_m "$label desplegado limpio desde copia local ($local_fallback)" "$label cleanly deployed from local copy ($local_fallback)")"
        return 0
    fi

    mkdir -p "$(dirname "$dest")"
    local tmp_clone="${dest}.cloning.$$"
    rm -rf "$tmp_clone"

    log_info "$(_m "Clonando $label ($url, rama: $branch)..." "Cloning $label ($url, branch: $branch)...")"
    if command -v git >/dev/null 2>&1 && GIT_TERMINAL_PROMPT=0 git clone --branch "$branch" "$url" "$tmp_clone"; then
        if [[ -e "$dest" ]]; then
            local bak="${dest}.bak.$(date +%Y%m%d_%H%M%S)"
            log_warn "$(_m "$dest existe sin .git; respaldando en $bak" "$dest exists without .git; backing up to $bak")"
            mv "$dest" "$bak"
        fi
        mv "$tmp_clone" "$dest"
        [[ "$name" == "hypr" ]] && {
            _DEPLOYED_HYPR_COMMIT="$(_read_repo_commit "$dest")"
            _DEPLOYED_HYPR_BRANCH="$branch"
            _record_hypr_tracked_files "$dest"
        }
        log_ok "$(_m "$label clonado desde GitHub (rama: $branch)" "$label cloned from GitHub (branch: $branch)")"
        return 0
    fi

    rm -rf "$tmp_clone"
    if [[ "$explicit" -eq 0 && -n "$local_fallback" ]]; then
        _deploy_local_repo_copy "$local_fallback" "$dest" "$name"
        [[ "$name" == "hypr" ]] && {
            _DEPLOYED_HYPR_COMMIT="$(_read_repo_commit "$local_fallback" "BUNDLE_HYPR_COMMIT")"
            _DEPLOYED_HYPR_BRANCH="$(_read_repo_branch "$local_fallback" "BUNDLE_HYPR_BRANCH")"
            _record_hypr_tracked_files "$local_fallback"
        }
        log_ok "$(_m "$label desplegado limpio desde copia local ($local_fallback)" "$label cleanly deployed from local copy ($local_fallback)")"
        return 0
    fi

    log_fail "$(_m "No se pudo clonar $label desde GitHub (rama: $branch) ni se encontró copia local" "Could not clone $label from GitHub (branch: $branch) and no local copy was found")"
    return 1
}

phase_repos() {
    if [[ "$SKIP_CLONE" -eq 1 ]]; then
        log_step "$(_m "Fase 2: Repositorios (omitido por --skip-clone, verificando fallback local)" "Phase 2: Repositories (skipped by --skip-clone, checking local fallback)")"
    else
        log_step "$(_m "Fase 2: Sincronización de CripertoShell y Hyprland-config" "Phase 2: Syncing CripertoShell & Hyprland-config")"
    fi

    _deploy_quickshell_clean "$QUICKSHELL_REPO" "$XDG_CONFIG_HOME/quickshell"
    _sync_repo "$HYPRLAND_REPO" "$XDG_CONFIG_HOME/hypr" "Hyprland-config" "hypr"
    _write_repos_state
}

