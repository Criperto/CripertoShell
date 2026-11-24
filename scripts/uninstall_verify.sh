#!/usr/bin/env bash
# CripertoOS module: Desinstalación (--uninstall) y verificación (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

# ── Modo Desinstalación (--uninstall) ─────────────────────────────────────────
_stop_quickshell_processes() {
    if [[ "${SKIP_KILL_QS:-0}" -eq 1 ]]; then
        return 0
    fi
    local cur_user
    cur_user="$(id -un)"
    if command -v pkill >/dev/null 2>&1; then
        pkill -u "$cur_user" -x quickshell 2>/dev/null || true
        pkill -u "$cur_user" -x ".quickshell-wrapped" 2>/dev/null || true
    fi
}

_uninstall_gtk4_live_css() {
    local conf="${PACMAN_CONF:-/etc/pacman.conf}"
    local has_pkg=0 has_repo=0
    if command -v pacman >/dev/null 2>&1 && pacman -Qq gtk4-live-css >/dev/null 2>&1; then
        has_pkg=1
    fi
    if _pacman_conf_has_repo "saneaspect" "$conf"; then
        has_repo=1
    fi
    if [[ "$has_pkg" -eq 0 && "$has_repo" -eq 0 ]]; then
        return 0
    fi

    printf "\n${C_BLU}==> Opcional: Parche GTK4 (gtk4-live-css)${C_RST}\n"
    printf "  • Detectado gtk4-live-css / repositorio [saneaspect] en %s.\n" "$conf"
    printf "  • Si lo desinstalás, se quitará [saneaspect] y se reinstalará el paquete oficial 'gtk4'\n"
    printf "    (no se desinstalará ningún otro paquete del sistema).\n"

    local do_remove=0
    if [[ "$REMOVE_GTK4_LIVE_CSS" -eq 1 ]]; then
        do_remove=1
    elif [[ "${TUI_UNINSTALL_GTK4_DECIDED:-0}" -eq 1 ]]; then
        log_info "Parche gtk4-live-css conservado por elección del usuario"
        return 0
    elif [[ "$AUTO_YES" -eq 1 ]]; then
        log_info "Parche gtk4-live-css conservado en modo -y (pasá --remove-gtk4-live-css para revertirlo a gtk4 oficial)"
        return 0
    elif confirm "¿Quitar el parche gtk4-live-css, remover [saneaspect] y volver al paquete oficial 'gtk4'?" "N"; then
        do_remove=1
    else
        log_info "Parche gtk4-live-css conservado por elección del usuario"
        return 0
    fi

    if [[ "$do_remove" -eq 1 ]]; then
        _remove_pacman_saneaspect_repo "$conf"
        if [[ "$has_pkg" -eq 1 ]] && command -v pacman >/dev/null 2>&1; then
            log_info "Reinstalando 'gtk4' oficial para reemplazar 'gtk4-live-css'..."
            if _sudo pacman -Syu --noconfirm --ask=4 gtk4; then
                log_ok "Paquete 'gtk4' oficial restaurado"
            else
                log_warn "No se pudo reinstalar 'gtk4' automáticamente; podés hacerlo luego con: sudo pacman -S gtk4"
            fi
        fi
    fi
}

