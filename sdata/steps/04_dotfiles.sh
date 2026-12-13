#!/usr/bin/env bash
# CripertoOS step 04 — Dotfiles genéricos y symlinks iniciales (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_BACKUP_BASELINE_DONE=0

_prune_install_backups() {
    local max_keep="${1:-3}"
    local -a baks=()
    while IFS= read -r d; do
        [[ -n "$d" ]] && baks+=("$d")
    done < <(find "$HOME" -maxdepth 1 -type d -name '.config-backup-*' 2>/dev/null | LC_ALL=C sort)
    local total="${#baks[@]}"
    if (( total > max_keep )); then
        local excess=$(( total - max_keep ))
        local i
        for (( i = 0; i < excess; i++ )); do
            rm -rf "${baks[$i]}" 2>/dev/null || true
        done
    fi
}

_create_backup_and_manifest() {
    if [[ "${_BACKUP_BASELINE_DONE:-0}" -eq 1 ]]; then
        return 0
    fi
    if [[ ! -d "$HOME_SRC" ]]; then
        log_fail "$(_m "No se encontró $HOME_SRC" "$HOME_SRC not found")"
        return 1
    fi

    mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$HOME/.local/bin"

    # Registrar estado previo único en baseline/ + manifest.tsv para --uninstall reversible
    _snapshot_path ".config/quickshell" "$XDG_CONFIG_HOME/quickshell"
    _snapshot_path ".config/hypr" "$XDG_CONFIG_HOME/hypr"
    _snapshot_path ".config/cripertoshell" "$XDG_CONFIG_HOME/cripertoshell"
    (
        shopt -s dotglob nullglob
        for item in "$HOME_SRC/.config/"*; do
            local base
            base="$(basename "$item")"
            [[ "$base" == "quickshell" || "$base" == "hypr" ]] && continue
            _snapshot_path ".config/$base" "$XDG_CONFIG_HOME/$base"
        done
        if [[ -d "$HOME_SRC/.local/bin" ]]; then
            for item in "$HOME_SRC/.local/bin/"*; do
                local bname
                bname="$(basename "$item")"
                _snapshot_path ".local/bin/$bname" "$HOME/.local/bin/$bname"
            done
        fi
    )
    _snapshot_path ".gtkrc-2.0" "$HOME/.gtkrc-2.0"
    _snapshot_path ".local/share/themes/CripertoGTK" "$XDG_DATA_HOME/themes/CripertoGTK"
    _snapshot_path ".local/share/themes/CripertoBridge" "$XDG_DATA_HOME/themes/CripertoBridge"
    for cli in qs-helper qs-reload qs-slurp qs-share-picker qs-wlogout qs-custom-launcher qs-lock qs-shortcuts qs-menu qs-files qs-asksudo criperto-update; do
        _snapshot_path ".local/bin/$cli" "$HOME/.local/bin/$cli"
    done

    # Respaldar dotfiles previos antes de que los repos/pasos escriban en ~/.config
    local backup_dir="$HOME/.config-backup-$(date +%Y%m%d_%H%M%S)"
    local backed_up=0
    local rel
    for rel in .config/quickshell .config/hypr .config/uwsm .config/cripertoshell .config/fastfetch .config/kitty .config/Kvantum .config/qt5ct .config/qt6ct .config/gtk-3.0 .config/gtk-4.0 .config/matugen .config/wal; do
        if [[ -e "$HOME/$rel" ]]; then
            if [[ ( "$rel" == ".config/quickshell" || "$rel" == ".config/hypr" ) && -d "$HOME/$rel/.git" ]]; then
                continue
            fi
            if [[ "$backed_up" -eq 0 ]]; then
                mkdir -p "$backup_dir"
                backed_up=1
            fi
            mkdir -p "$(dirname "$backup_dir/$rel")"
            cp -a "$HOME/$rel" "$backup_dir/$rel"
        fi
    done
    if [[ "$backed_up" -eq 1 ]]; then
        _prune_install_backups 3
        log_ok "$(_m "Respaldo preventivo guardado en $backup_dir" "Preventive backup saved to $backup_dir")"
    else
        log_ok "$(_m "Snapshot baseline registrado (sin configuraciones previas que respaldar)" "Baseline snapshot recorded (no prior configs to back up)")"
    fi
    _BACKUP_BASELINE_DONE=1
}

