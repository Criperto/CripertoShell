#!/usr/bin/env bash
# CripertoOS step 99 — Verificación de entorno (--check-only) (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

phase_verify() {
    log_step "Verificación final"

    if _detect_distro_info; then
        log_ok "Distro basada en Arch (/etc/os-release): $DISTRO_PRETTY (ID=${DISTRO_ID:-?}${DISTRO_ID_LIKE:+, ID_LIKE=$DISTRO_ID_LIKE})"
    else
        log_fail "Distro no basada en Arch (${OS_RELEASE_FILE:-/etc/os-release}): $DISTRO_PRETTY (ID=${DISTRO_ID:-?}${DISTRO_ID_LIKE:+, ID_LIKE=$DISTRO_ID_LIKE}) — se requiere Arch o derivada"
    fi

    for cmd in qs hyprctl matugen magick jq inotifywait pactl nmcli; do
        if command -v "$cmd" >/dev/null 2>&1; then
            log_ok "Binario disponible: $cmd"
        else
            log_warn "Binario faltante: $cmd"
        fi
    done

    if [[ -d /usr/share/xdg-desktop-portal/portals ]]; then
        log_ok "Directorio de portales XDG presente: /usr/share/xdg-desktop-portal/portals"
    else
        log_warn "Falta directorio de portales XDG: /usr/share/xdg-desktop-portal/portals (instalar xdg-desktop-portal)"
    fi

    if [[ -f /usr/share/xdg-desktop-portal/portals/hyprland.portal || -x /usr/lib/xdg-desktop-portal-hyprland ]]; then
        log_ok "Portal Hyprland disponible: xdg-desktop-portal-hyprland"
    else
        log_warn "Falta xdg-desktop-portal-hyprland (screen share / file picker en Wayland)"
    fi

    if command -v criperto-notes >/dev/null 2>&1; then
        log_ok "Aplicación disponible: criperto-notes"
    else
        log_warn "Aplicación opcional faltante: criperto-notes"
    fi

    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    if [[ -f "$qs_dir/shell.qml" ]]; then
        log_ok "CripertoShell presente: $qs_dir/shell.qml"
    else
        log_fail "Falta CripertoShell/shell.qml en $XDG_CONFIG_HOME/quickshell"
    fi

    if [[ -f "$XDG_CONFIG_HOME/hypr/hyprland.lua" || -f "$XDG_CONFIG_HOME/hypr/hyprland.conf" ]]; then
        log_ok "Hyprland config presente en $XDG_CONFIG_HOME/hypr"
    else
        log_fail "Falta $XDG_CONFIG_HOME/hypr/hyprland.lua (o hyprland.conf)"
    fi

    if [[ -x "$HOME/.local/bin/qs-helper" ]]; then
        log_ok "qs-helper ejecutable en ~/.local/bin/qs-helper"
    else
        log_warn "qs-helper no ejecutable en ~/.local/bin/qs-helper"
    fi

    if [[ "$NO_SYSTEM_WIDE" -eq 0 ]]; then
        if [[ -x "$SYS_LOCAL_BIN/criperto-user-init" ]]; then
            log_ok "Inicializador multi-usuario disponible: $SYS_LOCAL_BIN/criperto-user-init"
        else
            log_warn "Aún no instalado: $SYS_LOCAL_BIN/criperto-user-init"
        fi
        if [[ -f "$SKEL_DIR/.config/quickshell/CripertoShell/shell.qml" ]]; then
            log_ok "Plantilla /etc/skel lista en $SKEL_DIR"
        else
            log_warn "Aún no poblado: $SKEL_DIR"
        fi
    fi

    if command -v fc-list >/dev/null 2>&1 && [[ -n "$(fc-list "Google Sans" file 2>/dev/null || true)" ]]; then
        log_ok "Fuente disponible: Google Sans"
    else
        log_warn "Fuente Google Sans no detectada en fc-list (instalar ttf-google-sans vía AUR)"
    fi

    for f in colors colors.json matugen_colors.json pywal.kvconfig pywal.svg; do
        if [[ -s "$XDG_CACHE_HOME/wal/$f" ]]; then
            log_ok "Cache paleta: $f"
        else
            if [[ "$NO_WALLPAPER" -eq 1 || "$CHECK_ONLY" -eq 1 ]]; then
                log_warn "Cache paleta pendiente: $XDG_CACHE_HOME/wal/$f"
            else
                log_fail "Falta cache paleta: $XDG_CACHE_HOME/wal/$f"
            fi
        fi
    done

    local broken_after=""
    for d in "$XDG_CONFIG_HOME/Kvantum" "$XDG_CONFIG_HOME/matugen" "$XDG_CONFIG_HOME/gtk-3.0" "$XDG_CONFIG_HOME/gtk-4.0" "$XDG_CONFIG_HOME/qt5ct" "$XDG_CONFIG_HOME/qt6ct" "$HOME/.local/bin"; do
        [[ -d "$d" ]] || continue
        broken_after+="$(find "$d" -maxdepth 3 -xtype l 2>/dev/null || true)"
    done
    if [[ -z "$broken_after" ]]; then
        log_ok "Cero symlinks rotos"
    else
        log_fail "Symlinks rotos detectados:"
        printf "%s\n" "$broken_after"
    fi

    printf "\nResumen verificación → WARN: %d | FAIL: %d\n" "$WARN_COUNT" "$FAIL_COUNT"
    [[ "$FAIL_COUNT" -eq 0 ]]
}