_uninstall_restore_gsettings() {
    local gs_file="$1"
    command -v gsettings >/dev/null 2>&1 || return 0
    [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]] || return 0

    if [[ -s "$gs_file" ]]; then
        local line k v
        while IFS= read -r line; do
            [[ -n "$line" && "$line" == *=* ]] || continue
            k="${line%%=*}"
            v="${line#*=}"
            gsettings set org.gnome.desktop.interface "$k" "$v" 2>/dev/null || true
        done < "$gs_file"
        log_ok "Preferencias previas de gsettings restauradas"
        return 0
    fi

    # Fallback sin prev-gsettings.env: resetear solo valores puestos por CripertoOS
    local cur
    cur="$(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null || true)"
    [[ "$cur" == *"CripertoGTK"* || "$cur" == *"CripertoBridge"* ]] && gsettings reset org.gnome.desktop.interface gtk-theme 2>/dev/null || true

    cur="$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null || true)"
    [[ "$cur" == "'WhiteSur-dark'" ]] && gsettings reset org.gnome.desktop.interface icon-theme 2>/dev/null || true

    cur="$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null || true)"
    [[ "$cur" == "'prefer-dark'" ]] && gsettings reset org.gnome.desktop.interface color-scheme 2>/dev/null || true

    cur="$(gsettings get org.gnome.desktop.interface font-name 2>/dev/null || true)"
    [[ "$cur" == "'Google Sans 12'" ]] && gsettings reset org.gnome.desktop.interface font-name 2>/dev/null || true

    cur="$(gsettings get org.gnome.desktop.interface document-font-name 2>/dev/null || true)"
    [[ "$cur" == "'Google Sans 12'" ]] && gsettings reset org.gnome.desktop.interface document-font-name 2>/dev/null || true

    cur="$(gsettings get org.gnome.desktop.interface monospace-font-name 2>/dev/null || true)"
    [[ "$cur" == "'Google Sans Code 12'" ]] && gsettings reset org.gnome.desktop.interface monospace-font-name 2>/dev/null || true
}