phase_backup() {
    log_step "$(_m "Backup previo y snapshot de estado en $HOME" "Preventive backup & baseline snapshot in $HOME")"
    _create_backup_and_manifest
}

phase_dotfiles() {
    log_step "$(_m "Fase 3: Dotfiles genéricos en $HOME" "Phase 3: Generic dotfiles in $HOME")"
    if [[ ! -d "$HOME_SRC" ]]; then
        log_fail "$(_m "No se encontró $HOME_SRC" "$HOME_SRC not found")"
        return 1
    fi

    mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$HOME/.local/bin"
    _create_backup_and_manifest || return 1

    # Copiar árbol genérico OS/dots -> $HOME (omitir quickshell y hypr porque los gestiona phase_repos)
    (
        shopt -s dotglob nullglob
        for item in "$HOME_SRC/.config/"*; do
            local base
            base="$(basename "$item")"
            [[ "$base" == "quickshell" || "$base" == "hypr" ]] && continue
            cp -a "$item" "$XDG_CONFIG_HOME/"
        done
    )
    if [[ -d "$HOME_SRC/.local/share" ]]; then
        cp -a "$HOME_SRC/.local/share/." "$XDG_DATA_HOME/"
    fi
    if [[ -d "$HOME_SRC/.local/bin" ]]; then
        cp -a "$HOME_SRC/.local/bin/." "$HOME/.local/bin/"
    fi

    # Limpiar legado de instalaciones anteriores: assets symlinks en gtk-3.0, gtk.css de user override en gtk-3.0, assets/assets recursivo en gtk-4.0
    if [[ -d "$XDG_CONFIG_HOME/gtk-3.0/assets" ]]; then
        find "$XDG_CONFIG_HOME/gtk-3.0/assets" -type l -delete 2>/dev/null || true
        rmdir "$XDG_CONFIG_HOME/gtk-3.0/assets" 2>/dev/null || true
    fi
    rm -f "$XDG_CONFIG_HOME/gtk-3.0/gtk.css"
    rm -f "$XDG_CONFIG_HOME/gtk-4.0/assets/assets"

    # Asegurar archivos reales (no symlinks) para matugen/templates
    for f in "$XDG_CONFIG_HOME/matugen/templates/pywal.kvconfig" "$XDG_CONFIG_HOME/matugen/templates/pywal.svg" "$XDG_CONFIG_HOME/matugen/templates/gtk-wal-colors.css"; do
        if [[ -L "$f" ]]; then
            local src_name
            src_name="$(basename "$f")"
            rm -f "$f"
            if [[ -f "$HOME_SRC/.config/matugen/templates/$src_name" ]]; then
                cp -f "$HOME_SRC/.config/matugen/templates/$src_name" "$f"
            fi
        fi
    done

    # Sustitución quirúrgica de placeholder __HOME__ (cero sed global sobre ~/.config)
    for target in \
        "$XDG_CONFIG_HOME/qt5ct/qt5ct.conf" \
        "$XDG_CONFIG_HOME/qt6ct/qt6ct.conf"
    do
        if [[ -f "$target" ]]; then
            sed -i "s|__HOME__|$HOME|g" "$target"
        fi
    done

    # Construir o verificar binario precompilado qs-helper
    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local cargo_target_bin="$XDG_CACHE_HOME/cripertoshell/cargo-target/release/qs-helper"
    if [[ -x "$qs_dir/bin/qs-helper" || -x "$qs_dir/tools/qs-helper/target/release/qs-helper" || -x "$cargo_target_bin" ]]; then
        log_ok "$(_m "Binario precompilado qs-helper disponible" "Prebuilt qs-helper binary available")"
    elif [[ -x "$qs_dir/scripts/setup/build-helper.sh" ]]; then
        if command -v cargo >/dev/null 2>&1; then
            log_info "$(_m "Compilando qs-helper (build-helper.sh)..." "Building qs-helper (build-helper.sh)...")"
            "$qs_dir/scripts/setup/build-helper.sh" >/dev/null || log_warn "$(_m "Falló build-helper.sh" "build-helper.sh failed")"
        else
            log_warn "$(_m "'cargo' no encontrado; omitiendo compilación de qs-helper" "'cargo' not found; skipping qs-helper build")"
        fi
    fi

    # Inicializar idioma de CripertoShell si aún no existe i18n.conf (detecta locale con fallback a inglés)
    local i18n_conf="$XDG_CONFIG_HOME/cripertoshell/i18n.conf"
    if [[ ! -f "$i18n_conf" ]]; then
        mkdir -p "$XDG_CONFIG_HOME/cripertoshell"
        local detected_shell_lang="en"
        if declare -F _resolve_shell_i18n_lang >/dev/null 2>&1; then
            detected_shell_lang="$(_resolve_shell_i18n_lang "$qs_dir")"
        fi
        printf 'language=%s\n' "$detected_shell_lang" > "$i18n_conf"
        log_info "$(_m "Idioma inicial de CripertoShell detectado:" "Detected initial CripertoShell language:") $detected_shell_lang"
    fi

    # Si no existe sidepanel.conf y no se detecta hardware Wi-Fi ni Bluetooth, usar layout alternativo
    # añadiendo fila inferior con Bandeja, No molestar y Modo Juego (en vez de dejar fila Wi-Fi/BT vacía).
    local sidepanel_conf="$XDG_CONFIG_HOME/cripertoshell/sidepanel.conf"
    if [[ ! -f "$sidepanel_conf" ]]; then
        local has_wifi_hw=0 has_bt_hw=0
        if compgen -G "/sys/class/net/*/wireless" >/dev/null 2>&1; then
            has_wifi_hw=1
        elif command -v rfkill >/dev/null 2>&1 && timeout 2 rfkill list wifi </dev/null 2>/dev/null | grep -q .; then
            has_wifi_hw=1
        elif command -v nmcli >/dev/null 2>&1 && timeout 3 nmcli -t -f TYPE dev </dev/null 2>/dev/null | grep -qiE '^wifi$'; then
            has_wifi_hw=1
        fi
        if compgen -G "/sys/class/bluetooth/*" >/dev/null 2>&1; then
            has_bt_hw=1
        elif command -v rfkill >/dev/null 2>&1 && timeout 2 rfkill list bluetooth </dev/null 2>/dev/null | grep -q .; then
            has_bt_hw=1
        elif command -v bluetoothctl >/dev/null 2>&1 && command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet bluetooth.service 2>/dev/null && timeout 2 bluetoothctl --timeout 1 list </dev/null 2>/dev/null | grep -q .; then
            has_bt_hw=1
        fi
        if [[ "$has_wifi_hw" -eq 0 && "$has_bt_hw" -eq 0 ]]; then
            mkdir -p "$XDG_CONFIG_HOME/cripertoshell"
            printf 'quickSettingsRowsJson = [{"type":"tiles","columns":2,"spanScale":12,"items":["nightlight","recording"],"spans":[6,6]},{"type":"tiles","columns":3,"spanScale":12,"items":["tray","dnd","gamemode"],"spans":[4,4,4]},{"type":"volume"}]\n' > "$sidepanel_conf"
            log_info "$(_m "SidePanel configurado para equipo sin Wi-Fi/Bluetooth (+ Bandeja, No molestar, Modo Juego)" "SidePanel configured for no Wi-Fi/Bluetooth (+ System Tray, Do Not Disturb, Game Mode)")"
        fi
    fi

    # Sembrar preset editable localizado de lockscreen si aún no hay presets de usuario
    if [[ -f "$qs_dir/scripts/settings/seed-lockscreen-presets.sh" ]]; then
        chmod +x "$qs_dir/scripts/settings/seed-lockscreen-presets.sh" 2>/dev/null || true
        "$qs_dir/scripts/settings/seed-lockscreen-presets.sh" "$qs_dir" "$XDG_CONFIG_HOME/cripertoshell" >/dev/null 2>&1 || true
    fi

    _fix_symlinks
    _record_dots_hashes
    log_ok "$(_m "Dotfiles genéricos y symlinks dinámicos aplicados" "Generic dotfiles and dynamic symlinks applied")"
}

