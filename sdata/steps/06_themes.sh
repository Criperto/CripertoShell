#!/usr/bin/env bash
# CripertoOS step 06 — Temas CripertoGTK/Bridge, permisos y gsettings (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_install_cursor_theme() {
    local icons_dir="${XDG_DATA_HOME:-$HOME/.local/share}/icons"
    local dst="$icons_dir/WinSur-dark-cursors"
    local cursor_theme="Adwaita"

    if [[ -d "$dst/cursors" ]]; then
        cursor_theme="WinSur-dark-cursors"
    elif [[ -d "$HOME/.icons/WinSur-dark-cursors/cursors" ]]; then
        mkdir -p "$icons_dir"
        cp -a --no-preserve=ownership "$HOME/.icons/WinSur-dark-cursors" "$dst" 2>/dev/null || true
        [[ -d "$dst/cursors" ]] && cursor_theme="WinSur-dark-cursors"
    elif [[ -d "/usr/share/icons/WinSur-dark-cursors/cursors" ]]; then
        cursor_theme="WinSur-dark-cursors"
    elif command -v git >/dev/null 2>&1; then
        local tmp_cur
        tmp_cur="$(mktemp -d)"
        _register_temp_path "$tmp_cur"
        if timeout 20 env GIT_TERMINAL_PROMPT=0 git clone --depth=1 \
            "https://github.com/yeyushengfan258/WinSur-dark-cursors.git" "$tmp_cur/repo" >/dev/null 2>&1; then
            mkdir -p "$icons_dir"
            if [[ -d "$tmp_cur/repo/dist/cursors" ]]; then
                rm -rf "$dst"
                cp -a --no-preserve=ownership "$tmp_cur/repo/dist" "$dst" 2>/dev/null || true
            elif [[ -d "$tmp_cur/repo/cursors" ]]; then
                rm -rf "$dst"
                mkdir -p "$dst"
                tar -C "$tmp_cur/repo" --exclude='.git' -cf - . | tar -C "$dst" --no-same-owner -xf - 2>/dev/null || true
            fi
            [[ -d "$dst/cursors" ]] && cursor_theme="WinSur-dark-cursors"
        fi
        rm -rf "$tmp_cur"
    fi

    if [[ "$cursor_theme" == "WinSur-dark-cursors" ]]; then
        log_ok "$(_m "Tema de cursor instalado/activo:" "Cursor theme installed/active:") WinSur-dark-cursors"
    else
        log_info "$(_m "Usando tema de cursor fallback:" "Using fallback cursor theme:") Adwaita"
    fi
    DETECTED_CURSOR_THEME="$cursor_theme"
}

