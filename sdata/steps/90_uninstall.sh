#!/usr/bin/env bash
# CripertoOS step 90 — Desinstalación y rollback desde baseline (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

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

    printf "\n${C_BLU}==> %s${C_RST}\n" "$(_m "Opcional: Parche GTK4 (gtk4-live-css)" "Optional: GTK4 patch (gtk4-live-css)")"
    printf "  • %s\n" "$(_m "Detectado gtk4-live-css / repositorio [saneaspect] en $conf." "Detected gtk4-live-css / [saneaspect] repository in $conf.")"
    printf "  • %s\n" "$(_m "Si lo desinstalás, se quitará [saneaspect] y se reinstalará el paquete oficial 'gtk4'" "If removed, [saneaspect] will be removed and official 'gtk4' reinstalled")"
    printf "    (%s).\n" "$(_m "no se desinstalará ningún otro paquete del sistema" "no other system packages will be uninstalled")"

    local do_remove=0
    if [[ "$REMOVE_GTK4_LIVE_CSS" -eq 1 ]]; then
        do_remove=1
    elif [[ "${TUI_UNINSTALL_GTK4_DECIDED:-0}" -eq 1 ]]; then
        log_info "$(_m "Parche gtk4-live-css conservado por elección del usuario" "gtk4-live-css patch kept by user choice")"
        return 0
    elif [[ "$AUTO_YES" -eq 1 ]]; then
        log_info "$(_m "Parche gtk4-live-css conservado en modo -y (pasá --remove-gtk4-live-css para revertirlo a gtk4 oficial)" "gtk4-live-css patch kept in -y mode (pass --remove-gtk4-live-css to revert to official gtk4)")"
        return 0
    elif confirm "$(_m "¿Quitar el parche gtk4-live-css, remover [saneaspect] y volver al paquete oficial 'gtk4'?" "Remove gtk4-live-css patch, remove [saneaspect] and revert to official 'gtk4'?")" "N"; then
        do_remove=1
    else
        log_info "$(_m "Parche gtk4-live-css conservado por elección del usuario" "gtk4-live-css patch kept by user choice")"
        return 0
    fi

    if [[ "$do_remove" -eq 1 ]]; then
        _remove_pacman_saneaspect_repo "$conf"
        if [[ "$has_pkg" -eq 1 ]] && command -v pacman >/dev/null 2>&1; then
            log_info "$(_m "Reinstalando 'gtk4' oficial para reemplazar 'gtk4-live-css'..." "Reinstalling official 'gtk4' to replace 'gtk4-live-css'...")"
            if _sudo pacman -Syu --noconfirm --ask=4 gtk4; then
                log_ok "$(_m "Paquete 'gtk4' oficial restaurado" "Official 'gtk4' package restored")"
            else
                log_warn "$(_m "No se pudo reinstalar 'gtk4' automáticamente; podés hacerlo luego con: sudo pacman -S gtk4" "Could not reinstall 'gtk4' automatically; you can run later: sudo pacman -S gtk4")"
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
        log_ok "$(_m "Preferencias previas de gsettings restauradas" "Previous gsettings preferences restored")"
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
        if ! confirm "$(_m "$qs_root contiene un repo .git (posible workspace de desarrollo) y no tiene manifest. ¿Eliminar $qs_root de todas formas?" "$qs_root contains a .git repo (possible dev workspace) with no manifest. Delete $qs_root anyway?")" "N"; then
            log_info "$(_m "Se conserva $qs_root (.git dev)" "Keeping $qs_root (.git dev)")"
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
        "$target_home/.local/bin/qs-share-picker" \
        "$target_home/.local/bin/qs-wlogout" \
        "$target_home/.local/bin/qs-custom-launcher" \
        "$target_home/.local/bin/qs-lock" \
        "$target_home/.local/bin/qs-shortcuts" \
        "$target_home/.local/bin/qs-menu" \
        "$target_home/.local/bin/qs-files" \
        "$target_home/.local/bin/qs-asksudo" \
        "$target_home/.local/bin/criperto-update" \
        "$cache_dir/rembg_models" \
        "$cache_dir/qs-wallpaper" \
        "$cache_dir/wal" \
        "$cache_dir/paru-aur" \
        "$cache_dir/criperto-repos"
    _sys_exec "$target_home" find "$cache_dir" -maxdepth 1 -name 'rembg*' -exec rm -rf {} + 2>/dev/null || true

    # Limpiar dotfiles de OS/dots (luego el paso 2 restaura cualquier preexistente desde baseline/backup)
    if [[ -d "$HOME_SRC/.config" ]]; then
        local item base
        while IFS= read -r -d '' item; do
            base="$(basename "$item")"
            [[ "$base" == "quickshell" || "$base" == "hypr" ]] && continue
            _sys_exec "$target_home" rm -rf "$cfg_dir/$base"
        done < <(find "$HOME_SRC/.config" -mindepth 1 -maxdepth 1 -print0)
    else
        for base in fastfetch kitty ghostty alacritty foot wezterm Kvantum qt5ct qt6ct gtk-3.0 gtk-4.0 matugen wal uwsm xdg-desktop-portal xsettingsd mpv fontconfig; do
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
        log_ok "$(_m "Estado previo restaurado desde baseline en $target_home" "Previous state restored from baseline in $target_home")"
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
            log_ok "$(_m "Restaurado respaldo previo desde $oldest_bak" "Restored previous backup from $oldest_bak")"
        fi
        if [[ "$skip_quickshell" -eq 0 ]]; then
            local qs_bak
            qs_bak="$(find "$cfg_dir" -maxdepth 1 -name 'quickshell.bak.*' 2>/dev/null | sort | head -n1 || true)"
            if [[ -n "$qs_bak" ]]; then
                _sys_exec "$target_home" rm -rf "$qs_root"
                _sys_exec "$target_home" mv "$qs_bak" "$qs_root"
                log_ok "$(_m "Restaurado" "Restored") $qs_bak -> $qs_root"
            fi
        fi
        local hypr_bak
        hypr_bak="$(find "$cfg_dir" -maxdepth 1 -name 'hypr.bak.*' 2>/dev/null | sort | head -n1 || true)"
        if [[ -n "$hypr_bak" ]]; then
            _sys_exec "$target_home" rm -rf "$cfg_dir/hypr"
            _sys_exec "$target_home" mv "$hypr_bak" "$cfg_dir/hypr"
            log_ok "$(_m "Restaurado" "Restored") $hypr_bak -> $cfg_dir/hypr"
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

    for d in hypr uwsm fastfetch kitty Kvantum qt5ct qt6ct gtk-3.0 gtk-4.0 matugen wal xdg-desktop-portal xsettingsd mpv fontconfig; do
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
    for cli in qs-helper qs-reload qs-slurp qs-share-picker qs-wlogout qs-custom-launcher qs-lock qs-shortcuts qs-menu qs-files qs-asksudo criperto-update; do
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
    [[ "$changed" -eq 1 ]] && log_ok "$(_m "Plantilla CripertoOS removida de $SKEL_DIR" "CripertoOS template removed from $SKEL_DIR")"
}

