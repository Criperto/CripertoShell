#!/usr/bin/env bash
# CripertoOS step 08 — Capa compartida, criperto-user-init, /etc/skel y usuarios (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_mark_user_initialized() {
    local target_home="$1"
    local u_uid="${2:-}"
    local u_gid="${3:-}"
    local state_dir="$target_home/.local/state/criperto-os"
    local marker="$state_dir/initialized"
    local stamp
    stamp="$(date -Iseconds 2>/dev/null || date)"

    if [[ -n "$u_uid" && -n "$u_gid" && "$EUID" -eq 0 ]]; then
        install -d -m 755 -o "$u_uid" -g "$u_gid" "$target_home/.local/state" "$state_dir"
        printf 'initialized_at=%s\n' "$stamp" > "$marker"
        rm -f "$state_dir/installing" 2>/dev/null || true
        chown "$u_uid:$u_gid" "$marker"
        chmod 644 "$marker"
    elif [[ -n "$u_uid" && -n "$u_gid" && ! -w "$target_home" ]]; then
        _sudo bash -s "$target_home/.local/state" "$state_dir" "$marker" "$stamp" "$u_uid" "$u_gid" <<'EOSUDO'
            set -e
            install -d -m 755 -o "$5" -g "$6" "$1" "$2"
            printf 'initialized_at=%s\n' "$4" > "$3"
            rm -f "$2/installing" 2>/dev/null || true
            chown "$5:$6" "$3"
            chmod 644 "$3"
EOSUDO
    else
        mkdir -p "$state_dir"
        printf 'initialized_at=%s\n' "$stamp" > "$marker"
        rm -f "$state_dir/installing" 2>/dev/null || true
    fi
}

_install_criperto_user_init_script() {
    local tmp_script
    tmp_script="$(mktemp)"
    cat > "$tmp_script" <<'EOF'
#!/usr/bin/env bash
# criperto-user-init — Inicialización resiliente por usuario para CripertoOS
set -euo pipefail

FORCE=0
FIRST_BOOT=0
for arg in "$@"; do
    case "$arg" in
        --first-boot) FIRST_BOOT=1 ;;
        --force)      FORCE=1 ;;
    esac
done

SKEL_DIR="${CRIPERTO_SKEL_DIR:-/etc/skel}"
SYS_LOCAL_BIN="${CRIPERTO_SYS_BIN:-/usr/local/bin}"
SYS_WALL_DEFAULT="${CRIPERTO_SYS_WALL:-/usr/share/wallpapers/criperto/default-wallpaper.jpg}"

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

STATE_DIR="$XDG_STATE_HOME/criperto-os"
MARKER="$STATE_DIR/initialized"

_needs_home_placeholder_fix() {
    local f
    for f in \
        "$XDG_CONFIG_HOME/qt5ct/qt5ct.conf" \
        "$XDG_CONFIG_HOME/qt6ct/qt6ct.conf" \
        "$XDG_CONFIG_HOME/wal/backends/pywal-matugen.hook"
    do
        if [[ -f "$f" ]] && grep -q '__HOME__' "$f" 2>/dev/null; then
            return 0
        fi
    done
    return 1
}

_is_already_initialized() {
    [[ -f "$XDG_CONFIG_HOME/quickshell/CripertoShell/shell.qml" ]] || return 1
    [[ -f "$XDG_CONFIG_HOME/hypr/hyprland.lua" || -f "$XDG_CONFIG_HOME/hypr/hyprland.conf" ]] || return 1
    [[ -s "$XDG_CACHE_HOME/wal/colors.json" ]] || return 1
    [[ -d "$XDG_DATA_HOME/themes/CripertoGTK" ]] || return 1
    ! _needs_home_placeholder_fix
}

_write_marker() {
    mkdir -p "$STATE_DIR"
    printf 'initialized_at=%s\n' "$(date -Iseconds 2>/dev/null || date)" > "$MARKER"
}

if [[ "$FORCE" -ne 1 ]]; then
    if [[ -f "$MARKER" ]]; then
        exit 0
    fi
    if _is_already_initialized; then
        _write_marker
        exit 0
    fi
fi

mkdir -p \
    "$XDG_CONFIG_HOME/Kvantum/pywal" \
    "$XDG_CONFIG_HOME/qt5ct/qss" \
    "$XDG_CONFIG_HOME/qt6ct/qss" \
    "$XDG_DATA_HOME/themes" \
    "$XDG_CACHE_HOME/qs-wallpaper/thumbs" \
    "$XDG_CACHE_HOME/wal" \
    "$HOME/.local/bin" \
    "$STATE_DIR"

_copy_missing_tree() {
    local src="$1"
    local dst="$2"
    [[ -e "$src" ]] || return 0
    mkdir -p "$(dirname "$dst")"
    if [[ -d "$src" ]]; then
        mkdir -p "$dst"
        if cp --help 2>/dev/null | grep -q -- '--update'; then
            cp -a --no-preserve=ownership --update=none "$src/." "$dst/" 2>/dev/null || cp -an --no-preserve=ownership "$src/." "$dst/" 2>/dev/null || true
        else
            cp -an --no-preserve=ownership "$src/." "$dst/" 2>/dev/null || true
        fi
    elif [[ ! -e "$dst" ]]; then
        cp -a --no-preserve=ownership "$src" "$dst" 2>/dev/null || true
    fi
}