phase_themes() {
    log_step "$(_m "Fase 4: Instalación de temas CripertoGTK / CripertoBridge y paleta inicial" "Phase 4: Installing CripertoGTK / CripertoBridge themes & initial palette")"
    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local themes_src="$qs_dir/scripts/theme/gtk"
    local themes_dst="$XDG_DATA_HOME/themes"

    mkdir -p "$themes_dst"
    for theme in CripertoGTK CripertoBridge; do
        if [[ -d "$themes_src/$theme" ]]; then
            local dst_theme="$themes_dst/$theme"
            if [[ -L "$dst_theme" ]]; then
                rm -f "$dst_theme" 2>/dev/null || true
            elif [[ -e "$dst_theme" ]]; then
                chmod -R u+rwX "$dst_theme" 2>/dev/null || true
                if ! rm -rf "$dst_theme" 2>/dev/null || [[ -e "$dst_theme" ]]; then
                    local trash="$themes_dst/.${theme}.trash.$$"
                    if mv "$dst_theme" "$trash" 2>/dev/null; then
                        rm -rf "$trash" 2>/dev/null || _sudo rm -rf "$trash" 2>/dev/null || true
                    fi
                fi
            fi
            cp -a --no-preserve=ownership "$themes_src/$theme" "$dst_theme"
            chmod -R u+rwX "$dst_theme" 2>/dev/null || true
            find "$dst_theme" -name 'assets' -type d -exec sh -c 'rm -f "$1/assets"' _ {} \; 2>/dev/null || true
            log_ok "$(_m "Tema copiado como archivos reales:" "Theme copied as real files:") $dst_theme"
        else
            log_warn "$(_m "No se encontró fuente de tema:" "Theme source not found:") $themes_src/$theme"
        fi
    done

    # Permisos de ejecución en scripts de CripertoShell y Hyprland
    for dir in "$qs_dir/scripts" "$XDG_CONFIG_HOME/hypr/scripts"; do
        if [[ -d "$dir" ]]; then
            find "$dir" -type f \( -name '*.sh' -o -path '*/cli/*' \) -exec chmod +x {} +
        fi
    done
    [[ -f "$qs_dir/modules/polkit/asksudo" ]] && chmod +x "$qs_dir/modules/polkit/asksudo" 2>/dev/null || true

    simulate_background_cache

    local cursor_theme="Adwaita"
    DETECTED_CURSOR_THEME="Adwaita"
    _install_cursor_theme
    cursor_theme="${DETECTED_CURSOR_THEME:-Adwaita}"

    # Fuente por defecto en GTK 2 (.gtkrc-2.0) y gsettings
    local gtk2="$HOME/.gtkrc-2.0"
    if [[ -f "$gtk2" ]] && grep -q '^gtk-font-name' "$gtk2"; then
        sed -i 's|^gtk-font-name=.*|gtk-font-name="Google Sans 12"|' "$gtk2"
    else
        printf 'gtk-font-name="Google Sans 12"\n' >> "$gtk2"
    fi

    # Aplicar tema de cursor en GTK3/GTK4/xsettingsd/Hyprland
    if [[ -f "$qs_dir/scripts/settings/apply-cursor-theme.sh" ]]; then
        chmod +x "$qs_dir/scripts/settings/apply-cursor-theme.sh" 2>/dev/null || true
        bash "$qs_dir/scripts/settings/apply-cursor-theme.sh" "$cursor_theme" 24 >/dev/null 2>&1 || true
    else
        local ini
        for ini in "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" "$XDG_CONFIG_HOME/gtk-4.0/settings.ini"; do
            if [[ -f "$ini" ]]; then
                if grep -q '^gtk-cursor-theme-name=' "$ini"; then
                    sed -i "s|^gtk-cursor-theme-name=.*|gtk-cursor-theme-name=$cursor_theme|" "$ini"
                else
                    printf 'gtk-cursor-theme-name=%s\n' "$cursor_theme" >> "$ini"
                fi
            fi
        done
        if [[ -f "$XDG_CONFIG_HOME/xsettingsd/xsettingsd.conf" ]]; then
            sed -i "s|^Gtk/CursorThemeName .*|Gtk/CursorThemeName \"$cursor_theme\"|" "$XDG_CONFIG_HOME/xsettingsd/xsettingsd.conf"
        fi
        if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
            hyprctl setcursor "$cursor_theme" 24 >/dev/null 2>&1 || true
        fi
    fi

    # Aplicar gsettings si hay sesión D-Bus activa (respetando appTheme / settings.ini previos)
    local icon_theme="WhiteSur-dark"
    if [[ -f "$XDG_CONFIG_HOME/cripertoshell/icontheme.conf" ]]; then
        local cfg_icon
        cfg_icon="$(awk -F'=' '/^[[:space:]]*appTheme[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$XDG_CONFIG_HOME/cripertoshell/icontheme.conf" 2>/dev/null | xargs || true)"
        [[ -n "$cfg_icon" ]] && icon_theme="$cfg_icon"
    elif [[ -f "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" ]]; then
        local ini_icon
        ini_icon="$(sed -n 's/^[[:space:]]*gtk-icon-theme-name[[:space:]]*=[[:space:]]*//p' "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" 2>/dev/null | head -n1 | tr -d '[:space:]' || true)"
        [[ -n "$ini_icon" ]] && icon_theme="$ini_icon"
    fi

    if command -v gsettings >/dev/null 2>&1 && [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
        _snapshot_preinstall_gsettings
        gsettings set org.gnome.desktop.interface gtk-theme "CripertoGTK" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface icon-theme "$icon_theme" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface cursor-theme "$cursor_theme" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface color-scheme "prefer-dark" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface font-name "Google Sans 12" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface document-font-name "Google Sans 12" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface monospace-font-name "Google Sans Code 12" 2>/dev/null || true
    fi

    _set_kvantum_theme_safe "pywal"

    if [[ -f "$qs_dir/scripts/setup/post-update.sh" ]]; then
        chmod +x "$qs_dir/scripts/setup/post-update.sh" 2>/dev/null || true
        bash "$qs_dir/scripts/setup/post-update.sh" --skip-helper-build "$qs_dir" "$XDG_CONFIG_HOME/cripertoshell" >/dev/null 2>&1 || true
    fi
}