_print_session_notice() {
    printf "\n${C_YLW}╔════════════════════════════════════════════════════════════════════════════╗${C_RST}\n"
    printf "${C_YLW}║  IMPORTANTE PARA INICIAR SESIÓN EN HYPRLAND                               ║${C_RST}\n"
    printf "${C_YLW}╠════════════════════════════════════════════════════════════════════════════╣${C_RST}\n"
    printf "${C_YLW}║${C_RST}  Iniciá sesión eligiendo:  ${C_GRN}Hyprland${C_RST}  (comando: hyprland)                  ${C_YLW}║${C_RST}\n"
    printf "${C_YLW}║${C_RST}  ${C_RED}NO${C_RST} uses:                   ${C_RED}Hyprland (uwsm-managed)${C_RST} / ${C_RED}hyprland-uwsm${C_RST}       ${C_YLW}║${C_RST}\n"
    printf "${C_YLW}║${C_RST}  (CripertoShell, dbus y servicios de usuario ya se gestionan directo.)    ${C_YLW}║${C_RST}\n"
    printf "${C_YLW}╚════════════════════════════════════════════════════════════════════════════╝${C_RST}\n\n"
}

_prompt_hyprland_session_restart() {
    local verify_rc="${1:-0}"
    if [[ "$NO_HYPR_EXIT" -eq 1 ]]; then
        return 0
    fi
    if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || ! command -v hyprctl >/dev/null 2>&1; then
        return 0
    fi
    # Verificar que las configs mínimas existan antes de salir de Hyprland
    if [[ ! -f "$XDG_CONFIG_HOME/quickshell/CripertoShell/shell.qml" ]] || \
       [[ ! -f "$XDG_CONFIG_HOME/hypr/hyprland.lua" && ! -f "$XDG_CONFIG_HOME/hypr/hyprland.conf" ]]; then
        return 0
    fi

    printf "  Se detectó una sesión activa de Hyprland.\n"
    if [[ "$verify_rc" -ne 0 ]]; then
        log_warn "Hubo advertencias/fallos en verificación, pero las configs base de Hyprland y CripertoShell están presentes."
    fi
    if ! confirm "¿Reiniciar sesión Hyprland? (te devolverá al gestor de sesión)" "Y"; then
        log_info "Sesión actual mantenida. Cerrá sesión manualmente cuando quieras aplicar todo."
        return 0
    fi

    local wait_secs="${HYPR_EXIT_WAIT_SECONDS:-10}"
    local i
    for ((i = wait_secs; i > 0; i--)); do
        printf "\r  ${C_YLW}Cerrando sesión de Hyprland en %2ds...${C_RST} (Ctrl+C para cancelar) " "$i"
        sleep 1
    done
    printf "\r  ${C_GRN}Ejecutando hyprctl dispatch exit...${C_RST}                                  \n"
    hyprctl dispatch exit >/dev/null 2>&1 || true
}

