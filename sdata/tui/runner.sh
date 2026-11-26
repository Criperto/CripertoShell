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
    log_step "[DRY-RUN] Fase 1: Paquetes (packages.txt)"
    if [[ "$SKIP_PKGS" -eq 1 || "${TUI_INSTALL_PKGS:-1}" -eq 0 ]]; then
        log_info "Simulado: instalación de paquetes omitida por configuración"
    else
        if [[ "${DO_PACMAN_SYU:-1}" -eq 1 ]]; then
            log_ok "Simulado: actualización previa del sistema (pacman -Syu)"
        else
            log_info "Simulado: pacman -Syu previo omitido por configuración"
        fi
        log_info "Simulado: preview → pacman: ${TUI_DIAG_REPO_CNT:-0} | AUR: ${TUI_DIAG_AUR_CNT:-0} | Quickshell: ${QS_PKG_MODE:-bin}"
        log_ok "Simulado: paquetes sincronizados sin modificar el sistema"
        if [[ "${WITH_GTK4_LIVE_CSS:-0}" -eq 1 ]]; then
            log_ok "Simulado: [saneaspect] + gtk4-live-css (recarga GTK4 en vivo)"
        else
            log_info "Simulado: gtk4-live-css omitido (se conserva gtk4 oficial)"
        fi
    fi
    if [[ "${TUI_INSTALL_NOTES:-1}" -eq 1 ]]; then
        log_ok "Simulado: criperto-notes instalada y fijada como app predeterminada (.md, .txt, texto)"
    else
        log_info "Simulado: criperto-notes omitida"
    fi
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 2: Repositorios (CripertoShell & Hyprland-config)"
    log_ok "Simulado: ~/.config/quickshell/CripertoShell (solo árbol CripertoShell + bin/qs-helper)"
    log_ok "Simulado: ~/.config/hypr actualizado sin sobrescribir local/*.local.lua"
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 2b: Monitores y distribución de teclado"
    log_ok "Simulado: local/monitors.local.lua / local/workspaces.local.lua (primario índice ${TUI_PRIMARY_MON_IDX:-0})"
    log_ok "Simulado: local/input.local.lua alineado con teclado detectado (${TUI_DIAG_KBD:-auto})"
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 3: Dotfiles y enlaces simbólicos"
    log_ok "Simulado: backup preventivo en ~/.local/state/criperto-os/"
    log_ok "Simulado: symlinks de ~/.local/bin y configuraciones base"
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 4: Temas GTK/Qt, fuentes y matugen"
    if [[ "${NO_WALLPAPER:-0}" -eq 1 ]]; then
        log_info "Simulado: paleta inicial omitida (--no-wallpaper)"
    elif [[ "${DEFAULT_WALLPAPER_ONLY:-0}" -eq 1 ]]; then
        log_ok "Simulado: matugen aplicado con default-wallpaper.jpg"
    else
        log_ok "Simulado: matugen aplicado heredando wallpaper del DE"
    fi
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 5: Post-instalación y servicios"
    if [[ "$SKIP_REMBG" -eq 0 && "${TUI_INSTALL_REMBG:-1}" -eq 1 ]]; then
        log_ok "Simulado: entorno rembg + máscara inicial para wallpaper activo (y en futuros cambios)"
    else
        log_info "Simulado: setup rembg omitido"
    fi
    if [[ "${SKIP_SERVICES:-0}" -eq 1 ]]; then
        log_info "Simulado: servicios systemd omitidos"
    else
        log_ok "Simulado: servicios NetworkManager / bluetooth verificados"
    fi
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 5.5: Capa compartida, /etc/skel y multi-usuario"
    if [[ "${NO_SYSTEM_WIDE:-0}" -eq 1 ]]; then
        log_info "Simulado: despliegue global /etc/skel omitido"
    else
        log_ok "Simulado: /usr/local/bin y /etc/skel actualizados"
    fi
    _tui_sim_pause

    log_step "[DRY-RUN] Verificación final (simulada)"
    log_ok "Simulado: binarios, CripertoShell, Hyprland, caché de paleta y 0 symlinks rotos"
    _tui_sim_pause
    return 0
}

_tui_sim_uninstall_pipeline() {
    FAIL_COUNT=0
    WARN_COUNT=0
    log_step "[DRY-RUN] Paso 1: Deteniendo procesos simulados de Quickshell"
    log_ok "Simulado: sesión viva intacta (no se detuvo ningún proceso)"
    _tui_sim_pause

    log_step "[DRY-RUN] Paso 2: Parche GTK4 y capa global"
    if [[ "${REMOVE_GTK4_LIVE_CSS:-0}" -eq 1 ]]; then
        log_ok "Simulado: revertiría gtk4-live-css → gtk4 oficial (paquetes conservados)"
    else
        log_info "Simulado: gtk4-live-css conservado"
    fi
    if [[ "${TUI_UNINSTALL_OTHER_USERS:-1}" -eq 1 ]]; then
        log_ok "Simulado: limpieza de /etc/skel y otros usuarios locales"
        if [[ "${TUI_INSTALL_NOTES:-1}" -eq 1 ]]; then
            log_ok "Simulado: criperto-notes instalada y fijada como app predeterminada (.md, .txt, texto)"
        else
            log_info "Simulado: criperto-notes omitida"
        fi
        _verify_critical_packages_sim 2>/dev/null || true
    fi
    _tui_sim_pause

    log_step "[DRY-RUN] Paso 3: Restauración de backups en \$HOME"
    log_ok "Simulado: restauraría dotfiles previos y removería CripertoShell/caché/rembg"
    _tui_sim_pause

    log_step "[DRY-RUN] Paso 4: Finalización"
    log_ok "Simulado: desinstalación completada sin tocar el disco (paquetes conservados)"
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
        _tui_start_exec_surface "[TEST] $(_t exec_running)" 8
        _tui_sim_install_pipeline
        _tui_finish_exec_surface
        _tui_screen_summary "install" 0 0
        printf '\n  [TEST] %s\n\n' "$(_t dry_done)"
        return 0
    fi

    _tui_prepare_sudo_before_exec
    _tui_start_exec_surface "$(_t exec_running)" 9

    local irc=0
    phase_pkgs || irc=$?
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

    _tui_finish_exec_surface
    local ask_exit=$(( TUI_OPT_HYPR_EXIT == 1 ? 1 : 0 ))
    _tui_screen_summary "install" "$verify_rc" "$ask_exit"
    _print_session_notice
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

