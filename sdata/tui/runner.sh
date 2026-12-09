#!/usr/bin/env bash
# CripertoOS tui/runner — Orquestación TUI, DECSTBM exec, dry-run y entrada (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_tui_render_exec_header() {
    local phase_label="${1:-$TUI_EXEC_MODE_LABEL}"
    _TUI_HEADER_TITLE="$phase_label"
    _tui_sync_term_size
    local bw="$TUI_COLS"
    local inner=$((bw - 4))
    [[ "$inner" -lt 20 ]] && inner=20

    local cur="$TUI_STEP_CURRENT"
    local tot="$TUI_STEP_TOTAL"
    [[ "$tot" -lt 1 ]] && tot=1
    local pct=$(( cur * 100 / tot ))
    [[ "$pct" -gt 100 ]] && pct=100

    local bar_w=$((inner - 24))
    [[ "$bar_w" -lt 10 ]] && bar_w=10
    [[ "$bar_w" -gt 48 ]] && bar_w=48
    local filled=$(( bar_w * pct / 100 ))
    local empty=$(( bar_w - filled ))

    local lang_tag="${TUI_LANG^^}"
    local step_str="$(_t exec_step) $(printf '%02d/%02d' "$cur" "$tot")  [$lang_tag]"
    local title_left="▌ CRIPERTOSHELL  $(_t beta)  —  $TUI_EXEC_MODE_LABEL"
    title_left="$(_tui_trunc "$title_left" $((bw - ${#step_str} - 4)))"
    local gap1=$((bw - 3 - ${#title_left} - ${#step_str}))
    [[ "$gap1" -lt 1 ]] && gap1=1

    local ptxt="  $(_t exec_phase) $phase_label"
    ptxt="$(_tui_trunc "$ptxt" "$inner")"
    local gap2=$((bw - 2 - ${#ptxt}))
    [[ "$gap2" -lt 0 ]] && gap2=0

    local prog_line="  "
    local p_suffix="$(printf ' %3d%%' "$pct")"
    local gap3=$((bw - 4 - bar_w - ${#p_suffix}))
    [[ "$gap3" -lt 0 ]] && gap3=0

    # Save cursor (DECSC), draw rows 1..7, restore cursor (DECRC)
    printf '\0337\033[0m'
    printf '\033[1;1H%s%s\033[K' "$TC_ACC_BG" "$(_tui_repeat '▀' "$bw")"
    printf '\033[2;1H%s %s%s%s%s%s%s%s\033[K' \
        "$TC_SURF" "$TC_ACC$TC_BOLD" "$title_left" "$TC_RST$TC_SURF" \
        "$(_tui_repeat ' ' "$gap1")" "$TC_MUTED" "$step_str" "$TC_RST"
    printf '\033[3;1H%s%s%s%s\033[K' \
        "$TC_SURF$TC_TXT" "$ptxt" "$(_tui_repeat ' ' "$gap2")" "$TC_RST"
    printf '\033[4;1H%s  %s%s%s%s%s%s%s\033[K' \
        "$TC_SURF" \
        "$TC_ACC" "$(_tui_repeat '█' "$filled")" \
        "$TC_BORDER" "$(_tui_repeat '░' "$empty")" \
        "$TC_TXT$TC_BOLD" "$p_suffix" "$(_tui_repeat ' ' "$gap3")$TC_RST"
    printf '\033[5;1H%s%s%s\033[K' "$TC_BG$TC_BORDER" "$(_tui_repeat '─' "$bw")" "$TC_RST"
    printf '\033[6;1H%s  %s%s\033[K' "$TC_BG$TC_MUTED" "$(_tui_trunc "$(_t exec_log)" "$inner")" "$TC_RST"
    printf '\033[7;1H\033[K'
    printf '\0338'
}

_tui_prepare_sudo_before_exec() {
    # Solicita elevación automática de una sola vez antes de entrar al scroll de ejecución.
    if _user_can_sudo; then
        if _detect_sudo_askpass && sudo -A -v 2>/dev/null; then
            PRIV_MODE="sudo-askpass"
            _start_sudo_keepalive
            return 0
        fi
        if ! sudo -n true 2>/dev/null; then
            _tui_leave_alt_screen
            sudo -v || true
            if sudo -n true 2>/dev/null; then
                PRIV_MODE="sudo"
                _start_sudo_keepalive
            else
                _init_privilege_escalation || true
            fi
            _tui_enter_alt_screen
        else
            _init_privilege_escalation || true
        fi
    else
        _init_privilege_escalation || true
    fi
}

_tui_start_exec_surface() {
    _tui_disable_mouse
    TUI_EXEC_MODE_LABEL="$1"
    TUI_STEP_CURRENT=0
    TUI_STEP_TOTAL="${2:-9}"

    if _tui_supports_decstbm; then
        _tui_enter_alt_screen
        printf '\033[0m\033[H\033[2J\033[?25h'
        TUI_DECSTBM_ACTIVE=1
        _tui_sync_term_size
        printf '\033[8;%dr' "$TUI_ROWS"
        printf '\033[8;1H'
        _tui_render_exec_header "$TUI_EXEC_MODE_LABEL"
        printf '\033[8;1H'
    else
        _tui_leave_alt_screen
        TUI_DECSTBM_ACTIVE=0
        printf '\n%s▌ CRIPERTOSHELL [%s] — %s (%s)%s\n\n' \
            "$TC_ACC$TC_BOLD" "$(_t beta)" "$TUI_EXEC_MODE_LABEL" "$(_t decstbm_no)" "$TC_RST"
    fi
}

_tui_finish_exec_surface() {
    if [[ "$TUI_DECSTBM_ACTIVE" -eq 1 ]]; then
        printf '\033[r'
        TUI_DECSTBM_ACTIVE=0
    fi
}

_tui_sim_pause() {
    local delay="${TUI_TEST_STEP_DELAY:-0.35}"
    [[ "$delay" == "0" || -z "$delay" ]] || sleep "$delay"
}

_tui_sim_install_pipeline() {
    FAIL_COUNT=0
    WARN_COUNT=0
    log_step "$(_m "[DRY-RUN] Fase 1: Paquetes (packages.txt)" "[DRY-RUN] Phase 1: Packages (packages.txt)")"
    if [[ "$SKIP_PKGS" -eq 1 || "${TUI_INSTALL_PKGS:-1}" -eq 0 ]]; then
        log_info "$(_m "Simulado: instalación de paquetes omitida por configuración" "Simulated: package installation skipped by configuration")"
    else
        if [[ "${DO_PACMAN_SYU:-1}" -eq 1 ]]; then
            log_ok "$(_m "Simulado: actualización previa del sistema (pacman -Syu)" "Simulated: pre-update full system (pacman -Syu)")"
        else
            log_info "$(_m "Simulado: pacman -Syu previo omitido por configuración" "Simulated: pre-update pacman -Syu skipped by configuration")"
        fi
        log_info "$(_m "Simulado: preview → pacman: ${TUI_DIAG_REPO_CNT:-0} | AUR: ${TUI_DIAG_AUR_CNT:-0} | Quickshell: ${QS_PKG_MODE:-bin}" "Simulated: preview → pacman: ${TUI_DIAG_REPO_CNT:-0} | AUR: ${TUI_DIAG_AUR_CNT:-0} | Quickshell: ${QS_PKG_MODE:-bin}")"
        log_ok "$(_m "Simulado: paquetes sincronizados sin modificar el sistema" "Simulated: packages synchronized without modifying the system")"
        if [[ "${WITH_GTK4_LIVE_CSS:-0}" -eq 1 ]]; then
            log_ok "$(_m "Simulado: [saneaspect] + gtk4-live-css (recarga GTK4 en vivo)" "Simulated: [saneaspect] + gtk4-live-css (live GTK4 reload)")"
        else
            log_info "$(_m "Simulado: gtk4-live-css omitido (se conserva gtk4 oficial)" "Simulated: gtk4-live-css skipped (keeping official gtk4)")"
        fi
    fi
    if [[ "${SKIP_NOTES:-0}" -eq 1 || "${TUI_INSTALL_NOTES:-1}" -eq 0 ]]; then
        log_info "$(_m "Simulado: criperto-notes omitida" "Simulated: criperto-notes skipped")"
    elif [[ "${NOTES_PKG_MODE:-${TUI_OPT_NOTES_MODE:-bin}}" == "git" ]]; then
        log_info "$(_m "Simulado: criperto-notes se compilará al final de todos los pasos (tras rembg)" "Simulated: criperto-notes scheduled to compile at the very end (after rembg)")"
    else
        log_ok "$(_m "Simulado: criperto-notes precompilada de GitHub Releases + predeterminada .md/.txt" "Simulated: criperto-notes prebuilt from GitHub Releases + default .md/.txt")"
    fi
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Backup previo y snapshot de estado en \$HOME" "[DRY-RUN] Preventive backup & baseline snapshot in \$HOME")"
    log_ok "$(_m "Simulado: snapshot en ~/.local/state/criperto-os/ y respaldo en ~/.config-backup-*" "Simulated: snapshot in ~/.local/state/criperto-os/ & backup in ~/.config-backup-*")"
    _tui_sim_pause

    local qs_sim_tag="${QUICKSHELL_BRANCH:-$REPO_BRANCH}"
    local hypr_sim_tag="${HYPRLAND_BRANCH:-$REPO_BRANCH}"
    if declare -F _quickshell_branch_explicit >/dev/null 2>&1; then
        if [[ "$SKIP_CLONE" -eq 1 ]] || { ! _quickshell_branch_explicit && _find_local_repo_fallback "quickshell" >/dev/null 2>&1; }; then
            _find_local_repo_fallback "quickshell" >/dev/null 2>&1 && qs_sim_tag="local"
        fi
        if [[ "$SKIP_CLONE" -eq 1 ]] || { ! _hyprland_branch_explicit && _find_local_repo_fallback "hypr" >/dev/null 2>&1; }; then
            _find_local_repo_fallback "hypr" >/dev/null 2>&1 && hypr_sim_tag="local"
        fi
    fi
    log_step "$(_m "[DRY-RUN] Fase 2: Repositorios (CripertoShell & Hyprland-config)" "[DRY-RUN] Phase 2: Repositories (CripertoShell & Hyprland-config)")"
    log_ok "$(_m "Simulado: ~/.config/quickshell/CripertoShell [$qs_sim_tag] (solo árbol CripertoShell + bin/qs-helper)" "Simulated: ~/.config/quickshell/CripertoShell [$qs_sim_tag] (CripertoShell tree + bin/qs-helper only)")"
    log_ok "$(_m "Simulado: ~/.config/hypr [$hypr_sim_tag] actualizado sin sobrescribir local/*.local.lua" "Simulated: ~/.config/hypr [$hypr_sim_tag] updated without overwriting local/*.local.lua")"
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Fase 2b: Monitores y distribución de teclado" "[DRY-RUN] Phase 2b: Monitors & keyboard layout")"
    log_ok "$(_m "Simulado: local/monitors.local.lua / local/workspaces.local.lua (primario índice ${TUI_PRIMARY_MON_IDX:-0})" "Simulated: local/monitors.local.lua / local/workspaces.local.lua (primary index ${TUI_PRIMARY_MON_IDX:-0})")"
    log_ok "$(_m "Simulado: local/input.local.lua alineado con teclado detectado (${TUI_DIAG_KBD:-auto})" "Simulated: local/input.local.lua aligned with detected keyboard (${TUI_DIAG_KBD:-auto})")"
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Fase 3: Dotfiles y enlaces simbólicos" "[DRY-RUN] Phase 3: Dotfiles & symlinks")"
    log_ok "$(_m "Simulado: backup preventivo en ~/.local/state/criperto-os/" "Simulated: preventive backup in ~/.local/state/criperto-os/")"
    log_ok "$(_m "Simulado: symlinks de ~/.local/bin y configuraciones base" "Simulated: ~/.local/bin symlinks & base configs")"
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Fase 4: Temas GTK/Qt, fuentes y matugen" "[DRY-RUN] Phase 4: GTK/Qt themes, fonts & matugen")"
    if [[ "${NO_WALLPAPER:-0}" -eq 1 ]]; then
        log_info "$(_m "Simulado: paleta inicial omitida (--no-wallpaper)" "Simulated: initial palette skipped (--no-wallpaper)")"
    elif [[ "${DEFAULT_WALLPAPER_ONLY:-0}" -eq 1 ]]; then
        log_ok "$(_m "Simulado: matugen aplicado con default-wallpaper.jpg" "Simulated: matugen applied using default-wallpaper.jpg")"
    else
        log_ok "$(_m "Simulado: matugen aplicado heredando wallpaper del DE" "Simulated: matugen applied inheriting DE wallpaper")"
    fi
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Fase 5: Post-instalación y servicios" "[DRY-RUN] Phase 5: Post-install & services")"
    if [[ "${SKIP_SERVICES:-0}" -eq 1 ]]; then
        log_info "$(_m "Simulado: servicios systemd omitidos" "Simulated: systemd services skipped")"
    else
        log_ok "$(_m "Simulado: servicios NetworkManager / bluetooth verificados" "Simulated: NetworkManager / bluetooth services verified")"
    fi
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Fase 5.5: Capa compartida, /etc/skel y multi-usuario" "[DRY-RUN] Phase 5.5: Shared layer, /etc/skel & multi-user")"
    if [[ "${NO_SYSTEM_WIDE:-0}" -eq 1 ]]; then
        log_info "$(_m "Simulado: despliegue global /etc/skel omitido" "Simulated: system-wide /etc/skel deploy skipped")"
    else
        log_ok "$(_m "Simulado: /usr/local/bin y /etc/skel actualizados" "Simulated: /usr/local/bin and /etc/skel updated")"
    fi
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Verificación final (simulada)" "[DRY-RUN] Final verification (simulated)")"
    log_ok "$(_m "Simulado: binarios, CripertoShell, Hyprland, caché de paleta y 0 symlinks rotos" "Simulated: binaries, CripertoShell, Hyprland, palette cache & 0 broken symlinks")"
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Fase final: Lockscreen rembg (efecto profundidad)" "[DRY-RUN] Final phase: Lockscreen rembg (depth effect)")"
    if [[ "$SKIP_REMBG" -eq 0 && "${TUI_INSTALL_REMBG:-1}" -eq 1 ]]; then
        log_ok "$(_m "Simulado: entorno rembg + máscara liviana segura al final de la instalación" "Simulated: rembg venv + safe lightweight mask at end of install")"
    else
        log_info "$(_m "Simulado: setup rembg omitido" "Simulated: rembg setup skipped")"
    fi
    _tui_sim_pause

    if [[ "${SKIP_NOTES:-0}" -eq 0 && "${NOTES_PKG_MODE:-${TUI_OPT_NOTES_MODE:-bin}}" == "git" ]]; then
        log_step "$(_m "[DRY-RUN] Fase final extra: Compilando criperto-notes desde repo" "[DRY-RUN] Extra final phase: Compiling criperto-notes from repo")"
        log_ok "$(_m "Simulado: git clone + cargo build --release + build-arch.sh + pacman -U" "Simulated: git clone + cargo build --release + build-arch.sh + pacman -U")"
        _tui_sim_pause
    fi
    return 0
}

_tui_sim_update_pipeline() {
    FAIL_COUNT=0
    WARN_COUNT=0
    log_step "$(_m "[DRY-RUN] Estado y respaldo previo (update-backups/)" "[DRY-RUN] Pre-update state & backup (update-backups/)")"
    log_ok "$(_m "Simulado: respaldo de CripertoShell, Hyprland defaults y repos-state.env" "Simulated: backup of CripertoShell, Hyprland defaults & repos-state.env")"
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Paso 1/4: Actualizando CripertoShell (conserva *.conf)" "[DRY-RUN] Step 1/4: Updating CripertoShell (keeps *.conf)")"
    log_ok "$(_m "Simulado: CripertoShell actualizado sin pisar ~/.config/cripertoshell/*.conf" "Simulated: CripertoShell updated without overwriting ~/.config/cripertoshell/*.conf")"
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Paso 2/4: Actualizando Hyprland (conserva local/*.local.lua)" "[DRY-RUN] Step 2/4: Updating Hyprland (keeps local/*.local.lua)")"
    log_ok "$(_m "Simulado: defaults/, conf/ y scripts/ actualizados; local/*.local.lua intactos" "Simulated: defaults/, conf/ & scripts/ updated; local/*.local.lua untouched")"
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Paso 3/4: Dotfiles opcionales (${UPDATE_DOTS:-none}) y paquetes" "[DRY-RUN] Step 3/4: Optional dotfiles (${UPDATE_DOTS:-none}) & packages")"
    if [[ "$SKIP_PKGS" -eq 1 ]]; then
        log_info "$(_m "Simulado: instalación de paquetes omitida" "Simulated: package check skipped")"
    else
        log_ok "$(_m "Simulado: paquetes faltantes revisados + quickshell-deps sincronizado" "Simulated: missing packages checked + quickshell-deps synced")"
    fi
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Paso 4/4: Temas GTK/Qt, enlaces y recarga en vivo" "[DRY-RUN] Step 4/4: GTK/Qt themes, symlinks & live reload")"
    log_ok "$(_m "Simulado: post-update, /etc/skel (si aplica), hyprctl reload y qs-reload" "Simulated: post-update, /etc/skel (if enabled), hyprctl reload & qs-reload")"
    _tui_sim_pause
    return 0
}

_tui_sim_uninstall_pipeline() {
    FAIL_COUNT=0
    WARN_COUNT=0
    log_step "$(_m "[DRY-RUN] Paso 1: Deteniendo procesos simulados de Quickshell" "[DRY-RUN] Step 1: Stopping simulated Quickshell processes")"
    log_ok "$(_m "Simulado: sesión viva intacta (no se detuvo ningún proceso)" "Simulated: live session untouched (no processes killed)")"
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Paso 2: Parche GTK4 y capa global" "[DRY-RUN] Step 2: GTK4 patch & shared layer")"
    if [[ "${REMOVE_GTK4_LIVE_CSS:-0}" -eq 1 ]]; then
        log_ok "$(_m "Simulado: revertiría gtk4-live-css → gtk4 oficial (paquetes conservados)" "Simulated: would revert gtk4-live-css → official gtk4 (packages kept)")"
    else
        log_info "$(_m "Simulado: gtk4-live-css conservado" "Simulated: gtk4-live-css kept")"
    fi
    if [[ "${TUI_UNINSTALL_OTHER_USERS:-1}" -eq 1 ]]; then
        log_ok "$(_m "Simulado: limpieza de /etc/skel y otros usuarios locales" "Simulated: cleanup of /etc/skel and other local users")"
        if [[ "${TUI_INSTALL_NOTES:-1}" -eq 1 ]]; then
            log_ok "$(_m "Simulado: criperto-notes instalada y fijada como app predeterminada (.md, .txt, texto)" "Simulated: criperto-notes installed and set as default app (.md, .txt, text)")"
        else
            log_info "$(_m "Simulado: criperto-notes omitida" "Simulated: criperto-notes skipped")"
        fi
        _verify_critical_packages_sim 2>/dev/null || true
    fi
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Paso 3: Restauración de backups en \$HOME" "[DRY-RUN] Step 3: Restoring backups in \$HOME")"
    log_ok "$(_m "Simulado: restauraría dotfiles previos y removería CripertoShell/caché/rembg" "Simulated: would restore prior dotfiles and remove CripertoShell/cache/rembg")"
    _tui_sim_pause

    log_step "$(_m "[DRY-RUN] Paso 4: Finalización" "[DRY-RUN] Step 4: Finishing")"
    log_ok "$(_m "Simulado: desinstalación completada sin tocar el disco (paquetes conservados)" "Simulated: uninstall finished with no disk changes (packages kept)")"
    _tui_sim_pause
    return 0
}

_tui_run_install_pipeline() {
    _reset_log_counters
    if [[ "${TEST_MODE:-0}" -ne 1 ]] && ! _detect_distro_info; then
        _tui_modal_non_arch
        return 1
    fi
    if [[ "${TEST_MODE:-0}" -eq 1 ]]; then
        local dry_total=10
        [[ "${SKIP_NOTES:-0}" -eq 0 && "${NOTES_PKG_MODE:-${TUI_OPT_NOTES_MODE:-bin}}" == "git" ]] && dry_total=11
        _tui_start_exec_surface "[TEST] $(_t exec_running)" "$dry_total"
        _tui_sim_install_pipeline
        _tui_finish_exec_surface
        _tui_screen_summary "install" 0 0
        printf '\n  [TEST] %s\n\n' "$(_t dry_done)"
        return 0
    fi

    _start_caffeine_inhibit || true
    _tui_prepare_sudo_before_exec
    local real_total=11
    [[ "${SKIP_NOTES:-0}" -eq 0 && "${NOTES_PKG_MODE:-bin}" == "git" ]] && real_total=12
    _tui_start_exec_surface "$(_t exec_running)" "$real_total"
    if [[ "${CAFFEINE_ACTIVE:-0}" -eq 1 ]]; then
        log_ok "$(_m "Modo cafeína activo (suspensión bloqueada durante la instalación)" "Caffeine mode active (auto-suspend inhibited during install)")"
    fi

    local irc=0
    phase_pkgs || irc=$?
    if [[ "$irc" -eq 0 ]]; then
        phase_backup || irc=$?
    fi
    if [[ "$irc" -eq 0 ]]; then
        phase_repos || irc=$?
    fi
    if [[ "$irc" -eq 0 ]]; then
        _configure_hypr_monitors_and_workspaces || irc=$?
        _configure_hypr_input_layout || irc=$?
        phase_dotfiles || irc=$?
        phase_themes || irc=$?
        phase_post || irc=$?
        phase_system_multiuser || irc=$?
    fi
    local verify_rc=0
    phase_verify || verify_rc=$?
    [[ "$irc" -ne 0 ]] && verify_rc="$irc"
    if [[ "$irc" -eq 0 ]]; then
        phase_rembg || true
        if [[ "${SKIP_NOTES:-0}" -eq 0 && "${NOTES_PKG_MODE:-bin}" == "git" ]]; then
            phase_notes_git || true
        fi
    fi

    _tui_finish_exec_surface
    _tui_screen_summary "install" "$verify_rc" 0
    return "$verify_rc"
}

_tui_run_verify_pipeline() {
    _reset_log_counters
    _tui_start_exec_surface "$(_t verify_title)" 2
    local vrc=0
    phase_verify || vrc=$?
    _tui_finish_exec_surface
    _tui_screen_summary "verify" "$vrc" 0
    return "$vrc"
}

_tui_entry() {
    local start_screen="${1:-home}"
    TUI_ACTIVE=1
    _tui_detect_lang
    _tui_init_i18n
    _tui_init_colors
    _tui_detect_mouse_support
    _tui_sync_term_size

    _register_cleanup_traps
    trap _tui_on_winch WINCH

    _tui_enter_alt_screen
    local rc=0
    if [[ "$start_screen" == "uninstall" ]]; then
        _tui_screen_uninstall || rc=$?
        if [[ "$rc" -eq 1 && "${TUI_UNINSTALL_CONFIRMED:-0}" -eq 0 ]]; then
            rc=0
        fi
    else
        _tui_play_intro || true
        _tui_screen_home || rc=$?
    fi
    _tui_cleanup
    return "$rc"
}

_tui_can_run() {
    [[ "$NO_TUI" -eq 0 && "$AUTO_YES" -eq 0 && "$CHECK_ONLY" -eq 0 && -t 0 && -t 1 ]]
}

