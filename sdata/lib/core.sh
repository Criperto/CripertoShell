#!/usr/bin/env bash
# CripertoOS lib/core — Logging, confirmaciones, estado, baseline y symlinks (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

FAIL_COUNT=0
WARN_COUNT=0
declare -a _LOG_WARNS=()
declare -a _LOG_FAILS=()

HYPR_MANAGED_ROOT_FILES=(hyprland.lua xdph.conf LICENSE README.md .gitignore)

_escape_sed_replacement() {
    local s="${1:-}"
    s="${s//\\/\\\\}"
    s="${s//&/\\&}"
    s="${s//|/\\|}"
    printf '%s' "$s"
}

_is_runtime_theme_artifact() {
    local rel="$1"
    case "$rel" in
        .config/gtk-4.0/gtk.css|.config/gtk-4.0/gtk-dark.css|.config/gtk-4.0/colors.css|.config/gtk-4.0/assets/*|.config/gtk-3.0/colors.css|.config/qt5ct/style-colors.conf|.config/qt6ct/style-colors.conf)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

_lua_syntax_check() {
    local f="$1"
    if command -v luac >/dev/null 2>&1; then
        luac -p "$f"
    elif command -v luajit >/dev/null 2>&1; then
        luajit -bl "$f" >/dev/null
    else
        return 0
    fi
}

_reset_log_counters() {
    FAIL_COUNT=0
    WARN_COUNT=0
    _LOG_WARNS=()
    _LOG_FAILS=()
}

C_RST=$'\033[0m'
C_DIM=$'\033[2m'
C_RED=$'\033[1;31m'
C_GRN=$'\033[1;32m'
C_YLW=$'\033[1;33m'
C_BLU=$'\033[1;34m'

log_step() {
    if [[ "${TUI_DECSTBM_ACTIVE:-0}" -eq 1 ]]; then
        TUI_STEP_CURRENT=$((TUI_STEP_CURRENT + 1))
        if [[ "$TUI_STEP_CURRENT" -gt "$TUI_STEP_TOTAL" ]]; then
            TUI_STEP_TOTAL="$TUI_STEP_CURRENT"
        fi
        _tui_render_exec_header "$*"
    fi
    printf "\n${C_BLU}==> %s${C_RST}\n" "$*"
}
log_ok()   { printf "  ${C_GRN}[OK]${C_RST}   %s\n" "$*"; }
log_warn() { printf "  ${C_YLW}[WARN]${C_RST} %s\n" "$*"; WARN_COUNT=$((WARN_COUNT + 1)); _LOG_WARNS+=("$*"); }
log_fail() { printf "  ${C_RED}[FAIL]${C_RST} %s\n" "$*"; FAIL_COUNT=$((FAIL_COUNT + 1)); _LOG_FAILS+=("$*"); }
log_info() { printf "  ${C_DIM}%s${C_RST}\n" "$*"; }

confirm() {
    local prompt="$1"
    local default_ans="${2:-N}"
    if [[ "$AUTO_YES" -eq 1 ]]; then
        return 0
    fi
    local ans
    if [[ "${default_ans^^}" == "Y" ]]; then
        read -r -p "  $prompt [Y/n]: " ans || true
        [[ -z "$ans" || "$ans" =~ ^[yYsS]$ ]]
    else
        read -r -p "  $prompt [y/N]: " ans || true
        [[ "$ans" =~ ^[yYsS]$ ]]
    fi
}
# ── Helpers de symlinks (bash + realpath puro, cero Python) ───────────────────
_link_rel() {
    local target="$1"
    local link_path="$2"
    local link_dir rel_target
    link_dir="$(dirname "$link_path")"
    mkdir -p "$link_dir"
    rel_target="$(realpath -m --relative-to="$link_dir" "$target")"
    rm -rf "$link_path"
    ln -sfn "$rel_target" "$link_path"
}

_fix_symlinks() {
    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local hypr_dir="$XDG_CONFIG_HOME/hypr"
    local local_bin="$HOME/.local/bin"

    mkdir -p "$local_bin" "$XDG_CONFIG_HOME/Kvantum/pywal" "$XDG_CONFIG_HOME/matugen/postrun"

    # 1) Kvantum dinámico → ~/.cache/wal/*
    _link_rel "$XDG_CACHE_HOME/wal/pywal.kvconfig" "$XDG_CONFIG_HOME/Kvantum/pywal/pywal.kvconfig"
    _link_rel "$XDG_CACHE_HOME/wal/pywal.svg"      "$XDG_CONFIG_HOME/Kvantum/pywal/pywal.svg"

    # 2) Postrun GTK, Qt QSS y utilidades CLI si CripertoShell está presente
    if [[ -d "$qs_dir" ]]; then
        if [[ -f "$qs_dir/scripts/theme/gtk/gtk-pywal.sh" ]]; then
            _link_rel "$qs_dir/scripts/theme/gtk/gtk-pywal.sh" "$XDG_CONFIG_HOME/matugen/postrun/gtk-pywal.sh"
        fi
        if [[ -f "$qs_dir/scripts/theme/qt/qt6ct-helium-pywal.sh" ]]; then
            _link_rel "$qs_dir/scripts/theme/qt/qt6ct-helium-pywal.sh" "$XDG_CONFIG_HOME/matugen/postrun/qt6ct-helium-pywal.sh"
        fi
        if [[ -f "$qs_dir/scripts/theme/qt/criperto-overrides.qss" ]]; then
            _link_rel "$qs_dir/scripts/theme/qt/criperto-overrides.qss" "$XDG_CONFIG_HOME/qt5ct/qss/criperto-overrides.qss"
            _link_rel "$qs_dir/scripts/theme/qt/criperto-overrides.qss" "$XDG_CONFIG_HOME/qt6ct/qss/criperto-overrides.qss"
        fi
        if [[ -d "$qs_dir/scripts/cli" ]]; then
            local cli_src
            for cli_src in "$qs_dir/scripts/cli/"*; do
                [[ -f "$cli_src" ]] || continue
                chmod +x "$cli_src" 2>/dev/null || true
                ln -sfn "$cli_src" "$local_bin/$(basename "$cli_src")"
            done
        fi
        local helper_target=""
        if [[ -x "$qs_dir/bin/qs-helper" ]]; then
            helper_target="$(realpath -m "$qs_dir/bin/qs-helper")"
            [[ -x "$helper_target" ]] || helper_target=""
        fi
        if [[ -z "$helper_target" && -x "$qs_dir/tools/qs-helper/target/release/qs-helper" ]]; then
            helper_target="$qs_dir/tools/qs-helper/target/release/qs-helper"
        fi
        if [[ -z "$helper_target" && -x "$XDG_CACHE_HOME/cripertoshell/cargo-target/release/qs-helper" ]]; then
            helper_target="$XDG_CACHE_HOME/cripertoshell/cargo-target/release/qs-helper"
        fi
        if [[ -z "$helper_target" && -x "$SYS_LOCAL_BIN/qs-helper" ]]; then
            helper_target="$SYS_LOCAL_BIN/qs-helper"
        fi
        if [[ -n "$helper_target" ]]; then
            mkdir -p "$qs_dir/bin"
            if [[ ! -x "$qs_dir/bin/qs-helper" ]]; then
                ln -sfn "$helper_target" "$qs_dir/bin/qs-helper"
            fi
            ln -sfn "$helper_target" "$local_bin/qs-helper"
        fi
        if [[ -d "$hypr_dir/scripts" && -f "$qs_dir/scripts/runtime/wallpaper.sh" && ! -e "$hypr_dir/scripts/wallpaper.sh" ]]; then
            _link_rel "$qs_dir/scripts/runtime/wallpaper.sh" "$hypr_dir/scripts/wallpaper.sh"
        fi
    fi

    # 3) Verificar que no queden symlinks rotos en carpetas gestionadas
    local broken
    broken=$(find "$XDG_CONFIG_HOME/Kvantum" "$XDG_CONFIG_HOME/matugen" "$XDG_CONFIG_HOME/gtk-3.0" "$XDG_CONFIG_HOME/gtk-4.0" "$XDG_CONFIG_HOME/qt5ct" "$XDG_CONFIG_HOME/qt6ct" "$local_bin" \
        -maxdepth 3 -xtype l 2>/dev/null || true)
    if [[ -n "$broken" ]]; then
        while IFS= read -r b; do
            [[ -z "$b" ]] && continue
            # pywal.kvconfig / pywal.svg apuntan a ~/.cache/wal que se genera en phase_themes
            if [[ "$b" == *"/Kvantum/pywal/pywal."* ]]; then
                continue
            fi
            log_warn "$(_m "Symlink roto limpiado:" "Cleaned broken symlink:") $b"
            rm -f "$b"
        done <<< "$broken"
    fi
}

_record_system_change() {
    local key="$1"
    local val="${2:-1}"
    mkdir -p "$CRIPERTO_STATE_DIR"
    if [[ -f "$SYSTEM_CHANGES_FILE" ]] && grep -qE "^${key}=" "$SYSTEM_CHANGES_FILE"; then
        return 0
    fi
    printf '%s=%s\n' "$key" "$val" >> "$SYSTEM_CHANGES_FILE"
}

_snapshot_path() {
    local rel="$1"
    local abs_path="${2:-$HOME/$rel}"
    mkdir -p "$CRIPERTO_STATE_DIR" "$BASELINE_DIR"
    touch "$MANIFEST_FILE"

    if awk -F'\t' -v r="$rel" '$2 == r { found=1; exit } END { exit !found }' "$MANIFEST_FILE"; then
        return 0
    fi

    if [[ -e "$abs_path" || -L "$abs_path" ]]; then
        local bak_dst="$BASELINE_DIR/$rel"
        mkdir -p "$(dirname "$bak_dst")"
        rm -rf "$bak_dst"
        cp -a "$abs_path" "$bak_dst"
        printf 'RESTORE\t%s\n' "$rel" >> "$MANIFEST_FILE"
    else
        printf 'ADDED\t%s\n' "$rel" >> "$MANIFEST_FILE"
    fi
}

_snapshot_preinstall_gsettings() {
    command -v gsettings >/dev/null 2>&1 || return 0
    [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]] || return 0
    [[ -s "$PREV_GSETTINGS_FILE" ]] && return 0

    mkdir -p "$CRIPERTO_STATE_DIR"
    : > "$PREV_GSETTINGS_FILE"
    local k val
    for k in gtk-theme icon-theme cursor-theme color-scheme font-name document-font-name monospace-font-name; do
        val="$(gsettings get org.gnome.desktop.interface "$k" 2>/dev/null || true)"
        [[ -n "$val" ]] && printf '%s=%s\n' "$k" "$val" >> "$PREV_GSETTINGS_FILE"
    done
}

_sys_exec() {
    local dest_probe="$1"
    shift
    if [[ "$EUID" -eq 0 ]]; then
        "$@"
    elif [[ -w "$dest_probe" ]] || [[ ! -e "$dest_probe" && -w "$(dirname "$dest_probe")" ]]; then
        "$@"
    else
        _sudo "$@"
    fi
}

_criperto_desktop_exists() {
    local desk="$1"
    local data_apps="${2:-${XDG_DATA_HOME:-$HOME/.local/share}/applications}"
    [[ -n "$desk" ]] || return 1
    [[ -f "$data_apps/$desk" || -f "/usr/local/share/applications/$desk" || -f "/usr/share/applications/$desk" ]]
}

_criperto_detect_fm_desktop() {
    local data_apps="${1:-${XDG_DATA_HOME:-$HOME/.local/share}/applications}"
    local cand
    for cand in \
        org.gnome.Nautilus.desktop \
        org.kde.dolphin.desktop \
        thunar.desktop \
        nemo.desktop \
        pcmanfm.desktop \
        pcmanfm-qt.desktop
    do
        if _criperto_desktop_exists "$cand" "$data_apps"; then
            printf '%s\n' "$cand"
            return 0
        fi
    done
    return 1
}

_criperto_is_bad_dir_handler() {
    case "${1:-}" in
        ""|kitty-open.desktop|nautilus-autorun-software.desktop|org.gnome.baobab.desktop)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

_criperto_read_default_mime() {
    local mime_file="$1"
    local mime_type="$2"
    [[ -f "$mime_file" ]] || return 0
    awk -v m="$mime_type" '
        /^[[:space:]]*\[Default Applications\][[:space:]]*$/ { in_def = 1; next }
        /^[[:space:]]*\[/ { in_def = 0; next }
        in_def && /^[[:space:]]*[^#=]+=/ {
            eq = index($0, "=")
            k = substr($0, 1, eq - 1)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", k)
            if (k == m) {
                v = substr($0, eq + 1)
                gsub(/^[[:space:]]+|[[:space:]]+$|;.*$/, "", v)
                print v
                exit
            }
        }
    ' "$mime_file" 2>/dev/null || true
}

_criperto_upsert_mime_defaults() {
    local mime_file="$1"
    local desk_id="$2"
    shift 2
    local mimes=("$@")
    [[ -n "$desk_id" && "${#mimes[@]}" -gt 0 ]] || return 0

    mkdir -p "$(dirname "$mime_file")"
    [[ -f "$mime_file" ]] || : > "$mime_file"
    local tmp_m
    tmp_m="$(mktemp)"
    awk -v desk="$desk_id" -v mlist="${mimes[*]}" '
        BEGIN {
            n = split(mlist, arr, /[[:space:]]+/)
            for (i = 1; i <= n; i++) want[arr[i]] = 1
            in_def = 0; saw_def = 0
        }
        /^[[:space:]]*\[Default Applications\][[:space:]]*$/ { in_def = 1; saw_def = 1; print; next }
        /^[[:space:]]*\[/ {
            if (in_def) {
                for (i = 1; i <= n; i++) {
                    m = arr[i]
                    if (!(m in written)) { print m "=" desk; written[m] = 1 }
                }
            }
            in_def = 0; print; next
        }
        in_def && /^[[:space:]]*[^#=]+=/ {
            eq = index($0, "=")
            k = substr($0, 1, eq - 1)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", k)
            if (k in want) {
                if (!(k in written)) { print k "=" desk; written[k] = 1 }
                next
            }
        }
        { print }
        END {
            if (!saw_def) print "[Default Applications]"
            if (in_def || !saw_def) {
                for (i = 1; i <= n; i++) {
                    m = arr[i]
                    if (!(m in written)) { print m "=" desk; written[m] = 1 }
                }
            }
        }
    ' "$mime_file" > "$tmp_m" && mv -f "$tmp_m" "$mime_file"
}

_criperto_ensure_file_manager_mime() {
    local target_file="${1:-${XDG_CONFIG_HOME:-$HOME/.config}/mimeapps.list}"
    local quiet="${2:-0}"
    local data_apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
    local fm_desk
    fm_desk="$(_criperto_detect_fm_desktop "$data_apps" || true)"
    [[ -n "$fm_desk" ]] || return 0

    local cur_cfg=""
    cur_cfg="$(_criperto_read_default_mime "$target_file" "inode/directory" || true)"
    local need_fix=0
    if _criperto_is_bad_dir_handler "$cur_cfg" || ! _criperto_desktop_exists "$cur_cfg" "$data_apps"; then
        need_fix=1
    fi

    if [[ "$need_fix" -eq 0 ]]; then
        return 0
    fi

    if [[ "$target_file" == "${XDG_CONFIG_HOME:-$HOME/.config}/mimeapps.list" ]]; then
        _snapshot_path ".config/mimeapps.list" "$target_file"
        if command -v xdg-mime >/dev/null 2>&1; then
            xdg-mime default "$fm_desk" inode/directory 2>/dev/null || true
        fi
        if command -v gio >/dev/null 2>&1; then
            gio mime inode/directory "$fm_desk" >/dev/null 2>&1 || true
        fi
    fi

    _criperto_upsert_mime_defaults "$target_file" "$fm_desk" "inode/directory"
    if [[ "$target_file" == "${XDG_CONFIG_HOME:-$HOME/.config}/mimeapps.list" && -f "${XDG_CONFIG_HOME:-$HOME/.config}/hyprland-mimeapps.list" ]]; then
        _criperto_upsert_mime_defaults "${XDG_CONFIG_HOME:-$HOME/.config}/hyprland-mimeapps.list" "$fm_desk" "inode/directory"
    fi

    if [[ "$quiet" -eq 0 ]]; then
        log_ok "$(_m "Explorador predeterminado (inode/directory) → $fm_desk" "Default file manager (inode/directory) → $fm_desk")"
    fi
}

# Activa un tema Kvantum sin lanzar nunca la GUI si falta caché aún o en sesión TTY
_set_kvantum_theme_safe() {
    local theme="${1:-pywal}"
    local kv_dir="${XDG_CONFIG_HOME:-$HOME/.config}/Kvantum"
    local kv_conf="$kv_dir/kvantum.kvconfig"
    local kv_theme_cfg="$kv_dir/$theme/$theme.kvconfig"
    local kv_theme_svg="$kv_dir/$theme/$theme.svg"

    if [[ -s "$kv_theme_cfg" && -s "$kv_theme_svg" ]] && command -v kvantummanager >/dev/null 2>&1; then
        QT_QPA_PLATFORM=offscreen timeout 3 kvantummanager --set "$theme" </dev/null >/dev/null 2>&1 && return 0 || true
    fi

    mkdir -p "$kv_dir"
    local tmp
    tmp="$(mktemp)"
    if [[ -f "$kv_conf" ]]; then
        awk -v th="$theme" '
            /^\[/ {
                if (in_gen && !done_th) { print "theme=" th; done_th = 1 }
                sec = $0
                gsub(/[[:space:]]/, "", sec)
                in_gen = (sec == "[General]")
                if (in_gen) seen_gen = 1
            }
            in_gen && /^[[:space:]]*theme[[:space:]]*=/ {
                print "theme=" th
                done_th = 1
                next
            }
            { print }
            END {
                if (in_gen && !done_th) print "theme=" th
                else if (!seen_gen) { print "[General]\ntheme=" th }
            }
        ' "$kv_conf" > "$tmp" && mv -f "$tmp" "$kv_conf" || rm -f "$tmp"
    else
        printf '[General]\ntheme=%s\n' "$theme" > "$tmp" && mv -f "$tmp" "$kv_conf" || rm -f "$tmp"
    fi
}

