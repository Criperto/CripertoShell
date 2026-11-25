#!/usr/bin/env bash
# CripertoOS step 07 — Grupos hw, systemd, PipeWire y setup rembg (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_configure_user_audio_services() {
    command -v systemctl >/dev/null 2>&1 || return 0
    if ! systemctl --user show-environment >/dev/null 2>&1; then
        log_info "Bus systemd de usuario no activo; sockets PipeWire se activarán al iniciar sesión"
        return 0
    fi

    local svc
    for svc in pipewire.socket pipewire-pulse.socket wireplumber.service; do
        if ! systemctl --user cat "$svc" >/dev/null 2>&1; then
            continue
        fi
        if systemctl --user is-enabled --quiet "$svc" 2>/dev/null \
            && systemctl --user is-active --quiet "$svc" 2>/dev/null; then
            log_ok "Servicio de usuario activo (autoskip): $svc"
            continue
        fi
        if systemctl --user enable --now "$svc" >/dev/null 2>&1; then
            log_ok "Servicio de usuario habilitado: $svc"
        else
            log_warn "No se pudo habilitar servicio de usuario: $svc"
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
        log_ok "Grupos de hardware ya asignados para '$cur_user' (video, input)"
        return 0
    fi

    local missing_csv
    missing_csv="$(IFS=,; echo "${missing[*]}")"
    if _sudo usermod -aG "$missing_csv" "$cur_user"; then
        log_ok "Usuario '$cur_user' añadido a grupos: $missing_csv (efectivo al reiniciar sesión)"
    else
        log_warn "No se pudo añadir '$cur_user' a grupos $missing_csv"
    fi
}

_configure_systemd_services() {
    if [[ "$SKIP_SERVICES" -eq 1 ]]; then
        log_info "Configuración de servicios systemd omitida (--skip-services)"
        return 0
    fi
    if ! command -v systemctl >/dev/null 2>&1; then
        log_warn "systemctl no disponible; omitiendo configuración de servicios"
        return 0
    fi

    local svc
    for svc in NetworkManager bluetooth power-profiles-daemon; do
        if ! systemctl cat "${svc}.service" >/dev/null 2>&1; then
            log_warn "Servicio no instalado, omitiendo: ${svc}.service"
            continue
        fi

        if systemctl is-enabled --quiet "${svc}.service" 2>/dev/null \
            && systemctl is-active --quiet "${svc}.service" 2>/dev/null; then
            log_ok "Servicio ya habilitado y activo (autoskip): ${svc}.service"
            continue
        fi

        log_info "Habilitando e iniciando servicio systemd: ${svc}.service..."
        local -a ctl_args=(enable)
        [[ -d /run/systemd/system ]] && ctl_args+=(--now)
        if _sudo systemctl "${ctl_args[@]}" "${svc}.service"; then
            log_ok "Servicio habilitado: ${svc}.service"
        else
            log_warn "No se pudo habilitar ${svc}.service"
        fi
    done

    _configure_user_audio_services
}

phase_post() {
    log_step "Fase 5: Post-instalación y servicios del sistema"
    if command -v xdg-user-dirs-update >/dev/null 2>&1; then
        xdg-user-dirs-update || true
        log_ok "xdg-user-dirs-update ejecutado"
    fi
    if command -v fc-cache >/dev/null 2>&1; then
        fc-cache -f >/dev/null 2>&1 || true
        log_ok "Caché de fuentes reconstruido"
    fi

    _ensure_user_hw_groups
    _configure_systemd_services

    _setup_rembg_lockscreen
}