if [[ -d "$SKEL_DIR" ]]; then
    if [[ ! -f "$XDG_CONFIG_HOME/quickshell/CripertoShell/shell.qml" && -d "$SKEL_DIR/.config/quickshell/CripertoShell" ]]; then
        _copy_missing_tree "$SKEL_DIR/.config/quickshell/CripertoShell" "$XDG_CONFIG_HOME/quickshell/CripertoShell"
    fi
    if [[ ! -f "$XDG_CONFIG_HOME/hypr/hyprland.lua" && ! -f "$XDG_CONFIG_HOME/hypr/hyprland.conf" && -d "$SKEL_DIR/.config/hypr" ]]; then
        _copy_missing_tree "$SKEL_DIR/.config/hypr" "$XDG_CONFIG_HOME/hypr"
    fi
    if [[ ! -f "$XDG_CONFIG_HOME/hypr/hyprsunset.conf" && -f "$XDG_CONFIG_HOME/hypr/defaults/hyprsunset.conf" ]]; then
        cp -a --no-preserve=ownership "$XDG_CONFIG_HOME/hypr/defaults/hyprsunset.conf" "$XDG_CONFIG_HOME/hypr/hyprsunset.conf" 2>/dev/null || true
    fi
    for rel in fastfetch kitty ghostty alacritty foot wezterm matugen mpv fontconfig uwsm xdg-desktop-portal xsettingsd Kvantum qt5ct qt6ct gtk-3.0 gtk-4.0 wal; do
        _copy_missing_tree "$SKEL_DIR/.config/$rel" "$XDG_CONFIG_HOME/$rel"
    done
    for theme in CripertoGTK CripertoBridge; do
        if [[ ! -d "$XDG_DATA_HOME/themes/$theme" && -d "$SKEL_DIR/.local/share/themes/$theme" ]]; then
            _copy_missing_tree "$SKEL_DIR/.local/share/themes/$theme" "$XDG_DATA_HOME/themes/$theme"
        fi
    done
    _copy_missing_tree "$SKEL_DIR/.local/bin" "$HOME/.local/bin"
    [[ ! -e "$HOME/.gtkrc-2.0" && -e "$SKEL_DIR/.gtkrc-2.0" ]] && cp -a --no-preserve=ownership "$SKEL_DIR/.gtkrc-2.0" "$HOME/.gtkrc-2.0"
fi

# Resolver placeholders __HOME__ si quedaron de /etc/skel
_esc_home="${HOME//\\/\\\\}"
_esc_home="${_esc_home//&/\\&}"
_esc_home="${_esc_home//|/\\|}"
for cfg in \
    "$XDG_CONFIG_HOME/qt5ct/qt5ct.conf" \
    "$XDG_CONFIG_HOME/qt6ct/qt6ct.conf" \
    "$XDG_CONFIG_HOME/wal/backends/pywal-matugen.hook"
do
    if [[ -f "$cfg" ]] && grep -q '__HOME__' "$cfg" 2>/dev/null; then
        sed -i "s|__HOME__|${_esc_home}|g" "$cfg"
    fi
done

qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"

# Asegurar temas locales modificables por gtk-pywal.sh
for theme in CripertoGTK CripertoBridge; do
    if [[ ! -d "$XDG_DATA_HOME/themes/$theme" && -d "$qs_dir/scripts/theme/gtk/$theme" ]]; then
        cp -a "$qs_dir/scripts/theme/gtk/$theme" "$XDG_DATA_HOME/themes/$theme"
    fi
done

# Asegurar binarios y symlinks internos
if [[ -x "$SYS_LOCAL_BIN/qs-helper" ]]; then
    mkdir -p "$qs_dir/bin"
    [[ -x "$qs_dir/bin/qs-helper" ]] || ln -sfn "$SYS_LOCAL_BIN/qs-helper" "$qs_dir/bin/qs-helper"
    [[ -x "$HOME/.local/bin/qs-helper" ]] || ln -sfn "$SYS_LOCAL_BIN/qs-helper" "$HOME/.local/bin/qs-helper"
fi
for sys_cli in "$SYS_LOCAL_BIN"/qs-*; do
    [[ -f "$sys_cli" && -x "$sys_cli" ]] || continue
    cli="$(basename "$sys_cli")"
    [[ "$cli" == "qs-helper" ]] && continue
    if [[ ! -x "$HOME/.local/bin/$cli" ]]; then
        ln -sfn "$sys_cli" "$HOME/.local/bin/$cli"
    fi
done

if [[ -x "$qs_dir/scripts/settings/seed-lockscreen-presets.sh" ]]; then
    if [[ -z "$(ls -A "$XDG_CONFIG_HOME/cripertoshell/presets/lockscreens" 2>/dev/null || true)" ]]; then
        "$qs_dir/scripts/settings/seed-lockscreen-presets.sh" "$qs_dir" "$XDG_CONFIG_HOME/cripertoshell" >/dev/null 2>&1 || true
    fi
fi

_rel_link() {
    local target="$1"
    local link_path="$2"
    local link_dir rel_target
    link_dir="$(dirname "$link_path")"
    mkdir -p "$link_dir"
    rel_target="$(realpath -m --relative-to="$link_dir" "$target")"
    rm -rf "$link_path"
    ln -sfn "$rel_target" "$link_path"
}

[[ -e "$XDG_CONFIG_HOME/Kvantum/pywal/pywal.kvconfig" ]] || _rel_link "$XDG_CACHE_HOME/wal/pywal.kvconfig" "$XDG_CONFIG_HOME/Kvantum/pywal/pywal.kvconfig"
[[ -e "$XDG_CONFIG_HOME/Kvantum/pywal/pywal.svg" ]]      || _rel_link "$XDG_CACHE_HOME/wal/pywal.svg"      "$XDG_CONFIG_HOME/Kvantum/pywal/pywal.svg"
if [[ -f "$qs_dir/scripts/theme/gtk/gtk-pywal.sh" && ! -e "$XDG_CONFIG_HOME/matugen/postrun/gtk-pywal.sh" ]]; then
    _rel_link "$qs_dir/scripts/theme/gtk/gtk-pywal.sh" "$XDG_CONFIG_HOME/matugen/postrun/gtk-pywal.sh"
