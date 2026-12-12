#!/usr/bin/env bash
# CripertoOS step 06 — Temas CripertoGTK/Bridge, permisos y gsettings (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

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

    # Fuente por defecto en GTK 2 (.gtkrc-2.0) y gsettings
    local gtk2="$HOME/.gtkrc-2.0"
    if [[ -f "$gtk2" ]] && grep -q '^gtk-font-name' "$gtk2"; then
        sed -i 's|^gtk-font-name=.*|gtk-font-name="Google Sans 12"|' "$gtk2"
    else
        printf 'gtk-font-name="Google Sans 12"\n' >> "$gtk2"
    fi

    # Aplicar gsettings si hay sesión D-Bus activa
    if command -v gsettings >/dev/null 2>&1 && [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
        _snapshot_preinstall_gsettings
        gsettings set org.gnome.desktop.interface gtk-theme "CripertoGTK" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface icon-theme "WhiteSur-dark" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface cursor-theme "Adwaita" 2>/dev/null || true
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

