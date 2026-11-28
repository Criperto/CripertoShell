#!/usr/bin/env bash
# CripertoOS step 02 — Quickshell-config y Hyprland-config (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_find_local_repo_fallback() {
    local name="$1"
    for cand in "$HOME_SRC/.config/$name" "$SCRIPT_DIR/$name"; do
        if [[ -d "$cand" ]]; then
            printf '%s\n' "$cand"
            return 0
        fi
    done
    return 1
}

_extract_cripertoshell_only() {
    local src_root="$1"
    local qs_root="$2"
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

    # Limpiar cualquier archivo raíz ajeno a CripertoShell (AGENTS.md, test/, LICENSE, Designs/, .git, etc.)
    (
        shopt -s dotglob nullglob
        for item in "$qs_root/"*; do
            local base
            base="$(basename "$item")"
            [[ "$base" == "CripertoShell" ]] && continue
            rm -rf "$item"
        done
    )
    rm -rf "$qs_root/CripertoShell"
    mv "$stage_qs/CripertoShell" "$qs_root/CripertoShell"
    rm -rf "$stage_qs"

    if [[ -f "$qs_root/CripertoShell/scripts/setup/post-update.sh" ]]; then
        _snapshot_path ".config/cripertoshell" "$XDG_CONFIG_HOME/cripertoshell"
        chmod +x "$qs_root/CripertoShell/scripts/setup/post-update.sh" 2>/dev/null || true
        "$qs_root/CripertoShell/scripts/setup/post-update.sh" "$qs_root/CripertoShell" "$XDG_CONFIG_HOME/cripertoshell" >/dev/null 2>&1 || true
    fi
    return 0
}

_deploy_quickshell_clean() {
    local url="$1"
    local dest="$2"
    local local_fallback=""
    local_fallback="$(_find_local_repo_fallback "quickshell" || true)"

    # Proteger workspace de desarrollo cuando ~/.config/quickshell ya es un repo Git
    if [[ -d "$dest/.git" ]]; then
        if [[ "$SKIP_CLONE" -eq 1 ]]; then
            log_info "$(_m "Quickshell-config (.git dev) omitido por --skip-clone" "Quickshell-config (.git dev) skipped by --skip-clone")"
            return 0
        fi
        if [[ -n "$(git -C "$dest" status --porcelain 2>/dev/null || true)" ]]; then
            log_warn "$(_m "Quickshell-config tiene cambios locales sin commitear en $dest; se conserva tal cual (sin overwrite)." "Quickshell-config has uncommitted local changes in $dest; kept as-is (no overwrite).")"
            return 0
        fi
        log_info "$(_m "Actualizando Quickshell-config dev ($dest) desde origin/$REPO_BRANCH..." "Updating Quickshell-config dev ($dest) from origin/$REPO_BRANCH...")"
        if GIT_TERMINAL_PROMPT=0 git -C "$dest" pull --ff-only origin "$REPO_BRANCH" 2>/dev/null; then
            log_ok "$(_m "Quickshell-config actualizado" "Quickshell-config updated")"
        else
            log_warn "$(_m "No se pudo hacer pull fast-forward en $dest; se conserva estado actual." "Could not fast-forward pull in $dest; keeping current state.")"
        fi
        return 0
    fi

    _snapshot_path ".config/quickshell" "$dest"

    if [[ "$SKIP_CLONE" -eq 1 ]]; then
        if [[ -n "$local_fallback" ]] && _extract_cripertoshell_only "$local_fallback" "$dest"; then
            log_ok "$(_m "CripertoShell instalado limpio desde copia local ($local_fallback)" "CripertoShell installed cleanly from local copy ($local_fallback)")"
        elif [[ -f "$dest/CripertoShell/shell.qml" ]]; then
            log_info "$(_m "Quickshell-config omitido por --skip-clone" "Quickshell-config skipped by --skip-clone")"
        else
            log_fail "$(_m "No se encontró CripertoShell local con --skip-clone" "Local CripertoShell not found with --skip-clone")"
            return 1
        fi
        return 0
    fi

    local repo_cache="$XDG_CACHE_HOME/criperto-repos/Quickshell-config"
    local fetched=0
    if command -v git >/dev/null 2>&1; then
        mkdir -p "$(dirname "$repo_cache")"
        if [[ -d "$repo_cache/.git" ]]; then
            log_info "$(_m "Actualizando caché Quickshell-config ($repo_cache)..." "Updating Quickshell-config cache ($repo_cache)...")"
            if GIT_TERMINAL_PROMPT=0 git -C "$repo_cache" pull --ff-only origin "$REPO_BRANCH" 2>/dev/null; then
                fetched=1
            fi
        fi
        if [[ "$fetched" -eq 0 ]]; then
            rm -rf "$repo_cache"
            log_info "$(_m "Clonando Quickshell-config ($url) en caché para extraer solo CripertoShell/..." "Cloning Quickshell-config ($url) into cache to extract CripertoShell/ only...")"
            if GIT_TERMINAL_PROMPT=0 git clone --depth=1 --branch "$REPO_BRANCH" "$url" "$repo_cache" 2>/dev/null; then
                fetched=1
            fi
        fi
    fi

    if [[ "$fetched" -eq 1 ]] && _extract_cripertoshell_only "$repo_cache" "$dest"; then
        log_ok "$(_m "CripertoShell desplegado limpio en $dest/CripertoShell (sin AGENTS.md, test/ ni archivos de desarrollo)" "CripertoShell cleanly deployed to $dest/CripertoShell (without AGENTS.md, test/, or dev files)")"
        return 0
    fi

    if [[ -n "$local_fallback" ]] && _extract_cripertoshell_only "$local_fallback" "$dest"; then
        log_ok "$(_m "CripertoShell desplegado limpio desde paquete local ($local_fallback)" "CripertoShell cleanly deployed from local bundle ($local_fallback)")"
        return 0
    fi

    log_fail "$(_m "No se pudo clonar Quickshell-config desde GitHub ni desplegar CripertoShell" "Could not clone Quickshell-config from GitHub or deploy CripertoShell")"
    return 1
}