fi
if [[ -f "$qs_dir/scripts/theme/qt/qt6ct-helium-pywal.sh" && ! -e "$XDG_CONFIG_HOME/matugen/postrun/qt6ct-helium-pywal.sh" ]]; then
    _rel_link "$qs_dir/scripts/theme/qt/qt6ct-helium-pywal.sh" "$XDG_CONFIG_HOME/matugen/postrun/qt6ct-helium-pywal.sh"
fi
if [[ -f "$qs_dir/scripts/theme/qt/criperto-overrides.qss" ]]; then
    [[ -e "$XDG_CONFIG_HOME/qt5ct/qss/criperto-overrides.qss" ]] || _rel_link "$qs_dir/scripts/theme/qt/criperto-overrides.qss" "$XDG_CONFIG_HOME/qt5ct/qss/criperto-overrides.qss"
    [[ -e "$XDG_CONFIG_HOME/qt6ct/qss/criperto-overrides.qss" ]] || _rel_link "$qs_dir/scripts/theme/qt/criperto-overrides.qss" "$XDG_CONFIG_HOME/qt6ct/qss/criperto-overrides.qss"
fi

if command -v update-desktop-database >/dev/null 2>&1 && [[ -d "$XDG_DATA_HOME/applications" ]]; then
    update-desktop-database "$XDG_DATA_HOME/applications" >/dev/null 2>&1 || true
fi

# Asegurar explorador de archivos válido para inode/directory (evita caer en kitty-open / autorun)
_init_fm_desk=""
for _fm_c in org.gnome.Nautilus.desktop org.kde.dolphin.desktop thunar.desktop nemo.desktop pcmanfm.desktop pcmanfm-qt.desktop; do
    if [[ -f "$XDG_DATA_HOME/applications/$_fm_c" || -f "/usr/local/share/applications/$_fm_c" || -f "/usr/share/applications/$_fm_c" ]]; then
        _init_fm_desk="$_fm_c"
        break
    fi
done
if [[ -n "$_init_fm_desk" ]]; then
    _mime_f="$XDG_CONFIG_HOME/mimeapps.list"
    _cur_fm=""
    if [[ -f "$_mime_f" ]]; then
        _cur_fm="$(awk '
            /^[[:space:]]*\[Default Applications\][[:space:]]*$/ { in_def = 1; next }
            /^[[:space:]]*\[/ { in_def = 0; next }
            in_def && /^[[:space:]]*inode\/directory[[:space:]]*=/ {
                sub(/^[^=]*=/, ""); gsub(/^[[:space:]]+|[[:space:]]+$|;.*$/, ""); print; exit
            }
        ' "$_mime_f" 2>/dev/null || true)"
    fi
    _need_fm=0
    case "$_cur_fm" in
        ""|kitty-open.desktop|nautilus-autorun-software.desktop|org.gnome.baobab.desktop) _need_fm=1 ;;
        *) [[ -f "$XDG_DATA_HOME/applications/$_cur_fm" || -f "/usr/local/share/applications/$_cur_fm" || -f "/usr/share/applications/$_cur_fm" ]] || _need_fm=1 ;;
    esac
    if [[ "$_need_fm" -eq 1 ]]; then
        command -v xdg-mime >/dev/null 2>&1 && xdg-mime default "$_init_fm_desk" inode/directory >/dev/null 2>&1 || true
        command -v gio >/dev/null 2>&1 && gio mime inode/directory "$_init_fm_desk" >/dev/null 2>&1 || true
        mkdir -p "$(dirname "$_mime_f")"
        [[ -f "$_mime_f" ]] || : > "$_mime_f"
        _tmp_mf="$(mktemp)"
        awk -v desk="$_init_fm_desk" '
            /^[[:space:]]*\[Default Applications\][[:space:]]*$/ { in_def = 1; saw_def = 1; print; next }
            /^[[:space:]]*\[/ { if (in_def && !done) { print "inode/directory=" desk; done = 1 } in_def = 0; print; next }
            in_def && /^[[:space:]]*inode\/directory[[:space:]]*=/ { if (!done) { print "inode/directory=" desk; done = 1 } next }
            { print }
            END { if (!saw_def) print "[Default Applications]"; if (!done) print "inode/directory=" desk }
        ' "$_mime_f" > "$_tmp_mf" && mv -f "$_tmp_mf" "$_mime_f"
    fi
fi

# Generar paleta matugen + CSS GTK/Qt inicial si aún no existe
# (Solo usa CRIPERTO_INIT_WP cuando setup.sh migra un usuario existente con DE compatible;
#  usuarios nuevos creados después usan siempre el fallback default-wallpaper.jpg)
default_wp="$qs_dir/assets/default-wallpaper.jpg"
[[ -f "$default_wp" ]] || default_wp="$SYS_WALL_DEFAULT"

init_wp=""
if [[ -s "$XDG_CACHE_HOME/qs-wallpaper/current" ]]; then
    existing_wp="$(head -n1 "$XDG_CACHE_HOME/qs-wallpaper/current" | tr -d '\r')"
    [[ -f "$existing_wp" ]] && init_wp="$existing_wp"
fi
if [[ -z "$init_wp" && -n "${CRIPERTO_INIT_WP:-}" && -f "${CRIPERTO_INIT_WP}" ]]; then
    init_wp="$CRIPERTO_INIT_WP"
fi
[[ -n "$init_wp" ]] || init_wp="$default_wp"

generated_wal=0

if [[ -f "$init_wp" ]]; then
    [[ -s "$XDG_CACHE_HOME/qs-wallpaper/current" ]] || printf '%s\n' "$init_wp" > "$XDG_CACHE_HOME/qs-wallpaper/current"
    [[ -s "$XDG_CACHE_HOME/qs-wallpaper/type" ]]    || printf 'image\n' > "$XDG_CACHE_HOME/qs-wallpaper/type"
    if [[ ! -s "$XDG_CACHE_HOME/wal/colors.json" || ! -s "$XDG_CACHE_HOME/wal/pywal.kvconfig" || ! -s "$XDG_CACHE_HOME/wal/pywal.svg" || ! -s "$XDG_CACHE_HOME/wal/colors-hyprland.conf" ]]; then
        helper_bin="$HOME/.local/bin/qs-helper"
        [[ -x "$helper_bin" ]] || helper_bin="$SYS_LOCAL_BIN/qs-helper"
        [[ -x "$helper_bin" ]] || helper_bin="$(command -v qs-helper 2>/dev/null || echo "")"
        if [[ -n "$helper_bin" && -x "$helper_bin" ]] && command -v matugen >/dev/null 2>&1; then
            if "$helper_bin" theme image "$init_wp" --config "$XDG_CONFIG_HOME/matugen/config.toml" --out-dir "$XDG_CACHE_HOME/wal" >/dev/null 2>&1; then
                generated_wal=1
            fi
        fi
    fi
fi

for post_script in "$XDG_CONFIG_HOME/matugen/postrun/gtk-pywal.sh" "$XDG_CONFIG_HOME/matugen/postrun/qt6ct-helium-pywal.sh"; do
    if [[ -x "$post_script" && -s "$XDG_CACHE_HOME/wal/colors" ]]; then
        "$post_script" >/dev/null 2>&1 || true
    fi
done

local _mu_icon_theme="WhiteSur-dark"
if [[ -f "$XDG_CONFIG_HOME/cripertoshell/icontheme.conf" ]]; then
    local _mu_cfg_icon
    _mu_cfg_icon="$(awk -F'=' '/^[[:space:]]*appTheme[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$XDG_CONFIG_HOME/cripertoshell/icontheme.conf" 2>/dev/null | xargs || true)"
    [[ -n "$_mu_cfg_icon" ]] && _mu_icon_theme="$_mu_cfg_icon"