_dot_classify_tier() {
    local rel="$1"
    case "$rel" in
        .config/uwsm/*|.config/matugen/*|.config/Kvantum/*|.config/qt5ct/qss/*|.config/qt6ct/qss/*|.config/qt5ct/colors/*|.config/qt6ct/colors/*|.config/qt5ct/style-colors.conf|.config/qt6ct/style-colors.conf|.config/xdg-desktop-portal/*|.config/gtk-4.0/windows-assets/*|.config/gtk-3.0/colors.css|.config/gtk-4.0/colors.css|.config/gtk-4.0/gtk.css|.config/gtk-4.0/gtk-dark.css|.config/gtk-4.0/assets/*)
            printf 'infra\n'
            ;;
        .config/kitty/*|.config/ghostty/*|.config/alacritty/*|.config/foot/*|.config/wezterm/*)
            printf 'terminals\n'
            ;;
        .config/gtk-3.0/settings.ini|.config/gtk-4.0/settings.ini|.config/qt5ct/qt5ct.conf|.config/qt6ct/qt6ct.conf|.config/xsettingsd/*|.config/fontconfig/*|.gtkrc-2.0)
            printf 'appearance\n'
            ;;
        .config/fastfetch/*|.config/mpv/*)
            printf 'apps\n'
            ;;
        *)
            printf 'apps\n'
            ;;
    esac
}

_dot_render_upstream_file() {
    local src="$1"
    local dst="$2"
    cp -f "$src" "$dst"
    case "$src" in
        */qt5ct/qt5ct.conf|*/qt6ct/qt6ct.conf|*/wal/backends/pywal-matugen.hook)
            sed -i "s|__HOME__|$HOME|g" "$dst"
            ;;
    esac
}

