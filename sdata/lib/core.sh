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