elif [[ -f "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" ]]; then
    local _mu_ini_icon
    _mu_ini_icon="$(sed -n 's/^[[:space:]]*gtk-icon-theme-name[[:space:]]*=[[:space:]]*//p' "$XDG_CONFIG_HOME/gtk-3.0/settings.ini" 2>/dev/null | head -n1 | tr -d '[:space:]' || true)"
    [[ -n "$_mu_ini_icon" ]] && _mu_icon_theme="$_mu_ini_icon"
fi

if command -v gsettings >/dev/null 2>&1 && [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    gsettings set org.gnome.desktop.interface gtk-theme "CripertoGTK" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface icon-theme "$_mu_icon_theme" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface cursor-theme "Adwaita" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface color-scheme "prefer-dark" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface font-name "Google Sans 12" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface document-font-name "Google Sans 12" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface monospace-font-name "Google Sans Code 12" 2>/dev/null || true
fi

_kv_dir="$XDG_CONFIG_HOME/Kvantum"
_kv_conf="$_kv_dir/kvantum.kvconfig"
if [[ -s "$_kv_dir/pywal/pywal.kvconfig" && -s "$_kv_dir/pywal/pywal.svg" ]] && command -v kvantummanager >/dev/null 2>&1; then
    QT_QPA_PLATFORM=offscreen timeout 3 kvantummanager --set pywal </dev/null >/dev/null 2>&1 || true
else
    mkdir -p "$_kv_dir"
    _kv_tmp="$(mktemp)"
    if [[ -f "$_kv_conf" ]]; then
        awk '
            /^\[/ {
                if (in_gen && !done_th) { print "theme=pywal"; done_th = 1 }
                sec = $0; gsub(/[[:space:]]/, "", sec)
                in_gen = (sec == "[General]")
                if (in_gen) seen_gen = 1
            }
            in_gen && /^[[:space:]]*theme[[:space:]]*=/ {
                print "theme=pywal"; done_th = 1; next
            }
            { print }
            END {
                if (in_gen && !done_th) print "theme=pywal"
                else if (!seen_gen) { print "[General]\ntheme=pywal" }
            }
        ' "$_kv_conf" > "$_kv_tmp" && mv -f "$_kv_tmp" "$_kv_conf" || rm -f "$_kv_tmp"
    else
        printf '[General]\ntheme=pywal\n' > "$_kv_tmp" && mv -f "$_kv_tmp" "$_kv_conf" || rm -f "$_kv_tmp"
    fi
fi

if [[ "$generated_wal" -eq 1 && -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
    hyprctl reload >/dev/null 2>&1 || true
fi

_write_marker
EOF
    _sys_exec "$SYS_LOCAL_BIN" install -Dm755 "$tmp_script" "$SYS_LOCAL_BIN/criperto-user-init"
    rm -f "$tmp_script"
    log_ok "$(_m "Instalado" "Installed") $SYS_LOCAL_BIN/criperto-user-init"
}

_install_system_layer() {
    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local helper_src="$qs_dir/tools/qs-helper/target/release/qs-helper"
    [[ -x "$helper_src" ]] || helper_src="$(realpath -m "$qs_dir/bin/qs-helper" 2>/dev/null || true)"
    [[ -x "$helper_src" ]] || helper_src="$XDG_CACHE_HOME/cripertoshell/cargo-target/release/qs-helper"
    [[ -x "$helper_src" ]] || helper_src="$HOME/.local/bin/qs-helper"

    _sys_exec "$SYS_LOCAL_BIN" install -d -m 755 "$SYS_LOCAL_BIN"
    _sys_exec "$SYS_WALL_DIR"  install -d -m 755 "$SYS_WALL_DIR"

    if [[ -x "$helper_src" ]]; then
        _sys_exec "$SYS_LOCAL_BIN" install -Dm755 "$(realpath -m "$helper_src")" "$SYS_LOCAL_BIN/qs-helper"
        log_ok "$(_m "Instalado" "Installed") $SYS_LOCAL_BIN/qs-helper"
    else
        log_warn "$(_m "No se encontró binario compilado qs-helper para instalar en $SYS_LOCAL_BIN" "Compiled qs-helper binary not found to install in $SYS_LOCAL_BIN")"
    fi

    if [[ -d "$qs_dir/scripts/cli" ]]; then
        local src_cli script_name
        for src_cli in "$qs_dir/scripts/cli/"*; do
            [[ -f "$src_cli" && -x "$src_cli" ]] || continue
            script_name="$(basename "$src_cli")"
            _sys_exec "$SYS_LOCAL_BIN" install -Dm755 "$src_cli" "$SYS_LOCAL_BIN/$script_name"
            log_ok "$(_m "Instalado" "Installed") $SYS_LOCAL_BIN/$script_name"
        done
    fi

    _install_criperto_user_init_script

    local default_wp="$qs_dir/assets/default-wallpaper.jpg"
    [[ -f "$default_wp" ]] || default_wp="$ASSETS_DIR/default-wallpaper.jpg"
    if [[ -f "$default_wp" ]]; then
        _sys_exec "$SYS_WALL_DIR" install -Dm644 "$default_wp" "$SYS_WALL_DIR/default-wallpaper.jpg"
        log_ok "$(_m "Wallpaper global instalado en $SYS_WALL_DIR/default-wallpaper.jpg" "System-wide wallpaper installed at $SYS_WALL_DIR/default-wallpaper.jpg")"
    fi
}

_stage_skel_tree() {
    local stage_dir="$1"
    local qs_src="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local hypr_src="$XDG_CONFIG_HOME/hypr"
    local skel_cfg="$stage_dir/.config"
    local skel_data="$stage_dir/.local/share"
    local skel_bin="$stage_dir/.local/bin"

    mkdir -p "$skel_cfg" "$skel_data/themes" "$skel_bin" \
        "$skel_cfg/Kvantum/pywal" "$skel_cfg/matugen/postrun" "$skel_cfg/qt5ct/qss" "$skel_cfg/qt6ct/qss"

    # 1) Copiar dotfiles genéricos desde OS/dots (manteniendo __HOME__ intacto)
    if [[ -d "$HOME_SRC/.config" ]]; then
        (
            shopt -s dotglob nullglob
            for item in "$HOME_SRC/.config/"*; do
                local base
                base="$(basename "$item")"
                [[ "$base" == "quickshell" || "$base" == "hypr" ]] && continue
                cp -a --no-preserve=ownership "$item" "$skel_cfg/"
            done
        )
    fi
    if [[ -d "$HOME_SRC/.local/share" ]]; then
        cp -a --no-preserve=ownership "$HOME_SRC/.local/share/." "$skel_data/"
    fi
    if [[ -d "$HOME_SRC/.local/bin" ]]; then
        cp -a --no-preserve=ownership "$HOME_SRC/.local/bin/." "$skel_bin/"
    fi

    # Limpieza heredada en skel
    if [[ -d "$skel_cfg/gtk-3.0/assets" ]]; then
        find "$skel_cfg/gtk-3.0/assets" -type l -delete 2>/dev/null || true
        rmdir "$skel_cfg/gtk-3.0/assets" 2>/dev/null || true
    fi
    rm -f "$skel_cfg/gtk-3.0/gtk.css" "$skel_cfg/gtk-4.0/assets/assets"

    # Asegurar archivos reales en matugen/templates dentro del stage
    for f in "$skel_cfg/matugen/templates/pywal.kvconfig" "$skel_cfg/matugen/templates/pywal.svg" "$skel_cfg/matugen/templates/gtk-wal-colors.css"; do
        if [[ -L "$f" ]]; then
            local src_name
            src_name="$(basename "$f")"
            rm -f "$f"
            [[ -f "$HOME_SRC/.config/matugen/templates/$src_name" ]] && cp -f "$HOME_SRC/.config/matugen/templates/$src_name" "$f"
        fi
    done

    # 2) Copiar CripertoShell sin .git ni target de Rust
    if [[ -d "$qs_src" ]]; then
        mkdir -p "$skel_cfg/quickshell/CripertoShell"
        tar -C "$qs_src" \
            --exclude='.git' \
            --exclude='./tools/qs-helper/target' \
            --exclude='./bin/qs-helper' \
            --exclude='__pycache__' \
            --exclude='*.pyc' \
            -cf - . | tar -C "$skel_cfg/quickshell/CripertoShell" --no-same-owner -xf -
        find "$skel_cfg/quickshell/CripertoShell/scripts" -type f \( -name '*.sh' -o -path '*/cli/*' \) -exec chmod +x {} + 2>/dev/null || true
        if [[ -x "$skel_cfg/quickshell/CripertoShell/scripts/settings/seed-lockscreen-presets.sh" ]]; then
            mkdir -p "$skel_cfg/cripertoshell/presets/lockscreens"
            "$skel_cfg/quickshell/CripertoShell/scripts/settings/seed-lockscreen-presets.sh" \
                "$skel_cfg/quickshell/CripertoShell" "$skel_cfg/cripertoshell" >/dev/null 2>&1 || true
        fi
    fi

    # 3) Copiar Hyprland config sin .git ni overrides locales (local/, *.local.lua, user_settings.lua)
    if [[ -d "$hypr_src" ]]; then
        mkdir -p "$skel_cfg/hypr"
        tar -C "$hypr_src" \
            --exclude='.git' \
            --exclude='./local' \
            --exclude='./local/**' \
            --exclude='*.local.lua' \
            --exclude='./hyprsunset.conf' \
            --exclude='./conf/hyprsunset.conf' \
            --exclude='./user_settings.lua' \
            --exclude='./monitors.lua' \
            --exclude='./workspaces.lua' \
            --exclude='./monitors.conf' \
            --exclude='./workspaces.conf' \
            --exclude='*.bak*' \
            --exclude='*.tmp' \
            -cf - . | tar -C "$skel_cfg/hypr" --no-same-owner -xf -
        if [[ -d "$skel_cfg/hypr/scripts" ]]; then
            find "$skel_cfg/hypr/scripts" -maxdepth 3 -type f -name '*.sh' -exec chmod +x {} + 2>/dev/null || true
        fi
    fi

    # 4) Temas CripertoGTK / CripertoBridge por usuario (editable por gtk-pywal.sh)
    local skel_qs="$skel_cfg/quickshell/CripertoShell"
    for theme in CripertoGTK CripertoBridge; do
        if [[ -d "$skel_qs/scripts/theme/gtk/$theme" ]]; then
            rm -rf "$skel_data/themes/$theme"
            cp -a --no-preserve=ownership "$skel_qs/scripts/theme/gtk/$theme" "$skel_data/themes/$theme"
            find "$skel_data/themes/$theme" -name 'assets' -type d -exec sh -c 'rm -f "$1/assets"' _ {} \;
        fi
    done

    # 5) Symlinks portables en skel (relativos internos + apuntando a $SYS_LOCAL_BIN)
    mkdir -p "$skel_qs/bin"
    ln -sfn "$SYS_LOCAL_BIN/qs-helper" "$skel_qs/bin/qs-helper"
    ln -sfn "$SYS_LOCAL_BIN/qs-helper" "$skel_bin/qs-helper"
    if [[ -d "$skel_qs/scripts/cli" ]]; then
        local cli_f cli_name
        for cli_f in "$skel_qs/scripts/cli/"*; do
            [[ -f "$cli_f" && -x "$cli_f" ]] || continue
            cli_name="$(basename "$cli_f")"
            ln -sfn "$SYS_LOCAL_BIN/$cli_name" "$skel_bin/$cli_name"
        done
    fi

    ln -sfn "../../../.cache/wal/pywal.kvconfig" "$skel_cfg/Kvantum/pywal/pywal.kvconfig"
    ln -sfn "../../../.cache/wal/pywal.svg"      "$skel_cfg/Kvantum/pywal/pywal.svg"
    if [[ -f "$skel_qs/scripts/theme/gtk/gtk-pywal.sh" ]]; then
        _link_rel "$skel_qs/scripts/theme/gtk/gtk-pywal.sh" "$skel_cfg/matugen/postrun/gtk-pywal.sh"
    fi
    if [[ -f "$skel_qs/scripts/theme/qt/qt6ct-helium-pywal.sh" ]]; then
        _link_rel "$skel_qs/scripts/theme/qt/qt6ct-helium-pywal.sh" "$skel_cfg/matugen/postrun/qt6ct-helium-pywal.sh"
    fi
    if [[ -f "$skel_qs/scripts/theme/qt/criperto-overrides.qss" ]]; then
        _link_rel "$skel_qs/scripts/theme/qt/criperto-overrides.qss" "$skel_cfg/qt5ct/qss/criperto-overrides.qss"
        _link_rel "$skel_qs/scripts/theme/qt/criperto-overrides.qss" "$skel_cfg/qt6ct/qss/criperto-overrides.qss"
    fi

    printf 'gtk-font-name="Google Sans 12"\n' > "$stage_dir/.gtkrc-2.0"
    _criperto_ensure_file_manager_mime "$skel_cfg/mimeapps.list" 1
    if [[ -f "/usr/share/applications/io.github.criperto.notes.desktop" ]]; then
        _criperto_upsert_mime_defaults "$skel_cfg/mimeapps.list" "io.github.criperto.notes.desktop" \
            text/markdown text/x-markdown text/plain text/x-lua text/x-log text/csv text/tab-separated-values application/x-zerosize
    fi
}

_deploy_criperto_tree_to_target() {
    local stage_dir="$1"
    local dst_root="$2"
    local uid="${3:-}"
    local gid="${4:-}"
    local do_chown=0
    if [[ -n "$uid" && -n "$gid" ]]; then
        if [[ "$EUID" -eq 0 || ! -w "$dst_root" || "${FORCE_CHOWN:-0}" -eq 1 ]]; then
            do_chown=1
        fi
    fi

    _sys_exec "$dst_root" bash -s "$stage_dir" "$dst_root" "$uid" "$gid" "$do_chown" <<'EODEPLOY'
        set -e
        stage_dir="$1"
        dst_root="$2"
        uid="$3"
        gid="$4"
        do_chown="$5"

        mkdir -p \
            "$dst_root/.config/quickshell" \
            "$dst_root/.local/share/themes" \
            "$dst_root/.local/bin"

        deployed_paths=()

        if [[ -d "$stage_dir/.config/quickshell/CripertoShell" ]]; then
            rm -rf "$dst_root/.config/quickshell/CripertoShell"
            cp -a --no-preserve=ownership \
                "$stage_dir/.config/quickshell/CripertoShell" \
                "$dst_root/.config/quickshell/CripertoShell"
            deployed_paths+=("$dst_root/.config/quickshell/CripertoShell")
        fi

        shopt -s dotglob nullglob
        for item in "$stage_dir/.config/"*; do
            [[ -d "$item" ]] || continue
            dir_name="$(basename "$item")"
            [[ "$dir_name" == "quickshell" ]] && continue

            if [[ "$dir_name" == "hypr" && -d "$dst_root/.config/hypr" ]]; then
                hypr_preserve="$(mktemp -d)"
                [[ -d "$dst_root/.config/hypr/local" ]] && cp -a "$dst_root/.config/hypr/local" "$hypr_preserve/local"
                [[ -f "$dst_root/.config/hypr/hyprsunset.conf" ]] && cp -a "$dst_root/.config/hypr/hyprsunset.conf" "$hypr_preserve/hyprsunset.conf"
                rm -rf "$dst_root/.config/hypr"
                cp -a --no-preserve=ownership "$item" "$dst_root/.config/hypr"
                if [[ -d "$hypr_preserve/local" ]]; then
                    rm -rf "$dst_root/.config/hypr/local"
                    cp -a "$hypr_preserve/local" "$dst_root/.config/hypr/local"
                fi
                if [[ -f "$hypr_preserve/hyprsunset.conf" ]]; then
                    cp -a "$hypr_preserve/hyprsunset.conf" "$dst_root/.config/hypr/hyprsunset.conf"
                fi
                rm -rf "$hypr_preserve"
            else
                rm -rf "$dst_root/.config/$dir_name"
                cp -a --no-preserve=ownership "$item" "$dst_root/.config/$dir_name"
            fi
            deployed_paths+=("$dst_root/.config/$dir_name")
        done

        for theme in CripertoGTK CripertoBridge; do
            if [[ -d "$stage_dir/.local/share/themes/$theme" ]]; then
                rm -rf "$dst_root/.local/share/themes/$theme"
                cp -a --no-preserve=ownership \
                    "$stage_dir/.local/share/themes/$theme" \
                    "$dst_root/.local/share/themes/$theme"
                deployed_paths+=("$dst_root/.local/share/themes/$theme")
            fi
        done

        if [[ -d "$stage_dir/.local/bin" ]]; then
            for bf in "$stage_dir/.local/bin/"*; do
                [[ -e "$bf" || -L "$bf" ]] || continue
                bname="$(basename "$bf")"
                cp -a --no-preserve=ownership "$bf" "$dst_root/.local/bin/$bname"
                deployed_paths+=("$dst_root/.local/bin/$bname")
            done
        fi

        if [[ -f "$stage_dir/.gtkrc-2.0" ]]; then
            cp -a --no-preserve=ownership "$stage_dir/.gtkrc-2.0" "$dst_root/.gtkrc-2.0"
            deployed_paths+=("$dst_root/.gtkrc-2.0")
        fi
        if [[ -f "$stage_dir/.config/mimeapps.list" && ! -f "$dst_root/.config/mimeapps.list" ]]; then
            cp -a --no-preserve=ownership "$stage_dir/.config/mimeapps.list" "$dst_root/.config/mimeapps.list"
            deployed_paths+=("$dst_root/.config/mimeapps.list")
        fi

        if [[ "$do_chown" -eq 1 ]]; then
            chown "$uid:$gid" \
                "$dst_root/.config" \
                "$dst_root/.config/quickshell" \
                "$dst_root/.local" \
                "$dst_root/.local/share" \
                "$dst_root/.local/share/themes" \
                "$dst_root/.local/bin" 2>/dev/null || true
            if [[ "${#deployed_paths[@]}" -gt 0 ]]; then
                chown -Rh "$uid:$gid" "${deployed_paths[@]}" 2>/dev/null || true
            fi
        fi
EODEPLOY
}

_install_etc_skel() {
    local stage_dir="$1"
    _sys_exec "$SKEL_DIR" mkdir -p "$SKEL_DIR"
    if [[ "$EUID" -eq 0 ]]; then
        _deploy_criperto_tree_to_target "$stage_dir" "$SKEL_DIR" "0" "0"
    elif [[ -w "$SKEL_DIR" ]]; then
        _deploy_criperto_tree_to_target "$stage_dir" "$SKEL_DIR"
    else
        _deploy_criperto_tree_to_target "$stage_dir" "$SKEL_DIR" "0" "0"
    fi
    log_ok "$(_m "Plantilla /etc/skel actualizada en $SKEL_DIR (para nuevos usuarios)" "/etc/skel template updated at $SKEL_DIR (for new users)")"
}

_deploy_to_existing_users() {
    local stage_dir="$1"
    local passwd_file="${PASSWD_FILE:-/etc/passwd}"
    [[ -r "$passwd_file" ]] || return 0

    local current_user
    current_user="$(id -un)"
    local -a target_entries=()
    local -a target_names=()

    local u_name u_pass u_uid u_gid u_gecos u_home u_shell
    while IFS=: read -r u_name u_pass u_uid u_gid u_gecos u_home u_shell; do
        [[ -z "$u_name" || "$u_name" == "$current_user" || "$u_name" == "nobody" ]] && continue
        [[ "$u_uid" =~ ^[0-9]+$ ]] || continue
        (( u_uid >= 1000 && u_uid < 65000 )) || continue
        case "$u_shell" in
            */nologin|*/false|"") continue ;;
        esac
        [[ -d "$u_home" ]] || continue
        target_entries+=("$u_name:$u_uid:$u_gid:$u_home")
        target_names+=("$u_name ($u_home)")
    done < "$passwd_file"

    if [[ "${#target_entries[@]}" -eq 0 ]]; then
        log_info "$(_m "No se detectaron otros usuarios locales para desplegar" "No other local users detected for deployment")"
        return 0
    fi

    printf "  %s %s\n" "$(_m "Usuarios locales adicionales detectados:" "Additional local users detected:")" "${target_names[*]}"
    if [[ "${TUI_DEPLOY_EXISTING_USERS:-}" == "0" ]]; then
        log_info "$(_m "Despliegue a usuarios existentes omitido por elección" "Deployment to existing users skipped by choice")"
        return 0
    elif [[ "${TUI_DEPLOY_EXISTING_USERS:-}" != "1" ]] && ! confirm "$(_m "¿Desplegar configuración CripertoOS a estos usuarios existentes también?" "Deploy CripertoOS configuration to these existing users as well?")" "Y"; then
        log_info "$(_m "Despliegue a usuarios existentes omitido por elección" "Deployment to existing users skipped by choice")"
        return 0
    fi

    local entry
    for entry in "${target_entries[@]}"; do
        IFS=: read -r u_name u_uid u_gid u_home <<< "$entry"
        _deploy_criperto_tree_to_target "$stage_dir" "$u_home" "$u_uid" "$u_gid"

        local cfg esc_uhome
        esc_uhome="$(_escape_sed_replacement "$u_home")"
        for cfg in \
            "$u_home/.config/qt5ct/qt5ct.conf" \
            "$u_home/.config/qt6ct/qt6ct.conf"
        do
            if _sys_exec "$u_home" test -f "$cfg"; then
                _sys_exec "$u_home" sed -i "s|__HOME__|${esc_uhome}|g" "$cfg"
            fi
        done

        local u_wp=""
        u_wp="$(_detect_de_wallpaper "$u_home" "$u_name" 0 || true)"
        [[ -n "$u_wp" ]] && log_info "$(_m "Wallpaper heredado para '$u_name':" "Inherited wallpaper for '$u_name':") $u_wp"

        if [[ "${SKIP_PRIV_RUNUSER:-0}" -ne 1 ]] && [[ "$EUID" -eq 0 || -n "$PRIV_MODE" ]]; then
            _sys_exec "$u_home" runuser -u "$u_name" -- env \
                HOME="$u_home" \
                XDG_CONFIG_HOME="$u_home/.config" \
                XDG_DATA_HOME="$u_home/.local/share" \
                XDG_CACHE_HOME="$u_home/.cache" \
                XDG_STATE_HOME="$u_home/.local/state" \
                CRIPERTO_SKEL_DIR="$SKEL_DIR" \
                CRIPERTO_SYS_BIN="$SYS_LOCAL_BIN" \
                CRIPERTO_SYS_WALL="$SYS_WALL_DIR/default-wallpaper.jpg" \
                CRIPERTO_INIT_WP="$u_wp" \
                "$SYS_LOCAL_BIN/criperto-user-init" --force >/dev/null 2>&1 || true
        else
            HOME="$u_home" \
            XDG_CONFIG_HOME="$u_home/.config" \
            XDG_DATA_HOME="$u_home/.local/share" \
            XDG_CACHE_HOME="$u_home/.cache" \
            XDG_STATE_HOME="$u_home/.local/state" \
            CRIPERTO_SKEL_DIR="$SKEL_DIR" \
            CRIPERTO_SYS_BIN="$SYS_LOCAL_BIN" \
            CRIPERTO_SYS_WALL="$SYS_WALL_DIR/default-wallpaper.jpg" \
            CRIPERTO_INIT_WP="$u_wp" \
            "$SYS_LOCAL_BIN/criperto-user-init" --force >/dev/null 2>&1 || true
        fi

        _mark_user_initialized "$u_home" "$u_uid" "$u_gid"
        log_ok "$(_m "Usuario '$u_name' preparado ($u_home)" "User '$u_name' prepared ($u_home)")"
    done
}

phase_system_multiuser() {
    _mark_user_initialized "$HOME"

    if [[ "$NO_SYSTEM_WIDE" -eq 1 ]]; then
        log_info "$(_m "Despliegue global /etc/skel y multi-usuario omitido (--no-system-wide)" "System-wide /etc/skel and multi-user deploy skipped (--no-system-wide)")"
        return 0
    fi

    log_step "$(_m "Fase 5.5: Capa compartida ($SYS_LOCAL_BIN), $SKEL_DIR y multi-usuario" "Phase 5.5: Shared layer ($SYS_LOCAL_BIN), $SKEL_DIR & multi-user")"
    _install_system_layer

    local stage_dir
    stage_dir="$(mktemp -d)"
    _stage_skel_tree "$stage_dir"
    _install_etc_skel "$stage_dir"
    _deploy_to_existing_users "$stage_dir"
    rm -rf "$stage_dir"
}