_dot_resolve_target_path() {
    local rel="$1"
    case "$rel" in
        .config/*)       printf '%s\n' "$XDG_CONFIG_HOME/${rel#.config/}" ;;
        .local/share/*)  printf '%s\n' "$XDG_DATA_HOME/${rel#.local/share/}" ;;
        *)               printf '%s\n' "$HOME/$rel" ;;
    esac
}

_record_dots_hashes() {
    [[ -d "$HOME_SRC" ]] || return 0
    mkdir -p "$CRIPERTO_STATE_DIR"
    local tmp_tsv
    tmp_tsv="$(mktemp)"
    local src rel dst tier sha
    while IFS= read -r -d '' src; do
        rel="${src#"$HOME_SRC/"}"
        case "$rel" in
            .config/quickshell/*|.config/hypr/*|.local/bin/*) continue ;;
        esac
        dst="$(_dot_resolve_target_path "$rel")"
        if [[ -f "$dst" ]]; then
            sha="$(sha256sum "$dst" 2>/dev/null | awk '{print $1}')"
            tier="$(_dot_classify_tier "$rel")"
            printf '%s\t%s\t%s\n' "$rel" "$sha" "$tier" >> "$tmp_tsv"
        fi
    done < <(find "$HOME_SRC" -type f -print0 | LC_ALL=C sort -z)
    mv -f "$tmp_tsv" "$DOTS_HASHES_FILE"
}

