#!/usr/bin/env bash
# CripertoOS step 99 — Verificación de entorno (--check-only) (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

phase_verify() {
    log_step "$(_m "Verificación final" "Final verification")"

    if _detect_distro_info; then
        log_ok "$(_m "Distro basada en Arch (/etc/os-release): $DISTRO_PRETTY" "Arch-based distro (/etc/os-release): $DISTRO_PRETTY") (ID=${DISTRO_ID:-?}${DISTRO_ID_LIKE:+, ID_LIKE=$DISTRO_ID_LIKE})"
    else
        log_fail "$(_m "Distro no basada en Arch (${OS_RELEASE_FILE:-/etc/os-release}): $DISTRO_PRETTY (ID=${DISTRO_ID:-?}${DISTRO_ID_LIKE:+, ID_LIKE=$DISTRO_ID_LIKE}) — se requiere Arch o derivada" "Non-Arch distro (${OS_RELEASE_FILE:-/etc/os-release}): $DISTRO_PRETTY (ID=${DISTRO_ID:-?}${DISTRO_ID_LIKE:+, ID_LIKE=$DISTRO_ID_LIKE}) — Arch or derivative required")"
    fi

    for cmd in qs hyprctl uwsm matugen magick jq inotifywait pactl nmcli; do
        if command -v "$cmd" >/dev/null 2>&1; then
            log_ok "$(_m "Binario disponible:" "Binary available:") $cmd"
        else
            log_warn "$(_m "Binario faltante:" "Missing binary:") $cmd"
        fi
    done

    if [[ -d /usr/share/xdg-desktop-portal/portals ]]; then
        log_ok "$(_m "Directorio de portales XDG presente: /usr/share/xdg-desktop-portal/portals" "XDG portals directory present: /usr/share/xdg-desktop-portal/portals")"
    else
        log_warn "$(_m "Falta directorio de portales XDG: /usr/share/xdg-desktop-portal/portals (instalar xdg-desktop-portal)" "Missing XDG portals directory: /usr/share/xdg-desktop-portal/portals (install xdg-desktop-portal)")"
    fi

    if [[ -f /usr/share/xdg-desktop-portal/portals/hyprland.portal || -x /usr/lib/xdg-desktop-portal-hyprland ]]; then
        log_ok "$(_m "Portal Hyprland disponible: xdg-desktop-portal-hyprland" "Hyprland portal available: xdg-desktop-portal-hyprland")"
    else
        log_warn "$(_m "Falta xdg-desktop-portal-hyprland (screen share / file picker en Wayland)" "Missing xdg-desktop-portal-hyprland (Wayland screen share / file picker)")"
    fi

    if command -v xdg-mime >/dev/null 2>&1; then
        local def_fm=""
        def_fm="$(xdg-mime query default inode/directory 2>/dev/null || true)"
        if _criperto_is_bad_dir_handler "$def_fm" || ! _criperto_desktop_exists "$def_fm"; then
            log_warn "$(_m "Asociación de carpetas inválida o faltante (inode/directory=${def_fm:-vacío})" "Invalid or missing folder association (inode/directory=${def_fm:-empty})")"
        else
            log_ok "$(_m "Explorador predeterminado (inode/directory): $def_fm" "Default file manager (inode/directory): $def_fm")"
        fi
    fi

    if command -v criperto-notes >/dev/null 2>&1; then
        log_ok "$(_m "Aplicación disponible: criperto-notes" "Application available: criperto-notes")"
    elif [[ "${NOTES_PKG_MODE:-bin}" == "git" && "${SKIP_NOTES:-0}" -eq 0 ]]; then
        log_info "$(_m "criperto-notes se compilará desde el repo al final (tras rembg)" "criperto-notes will be compiled from repo at the end (after rembg)")"
    else
        log_warn "$(_m "Aplicación opcional faltante: criperto-notes" "Optional app missing: criperto-notes")"
    fi

    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    if [[ -f "$qs_dir/shell.qml" ]]; then
        log_ok "$(_m "CripertoShell presente:" "CripertoShell present:") $qs_dir/shell.qml"
    else
        log_fail "$(_m "Falta CripertoShell/shell.qml en $XDG_CONFIG_HOME/quickshell" "Missing CripertoShell/shell.qml in $XDG_CONFIG_HOME/quickshell")"
    fi

    if [[ -f "$XDG_CONFIG_HOME/hypr/hyprland.lua" || -f "$XDG_CONFIG_HOME/hypr/hyprland.conf" ]]; then
        log_ok "$(_m "Hyprland config presente en $XDG_CONFIG_HOME/hypr" "Hyprland config present in $XDG_CONFIG_HOME/hypr")"
    else
        log_fail "$(_m "Falta $XDG_CONFIG_HOME/hypr/hyprland.lua (o hyprland.conf)" "Missing $XDG_CONFIG_HOME/hypr/hyprland.lua (or hyprland.conf)")"
    fi

    if [[ -f "$XDG_CONFIG_HOME/uwsm/env-hyprland" ]]; then
        log_ok "$(_m "Entorno UWSM presente en $XDG_CONFIG_HOME/uwsm" "UWSM environment present in $XDG_CONFIG_HOME/uwsm")"
    else
        log_warn "$(_m "Falta $XDG_CONFIG_HOME/uwsm/env-hyprland (sesión uwsm usará fallback local)" "Missing $XDG_CONFIG_HOME/uwsm/env-hyprland (uwsm session will use local fallback)")"
    fi

    if [[ -x "$HOME/.local/bin/qs-helper" ]] && "$HOME/.local/bin/qs-helper" help >/dev/null 2>&1; then
        log_ok "$(_m "qs-helper ejecutable y funcional en ~/.local/bin/qs-helper" "qs-helper executable and working at ~/.local/bin/qs-helper")"
        if declare -F _qs_helper_rust_hash >/dev/null 2>&1 && [[ -r "$CRIPERTO_STATE_DIR/qs-helper.src.sha256" ]]; then
            local cur_h prev_h
            cur_h="$(_qs_helper_rust_hash "$qs_dir")"
            prev_h="$(<"$CRIPERTO_STATE_DIR/qs-helper.src.sha256")"
            if [[ -n "$cur_h" && -n "$prev_h" && "$cur_h" != "$prev_h" ]]; then
                log_warn "$(_m "El código fuente Rust de qs-helper cambió; ejecutá build-helper.sh" "qs-helper Rust source changed; run build-helper.sh")"
            fi
        fi
    else
        log_warn "$(_m "qs-helper no ejecutable o falló 'qs-helper help' en ~/.local/bin/qs-helper" "qs-helper not executable or 'qs-helper help' failed at ~/.local/bin/qs-helper")"
    fi

    if [[ -x "$HOME/.local/bin/qs-share-picker" || -x "$SYS_LOCAL_BIN/qs-share-picker" ]]; then
        log_ok "$(_m "qs-share-picker ejecutable en PATH" "qs-share-picker executable in PATH")"
    else
        log_warn "$(_m "qs-share-picker no encontrado en ~/.local/bin ni $SYS_LOCAL_BIN" "qs-share-picker not found in ~/.local/bin or $SYS_LOCAL_BIN")"
    fi

    if [[ -f "$XDG_CONFIG_HOME/hypr/xdph.conf" ]]; then
        log_ok "$(_m "Configuración XDPH presente: $XDG_CONFIG_HOME/hypr/xdph.conf" "XDPH config present: $XDG_CONFIG_HOME/hypr/xdph.conf")"
    else
        log_warn "$(_m "Falta $XDG_CONFIG_HOME/hypr/xdph.conf (share picker usará defecto de XDPH)" "Missing $XDG_CONFIG_HOME/hypr/xdph.conf (share picker will use XDPH default)")"
    fi

    if [[ "$NO_SYSTEM_WIDE" -eq 0 ]]; then
        if [[ -x "$SYS_LOCAL_BIN/criperto-user-init" ]]; then
            log_ok "$(_m "Inicializador multi-usuario disponible: $SYS_LOCAL_BIN/criperto-user-init" "Multi-user initializer available: $SYS_LOCAL_BIN/criperto-user-init")"
        else
            log_warn "$(_m "Aún no instalado: $SYS_LOCAL_BIN/criperto-user-init" "Not installed yet: $SYS_LOCAL_BIN/criperto-user-init")"
        fi
        if [[ -f "$SKEL_DIR/.config/quickshell/CripertoShell/shell.qml" ]]; then
            log_ok "$(_m "Plantilla /etc/skel lista en $SKEL_DIR" "/etc/skel template ready at $SKEL_DIR")"
        else
            log_warn "$(_m "Aún no poblado: $SKEL_DIR" "Not populated yet: $SKEL_DIR")"
        fi
    fi

    if command -v fc-list >/dev/null 2>&1 && [[ -n "$(fc-list "Google Sans" file 2>/dev/null || true)" ]]; then
        log_ok "$(_m "Fuente disponible: Google Sans" "Font available: Google Sans")"
    else
        log_warn "$(_m "Fuente Google Sans no detectada en fc-list (instalar ttf-google-sans vía AUR)" "Google Sans font not detected in fc-list (install ttf-google-sans via AUR)")"
    fi

    for f in colors colors.json matugen_colors.json pywal.kvconfig pywal.svg; do
        if [[ -s "$XDG_CACHE_HOME/wal/$f" ]]; then
            log_ok "$(_m "Cache paleta:" "Palette cache:") $f"
        else
            if [[ "$NO_WALLPAPER" -eq 1 || "$CHECK_ONLY" -eq 1 ]]; then
                log_warn "$(_m "Cache paleta pendiente:" "Palette cache pending:") $XDG_CACHE_HOME/wal/$f"
            else
                log_fail "$(_m "Falta cache paleta:" "Missing palette cache:") $XDG_CACHE_HOME/wal/$f"
            fi
        fi
    done

    local broken_after=""
    for d in "$XDG_CONFIG_HOME/Kvantum" "$XDG_CONFIG_HOME/matugen" "$XDG_CONFIG_HOME/gtk-3.0" "$XDG_CONFIG_HOME/gtk-4.0" "$XDG_CONFIG_HOME/qt5ct" "$XDG_CONFIG_HOME/qt6ct" "$HOME/.local/bin"; do
        [[ -d "$d" ]] || continue
        broken_after+="$(find "$d" -maxdepth 3 -xtype l 2>/dev/null || true)"
    done
    if [[ -z "$broken_after" ]]; then
        log_ok "$(_m "Cero symlinks rotos" "Zero broken symlinks")"
    else
        log_fail "$(_m "Symlinks rotos detectados:" "Broken symlinks detected:")"
        printf "%s\n" "$broken_after"
    fi

    printf "\n%s → WARN: %d | FAIL: %d\n" "$(_m "Resumen verificación" "Verification summary")" "$WARN_COUNT" "$FAIL_COUNT"
    [[ "$FAIL_COUNT" -eq 0 ]]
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

    printf "  %s\n" "$(_m "Se detectó una sesión activa de Hyprland." "Active Hyprland session detected.")"
    if [[ "$verify_rc" -ne 0 ]]; then
        log_warn "$(_m "Hubo advertencias/fallos en verificación, pero las configs base de Hyprland y CripertoShell están presentes." "Verification had warnings/errors, but base Hyprland and CripertoShell configs are present.")"
    fi
    if ! confirm "$(_m "¿Reiniciar sesión Hyprland? (te devolverá al gestor de sesión)" "Restart Hyprland session? (returns you to your login manager)")" "Y"; then
        log_info "$(_m "Sesión actual mantenida. Cerrá sesión manualmente cuando quieras aplicar todo." "Current session kept. Log out manually whenever ready to apply changes.")"
        return 0
    fi

    local wait_secs="${HYPR_EXIT_WAIT_SECONDS:-10}"
    local i
    for ((i = wait_secs; i > 0; i--)); do
        printf "\r  ${C_YLW}%s %2ds...${C_RST} (%s) " "$(_m "Cerrando sesión de Hyprland en" "Exiting Hyprland session in")" "$i" "$(_m "Ctrl+C para cancelar" "Ctrl+C to cancel")"
        sleep 1
    done
    if command -v uwsm >/dev/null 2>&1 && uwsm check is-active >/dev/null 2>&1; then
        printf "\r  ${C_GRN}%s${C_RST}                                  \n" "$(_m "Ejecutando uwsm stop..." "Running uwsm stop...")"
        uwsm stop >/dev/null 2>&1 || hyprctl dispatch exit >/dev/null 2>&1 || true
    else
        printf "\r  ${C_GRN}%s${C_RST}                                  \n" "$(_m "Ejecutando hyprctl dispatch exit..." "Running hyprctl dispatch exit...")"
        hyprctl dispatch exit >/dev/null 2>&1 || true
    fi
}