_sync_repo() {
    local url="$1"
    local dest="$2"
    local label="$3"
    local name="$4"
    local local_fallback=""
    local_fallback="$(_find_local_repo_fallback "$name" || true)"

    if [[ "$SKIP_CLONE" -eq 1 ]]; then
        if [[ ! -d "$dest" && -n "$local_fallback" ]]; then
            _snapshot_path ".config/$name" "$dest"
            mkdir -p "$(dirname "$dest")"
            cp -a "$local_fallback" "$dest"
            log_ok "$(_m "$label instalado desde copia local incluida ($local_fallback)" "$label installed from bundled local copy ($local_fallback)")"
        else
            log_info "$(_m "$label omitido por --skip-clone" "$label skipped by --skip-clone")"
        fi
        return 0
    fi

    if [[ -d "$dest/.git" ]]; then
        if [[ -n "$(git -C "$dest" status --porcelain 2>/dev/null || true)" ]]; then
            log_warn "$(_m "$label tiene cambios locales sin commitear en $dest; se conserva tal cual (sin overwrite)." "$label has uncommitted local changes in $dest; kept as-is (no overwrite).")"
            return 0
        fi
        log_info "$(_m "Actualizando $label ($dest) desde origin/$REPO_BRANCH..." "Updating $label ($dest) from origin/$REPO_BRANCH...")"
        if GIT_TERMINAL_PROMPT=0 git -C "$dest" pull --ff-only origin "$REPO_BRANCH" 2>/dev/null; then
            log_ok "$(_m "$label actualizado" "$label updated")"
        else
            log_warn "$(_m "No se pudo hacer pull fast-forward en $dest; se conserva estado actual." "Could not fast-forward pull in $dest; keeping current state.")"
        fi
        return 0
    fi

    _snapshot_path ".config/$name" "$dest"

    mkdir -p "$(dirname "$dest")"
    local tmp_clone="${dest}.cloning.$$"
    rm -rf "$tmp_clone"

    log_info "$(_m "Intentando clonar $label ($url)..." "Trying to clone $label ($url)...")"
    if command -v git >/dev/null 2>&1 && GIT_TERMINAL_PROMPT=0 git clone --branch "$REPO_BRANCH" "$url" "$tmp_clone"; then
        if [[ -e "$dest" ]]; then
            local bak="${dest}.bak.$(date +%Y%m%d_%H%M%S)"
            log_warn "$(_m "$dest existe sin .git; respaldando en $bak" "$dest exists without .git; backing up to $bak")"
            mv "$dest" "$bak"
        fi
        mv "$tmp_clone" "$dest"
        log_ok "$(_m "$label clonado desde GitHub" "$label cloned from GitHub")"
        return 0
    fi

    rm -rf "$tmp_clone"
    if [[ -n "$local_fallback" ]]; then
        if [[ -e "$dest" ]]; then
            local bak="${dest}.bak.$(date +%Y%m%d_%H%M%S)"
            log_warn "$(_m "$dest existe sin .git; respaldando en $bak" "$dest exists without .git; backing up to $bak")"
            mv "$dest" "$bak"
        fi
        log_info "$(_m "$label desplegándose desde copia local incluida ($local_fallback)..." "Deploying $label from bundled local copy ($local_fallback)...")"
        cp -a "$local_fallback" "$dest"
        log_ok "$(_m "$label desplegado limpio desde copia local" "$label cleanly deployed from local copy")"
        return 0
    fi

    log_fail "$(_m "No se pudo clonar $label desde GitHub ni se encontró copia local incluida" "Could not clone $label from GitHub and no local bundled copy was found")"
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
}

