#!/usr/bin/env bash
# CripertoOS step 07 — Grupos hw, systemd, PipeWire y setup rembg (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_configure_user_audio_services() {
    command -v systemctl >/dev/null 2>&1 || return 0
    if ! systemctl --user show-environment >/dev/null 2>&1; then
        log_info "$(_m "Bus systemd de usuario no activo; sockets PipeWire se activarán al iniciar sesión" "User systemd bus inactive; PipeWire sockets will activate on login")"
        return 0
    fi

    local svc
    for svc in pipewire.socket pipewire-pulse.socket wireplumber.service; do
        if ! systemctl --user cat "$svc" >/dev/null 2>&1; then
            continue
        fi
        if systemctl --user is-enabled --quiet "$svc" 2>/dev/null \
            && systemctl --user is-active --quiet "$svc" 2>/dev/null; then
            log_ok "$(_m "Servicio de usuario activo (autoskip):" "User service active (autoskip):") $svc"
            continue
        fi
        if systemctl --user enable --now "$svc" >/dev/null 2>&1; then
            log_ok "$(_m "Servicio de usuario habilitado:" "User service enabled:") $svc"
        else
            log_warn "$(_m "No se pudo habilitar servicio de usuario:" "Could not enable user service:") $svc"
        fi
    done
}

_ensure_user_hw_groups() {
    local cur_user cur_groups
    cur_user="$(id -un 2>/dev/null || true)"
    [[ -n "$cur_user" ]] || return 0
    cur_groups=" $(id -nG "$cur_user" 2>/dev/null || true) "

    local -a missing=()
    local grp
    for grp in video input; do
        getent group "$grp" >/dev/null 2>&1 || continue
        [[ "$cur_groups" == *" $grp "* ]] && continue
        missing+=("$grp")
    done

    if [[ "${#missing[@]}" -eq 0 ]]; then
        log_ok "$(_m "Grupos de hardware ya asignados para '$cur_user' (video, input)" "Hardware groups already assigned for '$cur_user' (video, input)")"
        return 0
    fi

    local missing_csv
    missing_csv="$(IFS=,; echo "${missing[*]}")"
    if _sudo usermod -aG "$missing_csv" "$cur_user"; then
        log_ok "$(_m "Usuario '$cur_user' añadido a grupos: $missing_csv (efectivo al reiniciar sesión)" "User '$cur_user' added to groups: $missing_csv (effective after re-login)")"
    else
        log_warn "$(_m "No se pudo añadir '$cur_user' a grupos $missing_csv" "Could not add '$cur_user' to groups $missing_csv")"
    fi
}

_configure_systemd_services() {
    if [[ "$SKIP_SERVICES" -eq 1 ]]; then
        log_info "$(_m "Configuración de servicios systemd omitida (--skip-services)" "Systemd service configuration skipped (--skip-services)")"
        return 0
    fi
    if ! command -v systemctl >/dev/null 2>&1; then
        log_warn "$(_m "systemctl no disponible; omitiendo configuración de servicios" "systemctl unavailable; skipping service configuration")"
        return 0
    fi

    local svc
    for svc in NetworkManager bluetooth power-profiles-daemon; do
        if ! systemctl cat "${svc}.service" >/dev/null 2>&1; then
            log_warn "$(_m "Servicio no instalado, omitiendo:" "Service not installed, skipping:") ${svc}.service"
            continue
        fi

        if [[ "$svc" == "NetworkManager" ]]; then
            local net_alt=""
            for net_alt in systemd-networkd iwd dhcpcd; do
                if systemctl is-active --quiet "${net_alt}.service" 2>/dev/null; then
                    log_info "$(_m "Otro gestor de red activo ($net_alt); omitiendo NetworkManager.service" "Another network manager active ($net_alt); skipping NetworkManager.service")"
                    net_alt="FOUND"
                    break
                fi
            done
            [[ "$net_alt" == "FOUND" ]] && continue
        elif [[ "$svc" == "bluetooth" ]]; then
            local has_bt=0
            if compgen -G "/sys/class/bluetooth/*" >/dev/null 2>&1; then
                has_bt=1
            elif command -v rfkill >/dev/null 2>&1 && timeout 2 rfkill list bluetooth </dev/null 2>/dev/null | grep -q .; then
                has_bt=1
            fi
            if [[ "$has_bt" -eq 0 ]]; then
                log_info "$(_m "Sin hardware Bluetooth detectado; omitiendo bluetooth.service" "No Bluetooth hardware detected; skipping bluetooth.service")"
                continue
            fi
        elif [[ "$svc" == "power-profiles-daemon" ]]; then
            local pwr_alt=""
            for pwr_alt in tlp tuned tuned-ppd auto-cpufreq; do
                if systemctl is-active --quiet "${pwr_alt}.service" 2>/dev/null || systemctl is-enabled --quiet "${pwr_alt}.service" 2>/dev/null; then
                    log_info "$(_m "Gestor de energía alternativo activo ($pwr_alt); omitiendo power-profiles-daemon.service" "Alternative power manager active ($pwr_alt); skipping power-profiles-daemon.service")"
                    pwr_alt="FOUND"
                    break
                fi
            done
            [[ "$pwr_alt" == "FOUND" ]] && continue
        fi

        if systemctl is-enabled --quiet "${svc}.service" 2>/dev/null \
            && systemctl is-active --quiet "${svc}.service" 2>/dev/null; then
            log_ok "$(_m "Servicio ya habilitado y activo (autoskip):" "Service already enabled and active (autoskip):") ${svc}.service"
            continue
        fi

        log_info "$(_m "Habilitando e iniciando servicio systemd:" "Enabling and starting systemd service:") ${svc}.service..."
        local -a ctl_args=(enable)
        [[ -d /run/systemd/system ]] && ctl_args+=(--now)
        if _sudo systemctl "${ctl_args[@]}" "${svc}.service"; then
            log_ok "$(_m "Servicio habilitado:" "Service enabled:") ${svc}.service"
        else
            log_warn "$(_m "No se pudo habilitar" "Could not enable") ${svc}.service"
        fi
    done

    _configure_user_audio_services
    if systemctl --user is-active --quiet xdg-desktop-portal-hyprland.service 2>/dev/null; then
        systemctl --user try-restart xdg-desktop-portal-hyprland.service >/dev/null 2>&1 || true
    fi
}

phase_post() {
    log_step "$(_m "Fase 5: Post-instalación y servicios del sistema" "Phase 5: Post-install & system services")"
    if command -v xdg-user-dirs-update >/dev/null 2>&1; then
        xdg-user-dirs-update || true
        log_ok "$(_m "xdg-user-dirs-update ejecutado" "xdg-user-dirs-update completed")"
    fi
    if command -v update-desktop-database >/dev/null 2>&1 && [[ -d "$XDG_DATA_HOME/applications" ]]; then
        update-desktop-database "$XDG_DATA_HOME/applications" >/dev/null 2>&1 || true
    fi
    _criperto_ensure_file_manager_mime "$XDG_CONFIG_HOME/mimeapps.list" 0
    if command -v fc-cache >/dev/null 2>&1; then
        fc-cache -f >/dev/null 2>&1 || true
        log_ok "$(_m "Caché de fuentes reconstruido" "Font cache rebuilt")"
    fi

    _ensure_user_hw_groups
    _configure_systemd_services
}