_uninstall_system_layer() {
    local conf="${PACMAN_CONF:-/etc/pacman.conf}"

    # 1) Revertir IgnorePkg = noctalia-qs y repo [criperto] si nosotros los añadimos
    if [[ -f "$SYSTEM_CHANGES_FILE" ]] && grep -q '^ADDED_IGNORE_noctalia_qs=1' "$SYSTEM_CHANGES_FILE"; then
        _pacman_conf_remove_ignorepkg "noctalia-qs" "$conf"
    fi
    if [[ -f "$SYSTEM_CHANGES_FILE" ]] && grep -q '^ADDED_CRIPERTO_REPO=1' "$SYSTEM_CHANGES_FILE"; then
        _remove_pacman_criperto_repo "$conf"
    fi
    if pacman -Qq quickshell-deps >/dev/null 2>&1; then
        if _sudo pacman -R --noconfirm quickshell-deps >/dev/null 2>&1; then
            log_ok "$(_m "Meta-paquete quickshell-deps removido (tus paquetes instalados se conservaron)" "quickshell-deps meta-package removed (your installed packages were preserved)")"
        fi
    fi

    # 2) Restaurar archivos de sistema heredados si existieran en manifest.tsv
    if [[ -f "$MANIFEST_FILE" ]]; then
        local kind rel orig bak
        while IFS=$'\t' read -r kind rel; do
            [[ "$rel" == _raiz/* ]] || continue
            orig="/${rel#_raiz/}"
            if [[ "$kind" == "RESTORE" ]]; then
                bak="$BASELINE_DIR/$rel"
                if [[ -e "$bak" ]]; then
                    _sudo install -Dm644 "$bak" "$orig"
                    log_ok "$(_m "Restaurado" "Restored") $orig"
                fi
            elif [[ "$kind" == "ADDED" ]]; then
                _sudo rm -f "$orig"
                log_ok "$(_m "Removido" "Removed") $orig"
            fi
        done < "$MANIFEST_FILE"
    fi

    # 3) Remover binarios compartidos, wallpaper global, hook de pacman y backends matugen
    local f
    for f in qs-helper qs-reload qs-slurp qs-share-picker qs-wlogout qs-custom-launcher qs-lock qs-shortcuts qs-menu qs-files qs-asksudo criperto-update criperto-user-init; do
        if _sys_exec "$SYS_LOCAL_BIN" test -e "$SYS_LOCAL_BIN/$f" || _sys_exec "$SYS_LOCAL_BIN" test -L "$SYS_LOCAL_BIN/$f"; then
            _sys_exec "$SYS_LOCAL_BIN" rm -f "$SYS_LOCAL_BIN/$f"
            log_ok "$(_m "Removido" "Removed") $SYS_LOCAL_BIN/$f"
        fi
    done

    if _sys_exec "$SYS_WALL_DIR" test -d "$SYS_WALL_DIR"; then
        _sys_exec "$SYS_WALL_DIR" rm -rf "$SYS_WALL_DIR"
        log_ok "$(_m "Removido" "Removed") $SYS_WALL_DIR"
    fi

    local pywal_hook="${PYWAL_HOOK_PATH:-/etc/pacman.d/hooks/pywal-matugen.hook}"
    if [[ -f "$pywal_hook" ]]; then
        _sys_exec "$pywal_hook" rm -f "$pywal_hook"
        log_ok "$(_m "Removido" "Removed") $pywal_hook"
    fi

    local py_backends
    local py_glob_root="${PYWAL_SITE_ROOT:-/usr/lib}"
    for py_backends in "$py_glob_root"/python3.*/site-packages/pywal/backends; do
        [[ -d "$py_backends" ]] || continue
        if [[ -f "$py_backends/matugen.py" || -f "$py_backends/matugenlight.py" ]]; then
            _sys_exec "$py_backends" rm -f "$py_backends/matugen.py" "$py_backends/matugenlight.py" \
                "$py_backends/__pycache__/matugen."*.pyc "$py_backends/__pycache__/matugenlight."*.pyc
            log_ok "$(_m "Backends matugen removidos de $py_backends" "Matugen backends removed from $py_backends")"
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
            printf "  %s %s\n" "$(_m "Otros usuarios con CripertoOS detectado:" "Other users with CripertoOS detected:")" "${other_names[*]}"
            if [[ "${TUI_UNINSTALL_OTHER_USERS:-}" == "0" ]]; then
                log_info "$(_m "Limpieza de otros usuarios omitida por elección del usuario" "Cleanup of other users skipped by user choice")"
            elif [[ "${TUI_UNINSTALL_OTHER_USERS:-}" == "1" ]] || confirm "$(_m "¿Desinstalar CripertoOS también de estos usuarios?" "Uninstall CripertoOS from these users too?")" "Y"; then
                local entry
                for entry in "${other_entries[@]}"; do
                    IFS=: read -r u_name u_uid u_gid u_home <<< "$entry"
                    _uninstall_user_tree "$u_home" 0 "$u_uid" "$u_gid"
                    log_ok "$(_m "CripertoOS removido de usuario '$u_name'" "CripertoOS removed from user '$u_name'")"
                done
            fi
        fi
    fi
}

phase_uninstall() {
    log_step "$(_m "Desinstalación de CripertoOS (conservando paquetes instalados)" "Uninstalling CripertoOS (preserving installed packages)")"
    printf "  • %s\n" "$(_m "Restaurará dotfiles y configuraciones previas si existían respaldos." "Will restore previous dotfiles and configs if backups exist.")"
    printf "  • %s\n" "$(_m "Eliminará CripertoShell, Hyprland-config, temas, symlinks, caché y rembg." "Will remove CripertoShell, Hyprland-config, themes, symlinks, cache and rembg.")"
    printf "  • %s\n" "$(_m "NO desinstalará paquetes generales (hyprland, quickshell, kitty, etc.)." "Will NOT uninstall general packages (hyprland, quickshell, kitty, etc.).")"

    if [[ "${TUI_UNINSTALL_CONFIRMED:-0}" -ne 1 ]] && ! confirm "$(_m "¿Confirmás desinstalar CripertoOS ahora?" "Confirm uninstalling CripertoOS now?")" "N"; then
        log_info "$(_m "Desinstalación cancelada." "Uninstall cancelled.")"
        return 0
    fi

    _stop_quickshell_processes
    _uninstall_gtk4_live_css
    _uninstall_system_layer
    _uninstall_user_tree "$HOME" 1

    log_ok "$(_m "Desinstalación completada. Todos tus paquetes se conservaron." "Uninstall completed. All your packages were preserved.")"
    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
        if [[ "${TUI_ACTIVE:-0}" -eq 0 ]] && confirm "$(_m "¿Cerrar la sesión actual de Hyprland para volver al gestor de sesión?" "Log out of active Hyprland session now?")" "Y"; then
            hyprctl dispatch exit >/dev/null 2>&1 || true
        fi
    fi
}