_uninstall_user_tree() {
    local target_home="$1"
    local is_primary="${2:-0}"
    local target_uid="${3:-}"
    local target_gid="${4:-}"

    local cfg_dir data_dir cache_dir state_dir
    if [[ "$is_primary" -eq 1 ]]; then
        cfg_dir="$XDG_CONFIG_HOME"
        data_dir="$XDG_DATA_HOME"
        cache_dir="$XDG_CACHE_HOME"
        state_dir="$CRIPERTO_STATE_DIR"
    else
        cfg_dir="$target_home/.config"
        data_dir="$target_home/.local/share"
        cache_dir="$target_home/.cache"
        state_dir="$target_home/.local/state/criperto-os"
    fi

    local baseline_dir="$state_dir/baseline"
    local manifest_file="$state_dir/manifest.tsv"
    local qs_root="$cfg_dir/quickshell"
    local skip_quickshell=0

    # Seguridad dev: si hay .git en ~/.config/quickshell sin manifest.tsv, no borrar sin confirmación extra
    if [[ "$is_primary" -eq 1 && -d "$qs_root/.git" && ! -f "$manifest_file" ]]; then
        if ! confirm "$qs_root contiene un repo .git (posible workspace de desarrollo) y no tiene manifest. ¿Eliminar $qs_root de todas formas?" "N"; then
            log_info "Se conserva $qs_root (.git dev)"
            skip_quickshell=1
        fi
    fi

    # 1) Borrar todos los artefactos/enlaces/temas/rembg creados por CripertoOS ANTES de restaurar backups
    if [[ "$skip_quickshell" -eq 0 ]]; then
        if _sys_exec "$target_home" test -d "$qs_root/.git"; then
            _sys_exec "$target_home" rm -rf "$qs_root"
        else
            _sys_exec "$target_home" rm -rf "$qs_root/CripertoShell"
            _sys_exec "$target_home" rmdir "$qs_root" 2>/dev/null || true
        fi
    fi

    _sys_exec "$target_home" rm -rf \
        "$cfg_dir/hypr" \
        "$cfg_dir/cripertoshell" \
        "$cfg_dir/matugen/postrun/gtk-pywal.sh" \
        "$cfg_dir/matugen/postrun/qt6ct-helium-pywal.sh" \
        "$cfg_dir/wal/postrun/gtk-pywal.sh" \
        "$cfg_dir/qt5ct/qss/criperto-overrides.qss" \
        "$cfg_dir/qt6ct/qss/criperto-overrides.qss" \
        "$cfg_dir/Kvantum/pywal" \
        "$data_dir/themes/CripertoGTK" \
        "$data_dir/themes/CripertoBridge" \
        "$data_dir/quickshell/rembg_venv" \
        "$target_home/.local/bin/qs-helper" \
        "$target_home/.local/bin/qs-reload" \
        "$target_home/.local/bin/qs-slurp" \
        "$cache_dir/rembg_models" \
        "$cache_dir/qs-wallpaper" \
        "$cache_dir/wal" \
        "$cache_dir/paru-aur" \
        "$cache_dir/criperto-repos"
    _sys_exec "$target_home" find "$cache_dir" -maxdepth 1 -name 'rembg*' -exec rm -rf {} + 2>/dev/null || true

    # Limpiar dotfiles de OS/home (luego el paso 2 restaura cualquier preexistente desde baseline/backup)
    if [[ -d "$HOME_SRC/.config" ]]; then
        local item base
        while IFS= read -r -d '' item; do
            base="$(basename "$item")"
            [[ "$base" == "quickshell" || "$base" == "hypr" ]] && continue
            _sys_exec "$target_home" rm -rf "$cfg_dir/$base"
        done < <(find "$HOME_SRC/.config" -mindepth 1 -maxdepth 1 -print0)
    else
        for base in fastfetch kitty ghostty alacritty foot wezterm Kvantum qt5ct qt6ct gtk-3.0 gtk-4.0 matugen wal xdg-desktop-portal xsettingsd mpv fontconfig; do
            _sys_exec "$target_home" rm -rf "$cfg_dir/$base"
        done
    fi
    _sys_exec "$target_home" rm -f "$target_home/.gtkrc-2.0"

    # 2) Restaurar estado previo real
    if [[ -f "$manifest_file" ]]; then
        local kind rel dst src
        while IFS=$'\t' read -r kind rel; do
            [[ -n "$kind" && -n "$rel" ]] || continue
            [[ "$rel" == _raiz/* ]] && continue
            if [[ "$skip_quickshell" -eq 1 && "$rel" == ".config/quickshell" ]]; then
                continue
            fi
            dst="$target_home/$rel"
            if [[ "$is_primary" -eq 1 ]]; then
                case "$rel" in
                    .config/*)       dst="$cfg_dir/${rel#.config/}" ;;
                    .local/share/*)  dst="$data_dir/${rel#.local/share/}" ;;
                esac
            fi
            if [[ "$kind" == "RESTORE" ]]; then
                src="$baseline_dir/$rel"
                if [[ -e "$src" || -L "$src" ]]; then
                    _sys_exec "$target_home" rm -rf "$dst"
                    _sys_exec "$target_home" mkdir -p "$(dirname "$dst")"
                    _sys_exec "$target_home" cp -a --no-preserve=ownership "$src" "$dst"
                    if [[ -n "$target_uid" && -n "$target_gid" && "$EUID" -eq 0 ]]; then
                        chown -R "$target_uid:$target_gid" "$dst"
                    elif [[ -n "$target_uid" && -n "$target_gid" && ! -w "$target_home" ]]; then
                        _sudo chown -R "$target_uid:$target_gid" "$dst"
                    fi
                fi
            elif [[ "$kind" == "ADDED" ]]; then
                _sys_exec "$target_home" rm -rf "$dst"
            fi
        done < "$manifest_file"
        log_ok "Estado previo restaurado desde baseline en $target_home"
    else
        # Compatibilidad fallback con instalaciones previas sin manifest.tsv
        local oldest_bak=""
        oldest_bak="$(find "$target_home" -maxdepth 1 -type d -name '.config-backup-*' 2>/dev/null | sort | head -n1 || true)"
        if [[ -n "$oldest_bak" && -d "$oldest_bak/.config" ]]; then
            local bitem bname
            while IFS= read -r -d '' bitem; do
                bname="$(basename "$bitem")"
                _sys_exec "$target_home" rm -rf "$cfg_dir/$bname"
                _sys_exec "$target_home" cp -a --no-preserve=ownership "$bitem" "$cfg_dir/$bname"
            done < <(find "$oldest_bak/.config" -mindepth 1 -maxdepth 1 -print0)
            log_ok "Restaurado respaldo previo desde $oldest_bak"
        fi
        if [[ "$skip_quickshell" -eq 0 ]]; then
            local qs_bak
            qs_bak="$(find "$cfg_dir" -maxdepth 1 -name 'quickshell.bak.*' 2>/dev/null | sort | head -n1 || true)"
            if [[ -n "$qs_bak" ]]; then
                _sys_exec "$target_home" rm -rf "$qs_root"
                _sys_exec "$target_home" mv "$qs_bak" "$qs_root"
                log_ok "Restaurado $qs_bak -> $qs_root"
            fi
        fi
        local hypr_bak
        hypr_bak="$(find "$cfg_dir" -maxdepth 1 -name 'hypr.bak.*' 2>/dev/null | sort | head -n1 || true)"
        if [[ -n "$hypr_bak" ]]; then
            _sys_exec "$target_home" rm -rf "$cfg_dir/hypr"
            _sys_exec "$target_home" mv "$hypr_bak" "$cfg_dir/hypr"
            log_ok "Restaurado $hypr_bak -> $cfg_dir/hypr"
        fi
    fi

    if [[ "$is_primary" -eq 1 ]]; then
        _uninstall_restore_gsettings "$state_dir/prev-gsettings.env"
    fi

    # Limpiar carpetas contenedoras si quedaron vacías
    _sys_exec "$target_home" rmdir "$data_dir/quickshell" "$data_dir/themes" "$target_home/.local/bin" 2>/dev/null || true
    _sys_exec "$target_home" rm -rf "$state_dir"
    _sys_exec "$target_home" rmdir "$target_home/.local/state" 2>/dev/null || true
}

_uninstall_skel() {
    [[ -d "$SKEL_DIR" ]] || return 0
    local changed=0
    for d in CripertoShell; do
        if _sys_exec "$SKEL_DIR" test -e "$SKEL_DIR/.config/quickshell/$d"; then
            _sys_exec "$SKEL_DIR" rm -rf "$SKEL_DIR/.config/quickshell/$d"
            changed=1
        fi
    done
    _sys_exec "$SKEL_DIR" rmdir "$SKEL_DIR/.config/quickshell" 2>/dev/null || true

    for d in hypr fastfetch kitty Kvantum qt5ct qt6ct gtk-3.0 gtk-4.0 matugen wal xdg-desktop-portal xsettingsd mpv fontconfig; do
        if _sys_exec "$SKEL_DIR" test -e "$SKEL_DIR/.config/$d"; then
            _sys_exec "$SKEL_DIR" rm -rf "$SKEL_DIR/.config/$d"
            changed=1
        fi
    done
    for theme in CripertoGTK CripertoBridge; do
        if _sys_exec "$SKEL_DIR" test -e "$SKEL_DIR/.local/share/themes/$theme"; then
            _sys_exec "$SKEL_DIR" rm -rf "$SKEL_DIR/.local/share/themes/$theme"
            changed=1
        fi
    done
    for cli in qs-helper qs-reload qs-slurp; do
        if _sys_exec "$SKEL_DIR" test -e "$SKEL_DIR/.local/bin/$cli" || _sys_exec "$SKEL_DIR" test -L "$SKEL_DIR/.local/bin/$cli"; then
            _sys_exec "$SKEL_DIR" rm -f "$SKEL_DIR/.local/bin/$cli"
            changed=1
        fi
    done
    if _sys_exec "$SKEL_DIR" test -f "$SKEL_DIR/.gtkrc-2.0" && _sys_exec "$SKEL_DIR" grep -q 'Google Sans' "$SKEL_DIR/.gtkrc-2.0" 2>/dev/null; then
        _sys_exec "$SKEL_DIR" rm -f "$SKEL_DIR/.gtkrc-2.0"
        changed=1
    fi
    _sys_exec "$SKEL_DIR" rmdir "$SKEL_DIR/.local/share/themes" "$SKEL_DIR/.local/share" "$SKEL_DIR/.local/bin" "$SKEL_DIR/.local" "$SKEL_DIR/.config" 2>/dev/null || true
    [[ "$changed" -eq 1 ]] && log_ok "Plantilla CripertoOS removida de $SKEL_DIR"
}

_uninstall_system_layer() {
    local conf="${PACMAN_CONF:-/etc/pacman.conf}"

    # 1) Revertir IgnorePkg = noctalia-qs si nosotros lo añadimos
    if [[ -f "$SYSTEM_CHANGES_FILE" ]] && grep -q '^ADDED_IGNORE_noctalia_qs=1' "$SYSTEM_CHANGES_FILE"; then
        _pacman_conf_remove_ignorepkg "noctalia-qs" "$conf"
    fi

    # 2) Restaurar o remover archivos copiados con --with-raiz
    if [[ -f "$MANIFEST_FILE" ]]; then
        local kind rel orig bak
        while IFS=$'\t' read -r kind rel; do
            [[ "$rel" == _raiz/* ]] || continue
            orig="/${rel#_raiz/}"
            if [[ "$kind" == "RESTORE" ]]; then
                bak="$BASELINE_DIR/$rel"
                if [[ -e "$bak" ]]; then
                    _sudo install -Dm644 "$bak" "$orig"
                    log_ok "Restaurado $orig"
                fi
            elif [[ "$kind" == "ADDED" ]]; then
                _sudo rm -f "$orig"
                log_ok "Removido $orig"
            fi
        done < "$MANIFEST_FILE"
    fi

    # 3) Remover binarios compartidos, wallpaper global, hook de pacman y backends matugen
    local f
    for f in qs-helper qs-reload qs-slurp criperto-user-init; do
        if _sys_exec "$SYS_LOCAL_BIN" test -e "$SYS_LOCAL_BIN/$f" || _sys_exec "$SYS_LOCAL_BIN" test -L "$SYS_LOCAL_BIN/$f"; then
            _sys_exec "$SYS_LOCAL_BIN" rm -f "$SYS_LOCAL_BIN/$f"
            log_ok "Removido $SYS_LOCAL_BIN/$f"
        fi
    done

    if _sys_exec "$SYS_WALL_DIR" test -d "$SYS_WALL_DIR"; then
        _sys_exec "$SYS_WALL_DIR" rm -rf "$SYS_WALL_DIR"
        log_ok "Removido $SYS_WALL_DIR"
    fi

    local pywal_hook="${PYWAL_HOOK_PATH:-/etc/pacman.d/hooks/pywal-matugen.hook}"
    if [[ -f "$pywal_hook" ]]; then
        _sys_exec "$pywal_hook" rm -f "$pywal_hook"
        log_ok "Removido $pywal_hook"
    fi

    local py_backends
    local py_glob_root="${PYWAL_SITE_ROOT:-/usr/lib}"
    for py_backends in "$py_glob_root"/python3.*/site-packages/pywal/backends; do
        [[ -d "$py_backends" ]] || continue
        if [[ -f "$py_backends/matugen.py" || -f "$py_backends/matugenlight.py" ]]; then
            _sys_exec "$py_backends" rm -f "$py_backends/matugen.py" "$py_backends/matugenlight.py" \
                "$py_backends/__pycache__/matugen."*.pyc "$py_backends/__pycache__/matugenlight."*.pyc
            log_ok "Backends matugen removidos de $py_backends"
        fi
    done

    # 4) Limpiar /etc/skel
    _uninstall_skel

    # 5) Ofrecer limpiar también otros usuarios inicializados
    local passwd_file="${PASSWD_FILE:-/etc/passwd}"
    if [[ -r "$passwd_file" ]]; then
        local cur_user
        cur_user="$(id -un)"
        local -a other_entries=()
        local -a other_names=()
        local u_name u_pass u_uid u_gid u_gecos u_home u_shell
        while IFS=: read -r u_name u_pass u_uid u_gid u_gecos u_home u_shell; do
            [[ -z "$u_name" || "$u_name" == "$cur_user" || "$u_name" == "nobody" ]] && continue
            [[ "$u_home" == "$HOME" ]] && continue
            [[ "$u_uid" =~ ^[0-9]+$ ]] || continue
            (( u_uid >= 1000 && u_uid < 65000 )) || continue
            [[ -f "$u_home/.local/state/criperto-os/initialized" || -d "$u_home/.config/quickshell/CripertoShell" ]] || continue
            other_entries+=("$u_name:$u_uid:$u_gid:$u_home")
            other_names+=("$u_name ($u_home)")
        done < "$passwd_file"

        if [[ "${#other_entries[@]}" -gt 0 ]]; then
            printf "  Otros usuarios con CripertoOS detectado: %s\n" "${other_names[*]}"
            if [[ "${TUI_UNINSTALL_OTHER_USERS:-}" == "0" ]]; then
                log_info "Limpieza de otros usuarios omitida por elección del usuario"
            elif [[ "${TUI_UNINSTALL_OTHER_USERS:-}" == "1" ]] || confirm "¿Desinstalar CripertoOS también de estos usuarios?" "Y"; then
                local entry
                for entry in "${other_entries[@]}"; do
                    IFS=: read -r u_name u_uid u_gid u_home <<< "$entry"
                    _uninstall_user_tree "$u_home" 0 "$u_uid" "$u_gid"
                    log_ok "CripertoOS removido de usuario '$u_name'"
                done
            fi
        fi
    fi
}

phase_uninstall() {
    log_step "Desinstalación de CripertoOS (conservando paquetes instalados)"
    printf "  • Restaurará dotfiles y configuraciones previas si existían respaldos.\n"
    printf "  • Eliminará CripertoShell, Hyprland-config, temas, symlinks, caché y rembg.\n"
    printf "  • NO desinstalará paquetes generales (hyprland, quickshell, kitty, etc.).\n"

    if [[ "${TUI_UNINSTALL_CONFIRMED:-0}" -ne 1 ]] && ! confirm "¿Confirmás desinstalar CripertoOS ahora?" "N"; then
        log_info "Desinstalación cancelada."
        return 0
    fi

    _stop_quickshell_processes
    _uninstall_gtk4_live_css
    _uninstall_system_layer
    _uninstall_user_tree "$HOME" 1

    log_ok "Desinstalación completada. Todos tus paquetes se conservaron."
    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
        if [[ "${TUI_ACTIVE:-0}" -eq 0 ]] && confirm "¿Cerrar la sesión actual de Hyprland para volver al gestor de sesión?" "Y"; then
            hyprctl dispatch exit >/dev/null 2>&1 || true
        fi
    fi
}

# ── Verificación ──────────────────────────────────────────────────────────────
phase_verify() {
    log_step "Verificación final"

    if _detect_distro_info; then
        log_ok "Distro basada en Arch (/etc/os-release): $DISTRO_PRETTY (ID=${DISTRO_ID:-?}${DISTRO_ID_LIKE:+, ID_LIKE=$DISTRO_ID_LIKE})"
    else
        log_fail "Distro no basada en Arch (${OS_RELEASE_FILE:-/etc/os-release}): $DISTRO_PRETTY (ID=${DISTRO_ID:-?}${DISTRO_ID_LIKE:+, ID_LIKE=$DISTRO_ID_LIKE}) — se requiere Arch o derivada"
    fi

    if _user_can_sudo; then
        if _detect_sudo_askpass; then
            log_ok "Askpass gráfico disponible (sudo -A): ${SUDO_ASKPASS_LABEL:-$SUDO_ASKPASS}"
        else
            log_info "Sudo en terminal disponible (sin askpass gráfico para sudo -A)"
        fi
    elif command -v pkexec >/dev/null 2>&1; then
        log_warn "Usuario sin acceso sudo directo; se utilizará pkexec (Polkit)"
    else
        log_warn "No se detectó sudo ni pkexec disponible"
    fi

    for cmd in qs hyprctl matugen magick jq; do
        if command -v "$cmd" >/dev/null 2>&1; then
            log_ok "Binario disponible: $cmd"
        else
            log_warn "Binario faltante: $cmd"
        fi
    done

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

