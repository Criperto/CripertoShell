#!/usr/bin/env bash
set -euo pipefail

# ─────────────────────────────────────────────────────────────────────────────
# CripertoOS setup.sh — Instalador unificado de dotfiles (Arch + Hyprland)
# Gestiona paquetes, repositorios (Quickshell-config & Hyprland-config),
# dotfiles genéricos, symlinks dinámicos mínimos, temas GTK/Qt y verificación.
# ─────────────────────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOME_SRC="$SCRIPT_DIR/home"
RAIZ_SRC="$SCRIPT_DIR/raiz"
PAQUETES_FILE="$SCRIPT_DIR/paquetes.txt"

QUICKSHELL_REPO="${QUICKSHELL_REPO:-https://github.com/Criperto/Quickshell-config.git}"
HYPRLAND_REPO="${HYPRLAND_REPO:-https://github.com/Criperto/Hyprland-config.git}"
REPO_BRANCH="${REPO_BRANCH:-main}"

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

CRIPERTO_STATE_DIR="${CRIPERTO_STATE_DIR:-$XDG_STATE_HOME/criperto-os}"
BASELINE_DIR="$CRIPERTO_STATE_DIR/baseline"
MANIFEST_FILE="$CRIPERTO_STATE_DIR/manifest.tsv"
SYSTEM_CHANGES_FILE="$CRIPERTO_STATE_DIR/system-changes.env"
PREV_GSETTINGS_FILE="$CRIPERTO_STATE_DIR/prev-gsettings.env"

AUTO_YES="${AUTO_YES:-0}"
CHECK_ONLY="${CHECK_ONLY:-0}"
UNINSTALL="${UNINSTALL:-0}"
REMOVE_GTK4_LIVE_CSS="${REMOVE_GTK4_LIVE_CSS:-0}"
SKIP_PKGS="${SKIP_PKGS:-0}"
SKIP_CLONE="${SKIP_CLONE:-0}"
SKIP_SERVICES="${SKIP_SERVICES:-0}"
WITH_RAIZ="${WITH_RAIZ:-0}"
NO_WALLPAPER="${NO_WALLPAPER:-0}"
DEFAULT_WALLPAPER_ONLY="${DEFAULT_WALLPAPER_ONLY:-0}"
QS_PKG_MODE="${QS_PKG_MODE:-}"
SKIP_REMBG="${SKIP_REMBG:-0}"
NO_SYSTEM_WIDE="${NO_SYSTEM_WIDE:-0}"
NO_HYPR_EXIT="${NO_HYPR_EXIT:-0}"
WITH_GTK4_LIVE_CSS="${WITH_GTK4_LIVE_CSS:-0}"
NO_TUI="${NO_TUI:-0}"
TUI_ACTIVE=0
TUI_DECSTBM_ACTIVE=0
TUI_STEP_CURRENT=0
TUI_STEP_TOTAL=9
TUI_LANG="${TUI_LANG:-}"
TUI_INSTALL_PARU="${TUI_INSTALL_PARU:-}"
TUI_INSTALL_PKGS="${TUI_INSTALL_PKGS:-}"
TUI_SKIP_GTK4_PROMPT="${TUI_SKIP_GTK4_PROMPT:-0}"
TUI_PRIMARY_MON_IDX="${TUI_PRIMARY_MON_IDX:-}"
TUI_INSTALL_REMBG="${TUI_INSTALL_REMBG:-}"
TUI_DEPLOY_EXISTING_USERS="${TUI_DEPLOY_EXISTING_USERS:-}"
TUI_UNINSTALL_CONFIRMED="${TUI_UNINSTALL_CONFIRMED:-0}"
TUI_UNINSTALL_GTK4_DECIDED="${TUI_UNINSTALL_GTK4_DECIDED:-0}"
TUI_UNINSTALL_OTHER_USERS="${TUI_UNINSTALL_OTHER_USERS:-}"
TUI_UNINSTALL_EXIT_HYPR="${TUI_UNINSTALL_EXIT_HYPR:-}"
PARU_AUR_URL="${PARU_AUR_URL:-https://aur.archlinux.org/paru.git}"
GTK4_LIVE_CSS_URL="https://github.com/saneaspect/gtk4-live-css"
GTK4_LIVE_CSS_README_RAW="https://raw.githubusercontent.com/saneaspect/gtk4-live-css/main/README.md"
GTK4_LIVE_CSS_SERVER="https://github.com/saneaspect/gtk4-live-css/releases/download/repo"

SKEL_DIR="${SKEL_DIR:-/etc/skel}"
SYS_LOCAL_BIN="${SYS_LOCAL_BIN:-/usr/local/bin}"
SYS_WALL_DIR="${SYS_WALL_DIR:-/usr/share/wallpapers/criperto}"

PRIV_MODE=""
SUDO_KEEPALIVE_PID=""

FAIL_COUNT=0
WARN_COUNT=0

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
log_warn() { printf "  ${C_YLW}[WARN]${C_RST} %s\n" "$*"; WARN_COUNT=$((WARN_COUNT + 1)); }
log_fail() { printf "  ${C_RED}[FAIL]${C_RST} %s\n" "$*"; FAIL_COUNT=$((FAIL_COUNT + 1)); }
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

usage() {
    cat <<EOF
Uso: $(basename "$0") [opciones]

Opciones:
  -y, --yes           Acepta confirmaciones automáticamente
      --check-only    Solo verifica entorno, repos y enlaces (sin modificar archivos)
      --uninstall     Desinstala CripertoOS restaurando estado previo (sin quitar paquetes generales)
      --remove-gtk4-live-css Con --uninstall, revierte gtk4-live-css a gtk4 oficial sin preguntar
      --skip-pkgs     Omite instalación de paquetes (paquetes.txt)
      --qs-bin        Usa quickshell precompilado desde repositorios pacman
      --qs-git        Compila aur/quickshell-git desde AUR
      --skip-clone    Omite git clone/pull de Quickshell-config y Hyprland-config
      --skip-services Omite habilitación de servicios systemd (NetworkManager, bluetooth, etc.)
      --skip-rembg    Omite la configuración interactiva de rembg para el Lockscreen
      --no-system-wide Omite instalación global (/usr/local/bin, /etc/skel y otros usuarios)
      --with-raiz     Instala hooks/archivos de sistema opcionales definidos en raiz-paths.txt vía elevación
      --with-gtk4-live-css Instala gtk4-live-css sin preguntar (recarga CSS GTK4 en vivo)
      --default-wallpaper Ignora wallpaper previo del DE y usa el default de CripertoOS
      --no-wallpaper  Omite generación inicial de paleta matugen / wallpaper cache
      --no-exit       No solicita reiniciar sesión de Hyprland al finalizar
      --no-tui        Ejecuta en modo terminal clásico sin interfaz interactiva TUI
  -h, --help          Muestra esta ayuda

Variables opcionales:
  QUICKSHELL_REPO     URL git de CripertoShell (default: $QUICKSHELL_REPO)
  HYPRLAND_REPO       URL git de Hyprland-config (default: $HYPRLAND_REPO)
  REPO_BRANCH         Rama a clonar/actualizar (default: $REPO_BRANCH)
  QS_PKG_MODE         Modo de paquete Quickshell: bin | git
EOF
}

_parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -y|--yes)           AUTO_YES=1; shift ;;
            --check-only)       CHECK_ONLY=1; shift ;;
            --uninstall)        UNINSTALL=1; shift ;;
            --remove-gtk4-live-css) REMOVE_GTK4_LIVE_CSS=1; shift ;;
            --skip-pkgs)        SKIP_PKGS=1; shift ;;
            --qs-bin)           QS_PKG_MODE="bin"; shift ;;
            --qs-git)           QS_PKG_MODE="git"; shift ;;
            --skip-clone)       SKIP_CLONE=1; shift ;;
            --skip-services)    SKIP_SERVICES=1; shift ;;
            --skip-rembg)       SKIP_REMBG=1; shift ;;
            --no-system-wide)   NO_SYSTEM_WIDE=1; shift ;;
            --with-raiz)        WITH_RAIZ=1; shift ;;
            --with-gtk4-live-css) WITH_GTK4_LIVE_CSS=1; shift ;;
            --default-wallpaper) DEFAULT_WALLPAPER_ONLY=1; shift ;;
            --no-wallpaper)     NO_WALLPAPER=1; shift ;;
            --no-exit)          NO_HYPR_EXIT=1; shift ;;
            --no-tui)           NO_TUI=1; shift ;;
            -h|--help)      usage; exit 0 ;;
            *) echo "Opción desconocida: $1" >&2; usage; exit 1 ;;
        esac
    done
}

_assert_non_root() {
    if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
        printf "\n  ${C_RED}[ERROR]${C_RST} No ejecutes %s con sudo ni como root.\n" "$(basename "$0")" >&2
        printf "  Ejecutalo como tu usuario normal: ./%s\n" "$(basename "$0")" >&2
        printf "  (El instalador pedirá sudo o pkexec solo cuando sea necesario.)\n\n" >&2
        exit 1
    fi
}

# ── Escalado de privilegios unificado (sudo -A / sudo / pkexec) ──────────────
_detect_sudo_askpass() {
    [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] || return 1
    if [[ -n "${SUDO_ASKPASS:-}" && -x "${SUDO_ASKPASS:-}" ]]; then
        return 0
    fi
    local cand resolved=""
    for cand in \
        ksshaskpass \
        /usr/lib/ssh/ksshaskpass \
        cosmic-askpass \
        gnome-ssh-askpass \
        /usr/lib/seahorse/ssh-askpass \
        /usr/lib/openssh/gnome-ssh-askpass \
        lxqt-openssh-askpass \
        x11-ssh-askpass \
        /usr/lib/ssh/x11-ssh-askpass \
        ssh-askpass \
        /usr/lib/ssh/ssh-askpass
    do
        if [[ "$cand" == /* ]]; then
            [[ -x "$cand" ]] && resolved="$cand"
        else
            resolved="$(command -v "$cand" 2>/dev/null || true)"
        fi
        if [[ -n "$resolved" && -x "$resolved" ]]; then
            export SUDO_ASKPASS="$resolved"
            return 0
        fi
    done
    return 1
}

_user_can_sudo() {
    command -v sudo >/dev/null 2>&1 || return 1
    if sudo -n true 2>/dev/null; then
        return 0
    fi
    if ! id -Gn 2>/dev/null | tr ' ' '\n' | grep -qxE 'wheel|sudo|admin'; then
        local out
        out="$(LC_ALL=C sudo -n -l 2>&1 || true)"
        if [[ "$out" == *"may not run sudo"* || "$out" == *"not in the sudoers"* ]]; then
            return 1
        fi
    fi
    return 0
}

_stop_sudo_keepalive() {
    if [[ -n "${SUDO_KEEPALIVE_PID:-}" ]]; then
        kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
        SUDO_KEEPALIVE_PID=""
    fi
}

_cleanup_on_exit() {
    _stop_sudo_keepalive
    if declare -F _tui_cleanup >/dev/null 2>&1; then
        _tui_cleanup
    fi
}

_start_sudo_keepalive() {
    if [[ -n "${SUDO_KEEPALIVE_PID:-}" ]] && kill -0 "$SUDO_KEEPALIVE_PID" 2>/dev/null; then
        return 0
    fi
    (
        while kill -0 "$$" 2>/dev/null; do
            sudo -n true 2>/dev/null || break
            sleep 50
        done
    ) >/dev/null 2>&1 &
    SUDO_KEEPALIVE_PID=$!
    trap _cleanup_on_exit EXIT INT TERM
}

_init_privilege_escalation() {
    if [[ -n "${PRIV_MODE:-}" ]]; then
        return 0
    fi

    if _user_can_sudo; then
        if _detect_sudo_askpass; then
            if sudo -A -v 2>/dev/null; then
                PRIV_MODE="sudo-askpass"
                _start_sudo_keepalive
                log_ok "Autenticación sudo (-A askpass: $SUDO_ASKPASS) activa"
                return 0
            fi
        fi
        if sudo -v; then
            PRIV_MODE="sudo"
            _start_sudo_keepalive
            return 0
        fi
    fi

    if command -v pkexec >/dev/null 2>&1; then
        PRIV_MODE="pkexec"
        log_warn "Usuario sin acceso sudo directo; se utilizará pkexec (Polkit) para operaciones de administrador"
        return 0
    fi

    log_fail "No se encontró sudo ni pkexec para elevar privilegios"
    return 1
}

_sudo() {
    _init_privilege_escalation || return 1
    case "$PRIV_MODE" in
        pkexec)       pkexec "$@" ;;
        sudo-askpass) sudo -A "$@" ;;
        *)            sudo "$@" ;;
    esac
}

_paru_exec() {
    _init_privilege_escalation || return 1
    case "$PRIV_MODE" in
        pkexec)       paru --sudo pkexec "$@" ;;
        sudo-askpass) paru --sudo sudo --sudoflags -A --sudoloop "$@" ;;
        *)            paru --sudoloop "$@" ;;
    esac
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    _parse_args "$@"
    _assert_non_root
fi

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
        if [[ -f "$qs_dir/scripts/qs-reload" ]]; then
            ln -sfn "$qs_dir/scripts/qs-reload" "$local_bin/qs-reload"
        fi
        if [[ -f "$qs_dir/scripts/qs-slurp" ]]; then
            ln -sfn "$qs_dir/scripts/qs-slurp" "$local_bin/qs-slurp"
        fi
        if [[ -x "$qs_dir/tools/qs-helper/target/release/qs-helper" ]]; then
            mkdir -p "$qs_dir/bin"
            ln -sfn "../tools/qs-helper/target/release/qs-helper" "$qs_dir/bin/qs-helper"
            ln -sfn "$qs_dir/tools/qs-helper/target/release/qs-helper" "$local_bin/qs-helper"
        elif [[ -x "$SYS_LOCAL_BIN/qs-helper" ]]; then
            mkdir -p "$qs_dir/bin"
            ln -sfn "$SYS_LOCAL_BIN/qs-helper" "$qs_dir/bin/qs-helper"
            ln -sfn "$SYS_LOCAL_BIN/qs-helper" "$local_bin/qs-helper"
        fi
        if [[ -d "$hypr_dir/scripts" && -f "$qs_dir/scripts/wallpaper.sh" && ! -e "$hypr_dir/scripts/wallpaper.sh" ]]; then
            _link_rel "$qs_dir/scripts/wallpaper.sh" "$hypr_dir/scripts/wallpaper.sh"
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
            log_warn "Symlink roto limpiado: $b"
            rm -f "$b"
        done <<< "$broken"
    fi
}

# ── Fase 1: Paquetes ──────────────────────────────────────────────────────────
_pacman_conf_has_ignorepkg() {
    local pkg="$1"
    local conf="${2:-/etc/pacman.conf}"
    [[ -f "$conf" ]] || return 1
    awk -v pkg="$pkg" '
        BEGIN { found=0; in_opts=0 }
        /^[[:space:]]*\[options\]([[:space:]]*(#.*)?)?$/ { in_opts=1; next }
        /^[[:space:]]*\[/ { in_opts=0; next }
        in_opts && /^[[:space:]]*IgnorePkg[[:space:]]*=/ {
            line = $0
            sub(/#.*$/, "", line)
            sub(/^[[:space:]]*IgnorePkg[[:space:]]*=[[:space:]]*/, "", line)
            n = split(line, arr, /[[:space:]]+/)
            for (i = 1; i <= n; i++) {
                if (arr[i] == pkg) { found=1; exit 0 }
            }
        }
        END { exit(found ? 0 : 1) }
    ' "$conf"
}

_pacman_conf_add_ignorepkg() {
    local pkg="$1"
    local src="${2:-/etc/pacman.conf}"
    awk -v pkg="$pkg" '
        BEGIN { done=0; in_opts=0 }
        /^[[:space:]]*\[options\]([[:space:]]*(#.*)?)?$/ { in_opts=1; print; next }
        /^[[:space:]]*\[/ {
            if (in_opts && !done) { print "IgnorePkg   = " pkg; done=1 }
            in_opts=0
            print
            next
        }
        !done && in_opts && /^[[:space:]]*IgnorePkg[[:space:]]*=/ {
            line = $0
            comment = ""
            if (match(line, /[[:space:]]*#.*$/)) {
                comment = substr(line, RSTART)
                line = substr(line, 1, RSTART - 1)
            }
            sub(/[[:space:]]+$/, "", line)
            print line " " pkg comment
            done=1
            next
        }
        !done && in_opts && /^[[:space:]]*#[[:space:]]*IgnorePkg[[:space:]]*=/ {
            print $0
            print "IgnorePkg   = " pkg
            done=1
            next
        }
        { print }
        END {
            if (in_opts && !done) { print "IgnorePkg   = " pkg }
        }
    ' "$src"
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
    for k in gtk-theme icon-theme cursor-theme font-name document-font-name monospace-font-name; do
        val="$(gsettings get org.gnome.desktop.interface "$k" 2>/dev/null || true)"
        [[ -n "$val" ]] && printf '%s=%s\n' "$k" "$val" >> "$PREV_GSETTINGS_FILE"
    done
}

_ensure_pacman_ignorepkg() {
    local pkg="$1"
    local conf="${2:-${PACMAN_CONF:-/etc/pacman.conf}}"
    if [[ ! -f "$conf" ]]; then
        log_warn "No se encontró $conf; no se pudo configurar IgnorePkg = $pkg"
        return 0
    fi
    if _pacman_conf_has_ignorepkg "$pkg" "$conf"; then
        log_info "IgnorePkg en $conf ya incluye '$pkg'"
        return 0
    fi
    local tmp
    tmp="$(mktemp)"
    _pacman_conf_add_ignorepkg "$pkg" "$conf" > "$tmp"
    if [[ "$conf" == "/etc/pacman.conf" ]]; then
        _sudo install -m644 "$tmp" "$conf"
    else
        install -m644 "$tmp" "$conf"
    fi
    rm -f "$tmp"
    _record_system_change "ADDED_IGNORE_${pkg//-/_}" "1"
    log_ok "Agregado 'IgnorePkg = $pkg' en $conf para evitar sustituciones de CachyOS"
}

_pacman_conf_remove_ignorepkg() {
    local pkg="$1"
    local conf="${2:-${PACMAN_CONF:-/etc/pacman.conf}}"
    [[ -f "$conf" ]] || return 0
    _pacman_conf_has_ignorepkg "$pkg" "$conf" || return 0

    local tmp
    tmp="$(mktemp)"
    awk -v pkg="$pkg" '
        BEGIN { in_opts=0 }
        /^[[:space:]]*\[options\][[:space:]]*$/ { in_opts=1; print; next }
        /^[[:space:]]*\[[^]]+\][[:space:]]*$/ { in_opts=0; print; next }
        in_opts && /^[[:space:]]*IgnorePkg[[:space:]]*=/ {
            line = $0
            comment = ""
            if (match(line, /[[:space:]]*#.*$/)) {
                comment = substr(line, RSTART)
                line = substr(line, 1, RSTART - 1)
            }
            sub(/^[[:space:]]*IgnorePkg[[:space:]]*=[[:space:]]*/, "", line)
            n = split(line, arr, /[[:space:]]+/)
            kept = ""
            for (i = 1; i <= n; i++) {
                if (arr[i] != "" && arr[i] != pkg) {
                    kept = (kept == "" ? arr[i] : kept " " arr[i])
                }
            }
            if (kept != "") {
                print "IgnorePkg   = " kept comment
            }
            next
        }
        { print }
    ' "$conf" > "$tmp"

    if [[ "$conf" == "/etc/pacman.conf" ]]; then
        _sudo install -m644 "$tmp" "$conf"
    else
        install -m644 "$tmp" "$conf"
    fi
    rm -f "$tmp"
    log_ok "Quitado '$pkg' de IgnorePkg en $conf"
}

_pacman_conf_has_repo() {
    local repo_name="$1"
    local conf="${2:-${PACMAN_CONF:-/etc/pacman.conf}}"
    [[ -f "$conf" ]] && grep -qE "^[[:space:]]*\\[$repo_name\\][[:space:]]*$" "$conf"
}

_ensure_pacman_saneaspect_repo() {
    local conf="${1:-${PACMAN_CONF:-/etc/pacman.conf}}"
    if [[ ! -f "$conf" ]]; then
        log_fail "No se encontró $conf"
        return 1
    fi
    if _pacman_conf_has_repo "saneaspect" "$conf"; then
        log_info "Repositorio [saneaspect] ya presente en $conf"
        return 0
    fi

    local tmp
    tmp="$(mktemp)"
    cp "$conf" "$tmp"
    {
        printf '\n# >>> gtk4-live-css (saneaspect)\n'
        printf '[saneaspect]\n'
        printf 'SigLevel = Optional TrustAll\n'
        printf 'Server = %s\n' "$GTK4_LIVE_CSS_SERVER"
        printf '# <<< gtk4-live-css (saneaspect)\n'
    } >> "$tmp"

    if [[ "$conf" == "/etc/pacman.conf" ]]; then
        _sudo install -m644 "$tmp" "$conf"
    else
        install -m644 "$tmp" "$conf"
    fi
    rm -f "$tmp"
    _record_system_change "ADDED_SANEASPECT" "1"
    log_ok "Repositorio [saneaspect] agregado en $conf"
}

_remove_pacman_saneaspect_repo() {
    local conf="${1:-${PACMAN_CONF:-/etc/pacman.conf}}"
    [[ -f "$conf" ]] || return 0
    _pacman_conf_has_repo "saneaspect" "$conf" || return 0

    local tmp
    tmp="$(mktemp)"
    awk '
        BEGIN { skip=0; in_sa=0 }
        /^[[:space:]]*# >>> gtk4-live-css \(saneaspect\)/ { skip=1; next }
        skip && /^[[:space:]]*# <<< gtk4-live-css \(saneaspect\)/ { skip=0; next }
        skip { next }
        /^[[:space:]]*\[saneaspect\][[:space:]]*$/ { in_sa=1; next }
        in_sa && /^[[:space:]]*\[/ { in_sa=0 }
        in_sa { next }
        { print }
    ' "$conf" > "$tmp"

    # Eliminar líneas en blanco sobrantes al final
    sed -i -e :a -e '/^\n*$/{$d;N;ba' -e '}' "$tmp" 2>/dev/null || true

    if [[ "$conf" == "/etc/pacman.conf" ]]; then
        _sudo install -m644 "$tmp" "$conf"
    else
        install -m644 "$tmp" "$conf"
    fi
    rm -f "$tmp"
    log_ok "Repositorio [saneaspect] removido de $conf"
}

_show_gtk4_live_css_info() {
    printf "\n  ${C_BLU}Proyecto:${C_RST} %s\n" "$GTK4_LIVE_CSS_URL"

    local opened_browser=0
    if [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && command -v xdg-open >/dev/null 2>&1; then
        local browser_handler=""
        if command -v xdg-mime >/dev/null 2>&1; then
            browser_handler="$(xdg-mime query default x-scheme-handler/https 2>/dev/null || true)"
        fi
        if [[ -n "$browser_handler" ]]; then
            nohup xdg-open "$GTK4_LIVE_CSS_URL" >/dev/null 2>&1 </dev/null &
            opened_browser=1
            log_ok "Abriendo repositorio y README en el navegador ($browser_handler)..."
        fi
    fi

    if [[ "$opened_browser" -eq 0 ]]; then
        if command -v curl >/dev/null 2>&1; then
            local readme_txt=""
            readme_txt="$(curl -fsSL --max-time 8 "$GTK4_LIVE_CSS_README_RAW" 2>/dev/null || true)"
            if [[ -n "$readme_txt" ]]; then
                printf "\n${C_DIM}── README.md (saneaspect/gtk4-live-css) ───────────────────────────────────${C_RST}\n"
                printf "%s\n" "$readme_txt"
                printf "${C_DIM}────────────────────────────────────────────────────────────────────────────${C_RST}\n\n"
                return 0
            fi
        fi
        log_warn "No hay navegador configurado ni conexión para descargar el README. Abrí manualmente:"
        printf "  %s\n\n" "$GTK4_LIVE_CSS_URL"
    fi
}

_install_gtk4_live_css() {
    local conf="${PACMAN_CONF:-/etc/pacman.conf}"

    if pacman -Qq gtk4-live-css >/dev/null 2>&1; then
        log_ok "gtk4-live-css ya está instalado (recarga en vivo GTK4 activa)"
        return 0
    fi

    printf "\n${C_BLU}==> Opcional: gtk4-live-css (colores en vivo para Nautilus / apps GTK4)${C_RST}\n"
    printf "  • Qué hace: en GTK4 normal, apps como Nautilus leen el tema una sola vez al\n"
    printf "    abrirse. gtk4-live-css reemplaza 'gtk4' con un parche que recarga los colores\n"
    printf "    al instante cuando cambiás de wallpaper.\n"
    printf "  • A tener en cuenta: agrega el repo externo [saneaspect] en pacman.conf\n"
    printf "    (paquete compilado en GitHub Actions sin firma GPG).\n"
    printf "  • Reversible: volvés al oficial en cualquier momento con 'sudo pacman -S gtk4'.\n"
    printf "  • Enlace: %s\n" "$GTK4_LIVE_CSS_URL"

    if [[ "$WITH_GTK4_LIVE_CSS" -ne 1 ]]; then
        if [[ "${TUI_SKIP_GTK4_PROMPT:-0}" -eq 1 ]]; then
            log_info "gtk4-live-css omitido por elección (las apps GTK4 tomarán los colores al reabrirse)"
            return 0
        fi
        if [[ "$AUTO_YES" -eq 1 ]]; then
            log_info "gtk4-live-css omitido por defecto (pasá --with-gtk4-live-css para instalarlo automático)"
            return 0
        fi

        local ans=""
        while true; do
            read -r -p "  ¿Instalar gtk4-live-css? [y/N/? para ver README/enlace]: " ans || { ans="n"; break; }
            case "${ans,,}" in
                "?"|"h"|"help")
                    _show_gtk4_live_css_info
                    ;;
                s|si|sí|y|yes)
                    break
                    ;;
                ""|n|no)
                    log_info "gtk4-live-css omitido (las apps GTK4 tomarán los colores al reabrirse)"
                    return 0
                    ;;
                *)
                    printf "  Escribí 'y' (sí), 'n' (no) o '?' para abrir el enlace / README.\n"
                    ;;
            esac
        done
    fi

    _init_privilege_escalation || return 1
    _ensure_pacman_saneaspect_repo "$conf" || return 1

    log_info "Sincronizando e instalando gtk4-live-css (reemplaza gtk4)..."
    if _sudo pacman -Syu --noconfirm --ask=4 gtk4-live-css; then
        log_ok "gtk4-live-css instalado correctamente (Nautilus y apps GTK4 recargarán colores en vivo)"
    else
        log_warn "No se pudo instalar gtk4-live-css desde [saneaspect]; se mantiene gtk4 estándar"
    fi
}

_detect_noctalia_conflict() {
    if pacman -Qq noctalia-qs >/dev/null 2>&1; then
        return 0
    fi
    local sp
    sp="$(pacman -Sp quickshell 2>/dev/null || true)"
    if [[ "$sp" == *noctalia-qs* ]]; then
        return 0
    fi
    return 1
}

_resolve_quickshell_pkg_spec() {
    if [[ "${QS_PKG_MODE:-bin}" == "git" ]]; then
        printf 'aur/quickshell-git\n'
        return 0
    fi
    local sp_out fname
    sp_out="$(pacman -Sp quickshell 2>/dev/null | tail -n1 || true)"
    fname="$(basename "$sp_out" 2>/dev/null || true)"
    if [[ "$sp_out" == *noctalia-qs* ]] || { [[ -n "$fname" ]] && [[ "$fname" != quickshell-* ]]; }; then
        if pacman -Si extra/quickshell >/dev/null 2>&1; then
            printf 'extra/quickshell\n'
            return 0
        fi
    fi
    printf 'quickshell\n'
}

NOTES_REMOTE_TAG=""
NOTES_PKG_URL=""
NOTES_SHA_URL=""

_fetch_criperto_notes_release() {
    NOTES_REMOTE_TAG=""
    NOTES_PKG_URL=""
    NOTES_SHA_URL=""
    command -v curl >/dev/null 2>&1 || return 1

    local json tag="" pkg_url="" sha_url=""
    json="$(curl -fsSL --connect-timeout 5 --max-time 20 "https://api.github.com/repos/Criperto/notes/releases/latest" 2>/dev/null || true)"
    [[ -n "$json" ]] || return 1

    if command -v jq >/dev/null 2>&1; then
        tag="$(jq -r '.tag_name // ""' <<<"$json" 2>/dev/null || true)"
        pkg_url="$(jq -r '[.assets[]? | select(.name | test("-x86_64\\.pkg\\.tar\\.zst$")) | .browser_download_url] | .[0] // ""' <<<"$json" 2>/dev/null || true)"
        sha_url="$(jq -r '[.assets[]? | select(.name | test("-x86_64\\.pkg\\.tar\\.zst\\.sha256$")) | .browser_download_url] | .[0] // ""' <<<"$json" 2>/dev/null || true)"
    else
        tag="$(grep -Eo '"tag_name"[[:space:]]*:[[:space:]]*"[^"]+"' <<<"$json" | head -n1 | sed -E 's/.*"([^"]+)"$/\1/' || true)"
        pkg_url="$(grep -Eo 'https://[^"]+-x86_64\.pkg\.tar\.zst' <<<"$json" | head -n1 || true)"
        sha_url="$(grep -Eo 'https://[^"]+-x86_64\.pkg\.tar\.zst\.sha256' <<<"$json" | head -n1 || true)"
    fi

    [[ -n "$pkg_url" ]] || return 1
    NOTES_REMOTE_TAG="${tag#v}"
    NOTES_PKG_URL="$pkg_url"
    NOTES_SHA_URL="$sha_url"
    return 0
}

_install_criperto_notes() {
    local cur_ver=""
    if pacman -Qq criperto-notes >/dev/null 2>&1; then
        cur_ver="$(pacman -Q criperto-notes 2>/dev/null | awk '{print $2}' | cut -d- -f1 || true)"
    fi

    if [[ -z "$NOTES_PKG_URL" ]]; then
        _fetch_criperto_notes_release || true
    fi

    if [[ -z "$NOTES_PKG_URL" ]]; then
        if [[ -n "$cur_ver" ]]; then
            log_ok "criperto-notes ($cur_ver) ya disponible localmente"
        else
            log_warn "No se pudo descargar criperto-notes desde GitHub Releases (¿sin internet?)"
        fi
        return 0
    fi

    if [[ -n "$cur_ver" && -n "$NOTES_REMOTE_TAG" && "$cur_ver" == "$NOTES_REMOTE_TAG" ]]; then
        log_ok "criperto-notes ($NOTES_REMOTE_TAG) ya está instalado"
        return 0
    fi

    local tmp_dir pkg_name sha_name
    tmp_dir="$(mktemp -d)"
    pkg_name="$(basename "$NOTES_PKG_URL")"
    log_info "Descargando $pkg_name desde GitHub Releases..."
    if ! curl -fsSL --connect-timeout 10 --max-time 120 "$NOTES_PKG_URL" -o "$tmp_dir/$pkg_name"; then
        rm -rf "$tmp_dir"
        log_warn "Falló la descarga de $pkg_name (¿sin internet?)"
        return 0
    fi

    if [[ -n "$NOTES_SHA_URL" ]]; then
        sha_name="$(basename "$NOTES_SHA_URL")"
        if curl -fsSL --connect-timeout 10 --max-time 30 "$NOTES_SHA_URL" -o "$tmp_dir/$sha_name"; then
            local expected_sha actual_sha
            expected_sha="$(awk '{print $1; exit}' "$tmp_dir/$sha_name")"
            actual_sha="$(sha256sum "$tmp_dir/$pkg_name" | awk '{print $1}')"
            if [[ -n "$expected_sha" && "$expected_sha" != "$actual_sha" ]]; then
                rm -rf "$tmp_dir"
                log_warn "Checksum SHA256 inválido para $pkg_name; instalación cancelada por seguridad"
                return 0
            fi
        fi
    fi

    if _sudo pacman -U --needed --noconfirm "$tmp_dir/$pkg_name"; then
        log_ok "criperto-notes (${NOTES_REMOTE_TAG:-última versión}) instalado correctamente"
    else
        log_warn "Falló 'pacman -U' para criperto-notes"
    fi
    rm -rf "$tmp_dir"
}

_verify_critical_packages() {
    log_info "Verificando paquetes y binarios críticos..."
    local -a ignore_args=()
    if _detect_noctalia_conflict; then
        ignore_args=(--ignore noctalia-qs)
    fi

    if ! command -v qs >/dev/null 2>&1; then
        if [[ "${QS_PKG_MODE:-bin}" == "git" ]]; then
            log_warn "'qs' no detectado tras instalación batch; reintentando aur/quickshell-git..."
            _paru_exec -S --needed --noconfirm --skipreview --noprovides "${ignore_args[@]}" aur/quickshell-git || true
            if ! command -v qs >/dev/null 2>&1; then
                log_warn "aur/quickshell-git no instaló 'qs'; intentando fallback oficial extra/quickshell..."
                _sudo pacman -S --needed --noconfirm "${ignore_args[@]}" extra/quickshell || log_warn "Falló fallback extra/quickshell"
            fi
        else
            log_warn "'qs' no detectado tras instalación batch; intentando fallback oficial extra/quickshell..."
            _sudo pacman -S --needed --noconfirm "${ignore_args[@]}" extra/quickshell || true
            if ! command -v qs >/dev/null 2>&1; then
                log_warn "extra/quickshell no instaló 'qs'; reintentando aur/quickshell-git..."
                _paru_exec -S --needed --noconfirm --skipreview --noprovides "${ignore_args[@]}" aur/quickshell-git || log_warn "Falló fallback aur/quickshell-git"
            fi
        fi
    fi
    if command -v qs >/dev/null 2>&1; then
        log_ok "Crítico disponible: qs ($(command -v qs))"
    else
        log_fail "Falta binario crítico: qs (quickshell)"
    fi

    if ! command -v hyprctl >/dev/null 2>&1 && ! pacman -Qq hyprland >/dev/null 2>&1; then
        log_warn "hyprland faltante tras batch; intentando instalar hyprland..."
        _sudo pacman -S --needed --noconfirm hyprland || true
    fi
    if command -v hyprctl >/dev/null 2>&1 || pacman -Qq hyprland >/dev/null 2>&1; then
        log_ok "Crítico disponible: hyprland"
    else
        log_fail "Falta paquete/binario crítico: hyprland"
    fi

    if ! command -v matugen >/dev/null 2>&1 && ! pacman -Qq matugen >/dev/null 2>&1 && ! pacman -Qq matugen-bin >/dev/null 2>&1; then
        log_warn "matugen faltante tras batch; reintentando..."
        _sudo pacman -S --needed --noconfirm matugen || _paru_exec -S --needed --noconfirm --skipreview --noprovides matugen-bin || true
    fi
    if command -v matugen >/dev/null 2>&1 || pacman -Qq matugen >/dev/null 2>&1 || pacman -Qq matugen-bin >/dev/null 2>&1; then
        log_ok "Crítico disponible: matugen"
    else
        log_fail "Falta paquete/binario crítico: matugen"
    fi
}

_ensure_paru() {
    if command -v paru >/dev/null 2>&1; then
        return 0
    fi

    log_warn "'paru' no está instalado en el sistema (requerido para paquetes AUR)."
    if [[ "${TUI_INSTALL_PARU:-}" == "0" ]]; then
        log_warn "Instalación de 'paru' omitida por el usuario."
        return 1
    elif [[ "${TUI_INSTALL_PARU:-}" != "1" ]] && ! confirm "¿Intentar instalar 'paru' ahora automáticamente?" "Y"; then
        log_warn "Instalación de 'paru' omitida por el usuario."
        return 1
    fi

    # Método 1: repositorio pacman (disponible en CachyOS / repos de terceros)
    if pacman -Si paru >/dev/null 2>&1; then
        log_info "Método 1: intentando instalar 'paru' vía pacman..."
        if _sudo pacman -S --needed --noconfirm paru; then
            hash -r 2>/dev/null || true
            if command -v paru >/dev/null 2>&1; then
                log_ok "'paru' instalado correctamente vía pacman"
                return 0
            fi
        fi
        log_warn "Falló la instalación de 'paru' vía pacman."
    else
        log_info "'paru' no está disponible en los repositorios pacman configurados."
    fi

    # Método 2: clonar AUR en caché y compilar con makepkg
    local paru_cache="$XDG_CACHE_HOME/paru-aur"
    if [[ "${TUI_INSTALL_PARU:-}" == "0" ]]; then
        log_warn "Compilación de 'paru' desde AUR omitida por el usuario."
        return 1
    elif [[ "${TUI_INSTALL_PARU:-}" != "1" ]] && ! confirm "¿Clonar '$PARU_AUR_URL' en '$paru_cache' y compilar/instalar 'paru' desde AUR?" "Y"; then
        log_warn "Compilación de 'paru' desde AUR omitida por el usuario."
        return 1
    fi

    log_info "Método 2: instalando dependencias base de compilación (base-devel, git, rust)..."
    if ! _sudo pacman -S --needed --noconfirm base-devel git rust; then
        log_fail "No se pudieron instalar dependencias (base-devel/git/rust) para compilar 'paru'"
        return 1
    fi

    rm -rf "$paru_cache"
    mkdir -p "$(dirname "$paru_cache")"
    log_info "Clonando $PARU_AUR_URL en $paru_cache..."
    if ! git clone --depth=1 "$PARU_AUR_URL" "$paru_cache"; then
        log_fail "No se pudo clonar $PARU_AUR_URL"
        return 1
    fi

    log_info "Compilando paquete 'paru' en caché (makepkg)..."
    local makepkg_rc=0
    (
        cd "$paru_cache"
        makepkg -s --noconfirm
    ) || makepkg_rc=$?

    if [[ "$makepkg_rc" -ne 0 ]]; then
        log_fail "Falló makepkg al compilar 'paru'"
        return 1
    fi

    local -a built_pkgs=()
    while IFS= read -r -d '' p; do
        [[ "$p" == *-debug-* ]] && continue
        built_pkgs+=("$p")
    done < <(find "$paru_cache" -maxdepth 1 -type f -name 'paru-*.pkg.tar*' -print0)

    if [[ "${#built_pkgs[@]}" -eq 0 ]]; then
        log_fail "makepkg terminó sin generar un paquete .pkg.tar* en $paru_cache"
        return 1
    fi

    if _sudo pacman -U --noconfirm "${built_pkgs[@]}"; then
        hash -r 2>/dev/null || true
        if command -v paru >/dev/null 2>&1; then
            log_ok "'paru' compilado e instalado correctamente desde AUR"
            return 0
        fi
    fi

    log_fail "No se pudo instalar el paquete compilado de 'paru'"
    return 1
}

phase_pkgs() {
    if [[ "$SKIP_PKGS" -eq 1 ]]; then
        log_step "Fase 1: Paquetes (omitido por --skip-pkgs)"
        return
    fi

    log_step "Fase 1: Instalación de paquetes (paquetes.txt)"
    if [[ ! -f "$PAQUETES_FILE" ]]; then
        log_fail "No se encontró $PAQUETES_FILE"
        return 1
    fi

    if ! _ensure_paru; then
        log_warn "'paru' no disponible; no se pueden procesar paquetes AUR + pacman."
        return 1
    fi

    if [[ -z "$QS_PKG_MODE" ]]; then
        if [[ "$AUTO_YES" -eq 0 && -t 0 ]] && { ! command -v qs >/dev/null 2>&1 || pacman -Qq noctalia-qs >/dev/null 2>&1; }; then
            printf "\n  ¿Cómo preferís instalar Quickshell?\n"
            printf "    1) quickshell precompilado desde pacman (recomendado, rápido)\n"
            printf "    2) aur/quickshell-git compilado desde AUR (última versión de desarrollo)\n"
            local qs_choice=""
            read -r -p "  Seleccioná una opción [1/2] (default: 1): " qs_choice || true
            if [[ "$qs_choice" == "2" ]]; then
                QS_PKG_MODE="git"
            else
                QS_PKG_MODE="bin"
            fi
        else
            QS_PKG_MODE="bin"
        fi
    fi

    local qs_spec
    qs_spec="$(_resolve_quickshell_pkg_spec)"

    local -a pkgs=()
    while IFS= read -r tok; do
        [[ -z "$tok" || "$tok" == "paru" ]] && continue
        if [[ "$tok" == "quickshell" || "$tok" == "quickshell-git" || "$tok" == "aur/quickshell-git" || "$tok" == "extra/quickshell" ]]; then
            pkgs+=("$qs_spec")
        else
            pkgs+=("$tok")
        fi
    done < <(awk '
        /^paru -S --needed/ { in_list=1; next }
        in_list && /^[[:space:]]*$/ { in_list=0; next }
        in_list {
            gsub(/\\/, "");
            gsub(/^[[:space:]]+|[[:space:]]+$/, "");
            if ($0 != "" && substr($0, 1, 1) != "#") print $0;
        }
    ' "$PAQUETES_FILE")

    local -a already_installed=()
    local -a to_install_repo=()
    local -a to_install_aur=()
    local pkg installed_flag

    for pkg in "${pkgs[@]}"; do
        installed_flag=0
        if [[ "$pkg" == "quickshell" || "$pkg" == "extra/quickshell" ]]; then
            if command -v qs >/dev/null 2>&1 && ! pacman -Qq noctalia-qs >/dev/null 2>&1; then
                installed_flag=1
            fi
        elif [[ "$pkg" == "aur/quickshell-git" ]]; then
            if command -v qs >/dev/null 2>&1 && pacman -Qq quickshell-git >/dev/null 2>&1; then
                installed_flag=1
            fi
        else
            if pacman -Qq "${pkg#*/}" >/dev/null 2>&1; then
                installed_flag=1
            fi
        fi

        if [[ "$installed_flag" -eq 1 ]]; then
            already_installed+=("$pkg")
        elif [[ "$pkg" != aur/* ]] && pacman -Si "$pkg" >/dev/null 2>&1; then
            to_install_repo+=("$pkg")
        else
            to_install_aur+=("$pkg")
        fi
    done

    local noctalia_conflict=0
    if _detect_noctalia_conflict; then
        noctalia_conflict=1
    fi

    local notes_pending=0
    local notes_cur_ver=""
    if pacman -Qq criperto-notes >/dev/null 2>&1; then
        notes_cur_ver="$(pacman -Q criperto-notes 2>/dev/null | awk '{print $2}' | cut -d- -f1 || true)"
    fi
    if _fetch_criperto_notes_release; then
        if [[ -z "$notes_cur_ver" || ( -n "$NOTES_REMOTE_TAG" && "$notes_cur_ver" != "$NOTES_REMOTE_TAG" ) ]]; then
            notes_pending=1
        fi
    fi

    local pending_total=$(( ${#to_install_repo[@]} + ${#to_install_aur[@]} + notes_pending ))
    log_info "Preview → Declarados: ${#pkgs[@]} | Ya instalados: ${#already_installed[@]} | Pendientes: $pending_total"
    if [[ "${#to_install_repo[@]}" -gt 0 ]]; then
        printf "  ${C_BLU}Pacman (${#to_install_repo[@]}):${C_RST} %s\n" "${to_install_repo[*]}"
    fi
    if [[ "${#to_install_aur[@]}" -gt 0 ]]; then
        printf "  ${C_YLW}AUR (${#to_install_aur[@]}):${C_RST}    %s\n" "${to_install_aur[*]}"
    fi
    if [[ "$notes_pending" -eq 1 ]]; then
        printf "  ${C_GRN}GitHub Release:${C_RST} criperto-notes (%s .pkg.tar.zst)\n" "${NOTES_REMOTE_TAG:-última versión}"
    elif [[ -n "$notes_cur_ver" ]]; then
        log_info "GitHub Release: criperto-notes ($notes_cur_ver) ya instalado"
    else
        log_warn "GitHub Release: criperto-notes omitido (sin conexión o release inaccesible)"
    fi
    if [[ "$noctalia_conflict" -eq 1 ]]; then
        log_warn "Conflicto detectado con noctalia-qs; se bloqueará vía IgnorePkg = noctalia-qs"
    fi

    if [[ "$pending_total" -eq 0 && "$noctalia_conflict" -eq 0 ]]; then
        log_ok "Todos los paquetes declarados ya están instalados"
    elif [[ "${TUI_INSTALL_PKGS:-}" == "0" ]]; then
        log_warn "Instalación de paquetes omitida por el usuario"
    elif [[ "${TUI_INSTALL_PKGS:-}" == "1" ]] || confirm "¿Instalar los paquetes pendientes ahora (sin preguntas intermedias ni edición de PKGBUILDs)?"; then
        _init_privilege_escalation || return 1

        local -a ignore_args=()
        if [[ "$noctalia_conflict" -eq 1 ]]; then
            _ensure_pacman_ignorepkg "noctalia-qs"
            if pacman -Qq noctalia-qs >/dev/null 2>&1; then
                log_warn "Se detectó noctalia-qs instalado; removiéndolo para evitar conflicto con quickshell..."
                _sudo pacman -R --noconfirm noctalia-qs || _sudo pacman -Rdd --noconfirm noctalia-qs
            fi
            ignore_args=(--ignore noctalia-qs)
        fi

        if [[ "${#to_install_repo[@]}" -gt 0 ]]; then
            if ! _sudo pacman -S --needed --noconfirm "${ignore_args[@]}" "${to_install_repo[@]}"; then
                if [[ "$QS_PKG_MODE" == "bin" ]] && ! command -v qs >/dev/null 2>&1 && pacman -Si extra/quickshell >/dev/null 2>&1; then
                    log_warn "pacman -S batch falló; reintentando repositorios forzando extra/quickshell..."
                    local -a retry_repo=()
                    local rpkg
                    for rpkg in "${to_install_repo[@]}"; do
                        if [[ "$rpkg" == "quickshell" ]]; then
                            retry_repo+=("extra/quickshell")
                        else
                            retry_repo+=("$rpkg")
                        fi
                    done
                    _sudo pacman -S --needed --noconfirm "${ignore_args[@]}" "${retry_repo[@]}" || \
                        log_warn "pacman devolvió código distinto de cero; verificando críticos..."
                else
                    log_warn "pacman devolvió código distinto de cero; verificando críticos..."
                fi
            fi
        fi

        if [[ "${#to_install_aur[@]}" -gt 0 ]]; then
            _paru_exec -S --needed --noconfirm --skipreview --noprovides "${ignore_args[@]}" "${to_install_aur[@]}" || \
                log_warn "paru devolvió código distinto de cero en algún paquete AUR; verificando paquetes críticos..."
        fi

        _verify_critical_packages
        _install_criperto_notes
        log_ok "Paquetes procesados"
    else
        log_warn "Instalación de paquetes omitida por el usuario"
    fi

    _install_gtk4_live_css
}

# ── Fase 2: Repositorios externos (Quickshell-config & Hyprland-config) ───────
_find_local_repo_fallback() {
    local name="$1"
    for cand in "$HOME_SRC/.config/$name" "$SCRIPT_DIR/$name"; do
        if [[ -d "$cand" ]]; then
            printf '%s\n' "$cand"
            return 0
        fi
    done
    return 1
}

_extract_cripertoshell_only() {
    local src_root="$1"
    local qs_root="$2"
    local src_shell=""

    if [[ -f "$src_root/CripertoShell/shell.qml" ]]; then
        src_shell="$src_root/CripertoShell"
    elif [[ -f "$src_root/shell.qml" ]]; then
        src_shell="$src_root"
    else
        return 1
    fi

    local stage_qs="${qs_root}.staging.$$"
    rm -rf "$stage_qs"
    mkdir -p "$stage_qs/CripertoShell"
    tar -C "$src_shell" --exclude='.git' -cf - . | tar -C "$stage_qs/CripertoShell" --no-same-owner -xf -

    mkdir -p "$qs_root"
    # Limpiar cualquier archivo raíz ajeno a CripertoShell (AGENTS.md, test/, LICENSE, Designs/, .git, etc.)
    (
        shopt -s dotglob nullglob
        for item in "$qs_root/"*; do
            local base
            base="$(basename "$item")"
            [[ "$base" == "CripertoShell" ]] && continue
            rm -rf "$item"
        done
    )
    rm -rf "$qs_root/CripertoShell"
    mv "$stage_qs/CripertoShell" "$qs_root/CripertoShell"
    rm -rf "$stage_qs"
    return 0
}

_deploy_quickshell_clean() {
    local url="$1"
    local dest="$2"
    local local_fallback=""
    local_fallback="$(_find_local_repo_fallback "quickshell" || true)"

    # Proteger workspace de desarrollo cuando ~/.config/quickshell ya es un repo Git
    if [[ -d "$dest/.git" ]]; then
        if [[ "$SKIP_CLONE" -eq 1 ]]; then
            log_info "Quickshell-config (.git dev) omitido por --skip-clone"
            return 0
        fi
        if [[ -n "$(git -C "$dest" status --porcelain 2>/dev/null || true)" ]]; then
            log_warn "Quickshell-config tiene cambios locales sin commitear en $dest; se conserva tal cual (sin overwrite)."
            return 0
        fi
        log_info "Actualizando Quickshell-config dev ($dest) desde origin/$REPO_BRANCH..."
        if GIT_TERMINAL_PROMPT=0 git -C "$dest" pull --ff-only origin "$REPO_BRANCH" 2>/dev/null; then
            log_ok "Quickshell-config actualizado"
        else
            log_warn "No se pudo hacer pull fast-forward en $dest; se conserva estado actual."
        fi
        return 0
    fi

    _snapshot_path ".config/quickshell" "$dest"

    if [[ "$SKIP_CLONE" -eq 1 ]]; then
        if [[ -n "$local_fallback" ]] && _extract_cripertoshell_only "$local_fallback" "$dest"; then
            log_ok "CripertoShell instalado limpio desde copia local ($local_fallback)"
        elif [[ -f "$dest/CripertoShell/shell.qml" ]]; then
            log_info "Quickshell-config omitido por --skip-clone"
        else
            log_fail "No se encontró CripertoShell local con --skip-clone"
            return 1
        fi
        return 0
    fi

    local repo_cache="$XDG_CACHE_HOME/criperto-repos/Quickshell-config"
    local fetched=0
    if command -v git >/dev/null 2>&1; then
        mkdir -p "$(dirname "$repo_cache")"
        if [[ -d "$repo_cache/.git" ]]; then
            log_info "Actualizando caché Quickshell-config ($repo_cache)..."
            if GIT_TERMINAL_PROMPT=0 git -C "$repo_cache" pull --ff-only origin "$REPO_BRANCH" 2>/dev/null; then
                fetched=1
            fi
        fi
        if [[ "$fetched" -eq 0 ]]; then
            rm -rf "$repo_cache"
            log_info "Clonando Quickshell-config ($url) en caché para extraer solo CripertoShell/..."
            if GIT_TERMINAL_PROMPT=0 git clone --depth=1 --branch "$REPO_BRANCH" "$url" "$repo_cache" 2>/dev/null; then
                fetched=1
            fi
        fi
    fi

    if [[ "$fetched" -eq 1 ]] && _extract_cripertoshell_only "$repo_cache" "$dest"; then
        log_ok "CripertoShell desplegado limpio en $dest/CripertoShell (sin AGENTS.md, test/ ni archivos de desarrollo)"
        return 0
    fi

    if [[ -n "$local_fallback" ]] && _extract_cripertoshell_only "$local_fallback" "$dest"; then
        log_warn "No se pudo clonar Quickshell-config desde GitHub; desplegado CripertoShell limpio desde fallback local"
        return 0
    fi

    log_fail "No se pudo clonar Quickshell-config desde GitHub ni desplegar CripertoShell"
    return 1
}

_sync_repo() {
    local url="$1"
    local dest="$2"
    local label="$3"
    local name="$4"
    local local_fallback=""
    local_fallback="$(_find_local_repo_fallback "$name" || true)"

    if [[ "$SKIP_CLONE" -eq 1 ]]; then
        if [[ ! -d "$dest" && -n "$local_fallback" ]]; then
            _snapshot_path ".config/$name" "$dest"
            mkdir -p "$(dirname "$dest")"
            cp -a "$local_fallback" "$dest"
            log_ok "$label instalado desde copia local incluida ($local_fallback)"
        else
            log_info "$label omitido por --skip-clone"
        fi
        return 0
    fi

    if [[ -d "$dest/.git" ]]; then
        if [[ -n "$(git -C "$dest" status --porcelain 2>/dev/null || true)" ]]; then
            log_warn "$label tiene cambios locales sin commitear en $dest; se conserva tal cual (sin overwrite)."
            return 0
        fi
        log_info "Actualizando $label ($dest) desde origin/$REPO_BRANCH..."
        if GIT_TERMINAL_PROMPT=0 git -C "$dest" pull --ff-only origin "$REPO_BRANCH" 2>/dev/null; then
            log_ok "$label actualizado"
        else
            log_warn "No se pudo hacer pull fast-forward en $dest; se conserva estado actual."
        fi
        return 0
    fi

    _snapshot_path ".config/$name" "$dest"

    mkdir -p "$(dirname "$dest")"
    local tmp_clone="${dest}.cloning.$$"
    rm -rf "$tmp_clone"

    log_info "Intentando clonar $label ($url)..."
    if command -v git >/dev/null 2>&1 && GIT_TERMINAL_PROMPT=0 git clone --branch "$REPO_BRANCH" "$url" "$tmp_clone"; then
        if [[ -e "$dest" ]]; then
            local bak="${dest}.bak.$(date +%Y%m%d_%H%M%S)"
            log_warn "$dest existe sin .git; respaldando en $bak"
            mv "$dest" "$bak"
        fi
        mv "$tmp_clone" "$dest"
        log_ok "$label clonado desde GitHub"
        return 0
    fi

    rm -rf "$tmp_clone"
    if [[ -n "$local_fallback" ]]; then
        if [[ -e "$dest" ]]; then
            local bak="${dest}.bak.$(date +%Y%m%d_%H%M%S)"
            log_warn "$dest existe sin .git; respaldando en $bak"
            mv "$dest" "$bak"
        fi
        log_warn "No se pudo clonar $label desde GitHub (repo privado u offline). Usando fallback local: $local_fallback"
        cp -a "$local_fallback" "$dest"
        log_ok "$label desplegado desde fallback local"
        return 0
    fi

    log_fail "No se pudo clonar $label desde GitHub ni se encontró copia local incluida"
    return 1
}

phase_repos() {
    if [[ "$SKIP_CLONE" -eq 1 ]]; then
        log_step "Fase 2: Repositorios (omitido por --skip-clone, verificando fallback local)"
    else
        log_step "Fase 2: Sincronización de CripertoShell y Hyprland-config"
    fi

    _deploy_quickshell_clean "$QUICKSHELL_REPO" "$XDG_CONFIG_HOME/quickshell"
    _sync_repo "$HYPRLAND_REPO" "$XDG_CONFIG_HOME/hypr" "Hyprland-config" "hypr"
}

# ── Fase 2b: Autodetección de monitores, workspaces y teclado para Hyprland ───
_normalize_monitor_rows() {
    awk -F'\t' '
        NF >= 8 {
            name = $1
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", name)
            w = int($2 + 0)
            h = int($3 + 0)
            if (name == "" || w <= 0 || h <= 0) next
            if (tolower(name) ~ /^(headless|noop|writeback)-?/) next
            hz = $4 + 0
            if (hz > 1000) hz = hz / 1000.0
            if (hz <= 0) hz = 60.0
            hz_str = sprintf("%.2f", hz)
            sc = $5 + 0
            if (sc <= 0) sc = 1.0
            sc_str = sprintf("%.4f", sc)
            sub(/0+$/, "", sc_str)
            sub(/\.$/, "", sc_str)
            if (sc_str == "") sc_str = "1"
            x = int($6 + 0)
            y = int($7 + 0)
            pri = (int($8 + 0) == 1) ? 1 : 0
            if (!seen[name]++) {
                printf "%s\t%d\t%d\t%s\t%s\t%d\t%d\t%d\n", name, w, h, hz_str, sc_str, x, y, pri
            }
        }
    '
}

_detect_monitors_hyprctl() {
    command -v hyprctl >/dev/null 2>&1 || return 1
    command -v jq >/dev/null 2>&1 || return 1
    local json
    json="$(hyprctl monitors all -j 2>/dev/null || true)"
    [[ -n "$json" ]] || return 1
    jq -e 'type == "array" and length > 0' >/dev/null 2>&1 <<<"$json" || return 1
    jq -r '
        .[]
        | select((.disabled // false) == false)
        | select((.name // "") != "")
        | [
            .name,
            ((.width // 0) | floor),
            ((.height // 0) | floor),
            (.refreshRate // 60),
            (.scale // 1),
            ((.x // 0) | floor),
            ((.y // 0) | floor),
            (if .focused == true then 1 else 0 end)
          ]
        | @tsv
    ' <<<"$json" 2>/dev/null | _normalize_monitor_rows
}

_detect_monitors_kscreen() {
    command -v kscreen-doctor >/dev/null 2>&1 || return 1
    if command -v jq >/dev/null 2>&1; then
        local json out
        json="$(kscreen-doctor -j 2>/dev/null || true)"
        if [[ -n "$json" ]] && jq -e '.outputs | type == "array"' >/dev/null 2>&1 <<<"$json"; then
            out="$(jq -r '
                (.outputs | map(select((.connected // false) == true and (.enabled // true) == true))) as $active
                | (if ($active | length) > 0 then $active else (.outputs | map(select((.connected // false) == true))) end)
                | .[]
                | select((.name // "") != "")
                | . as $o
                | (($o.currentModeId // ($o.preferredModes[0]? // "")) | tostring) as $cid
                | (
                    ($o.modes // [] | map(select((.id | tostring) == $cid)) | .[0])
                    // ($o.modes // [] | .[0])
                    // {}
                  ) as $m
                | [
                    $o.name,
                    (($m.size.width // 0) | floor),
                    (($m.size.height // 0) | floor),
                    ($m.refreshRate // 60),
                    ($o.scale // 1),
                    (($o.pos.x // 0) | floor),
                    (($o.pos.y // 0) | floor),
                    (if ($o.priority // 0) == 1 then 1 else 0 end)
                  ]
                | @tsv
            ' <<<"$json" 2>/dev/null | _normalize_monitor_rows || true)"
            if [[ -n "$out" ]]; then
                printf '%s\n' "$out"
                return 0
            fi
        fi
    fi

    local text
    text="$(LC_ALL=C kscreen-doctor -o 2>/dev/null || true)"
    [[ -n "$text" ]] || return 1
    awk '
        function reset_mon() {
            name=""; conn=0; en=0; pri=0; sc=1; x=0; y=0; has_pos=0; next_x_used=0
            cur_w=0; cur_h=0; cur_hz=0
            pref_w=0; pref_h=0; pref_hz=0
            first_w=0; first_h=0; first_hz=0
            geo_w=0; geo_h=0
        }
        function flush_mon(    w, h, hz) {
            if (name == "" || !conn || !en) return
            w = cur_w; h = cur_h; hz = cur_hz
            if (w <= 0) { w = pref_w; h = pref_h; hz = pref_hz }
            if (w <= 0) { w = first_w; h = first_h; hz = first_hz }
            if (w <= 0) { w = geo_w; h = geo_h; hz = 60 }
            if (w <= 0 || h <= 0) return
            if (!has_pos) { x = seq_x; y = 0; seq_x += w }
            else if (x + w > seq_x) { seq_x = x + w }
            printf "%s\t%d\t%d\t%s\t%s\t%d\t%d\t%d\n", name, w, h, hz, sc, x, y, pri
        }
        BEGIN { reset_mon(); seq_x = 0 }
        {
            gsub(/\033\[[0-9;]*[A-Za-z]/, "")
        }
        /^[[:space:]]*Output:[[:space:]]+/ {
            flush_mon()
            reset_mon()
            name = $3
            if ($0 ~ /(^|[[:space:]])connected([[:space:]]|$)/) conn = 1
            if ($0 ~ /(^|[[:space:]])enabled([[:space:]]|$)/) en = 1
            if ($0 ~ /(^|[[:space:]])priority[[:space:]]+1([[:space:]]|$)/) pri = 1
            next
        }
        {
            if ($0 ~ /^[[:space:]]*Geometry:[[:space:]]*/) {
                line = $0
                sub(/^[[:space:]]*Geometry:[[:space:]]*/, "", line)
                if (match(line, /^(-?[0-9]+),(-?[0-9]+)[[:space:]]+([0-9]+)x([0-9]+)/, m)) {
                    x = m[1] + 0; y = m[2] + 0; geo_w = m[3] + 0; geo_h = m[4] + 0; has_pos = 1
                }
            } else if ($0 ~ /^[[:space:]]*Scale:[[:space:]]*/) {
                sc = $2 + 0
            }
            for (i = 1; i <= NF; i++) {
                tok = $i
                if (tok ~ /^[0-9]+:[0-9]+x[0-9]+@[0-9.]+[*!]*$/) {
                    is_cur = (tok ~ /\*/)
                    is_pref = (tok ~ /!/)
                    sub(/^[0-9]+:/, "", tok)
                    sub(/[*!]+$/, "", tok)
                    split(tok, a, /[@x]/)
                    mw = a[1] + 0; mh = a[2] + 0; mhz = a[3] + 0
                    if (is_cur && cur_w == 0) { cur_w = mw; cur_h = mh; cur_hz = mhz }
                    if (is_pref && pref_w == 0) { pref_w = mw; pref_h = mh; pref_hz = mhz }
                    if (first_w == 0) { first_w = mw; first_h = mh; first_hz = mhz }
                }
            }
        }
        END { flush_mon() }
    ' <<<"$text" | _normalize_monitor_rows
}

_detect_monitors_wlr_randr() {
    command -v wlr-randr >/dev/null 2>&1 || return 1
    if command -v jq >/dev/null 2>&1; then
        local json out
        json="$(wlr-randr --json 2>/dev/null || true)"
        if [[ -n "$json" ]] && jq -e 'type == "array" and length > 0' >/dev/null 2>&1 <<<"$json"; then
            out="$(jq -r '
                .[]
                | select((.enabled // true) == true and (.name // "") != "")
                | (
                    (.current_mode // null)
                    // (.modes // [] | map(select(.current == true)) | .[0])
                    // (.modes // [] | map(select(.preferred == true)) | .[0])
                    // (.modes // [] | .[0])
                    // {}
                  ) as $m
                | [
                    .name,
                    (($m.width // 0) | floor),
                    (($m.height // 0) | floor),
                    ($m.refresh // 60),
                    (.scale // 1),
                    ((.position.x // .rect.x // 0) | floor),
                    ((.position.y // .rect.y // 0) | floor),
                    0
                  ]
                | @tsv
            ' <<<"$json" 2>/dev/null | _normalize_monitor_rows || true)"
            if [[ -n "$out" ]]; then
                printf '%s\n' "$out"
                return 0
            fi
        fi
    fi

    local text
    text="$(LC_ALL=C wlr-randr 2>/dev/null || true)"
    [[ -n "$text" ]] || return 1
    awk '
        function reset_mon() {
            name=""; en=1; sc=1; x=0; y=0
            cur_w=0; cur_h=0; cur_hz=0
            pref_w=0; pref_h=0; pref_hz=0
            first_w=0; first_h=0; first_hz=0
        }
        function flush_mon(    w, h, hz) {
            if (name == "" || !en) return
            w = cur_w; h = cur_h; hz = cur_hz
            if (w <= 0) { w = pref_w; h = pref_h; hz = pref_hz }
            if (w <= 0) { w = first_w; h = first_h; hz = first_hz }
            if (w <= 0 || h <= 0) return
            printf "%s\t%d\t%d\t%s\t%s\t%d\t%d\t0\n", name, w, h, hz, sc, x, y
        }
        BEGIN { reset_mon() }
        /^[^[:space:]]/ {
            flush_mon()
            reset_mon()
            name = $1
            next
        }
        /^[[:space:]]+Enabled:[[:space:]]*no/ { en = 0; next }
        /^[[:space:]]+Position:[[:space:]]*/ {
            line = $0
            sub(/^[[:space:]]*Position:[[:space:]]*/, "", line)
            if (match(line, /^(-?[0-9]+),(-?[0-9]+)/, m)) {
                x = m[1] + 0; y = m[2] + 0
            }
            next
        }
        /^[[:space:]]+Scale:[[:space:]]*/ { sc = $2 + 0; next }
        /^[[:space:]]+[0-9]+x[0-9]+[[:space:]]+px,[[:space:]]*[0-9.]+[[:space:]]*Hz/ {
            if (match($0, /([0-9]+)x([0-9]+)[[:space:]]+px,[[:space:]]*([0-9.]+)[[:space:]]*Hz/, m)) {
                mw = m[1] + 0; mh = m[2] + 0; mhz = m[3] + 0
                if ($0 ~ /current/ && cur_w == 0) { cur_w = mw; cur_h = mh; cur_hz = mhz }
                if ($0 ~ /preferred/ && pref_w == 0) { pref_w = mw; pref_h = mh; pref_hz = mhz }
                if (first_w == 0) { first_w = mw; first_h = mh; first_hz = mhz }
            }
        }
        END { flush_mon() }
    ' <<<"$text" | _normalize_monitor_rows
}

_detect_monitors_xrandr() {
    command -v xrandr >/dev/null 2>&1 || return 1
    [[ -n "${DISPLAY:-}" ]] || return 1
    local text
    text="$(LC_ALL=C xrandr --query 2>/dev/null || true)"
    [[ -n "$text" ]] || return 1
    awk '
        function reset_mon() {
            active=0; skip=0; name=""; pri=0; has_pos=0; x=0; y=0; hdr_w=0; hdr_h=0
            cur_w=0; cur_h=0; cur_hz=0
            pref_w=0; pref_h=0; pref_hz=0
            first_w=0; first_h=0; first_hz=0
        }
        function flush_mon(    w, h, hz) {
            if (!active || skip || name == "") return
            w = cur_w; h = cur_h; hz = cur_hz
            if (w <= 0) { w = pref_w; h = pref_h; hz = pref_hz }
            if (w <= 0) { w = first_w; h = first_h; hz = first_hz }
            if (w <= 0) { w = hdr_w; h = hdr_h; hz = 60.0 }
            if (w <= 0 || h <= 0) return
            if (!has_pos) { x = seq_x; y = 0; seq_x += w }
            else if (x + w > seq_x) { seq_x = x + w }
            printf "%s\t%d\t%d\t%s\t1\t%d\t%d\t%d\n", name, w, h, hz, x, y, pri
        }
        BEGIN { reset_mon(); seq_x = 0 }
        /^Screen[[:space:]]/ { next }
        /^[^[:space:]]+[[:space:]]+(dis)?connected/ {
            flush_mon()
            reset_mon()
            if ($2 != "connected") next
            active = 1
            name = $1
            if (toupper(name) ~ /^XWAYLAND/) { skip = 1; next }
            if ($0 ~ /[[:space:]]primary([[:space:]]|$)/) pri = 1
            for (i = 3; i <= NF; i++) {
                if (match($i, /^([0-9]+)x([0-9]+)\+(-?[0-9]+)\+(-?[0-9]+)$/, m)) {
                    hdr_w = m[1] + 0; hdr_h = m[2] + 0; x = m[3] + 0; y = m[4] + 0; has_pos = 1
                    break
                }
            }
            next
        }
        active && !skip && /^[[:space:]]+[0-9]+x[0-9]+[[:space:]]/ {
            res = $1
            sub(/[^0-9x].*$/, "", res)
            split(res, dm, "x")
            mw = dm[1] + 0; mh = dm[2] + 0
            if (mw <= 0 || mh <= 0) next
            for (i = 2; i <= NF; i++) {
                tok = $i
                if (tok ~ /^[0-9]+(\.[0-9]+)?/) {
                    r = tok
                    gsub(/[^0-9.]/, "", r)
                    is_cur = (tok ~ /\*/)
                    is_pref = (tok ~ /\+/)
                    while (i + 1 <= NF && $(i + 1) ~ /^[*+]+$/) {
                        i++
                        if ($i ~ /\*/) is_cur = 1
                        if ($i ~ /\+/) is_pref = 1
                    }
                    if (is_cur && cur_w == 0) { cur_w = mw; cur_h = mh; cur_hz = r + 0 }
                    if (is_pref && pref_w == 0) { pref_w = mw; pref_h = mh; pref_hz = r + 0 }
                    if (first_w == 0) { first_w = mw; first_h = mh; first_hz = r + 0 }
                }
            }
        }
        END { flush_mon() }
    ' <<<"$text" | _normalize_monitor_rows
}

_detect_monitors_drm() {
    local drm_dir="${DRM_SYS_DIR:-/sys/class/drm}"
    local next_x=0
    local found_any=0
    local conn base name status mode_line w h
    shopt -s nullglob
    for conn in "$drm_dir"/card*-*; do
        [[ -f "$conn/status" ]] || continue
        status="$(<"$conn/status")"
        [[ "$status" == "connected" ]] || continue
        base="$(basename "$conn")"
        if [[ "$base" =~ ^card[0-9]+-(.+)$ ]]; then
            name="${BASH_REMATCH[1]}"
        else
            continue
        fi
        w=1920
        h=1080
        if [[ -s "$conn/modes" ]]; then
            mode_line="$(head -n1 "$conn/modes" 2>/dev/null || true)"
            if [[ "$mode_line" =~ ^([0-9]+)x([0-9]+) ]]; then
                w="${BASH_REMATCH[1]}"
                h="${BASH_REMATCH[2]}"
            fi
        fi
        printf "%s\t%d\t%d\t60.00\t1\t%d\t0\t0\n" "$name" "$w" "$h" "$next_x"
        next_x=$((next_x + w))
        found_any=1
    done | _normalize_monitor_rows
    shopt -u nullglob
    [[ "$found_any" -eq 1 ]]
}

_detect_monitors() {
    local out=""
    local backend
    for backend in hyprctl kscreen wlr_randr xrandr drm; do
        out="$("_detect_monitors_${backend}" || true)"
        if [[ -n "$out" ]]; then
            DETECTED_MON_BACKEND="$backend"
            printf '%s\n' "$out"
            return 0
        fi
    done
    return 1
}

_backup_and_replace_lua() {
    local tmp_src="$1"
    local dest="$2"
    if [[ -s "$dest" ]]; then
        if ! diff -q <(grep -v '^-- ' "$dest" || true) <(grep -v '^-- ' "$tmp_src" || true) >/dev/null 2>&1; then
            local bak="${dest}.bak.$(date +%Y%m%d_%H%M%S)"
            cp -a "$dest" "$bak"
            log_info "Respaldo de $(basename "$dest") guardado en $bak"
        fi
    fi
    mv -f "$tmp_src" "$dest"
}

_configure_hypr_monitors_and_workspaces() {
    log_step "Configurando monitores y workspaces para Hyprland"
    local hypr_dir="$XDG_CONFIG_HOME/hypr"
    mkdir -p "$hypr_dir"

    DETECTED_MON_BACKEND=""
    local tmp_raw
    tmp_raw="$(mktemp)"
    _detect_monitors >"$tmp_raw" || true
    if [[ ! -s "$tmp_raw" ]]; then
        rm -f "$tmp_raw"
        log_warn "No se detectaron monitores conectados; se conserva monitors.lua/workspaces.lua actual"
        return 0
    fi

    local -a mons=()
    while IFS= read -r line; do
        [[ -n "$line" ]] && mons+=("$line")
    done <"$tmp_raw"
    rm -f "$tmp_raw"

    local count="${#mons[@]}"
    if [[ "$count" -eq 0 ]]; then
        log_warn "Lista de monitores vacía; se conserva configuración actual"
        return 0
    fi
    log_info "Monitores detectados vía '${DETECTED_MON_BACKEND:-desconocido}': $count"

    local primary_count=0
    local primary_idx=0
    local i
    for ((i = 0; i < count; i++)); do
        local _n _w _h _hz _sc _x _y _pri
        IFS=$'\t' read -r _n _w _h _hz _sc _x _y _pri <<<"${mons[$i]}"
        if [[ "$_pri" -eq 1 ]]; then
            primary_count=$((primary_count + 1))
            primary_idx="$i"
        fi
    done

    if [[ -n "${TUI_PRIMARY_MON_IDX:-}" && "${TUI_PRIMARY_MON_IDX:-}" =~ ^[0-9]+$ ]] && [[ "$TUI_PRIMARY_MON_IDX" -lt "$count" ]]; then
        primary_idx="$TUI_PRIMARY_MON_IDX"
    elif [[ "$count" -gt 1 && "$primary_count" -ne 1 ]]; then
        primary_idx=0
        if [[ "$AUTO_YES" -eq 0 && "${TUI_ACTIVE:-0}" -eq 0 && -t 0 ]]; then
            printf "  Se detectaron %d monitores sin primario único:\n" "$count"
            for ((i = 0; i < count; i++)); do
                local _n _w _h _hz _sc _x _y _pri
                IFS=$'\t' read -r _n _w _h _hz _sc _x _y _pri <<<"${mons[$i]}"
                printf "    %d) %s (%sx%s@%s, pos %sx%s, scale %s)\n" "$((i + 1))" "$_n" "$_w" "$_h" "$_hz" "$_x" "$_y" "$_sc"
            done
            local choice=""
            read -r -p "  Seleccioná el monitor principal [1-$count] (default 1): " choice || true
            if [[ "$choice" =~ ^[0-9]+$ ]] && [[ "$choice" -ge 1 && "$choice" -le "$count" ]]; then
                primary_idx=$((choice - 1))
            fi
        fi
    elif [[ "$count" -eq 1 ]]; then
        primary_idx=0
    fi

    local -a ordered=()
    ordered+=("${mons[$primary_idx]}")
    for ((i = 0; i < count; i++)); do
        [[ "$i" -eq "$primary_idx" ]] && continue
        ordered+=("${mons[$i]}")
    done

    local ts
    ts="$(date '+%Y-%m-%d %H:%M:%S')"
    local tmp_mon tmp_ws
    tmp_mon="$(mktemp)"
    tmp_ws="$(mktemp)"

    {
        printf -- "-- Auto-generated by CripertoOS setup.sh on %s. Editá manual con cuidado.\n" "$ts"
        for row in "${ordered[@]}"; do
            local name w h hz sc x y pri
            IFS=$'\t' read -r name w h hz sc x y pri <<<"$row"
            printf "hl.monitor({\n"
            printf "    output    = \"%s\",\n" "$name"
            printf "    mode      = \"%sx%s@%s\",\n" "$w" "$h" "$hz"
            printf "    position  = \"%sx%s\",\n" "$x" "$y"
            printf "    scale     = %s,\n" "$sc"
            printf "})\n"
        done
    } >"$tmp_mon"

    {
        printf -- "-- Auto-generated by CripertoOS setup.sh on %s.\n" "$ts"
        local m w_idx ws_num name w h hz sc x y pri
        for ((m = 0; m < count; m++)); do
            IFS=$'\t' read -r name w h hz sc x y pri <<<"${ordered[$m]}"
            for ((w_idx = 1; w_idx <= 10; w_idx++)); do
                ws_num=$((m * 10 + w_idx))
                if [[ "$w_idx" -eq 1 ]]; then
                    printf "hl.workspace_rule({ workspace = \"%d\", monitor = \"%s\", default = true })\n" "$ws_num" "$name"
                else
                    printf "hl.workspace_rule({ workspace = \"%d\", monitor = \"%s\" })\n" "$ws_num" "$name"
                fi
            done
        done
        for ((w_idx = 1; w_idx <= 10; w_idx++)); do
            ws_num=$((count * 10 + w_idx))
            if [[ "$w_idx" -eq 1 ]]; then
                printf "hl.workspace_rule({ workspace = \"%d\", monitor = \"FALLBACK\", default = true })\n" "$ws_num"
            else
                printf "hl.workspace_rule({ workspace = \"%d\", monitor = \"FALLBACK\" })\n" "$ws_num"
            fi
        done
    } >"$tmp_ws"

    _backup_and_replace_lua "$tmp_mon" "$hypr_dir/monitors.lua"
    _backup_and_replace_lua "$tmp_ws"  "$hypr_dir/workspaces.lua"
    log_ok "Generado $hypr_dir/monitors.lua y $hypr_dir/workspaces.lua ($count monitor(es))"
}

_reorder_layouts_active_first() {
    local layouts_csv="$1"
    local variants_csv="$2"
    local active_idx="${3:-0}"
    awk -v lstr="$layouts_csv" -v vstr="$variants_csv" -v idx="$active_idx" '
        BEGIN {
            nl = split(lstr, raw_l, ",")
            nv = split(vstr, raw_v, ",")
            n = 0
            for (i = 1; i <= nl; i++) {
                l = raw_l[i]
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", l)
                if (l == "") continue
                n++
                L[n] = l
                v = (i <= nv) ? raw_v[i] : ""
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
                V[n] = v
            }
            if (n == 0) exit 1
            a = int(idx + 0) + 1
            if (a < 1 || a > n) a = 1
            out_l = L[a]; out_v = V[a]
            has_v = (V[a] != "") ? 1 : 0
            for (i = 1; i <= n; i++) {
                if (i == a) continue
                out_l = out_l "," L[i]
                out_v = out_v "," V[i]
                if (V[i] != "") has_v = 1
            }
            if (!has_v) out_v = ""
            printf "%s|%s\n", out_l, out_v
        }
    '
}

_map_vconsole_to_xkb() {
    local km="${1:-}"
    km="${km%\"}"
    km="${km#\"}"
    km="${km%\'}"
    km="${km#\'}"
    km="${km##*/}"
    km="${km%.map*}"
    [[ -z "$km" || "$km" == "(unset)" ]] && return 1

    case "$km" in
        la-latin1|la-*|latam)      printf "latam|\n" ;;
        es|es-*)                   printf "es|\n" ;;
        us-intl|us-acentos)        printf "us|intl\n" ;;
        us|us-*|ansi-us|qwerty)    printf "us|\n" ;;
        br-abnt2|br-abnt|br-latin*|br) printf "br|\n" ;;
        de_CH*|sg*)                printf "ch|de\n" ;;
        fr_CH*)                    printf "ch|fr\n" ;;
        de|de-*)                   printf "de|\n" ;;
        fr|fr-*)                   printf "fr|\n" ;;
        it|it2|it-*)               printf "it|\n" ;;
        pt|pt-*)                   printf "pt|\n" ;;
        uk|gb|gb-*)                printf "gb|\n" ;;
        cf|fr_CA)                  printf "ca|fr\n" ;;
        ca|ca-*)                   printf "ca|\n" ;;
        ru|ru*)                    printf "ru|\n" ;;
        pl|pl*)                    printf "pl|\n" ;;
        cz|cz*)                    printf "cz|\n" ;;
        tr|tr*|trq)                printf "tr|\n" ;;
        jp|jp*)                    printf "jp|\n" ;;
        dk|dk-*)                   printf "dk|\n" ;;
        no|no-*)                   printf "no|\n" ;;
        se|se-*|sv-latin1)         printf "se|\n" ;;
        fi|fi-*)                   printf "fi|\n" ;;
        nl|nl*)                    printf "nl|\n" ;;
        be|be-*)                   printf "be|\n" ;;
        hu|hu*)                    printf "hu|\n" ;;
        ro|ro*)                    printf "ro|\n" ;;
        ua|ua*)                    printf "ua|\n" ;;
        is|is-*)                   printf "is|\n" ;;
        croat)                     printf "hr|\n" ;;
        slovene)                   printf "si|\n" ;;
        et)                        printf "ee|\n" ;;
        bg*)                       printf "bg|\n" ;;
        *)
            if [[ "$km" =~ ^[a-z]{2}$ ]]; then
                printf "%s|\n" "$km"
            else
                return 1
            fi
            ;;
    esac
}

_detect_kbd_hyprctl() {
    command -v hyprctl >/dev/null 2>&1 || return 1
    command -v jq >/dev/null 2>&1 || return 1
    local json line lay var idx
    json="$(hyprctl devices -j 2>/dev/null || true)"
    [[ -n "$json" ]] || return 1
    line="$(jq -r '
        (.keyboards // [])
        | (map(select(.main == true and (.layout // "") != "")) | .[0])
          // (map(select((.layout // "") != "")) | .[0])
          // empty
        | [(.layout // ""), (.variant // ""), ((.active_layout_index // 0) | tostring)]
        | join("|")
    ' <<<"$json" 2>/dev/null || true)"
    [[ -n "$line" ]] || return 1
    IFS='|' read -r lay var idx <<<"$line"
    [[ -n "$lay" ]] || return 1
    _reorder_layouts_active_first "$lay" "$var" "${idx:-0}"
}

_detect_kbd_setxkbmap() {
    command -v setxkbmap >/dev/null 2>&1 || return 1
    [[ -n "${DISPLAY:-}" ]] || return 1
    local out
    out="$(LC_ALL=C setxkbmap -query 2>&1 || true)"
    [[ -n "$out" ]] || return 1
    if [[ -n "${WAYLAND_DISPLAY:-}" && "$out" == *"Xwayland"* ]]; then
        return 1
    fi
    local lay var
    lay="$(awk -F: '/^layout:/ { gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit }' <<<"$out")"
    var="$(awk -F: '/^variant:/ { gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit }' <<<"$out")"
    [[ -n "$lay" ]] || return 1
    _reorder_layouts_active_first "$lay" "$var" 0
}

_parse_gsettings_xkb_list() {
    awk '
        {
            s = $0
            out = ""
            while (match(s, /[\x27"]xkb[\x27"][[:space:]]*,[[:space:]]*[\x27"]([^\x27"]+)[\x27"]/, m)) {
                out = (out == "" ? m[1] : out "|" m[1])
                s = substr(s, RSTART + RLENGTH)
            }
            if (out != "") print out
        }
    '
}

_detect_kbd_gsettings() {
    command -v gsettings >/dev/null 2>&1 || return 1
    local src mru items active_spec
    src="$(gsettings get org.gnome.desktop.input-sources sources 2>/dev/null || true)"
    [[ -n "$src" ]] || return 1
    items="$(_parse_gsettings_xkb_list <<<"$src")"
    [[ -n "$items" ]] || return 1

    mru="$(gsettings get org.gnome.desktop.input-sources mru-sources 2>/dev/null || true)"
    active_spec="$(_parse_gsettings_xkb_list <<<"$mru" | cut -d'|' -f1)"

    awk -v items="$items" -v active="$active_spec" '
        BEGIN {
            n = split(items, arr, "|")
            if (n == 0) exit 1
            a = 1
            if (active != "") {
                for (i = 1; i <= n; i++) {
                    if (arr[i] == active) { a = i; break }
                }
            }
            has_v = 0
            for (i = 1; i <= n; i++) {
                sp = arr[i]
                pos = index(sp, "+")
                if (pos > 0) {
                    L[i] = substr(sp, 1, pos - 1)
                    V[i] = substr(sp, pos + 1)
                } else {
                    L[i] = sp
                    V[i] = ""
                }
            }
            out_l = L[a]; out_v = V[a]
            if (V[a] != "") has_v = 1
            for (i = 1; i <= n; i++) {
                if (i == a) continue
                out_l = out_l "," L[i]
                out_v = out_v "," V[i]
                if (V[i] != "") has_v = 1
            }
            if (!has_v) out_v = ""
            printf "%s|%s\n", out_l, out_v
        }
    '
}

_detect_kbd_kxkbrc() {
    local kfile="${KXKBRC_FILE:-$XDG_CONFIG_HOME/kxkbrc}"
    [[ -f "$kfile" ]] || kfile="$HOME/.config/kxkbrc"
    [[ -f "$kfile" ]] || return 1

    local parsed
    parsed="$(awk -F= '
        BEGIN { in_sec=0; use=""; lay=""; var="" }
        /^[[:space:]]*\[/ {
            in_sec = ($0 ~ /^[[:space:]]*\[Layout\][[:space:]]*$/) ? 1 : 0
            next
        }
        in_sec && /^[[:space:]]*Use[[:space:]]*=/ {
            use = $2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", use)
        }
        in_sec && /^[[:space:]]*LayoutList[[:space:]]*=/ {
            lay = $2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", lay)
        }
        in_sec && /^[[:space:]]*VariantList[[:space:]]*=/ {
            var = $2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", var)
        }
        END {
            if (tolower(use) ~ /^(false|0|no)$/) exit 1
            if (lay == "") exit 1
            printf "%s|%s\n", lay, var
        }
    ' "$kfile" || true)"
    [[ -n "$parsed" ]] || return 1
    local lay var
    IFS='|' read -r lay var <<<"$parsed"
    _reorder_layouts_active_first "$lay" "$var" 0
}

_detect_kbd_localectl() {
    command -v localectl >/dev/null 2>&1 || return 1
    local out
    out="$(LC_ALL=C localectl status 2>/dev/null || true)"
    [[ -n "$out" ]] || return 1
    local lay var vc
    lay="$(awk -F: '/X11 Layout:/ { gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit }' <<<"$out")"
    var="$(awk -F: '/X11 Variant:/ { gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit }' <<<"$out")"
    [[ "$lay" == "(unset)" ]] && lay=""
    [[ "$var" == "(unset)" ]] && var=""
    if [[ -n "$lay" ]]; then
        _reorder_layouts_active_first "$lay" "$var" 0
        return $?
    fi
    vc="$(awk -F: '/VC Keymap:/ { gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit }' <<<"$out")"
    _map_vconsole_to_xkb "$vc"
}

_detect_kbd_xorg_conf() {
    local xconf="${XORG_KBD_CONF:-/etc/X11/xorg.conf.d/00-keyboard.conf}"
    [[ -f "$xconf" ]] || return 1
    local parsed
    parsed="$(awk '
        {
            if (match(tolower($0), /^[[:space:]]*option[[:space:]]+["\x27]xkblayout["\x27][[:space:]]+["\x27]([^"\x27]+)["\x27]/)) {
                line = $0
                sub(/^[[:space:]]*[Oo]ption[[:space:]]+["\x27][Xx][Kk][Bb][Ll]ayout["\x27][[:space:]]+["\x27]/, "", line)
                sub(/["\x27].*$/, "", line)
                lay = line
            }
            if (match(tolower($0), /^[[:space:]]*option[[:space:]]+["\x27]xkbvariant["\x27][[:space:]]+["\x27]([^"\x27]*)["\x27]/)) {
                line = $0
                sub(/^[[:space:]]*[Oo]ption[[:space:]]+["\x27][Xx][Kk][Bb][Vv]ariant["\x27][[:space:]]+["\x27]/, "", line)
                sub(/["\x27].*$/, "", line)
                var = line
            }
        }
        END {
            if (lay == "") exit 1
            printf "%s|%s\n", lay, var
        }
    ' "$xconf" || true)"
    [[ -n "$parsed" ]] || return 1
    local lay var
    IFS='|' read -r lay var <<<"$parsed"
    _reorder_layouts_active_first "$lay" "$var" 0
}

_detect_kbd_vconsole() {
    local vconf="${VCONSOLE_CONF:-/etc/vconsole.conf}"
    [[ -f "$vconf" ]] || return 1
    local lay="" var="" keymap=""
    lay="$(awk -F= '/^[[:space:]]*XKBLAYOUT[[:space:]]*=/ { v=$2; gsub(/^[[:space:]\x27"]+|[[:space:]\x27"]+$/, "", v); print v; exit }' "$vconf")"
    var="$(awk -F= '/^[[:space:]]*XKBVARIANT[[:space:]]*=/ { v=$2; gsub(/^[[:space:]\x27"]+|[[:space:]\x27"]+$/, "", v); print v; exit }' "$vconf")"
    if [[ -n "$lay" ]]; then
        _reorder_layouts_active_first "$lay" "$var" 0
        return $?
    fi
    keymap="$(awk -F= '/^[[:space:]]*KEYMAP[[:space:]]*=/ { v=$2; gsub(/^[[:space:]\x27"]+|[[:space:]\x27"]+$/, "", v); print v; exit }' "$vconf")"
    _map_vconsole_to_xkb "$keymap"
}

_detect_keyboard_layout() {
    local -a order=(hyprctl setxkbmap gsettings kxkbrc localectl xorg_conf vconsole)
    if [[ "${XDG_CURRENT_DESKTOP:-}" == *KDE* || "${XDG_CURRENT_DESKTOP:-}" == *Plasma* || "${KDE_FULL_SESSION:-}" == "true" ]]; then
        order=(hyprctl setxkbmap kxkbrc gsettings localectl xorg_conf vconsole)
    fi
    local src res
    for src in "${order[@]}"; do
        res="$("_detect_kbd_${src}" || true)"
        if [[ -n "$res" ]]; then
            DETECTED_KBD_BACKEND="$src"
            printf '%s\n' "$res"
            return 0
        fi
    done
    return 1
}

_configure_hypr_input_layout() {
    log_step "Detectando distribución de teclado para Hyprland"
    local input_lua="$XDG_CONFIG_HOME/hypr/input.lua"
    if [[ ! -f "$input_lua" ]]; then
        log_warn "No se encontró $input_lua; omitiendo actualización de teclado"
        return 0
    fi

    DETECTED_KBD_BACKEND=""
    local tmp_kbd detected lay var
    tmp_kbd="$(mktemp)"
    _detect_keyboard_layout >"$tmp_kbd" || true
    detected="$(<"$tmp_kbd")"
    rm -f "$tmp_kbd"
    if [[ -z "$detected" ]]; then
        log_warn "No se pudo detectar distribución de teclado; se conserva $input_lua sin cambios"
        return 0
    fi
    IFS='|' read -r lay var <<<"$detected"
    if [[ -z "$lay" ]]; then
        log_warn "Layout de teclado vacío; se conserva $input_lua sin cambios"
        return 0
    fi

    local cur_lay cur_var
    cur_lay="$(awk -F'"' '/^[[:space:]]*kb_layout[[:space:]]*=/ { print $2; exit }' "$input_lua")"
    cur_var="$(awk -F'"' '/^[[:space:]]*kb_variant[[:space:]]*=/ { print $2; exit }' "$input_lua")"
    if [[ "$cur_lay" == "$lay" && "$cur_var" == "$var" ]]; then
        log_ok "input.lua ya coincide con teclado detectado (${DETECTED_KBD_BACKEND}): kb_layout=\"$lay\" kb_variant=\"$var\""
        return 0
    fi

    local tmp
    tmp="$(mktemp)"
    awk -v lay="$lay" -v var="$var" '
        BEGIN { done_lay=0; done_var=0 }
        !done_lay && /^[[:space:]]*kb_layout[[:space:]]*=/ {
            sub(/["\x27][^"\x27]*["\x27]/, "\"" lay "\"")
            print
            done_lay = 1
            next
        }
        !done_var && /^[[:space:]]*kb_variant[[:space:]]*=/ {
            sub(/["\x27][^"\x27]*["\x27]/, "\"" var "\"")
            print
            done_var = 1
            next
        }
        { print }
    ' "$input_lua" >"$tmp"
    mv -f "$tmp" "$input_lua"
    log_ok "Teclado actualizado en input.lua (${DETECTED_KBD_BACKEND}): kb_layout=\"$lay\" kb_variant=\"$var\""
}

# ── Fase 3: Dotfiles genéricos y symlinks dinámicos ───────────────────────────
phase_dotfiles() {
    log_step "Fase 3: Dotfiles genéricos en $HOME"
    if [[ ! -d "$HOME_SRC" ]]; then
        log_fail "No se encontró $HOME_SRC"
        return 1
    fi

    mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$HOME/.local/bin"

    # Registrar estado previo único en baseline/ + manifest.tsv para --uninstall reversible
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
    _snapshot_path ".config/cripertoshell" "$XDG_CONFIG_HOME/cripertoshell"
    _snapshot_path ".gtkrc-2.0" "$HOME/.gtkrc-2.0"
    _snapshot_path ".local/share/themes/CripertoGTK" "$XDG_DATA_HOME/themes/CripertoGTK"
    _snapshot_path ".local/share/themes/CripertoBridge" "$XDG_DATA_HOME/themes/CripertoBridge"
    for cli in qs-helper qs-reload qs-slurp; do
        _snapshot_path ".local/bin/$cli" "$HOME/.local/bin/$cli"
    done

    # Respaldar dotfiles críticos si ya existen y no son symlinks del instalador
    local backup_dir="$HOME/.config-backup-$(date +%Y%m%d_%H%M%S)"
    local backed_up=0
    for rel in .config/fastfetch .config/kitty .config/Kvantum .config/qt5ct .config/qt6ct .config/gtk-3.0 .config/gtk-4.0 .config/matugen .config/wal; do
        if [[ -e "$HOME/$rel" ]]; then
            if [[ "$backed_up" -eq 0 ]]; then
                mkdir -p "$backup_dir"
                backed_up=1
            fi
            mkdir -p "$(dirname "$backup_dir/$rel")"
            cp -a "$HOME/$rel" "$backup_dir/$rel"
        fi
    done
    [[ "$backed_up" -eq 1 ]] && log_info "Respaldo previo guardado en $backup_dir"

    # Copiar árbol genérico OS/home -> $HOME (omitir quickshell y hypr porque los gestiona phase_repos)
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

    # Construir qs-helper y preparar CripertoShell si existe
    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    if [[ -x "$qs_dir/scripts/build-helper.sh" ]]; then
        if command -v cargo >/dev/null 2>&1; then
            log_info "Compilando qs-helper (build-helper.sh)..."
            "$qs_dir/scripts/build-helper.sh" >/dev/null || log_warn "Falló build-helper.sh"
        else
            log_warn "'cargo' no encontrado; omitiendo compilación de qs-helper"
        fi
    fi

    # Sembrar preset editable localizado de lockscreen si aún no hay presets de usuario
    if [[ -f "$qs_dir/scripts/seed-lockscreen-presets.sh" ]]; then
        chmod +x "$qs_dir/scripts/seed-lockscreen-presets.sh" 2>/dev/null || true
        "$qs_dir/scripts/seed-lockscreen-presets.sh" "$qs_dir" "$XDG_CONFIG_HOME/cripertoshell" >/dev/null 2>&1 || true
    fi

    _fix_symlinks
    log_ok "Dotfiles genéricos y symlinks dinámicos aplicados"
}

# ── Fase 4: Temas GTK/Qt, permisos y paleta pywal inicial ─────────────────────
_wp_url_decode() {
    local raw="$1"
    local target_home="${2:-$HOME}"
    raw="${raw%$'\r'}"
    raw="${raw#"${raw%%[![:space:]]*}"}"
    raw="${raw%"${raw##*[![:space:]]}"}"
    if [[ ( "$raw" == \"*\" && "$raw" == *\" ) || ( "$raw" == \'*\' && "$raw" == *\' ) ]]; then
        raw="${raw:1:${#raw}-2}"
    fi
    raw="${raw#file://}"
    [[ -n "$raw" ]] || return 0
    if [[ "$raw" == "~/"* ]]; then
        raw="$target_home/${raw#~/}"
    fi
    if [[ "$raw" == *%* ]]; then
        local esc="${raw//\\/\\\\}"
        esc="${esc//%/\\x}"
        printf '%b\n' "$esc" 2>/dev/null || printf '%s\n' "$raw"
    else
        printf '%s\n' "$raw"
    fi
}

_wp_read_file() {
    local target_home="$1"
    local path="$2"
    if [[ -r "$path" ]]; then
        cat "$path" 2>/dev/null || true
    elif [[ "$EUID" -eq 0 || -n "${PRIV_MODE:-}" ]]; then
        _sys_exec "$target_home" cat "$path" 2>/dev/null || true
    fi
}

_wp_test_flag() {
    local target_home="$1"
    local flag="$2"
    local path="$3"
    if test "$flag" "$path" 2>/dev/null; then
        return 0
    elif [[ "$EUID" -eq 0 || -n "${PRIV_MODE:-}" ]] && [[ ! -r "$(dirname "$path")" ]]; then
        _sys_exec "$target_home" test "$flag" "$path" 2>/dev/null
        return $?
    fi
    return 1
}

_wp_is_valid_raster_ext() {
    local lc="${1,,}"
    case "$lc" in
        *.jpg|*.jpeg|*.png|*.webp|*.bmp) return 0 ;;
        *) return 1 ;;
    esac
}

_wp_is_valid_raster() {
    local target_home="$1"
    local path="$2"
    _wp_is_valid_raster_ext "$path" || return 1
    _wp_test_flag "$target_home" -s "$path"
}

_wp_pick_best_image_in_dir() {
    local target_home="$1"
    local dir="$2"
    _wp_test_flag "$target_home" -d "$dir" || return 1

    local candidates=""
    if [[ -r "$dir" ]]; then
        candidates="$(find "$dir" -maxdepth 1 -type f 2>/dev/null || true)"
    elif [[ "$EUID" -eq 0 || -n "${PRIV_MODE:-}" ]]; then
        candidates="$(_sys_exec "$target_home" find "$dir" -maxdepth 1 -type f 2>/dev/null || true)"
    fi
    [[ -n "$candidates" ]] || return 1

    local best_path=""
    local best_score=-1
    local f base area w h
    while IFS= read -r f; do
        [[ -n "$f" ]] || continue
        _wp_is_valid_raster "$target_home" "$f" || continue
        base="$(basename "$f")"
        area=0
        if [[ "$base" =~ ([0-9]{3,5})x([0-9]{3,5}) ]]; then
            w="${BASH_REMATCH[1]}"
            h="${BASH_REMATCH[2]}"
            area=$(( 10#$w * 10#$h ))
        fi
        if (( area > best_score )); then
            best_score="$area"
            best_path="$f"
        fi
    done <<< "$candidates"

    [[ -n "$best_path" ]] || return 1
    printf '%s\n' "$best_path"
}

_wp_resolve_candidate() {
    local raw="$1"
    local target_home="${2:-$HOME}"
    local prefer_dark="${3:-0}"
    local decoded
    decoded="$(_wp_url_decode "$raw" "$target_home")"
    [[ -n "$decoded" ]] || return 1

    if _wp_is_valid_raster "$target_home" "$decoded"; then
        printf '%s\n' "$decoded"
        return 0
    fi

    # GNOME / XFCE XML dinámico o slideshow
    if [[ "${decoded,,}" == *.xml ]] && _wp_test_flag "$target_home" -s "$decoded"; then
        local xml_content inner
        xml_content="$(_wp_read_file "$target_home" "$decoded")"
        while IFS= read -r inner; do
            [[ -n "$inner" ]] || continue
            inner="$(_wp_url_decode "$inner" "$target_home")"
            if _wp_is_valid_raster "$target_home" "$inner"; then
                printf '%s\n' "$inner"
                return 0
            fi
        done < <(grep -oE '<file>[^<]+</file>' <<<"$xml_content" 2>/dev/null | sed -E 's|</?file>||g' || true)
        return 1
    fi

    # KDE KPackage o carpeta de imágenes
    if _wp_test_flag "$target_home" -d "$decoded"; then
        local -a subdirs=()
        if [[ "$prefer_dark" -eq 1 ]]; then
            subdirs+=("$decoded/contents/images_dark")
        fi
        subdirs+=("$decoded/contents/images" "$decoded/images" "$decoded")
        local sub resolved
        for sub in "${subdirs[@]}"; do
            resolved="$(_wp_pick_best_image_in_dir "$target_home" "$sub" || true)"
            if [[ -n "$resolved" ]]; then
                printf '%s\n' "$resolved"
                return 0
            fi
        done
    fi

    return 1
}

_wp_kde_is_dark() {
    local target_home="$1"
    local kdeglobals
    kdeglobals="$(_wp_read_file "$target_home" "$target_home/.config/kdeglobals")"
    if grep -qiE '^(ColorScheme|LookAndFeelPackage)=.*dark' <<<"$kdeglobals"; then
        return 0
    fi
    return 1
}

_wp_detect_kde() {
    local target_home="$1"
    local applets="$target_home/.config/plasma-org.kde.plasma.desktop-appletsrc"
    local kdeglobals="$target_home/.config/kdeglobals"
    local has_kde=0
    _wp_test_flag "$target_home" -s "$applets" && has_kde=1
    _wp_test_flag "$target_home" -s "$kdeglobals" && has_kde=1
    [[ "$has_kde" -eq 1 ]] || return 1

    local prefer_dark=0
    _wp_kde_is_dark "$target_home" && prefer_dark=1

    local content=""
    content="$(_wp_read_file "$target_home" "$applets")"

    # 1) Imagen explícita en org.kde.image (priorizando [Containments][...][Wallpaper][org.kde.image][General])
    local in_img_sec=0 line val resolved
    while IFS= read -r line; do
        if [[ "$line" =~ ^\[.*\]$ ]]; then
            if [[ "$line" == *"[Wallpaper][org.kde.image][General]"* ]]; then
                in_img_sec=1
            else
                in_img_sec=0
            fi
            continue
        fi
        if [[ "$in_img_sec" -eq 1 && "$line" == Image=* ]]; then
            val="${line#Image=}"
            resolved="$(_wp_resolve_candidate "$val" "$target_home" "$prefer_dark" || true)"
            if [[ -n "$resolved" ]]; then
                printf '%s\n' "$resolved"
                return 0
            fi
        fi
    done <<< "$content"

    # 2) Fallback: cualquier Image= o SlidePaths= en el appletsrc (ej. org.kde.slideshow)
    while IFS= read -r val; do
        [[ -n "$val" ]] || continue
        resolved="$(_wp_resolve_candidate "$val" "$target_home" "$prefer_dark" || true)"
        if [[ -n "$resolved" ]]; then
            printf '%s\n' "$resolved"
            return 0
        fi
    done < <(grep -E '^(Image|SlidePaths)=' <<<"$content" | sed -E 's/^[^=]+=//' | tr ',' '\n' || true)

    # 3) Tema global KDE (cuando el usuario usa el wallpaper default sin Image= guardado aún)
    local kg_content lnf_pkg="" defaults_file=""
    kg_content="$(_wp_read_file "$target_home" "$kdeglobals")"
    lnf_pkg="$(grep -m1 '^LookAndFeelPackage=' <<<"$kg_content" | cut -d= -f2- | tr -d '\r' || true)"
    [[ -n "$lnf_pkg" ]] || lnf_pkg="org.kde.breeze.desktop"

    for defaults_file in \
        "$target_home/.local/share/plasma/look-and-feel/$lnf_pkg/contents/defaults" \
        "/usr/share/plasma/look-and-feel/$lnf_pkg/contents/defaults"
    do
        if _wp_test_flag "$target_home" -s "$defaults_file"; then
            local def_content wp_theme
            def_content="$(_wp_read_file "$target_home" "$defaults_file")"
            wp_theme="$(grep -E '^(defaultWallpaperTheme|Image)=' <<<"$def_content" | head -n1 | cut -d= -f2- | tr -d '\r' || true)"
            if [[ -n "$wp_theme" ]]; then
                for base_dir in "$wp_theme" "$target_home/.local/share/wallpapers/$wp_theme" "/usr/share/wallpapers/$wp_theme"; do
                    resolved="$(_wp_resolve_candidate "$base_dir" "$target_home" "$prefer_dark" || true)"
                    if [[ -n "$resolved" ]]; then
                        printf '%s\n' "$resolved"
                        return 0
                    fi
                done
            fi
        fi
    done

    if _wp_test_flag "$target_home" -s "$applets"; then
        resolved="$(_wp_resolve_candidate "/usr/share/wallpapers/Next" "$target_home" "$prefer_dark" || true)"
        if [[ -n "$resolved" ]]; then
            printf '%s\n' "$resolved"
            return 0
        fi
    fi

    return 1
}

_wp_read_gsetting() {
    local schema="$1"
    local key="$2"
    local target_home="$3"
    local target_user="$4"
    local use_active_env="$5"

    command -v gsettings >/dev/null 2>&1 || return 1
    if [[ "$use_active_env" -eq 1 && "$target_user" == "$(id -un)" ]]; then
        gsettings get "$schema" "$key" 2>/dev/null || return 1
    elif [[ "$EUID" -eq 0 || -n "${PRIV_MODE:-}" ]]; then
        _sys_exec "$target_home" runuser -u "$target_user" -- env \
            HOME="$target_home" \
            XDG_CONFIG_HOME="$target_home/.config" \
            gsettings get "$schema" "$key" 2>/dev/null || return 1
    else
        HOME="$target_home" XDG_CONFIG_HOME="$target_home/.config" \
            gsettings get "$schema" "$key" 2>/dev/null || return 1
    fi
}

_wp_detect_gnome() {
    local target_home="$1"
    local target_user="$2"
    local use_active_env="$3"
    _wp_test_flag "$target_home" -s "$target_home/.config/dconf/user" || [[ "$use_active_env" -eq 1 ]] || return 1

    local scheme uri_dark uri_light resolved=""
    scheme="$(_wp_read_gsetting org.gnome.desktop.interface color-scheme "$target_home" "$target_user" "$use_active_env" || true)"
    uri_dark="$(_wp_read_gsetting org.gnome.desktop.background picture-uri-dark "$target_home" "$target_user" "$use_active_env" || true)"
    uri_light="$(_wp_read_gsetting org.gnome.desktop.background picture-uri "$target_home" "$target_user" "$use_active_env" || true)"

    local -a order=()
    if [[ "$scheme" == *"prefer-dark"* ]]; then
        order=("$uri_dark" "$uri_light")
    else
        order=("$uri_light" "$uri_dark")
    fi

    local cand
    for cand in "${order[@]}"; do
        [[ -n "$cand" && "$cand" != "''" && "$cand" != "none" && "$cand" != "'none'" ]] || continue
        resolved="$(_wp_resolve_candidate "$cand" "$target_home" 0 || true)"
        if [[ -n "$resolved" ]]; then
            printf '%s\n' "$resolved"
            return 0
        fi
    done
    return 1
}

_wp_detect_cinnamon() {
    local target_home="$1"
    local target_user="$2"
    local use_active_env="$3"
    _wp_test_flag "$target_home" -s "$target_home/.config/dconf/user" || [[ "$use_active_env" -eq 1 ]] || return 1

    local uri resolved
    uri="$(_wp_read_gsetting org.cinnamon.desktop.background picture-uri "$target_home" "$target_user" "$use_active_env" || true)"
    [[ -n "$uri" && "$uri" != "''" ]] || return 1
    resolved="$(_wp_resolve_candidate "$uri" "$target_home" 0 || true)"
    [[ -n "$resolved" ]] || return 1
    printf '%s\n' "$resolved"
}

_wp_detect_mate() {
    local target_home="$1"
    local target_user="$2"
    local use_active_env="$3"
    _wp_test_flag "$target_home" -s "$target_home/.config/dconf/user" || [[ "$use_active_env" -eq 1 ]] || return 1

    local uri resolved
    uri="$(_wp_read_gsetting org.mate.background picture-filename "$target_home" "$target_user" "$use_active_env" || true)"
    [[ -n "$uri" && "$uri" != "''" ]] || return 1
    resolved="$(_wp_resolve_candidate "$uri" "$target_home" 0 || true)"
    [[ -n "$resolved" ]] || return 1
    printf '%s\n' "$resolved"
}

_wp_detect_cosmic() {
    local target_home="$1"
    local cosmic_dir="$target_home/.config/cosmic/com.system76.CosmicBackground/v1"
    _wp_test_flag "$target_home" -d "$cosmic_dir" || return 1

    local -a files=("$cosmic_dir/all")
    local f
    if [[ -r "$cosmic_dir" ]]; then
        while IFS= read -r f; do
            [[ "$(basename "$f")" == "all" || "$(basename "$f")" == "same-on-all" || "$(basename "$f")" == "backgrounds" ]] && continue
            files+=("$f")
        done < <(find "$cosmic_dir" -maxdepth 1 -type f 2>/dev/null || true)
    elif [[ "$EUID" -eq 0 || -n "${PRIV_MODE:-}" ]]; then
        while IFS= read -r f; do
            [[ "$(basename "$f")" == "all" || "$(basename "$f")" == "same-on-all" || "$(basename "$f")" == "backgrounds" ]] && continue
            files+=("$f")
        done < <(_sys_exec "$target_home" find "$cosmic_dir" -maxdepth 1 -type f 2>/dev/null || true)
    fi

    local cfg content p resolved
    for cfg in "${files[@]}"; do
        _wp_test_flag "$target_home" -s "$cfg" || continue
        content="$(_wp_read_file "$target_home" "$cfg")"
        p="$(sed -nE 's/.*source:[[:space:]]*Path\("([^"]+)"\).*/\1/p' <<<"$content" | head -n1 || true)"
        [[ -n "$p" ]] || continue
        resolved="$(_wp_resolve_candidate "$p" "$target_home" 0 || true)"
        if [[ -n "$resolved" ]]; then
            printf '%s\n' "$resolved"
            return 0
        fi
    done
    return 1
}

_wp_detect_xfce() {
    local target_home="$1"
    local use_active_env="$2"
    local resolved="" val=""

    if [[ "$use_active_env" -eq 1 ]] && command -v xfconf-query >/dev/null 2>&1; then
        while IFS= read -r val; do
            [[ -n "$val" ]] || continue
            resolved="$(_wp_resolve_candidate "$val" "$target_home" 0 || true)"
            if [[ -n "$resolved" ]]; then
                printf '%s\n' "$resolved"
                return 0
            fi
        done < <(xfconf-query -c xfce4-desktop -l -v 2>/dev/null | awk '$1 ~ /\/last-image$/ { $1=""; sub(/^[[:space:]]+/, ""); print }' || true)
    fi

    local xml="$target_home/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml"
    if _wp_test_flag "$target_home" -s "$xml"; then
        local content
        content="$(_wp_read_file "$target_home" "$xml")"
        while IFS= read -r val; do
            [[ -n "$val" ]] || continue
            resolved="$(_wp_resolve_candidate "$val" "$target_home" 0 || true)"
            if [[ -n "$resolved" ]]; then
                printf '%s\n' "$resolved"
                return 0
            fi
        done < <(grep -oE '<property[^>]*name="last-image"[^>]*value="[^"]+"' <<<"$content" 2>/dev/null | sed -E 's/.*value="([^"]+)".*/\1/' || true)
    fi

    return 1
}

_wp_detect_lxqt() {
    local target_home="$1"
    local pcman_dir="$target_home/.config/pcmanfm-qt"
    _wp_test_flag "$target_home" -d "$pcman_dir" || return 1

    local -a cfgs=("$pcman_dir/lxqt/settings.conf" "$pcman_dir/default/settings.conf")
    local cfg content val resolved
    for cfg in "${cfgs[@]}"; do
        _wp_test_flag "$target_home" -s "$cfg" || continue
        content="$(_wp_read_file "$target_home" "$cfg")"
        val="$(grep -m1 '^Wallpaper=' <<<"$content" | cut -d= -f2- || true)"
        [[ -n "$val" ]] || continue
        resolved="$(_wp_resolve_candidate "$val" "$target_home" 0 || true)"
        if [[ -n "$resolved" ]]; then
            printf '%s\n' "$resolved"
            return 0
        fi
    done
    return 1
}

_detect_de_wallpaper() {
    local target_home="${1:-$HOME}"
    local target_user="${2:-$(id -un)}"
    local use_active_env="${3:-0}"

    if [[ "$DEFAULT_WALLPAPER_ONLY" -eq 1 ]]; then
        return 1
    fi

    local -a order=(kde cosmic gnome cinnamon xfce mate lxqt)
    if [[ "$use_active_env" -eq 1 ]]; then
        local de_hint="${XDG_CURRENT_DESKTOP:-}:${DESKTOP_SESSION:-}"
        local first=""
        case "${de_hint,,}" in
            *kde*|*plasma*)         first="kde" ;;
            *cosmic*)               first="cosmic" ;;
            *cinnamon*|*x-cinnamon*) first="cinnamon" ;;
            *gnome*|*budgie*|*ubuntu*) first="gnome" ;;
            *xfce*)                 first="xfce" ;;
            *mate*)                 first="mate" ;;
            *lxqt*)                 first="lxqt" ;;
        esac
        if [[ -n "$first" ]]; then
            local -a reordered=("$first")
            local d
            for d in "${order[@]}"; do
                [[ "$d" == "$first" ]] || reordered+=("$d")
            done
            order=("${reordered[@]}")
        fi
    fi

    local d wp=""
    for d in "${order[@]}"; do
        case "$d" in
            kde)      wp="$(_wp_detect_kde "$target_home" || true)" ;;
            cosmic)   wp="$(_wp_detect_cosmic "$target_home" || true)" ;;
            gnome)    wp="$(_wp_detect_gnome "$target_home" "$target_user" "$use_active_env" || true)" ;;
            cinnamon) wp="$(_wp_detect_cinnamon "$target_home" "$target_user" "$use_active_env" || true)" ;;
            xfce)     wp="$(_wp_detect_xfce "$target_home" "$use_active_env" || true)" ;;
            mate)     wp="$(_wp_detect_mate "$target_home" "$target_user" "$use_active_env" || true)" ;;
            lxqt)     wp="$(_wp_detect_lxqt "$target_home" || true)" ;;
        esac
        if [[ -n "$wp" ]]; then
            printf '%s\n' "$wp"
            return 0
        fi
    done

    return 1
}

simulate_background_cache() {
    if [[ "$NO_WALLPAPER" -eq 1 ]]; then
        log_info "Semilla inicial de wallpaper/paleta omitida (--no-wallpaper)"
        return 0
    fi

    local wp_cache="$XDG_CACHE_HOME/qs-wallpaper"
    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local default_wp="$qs_dir/assets/default-wallpaper.jpg"
    [[ -f "$default_wp" ]] || default_wp="$SCRIPT_DIR/default-wallpaper.jpg"

    mkdir -p "$wp_cache/thumbs" "$XDG_CACHE_HOME/wal"

    local chosen_wp=""
    if [[ -s "$wp_cache/current" ]]; then
        local existing_wp
        existing_wp="$(head -n1 "$wp_cache/current" | tr -d '\r')"
        [[ -f "$existing_wp" ]] && chosen_wp="$existing_wp"
    fi

    if [[ -z "$chosen_wp" ]]; then
        local detected_wp=""
        detected_wp="$(_detect_de_wallpaper "$HOME" "$(id -un)" 1 || true)"
        if [[ -n "$detected_wp" && -f "$detected_wp" ]]; then
            chosen_wp="$detected_wp"
            log_ok "Wallpaper heredado del entorno gráfico actual: $chosen_wp"
        elif [[ -f "$default_wp" ]]; then
            chosen_wp="$default_wp"
            log_info "Sin wallpaper de DE compatible detectado; usando fallback: $chosen_wp"
        fi
    fi

    if [[ -n "$chosen_wp" && -f "$chosen_wp" ]]; then
        [[ -s "$wp_cache/current" ]] || printf '%s\n' "$chosen_wp" > "$wp_cache/current"
        [[ -s "$wp_cache/type" ]]    || printf 'image\n' > "$wp_cache/type"

        if [[ -f "$XDG_CONFIG_HOME/hypr/monitors.lua" ]]; then
            local mon_out
            while IFS= read -r mon_out; do
                [[ -n "$mon_out" ]] || continue
                [[ -s "$wp_cache/current_$mon_out" ]] || printf '%s\n' "$chosen_wp" > "$wp_cache/current_$mon_out"
            done < <(sed -nE 's/^[[:space:]]*output[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' "$XDG_CONFIG_HOME/hypr/monitors.lua" || true)
        fi

        if [[ ! -s "$XDG_CACHE_HOME/wal/colors.json" || ! -s "$XDG_CACHE_HOME/wal/pywal.kvconfig" || ! -s "$XDG_CACHE_HOME/wal/pywal.svg" || ! -s "$XDG_CACHE_HOME/wal/colors-hyprland.conf" ]]; then
            local helper_bin="$qs_dir/bin/qs-helper"
            [[ -x "$helper_bin" ]] || helper_bin="$HOME/.local/bin/qs-helper"
            [[ -x "$helper_bin" ]] || helper_bin="$(command -v qs-helper 2>/dev/null || echo "")"
            if [[ -n "$helper_bin" && -x "$helper_bin" ]] && command -v matugen >/dev/null 2>&1; then
                log_info "Generando paleta matugen inicial desde $(basename "$chosen_wp")..."
                if "$helper_bin" theme image "$chosen_wp" --config "$XDG_CONFIG_HOME/matugen/config.toml" --out-dir "$XDG_CACHE_HOME/wal" >/dev/null 2>&1; then
                    log_ok "Paleta matugen generada"
                else
                    log_warn "qs-helper theme image falló al generar paleta inicial"
                fi
            fi
        fi
    fi

    for post_script in "$XDG_CONFIG_HOME/matugen/postrun/gtk-pywal.sh" "$XDG_CONFIG_HOME/matugen/postrun/qt6ct-helium-pywal.sh"; do
        if [[ -x "$post_script" && -s "$XDG_CACHE_HOME/wal/colors" ]]; then
            log_info "Ejecutando $(basename "$post_script")..."
            "$post_script" >/dev/null 2>&1 || log_warn "$(basename "$post_script") devolvió advertencia en modo headless"
        fi
    done
}

phase_themes() {
    log_step "Fase 4: Instalación de temas CripertoGTK / CripertoBridge y paleta inicial"
    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local themes_src="$qs_dir/scripts/theme/gtk"
    local themes_dst="$XDG_DATA_HOME/themes"

    mkdir -p "$themes_dst"
    for theme in CripertoGTK CripertoBridge; do
        if [[ -d "$themes_src/$theme" ]]; then
            rm -rf "$themes_dst/$theme"
            cp -a "$themes_src/$theme" "$themes_dst/$theme"
            find "$themes_dst/$theme" -name 'assets' -type d -exec sh -c 'rm -f "$1/assets"' _ {} \;
            log_ok "Tema copiado como archivos reales: $themes_dst/$theme"
        else
            log_warn "No se encontró fuente de tema: $themes_src/$theme"
        fi
    done

    # Permisos de ejecución en scripts de CripertoShell y Hyprland
    for dir in "$qs_dir/scripts" "$XDG_CONFIG_HOME/hypr/scripts"; do
        if [[ -d "$dir" ]]; then
            find "$dir" -maxdepth 3 -type f -name '*.sh' -exec chmod +x {} +
        fi
    done
    [[ -f "$qs_dir/scripts/qs-reload" ]] && chmod +x "$qs_dir/scripts/qs-reload"
    [[ -f "$qs_dir/scripts/qs-slurp" ]]  && chmod +x "$qs_dir/scripts/qs-slurp"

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
        gsettings set org.gnome.desktop.interface font-name "Google Sans 12" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface document-font-name "Google Sans 12" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface monospace-font-name "Google Sans Code 12" 2>/dev/null || true
    fi

    if command -v kvantummanager >/dev/null 2>&1; then
        kvantummanager --set pywal >/dev/null 2>&1 || true
    fi
}

# ── Fase 5: Post-instalación y servicios ──────────────────────────────────────
_setup_rembg_lockscreen() {
    if [[ "$SKIP_REMBG" -eq 1 ]]; then
        log_info "Configuración de rembg omitida (--skip-rembg)"
        return 0
    fi

    local rembg_script="$XDG_CONFIG_HOME/quickshell/CripertoShell/scripts/rembg/setup_rembg.sh"
    if [[ ! -f "$rembg_script" ]]; then
        log_warn "No se encontró $rembg_script; omitiendo setup de rembg"
        return 0
    fi

    chmod +x "$rembg_script" 2>/dev/null || true
    if "$rembg_script" --check >/dev/null 2>&1; then
        log_ok "Entorno rembg para Lockscreen ya está listo"
        return 0
    fi

    local rembg_choice=0
    if [[ "${TUI_INSTALL_REMBG:-}" == "1" ]]; then
        rembg_choice=1
    elif [[ "${TUI_INSTALL_REMBG:-}" == "0" ]]; then
        rembg_choice=0
    elif confirm "¿Configurar entorno virtual de rembg para el efecto de profundidad del Lockscreen (descarga rembg + onnxruntime)?"; then
        rembg_choice=1
    fi

    if [[ "$rembg_choice" -eq 1 ]]; then
        if "$rembg_script"; then
            log_ok "Entorno rembg para Lockscreen configurado correctamente"
        else
            log_warn "Falló setup_rembg.sh (podés reintentarlo luego con: $rembg_script)"
        fi
    else
        log_info "Setup de rembg omitido por el usuario (podés ejecutarlo luego con: $rembg_script)"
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

    _configure_systemd_services

    _setup_rembg_lockscreen
}

# ── Fase 5.5: Capa global (/usr/local/bin, /usr/share/wallpapers), /etc/skel y multi-usuario ─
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
        chown "$u_uid:$u_gid" "$marker"
        chmod 644 "$marker"
    elif [[ -n "$u_uid" && -n "$u_gid" && ! -w "$target_home" ]]; then
        _sudo install -d -m 755 -o "$u_uid" -g "$u_gid" "$target_home/.local/state" "$state_dir"
        printf 'initialized_at=%s\n' "$stamp" | _sudo tee "$marker" >/dev/null
        _sudo chown "$u_uid:$u_gid" "$marker"
        _sudo chmod 644 "$marker"
    else
        mkdir -p "$state_dir"
        printf 'initialized_at=%s\n' "$stamp" > "$marker"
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
    "$XDG_CONFIG_HOME/wal/postrun" \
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
    for rel in fastfetch kitty Kvantum qt5ct qt6ct gtk-3.0 gtk-4.0 wal; do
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
for cfg in \
    "$XDG_CONFIG_HOME/qt5ct/qt5ct.conf" \
    "$XDG_CONFIG_HOME/qt6ct/qt6ct.conf" \
    "$XDG_CONFIG_HOME/wal/backends/pywal-matugen.hook"
do
    if [[ -f "$cfg" ]] && grep -q '__HOME__' "$cfg" 2>/dev/null; then
        sed -i "s|__HOME__|$HOME|g" "$cfg"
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
for cli in qs-reload qs-slurp; do
    if [[ ! -x "$HOME/.local/bin/$cli" && -x "$SYS_LOCAL_BIN/$cli" ]]; then
        ln -sfn "$SYS_LOCAL_BIN/$cli" "$HOME/.local/bin/$cli"
    fi
done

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

if command -v gsettings >/dev/null 2>&1 && [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    gsettings set org.gnome.desktop.interface gtk-theme "CripertoGTK" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface icon-theme "WhiteSur-dark" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface cursor-theme "Adwaita" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface font-name "Google Sans 12" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface document-font-name "Google Sans 12" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface monospace-font-name "Google Sans Code 12" 2>/dev/null || true
fi

if command -v kvantummanager >/dev/null 2>&1; then
    kvantummanager --set pywal >/dev/null 2>&1 || true
fi

if [[ "$generated_wal" -eq 1 && -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
    hyprctl reload >/dev/null 2>&1 || true
fi

_write_marker
EOF
    _sys_exec "$SYS_LOCAL_BIN" install -Dm755 "$tmp_script" "$SYS_LOCAL_BIN/criperto-user-init"
    rm -f "$tmp_script"
    log_ok "Instalado $SYS_LOCAL_BIN/criperto-user-init"
}

_install_system_layer() {
    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local helper_src="$qs_dir/tools/qs-helper/target/release/qs-helper"
    [[ -x "$helper_src" ]] || helper_src="$HOME/.local/bin/qs-helper"

    _sys_exec "$SYS_LOCAL_BIN" install -d -m 755 "$SYS_LOCAL_BIN"
    _sys_exec "$SYS_WALL_DIR"  install -d -m 755 "$SYS_WALL_DIR"

    if [[ -x "$helper_src" ]]; then
        _sys_exec "$SYS_LOCAL_BIN" install -Dm755 "$(realpath -m "$helper_src")" "$SYS_LOCAL_BIN/qs-helper"
        log_ok "Instalado $SYS_LOCAL_BIN/qs-helper"
    else
        log_warn "No se encontró binario compilado qs-helper para instalar en $SYS_LOCAL_BIN"
    fi

    for script_name in qs-reload qs-slurp; do
        local src_cli="$qs_dir/scripts/$script_name"
        if [[ -f "$src_cli" ]]; then
            _sys_exec "$SYS_LOCAL_BIN" install -Dm755 "$src_cli" "$SYS_LOCAL_BIN/$script_name"
            log_ok "Instalado $SYS_LOCAL_BIN/$script_name"
        fi
    done

    _install_criperto_user_init_script

    local default_wp="$qs_dir/assets/default-wallpaper.jpg"
    [[ -f "$default_wp" ]] || default_wp="$SCRIPT_DIR/default-wallpaper.jpg"
    if [[ -f "$default_wp" ]]; then
        _sys_exec "$SYS_WALL_DIR" install -Dm644 "$default_wp" "$SYS_WALL_DIR/default-wallpaper.jpg"
        log_ok "Wallpaper global instalado en $SYS_WALL_DIR/default-wallpaper.jpg"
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

    # 1) Copiar dotfiles genéricos desde OS/home (manteniendo __HOME__ intacto)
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

    # 2) Copiar CripertoShell sin .git, target de Rust ni presets privados de usuario
    if [[ -d "$qs_src" ]]; then
        mkdir -p "$skel_cfg/quickshell/CripertoShell"
        tar -C "$qs_src" \
            --exclude='.git' \
            --exclude='./tools/qs-helper/target' \
            --exclude='./bin/qs-helper' \
            --exclude='./presets/lockscreens/*' \
            --exclude='__pycache__' \
            --exclude='*.pyc' \
            -cf - . | tar -C "$skel_cfg/quickshell/CripertoShell" --no-same-owner -xf -
        find "$skel_cfg/quickshell/CripertoShell/scripts" -maxdepth 3 -type f -name '*.sh' -exec chmod +x {} + 2>/dev/null || true
        [[ -f "$skel_cfg/quickshell/CripertoShell/scripts/qs-reload" ]] && chmod +x "$skel_cfg/quickshell/CripertoShell/scripts/qs-reload"
        [[ -f "$skel_cfg/quickshell/CripertoShell/scripts/qs-slurp" ]]  && chmod +x "$skel_cfg/quickshell/CripertoShell/scripts/qs-slurp"
        if [[ -x "$skel_cfg/quickshell/CripertoShell/scripts/seed-lockscreen-presets.sh" ]]; then
            "$skel_cfg/quickshell/CripertoShell/scripts/seed-lockscreen-presets.sh" \
                "$skel_cfg/quickshell/CripertoShell" "$skel_cfg/cripertoshell" >/dev/null 2>&1 || true
        fi
    fi

    # 3) Copiar Hyprland config sin .git ni overrides privados (*.local.lua / user_settings.lua)
    if [[ -d "$hypr_src" ]]; then
        mkdir -p "$skel_cfg/hypr"
        tar -C "$hypr_src" \
            --exclude='.git' \
            --exclude='*.local.lua' \
            --exclude='./user_settings.lua' \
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
    ln -sfn "$SYS_LOCAL_BIN/qs-reload" "$skel_bin/qs-reload"
    ln -sfn "$SYS_LOCAL_BIN/qs-slurp"  "$skel_bin/qs-slurp"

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
}

_deploy_criperto_tree_to_target() {
    local stage_dir="$1"
    local dst_root="$2"
    local uid="${3:-}"
    local gid="${4:-}"

    _sys_exec "$dst_root" mkdir -p \
        "$dst_root/.config/quickshell" \
        "$dst_root/.local/share/themes" \
        "$dst_root/.local/bin"

    for dir_name in CripertoShell; do
        if [[ -d "$stage_dir/.config/quickshell/$dir_name" ]]; then
            _sys_exec "$dst_root" rm -rf "$dst_root/.config/quickshell/$dir_name"
            _sys_exec "$dst_root" cp -a --no-preserve=ownership \
                "$stage_dir/.config/quickshell/$dir_name" \
                "$dst_root/.config/quickshell/$dir_name"
        fi
    done

    for dir_name in hypr fastfetch kitty Kvantum qt5ct qt6ct gtk-3.0 gtk-4.0 matugen; do
        if [[ -d "$stage_dir/.config/$dir_name" ]]; then
            _sys_exec "$dst_root" rm -rf "$dst_root/.config/$dir_name"
            _sys_exec "$dst_root" cp -a --no-preserve=ownership \
                "$stage_dir/.config/$dir_name" \
                "$dst_root/.config/$dir_name"
        fi
    done

    for theme in CripertoGTK CripertoBridge; do
        if [[ -d "$stage_dir/.local/share/themes/$theme" ]]; then
            _sys_exec "$dst_root" rm -rf "$dst_root/.local/share/themes/$theme"
            _sys_exec "$dst_root" cp -a --no-preserve=ownership \
                "$stage_dir/.local/share/themes/$theme" \
                "$dst_root/.local/share/themes/$theme"
        fi
    done

    if [[ -d "$stage_dir/.local/bin" ]]; then
        _sys_exec "$dst_root" cp -a --no-preserve=ownership \
            "$stage_dir/.local/bin/." "$dst_root/.local/bin/"
    fi
    if [[ -f "$stage_dir/.gtkrc-2.0" ]]; then
        _sys_exec "$dst_root" cp -a --no-preserve=ownership \
            "$stage_dir/.gtkrc-2.0" "$dst_root/.gtkrc-2.0"
    fi

    if [[ -n "$uid" && -n "$gid" ]]; then
        if [[ "$EUID" -eq 0 ]]; then
            chown -R "$uid:$gid" \
                "$dst_root/.config" \
                "$dst_root/.local" \
                "$dst_root/.gtkrc-2.0"
        elif [[ ! -w "$dst_root" || "${FORCE_CHOWN:-0}" -eq 1 ]]; then
            _sudo chown -R "$uid:$gid" \
                "$dst_root/.config" \
                "$dst_root/.local" \
                "$dst_root/.gtkrc-2.0"
        fi
    fi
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
    log_ok "Plantilla /etc/skel actualizada en $SKEL_DIR (para nuevos usuarios)"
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
        log_info "No se detectaron otros usuarios locales para desplegar"
        return 0
    fi

    printf "  Usuarios locales adicionales detectados: %s\n" "${target_names[*]}"
    if [[ "${TUI_DEPLOY_EXISTING_USERS:-}" == "0" ]]; then
        log_info "Despliegue a usuarios existentes omitido por elección"
        return 0
    elif [[ "${TUI_DEPLOY_EXISTING_USERS:-}" != "1" ]] && ! confirm "¿Desplegar configuración CripertoOS a estos usuarios existentes también?" "Y"; then
        log_info "Despliegue a usuarios existentes omitido por elección"
        return 0
    fi

    local entry
    for entry in "${target_entries[@]}"; do
        IFS=: read -r u_name u_uid u_gid u_home <<< "$entry"
        _deploy_criperto_tree_to_target "$stage_dir" "$u_home" "$u_uid" "$u_gid"

        local cfg
        for cfg in \
            "$u_home/.config/qt5ct/qt5ct.conf" \
            "$u_home/.config/qt6ct/qt6ct.conf"
        do
            if _sys_exec "$u_home" test -f "$cfg"; then
                _sys_exec "$u_home" sed -i "s|__HOME__|$u_home|g" "$cfg"
            fi
        done

        local u_wp=""
        u_wp="$(_detect_de_wallpaper "$u_home" "$u_name" 0 || true)"
        [[ -n "$u_wp" ]] && log_info "Wallpaper heredado para '$u_name': $u_wp"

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
        log_ok "Usuario '$u_name' preparado ($u_home)"
    done
}

phase_system_multiuser() {
    _mark_user_initialized "$HOME"

    if [[ "$NO_SYSTEM_WIDE" -eq 1 ]]; then
        log_info "Despliegue global /etc/skel y multi-usuario omitido (--no-system-wide)"
        return 0
    fi

    log_step "Fase 5.5: Capa compartida ($SYS_LOCAL_BIN), $SKEL_DIR y multi-usuario"
    _install_system_layer

    local stage_dir
    stage_dir="$(mktemp -d)"
    _stage_skel_tree "$stage_dir"
    _install_etc_skel "$stage_dir"
    _deploy_to_existing_users "$stage_dir"
    rm -rf "$stage_dir"
}

# ── Fase 6 (opcional): Archivos de sistema /raiz ──────────────────────────────
phase_raiz() {
    if [[ "$WITH_RAIZ" -ne 1 ]]; then
        return 0
    fi

    log_step "Fase 6: Archivos de sistema (--with-raiz)"
    if [[ -d "$RAIZ_SRC" ]]; then
        while IFS= read -r -d '' f; do
            local rel="${f#"$RAIZ_SRC/"}"
            [[ "$rel" == ".gitkeep" ]] && continue
            _snapshot_path "_raiz/$rel" "/$rel"
            _sudo install -Dm644 "$f" "/$rel"
            log_ok "Instalado /$rel"
        done < <(find "$RAIZ_SRC" -type f -print0)
    fi
}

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
        for base in fastfetch kitty Kvantum qt5ct qt6ct gtk-3.0 gtk-4.0 matugen wal xdg-desktop-portal xsettingsd mpv nvim fontconfig; do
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

    for d in hypr fastfetch kitty Kvantum qt5ct qt6ct gtk-3.0 gtk-4.0 matugen wal xdg-desktop-portal xsettingsd mpv nvim fontconfig; do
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

# ── TUI Engine ("Cine-Bloques" — Pure Bash, Zero External Deps) ──────────────
_TUI_ALT_ACTIVE=0
_TUI_ORIG_STTY=""
_TUI_RESIZED=0
_TUI_KEY=""
_TUI_LAST_SCREEN=""
_TUI_PREV_ROWS=0
_TUI_PREV_COLS=0
_TUI_IN_SYNC=0
_TUI_HEADER_TITLE=""
TUI_COLS=80
TUI_ROWS=24
TUI_COLOR_TIER="256"

TC_BG=""
TC_SURF=""
TC_ELEV=""
TC_BORDER=""
TC_TXT=""
TC_MUTED=""
TC_ACC=""
TC_ACC_BG=""
TC_INK=""
TC_OK=""
TC_WARN=""
TC_FAIL=""
TC_BOLD=""
TC_RST=""

declare -A _TUI_ES=()
declare -A _TUI_EN=()

_tui_detect_lang() {
    if [[ "${TUI_LANG,,}" == "es" || "${TUI_LANG,,}" == "en" ]]; then
        TUI_LANG="${TUI_LANG,,}"
        return 0
    fi
    local loc="${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}"
    case "${loc,,}" in
        es|es_*|es-*) TUI_LANG="es" ;;
        *)            TUI_LANG="en" ;;
    esac
}

_tui_toggle_lang() {
    if [[ "$TUI_LANG" == "es" ]]; then
        TUI_LANG="en"
    else
        TUI_LANG="es"
    fi
}

_tui_init_i18n() {
    _TUI_ES=(
        [tagline]="Tu escritorio Hyprland, configurado al detalle."
        [beta]="BETA"
        [lang_hint]="[L] Idioma"
        [nav_home]="[↑/↓] Mover  [Enter] Elegir  [L] Idioma  [q] Salir"
        [nav_wiz]="[↑/↓] Mover  [Space/Enter] Cambiar  [?] Info  [L] Idioma  [Esc] Volver"
        [nav_conf]="[Enter] Iniciar  [b/Esc] Volver  [L] Idioma  [q] Salir"
        [nav_modal]="[↑/↓] Scroll  [O] Abrir enlace  [R] Ver README  [Esc/Enter] Cerrar"
        [nav_sum]="[Enter] Finalizar  [L] Idioma"
        [home_title]="INSTALADOR INTERACTIVO ARCH + HYPRLAND"
        [home_intro]="Configuración completa: Quickshell, Hyprland Lua, matugen, temas GTK/Qt y multi-usuario."
        [menu_install]="Instalar / Actualizar CripertoOS"
        [menu_verify]="Verificar entorno (solo lectura)"
        [menu_uninstall]="Desinstalar CripertoOS (restaurar estado previo)"
        [menu_quit]="Salir"
        [sys_env]="Entorno"
        [small_term]="Terminal demasiado chica (%dx%d). Redimensioná a >= 76x22 o usá --no-tui. [q] Salir"
        [diag_title]="DIAGNÓSTICO DEL SISTEMA"
        [diag_distro]="Distro"
        [diag_de]="Sesión/DE"
        [diag_paru]="AUR (paru)"
        [diag_mons]="Monitores"
        [diag_kbd]="Teclado"
        [diag_wp]="Wallpaper"
        [diag_pkgs]="Paquetes"
        [paru_ok]="Instalado"
        [paru_miss]="No detectado (se instalará si se activa)"
        [wp_default]="Sin wallpaper previo (usará default CripertoOS)"
        [opt_title]="OPCIONES DE INSTALACIÓN"
        [opt_qs]="Paquete Quickshell"
        [opt_qs_bin]="pacman: quickshell (precompilado, recomendado)"
        [opt_qs_git]="AUR: quickshell-git (compila desarrollo)"
        [opt_pkgs]="Instalar paquetes pendientes (paquetes.txt)"
        [opt_paru]="Instalar/compilar paru si falta"
        [opt_mon]="Monitor principal"
        [opt_gtk4]="Parche gtk4-live-css (recarga CSS GTK4 al instante)"
        [opt_gtk4_hint]="[? Ver README/aviso]"
        [opt_gtk4_done]="Ya instalado (recarga en vivo activa)"
        [opt_rembg]="Entorno rembg para profundidad del Lockscreen"
        [opt_rembg_done]="Entorno rembg ya configurado"
        [opt_wp]="Heredar wallpaper actual del DE (si existe)"
        [opt_sys]="Instalación global (/usr/local/bin, /etc/skel, usuarios)"
        [opt_svc]="Habilitar servicios systemd (NetworkManager, bluetooth...)"
        [opt_hypr]="Reiniciar sesión Hyprland al terminar"
        [btn_continue]="CONTINUAR A CONFIRMACIÓN →"
        [btn_back]="← VOLVER AL INICIO"
        [gtk4_title]="INFO: GTK4-LIVE-CSS (OPCIONAL)"
        [gtk4_desc1]="En GTK4 estándar, apps como Nautilus leen el tema solo al abrirse."
        [gtk4_desc2]="gtk4-live-css parchea GTK4 para recargar colores al instante al cambiar wallpaper."
        [gtk4_desc3]="IMPORTANTE: Agrega el repo externo no firmado [saneaspect] en /etc/pacman.conf."
        [gtk4_desc4]="Reversible en cualquier momento ejecutando: sudo pacman -S gtk4"
        [gtk4_loading]="Descargando README.md..."
        [gtk4_err]="Sin navegador/conexión. Abrí manualmente:"
        [conf_banner]="INSTALACIÓN LISTA — REVISÁ EL PLAN"
        [conf_paths]="Rutas destino:"
        [conf_pkgs_line]="Paquetes pendientes:"
        [conf_conflict]="Conflicto detectado: se removerá noctalia-qs y bloqueará en IgnorePkg."
        [conf_notes_hint]="GitHub Release criperto-notes se verificará al ejecutar."
        [conf_btn_go]="▶ INICIAR INSTALACIÓN"
        [conf_btn_back]="← VOLVER A OPCIONES"
        [sudo_prep]="Autenticando permisos de administrador antes de comenzar..."
        [exec_running]="EJECUTANDO INSTALACIÓN"
        [exec_uninstall]="EJECUTANDO DESINSTALACIÓN"
        [exec_phase]="Fase actual:"
        [exec_log]="Registro en vivo (output estándar debajo):"
        [exec_step]="PASO"
        [sum_ok]="INSTALACIÓN COMPLETADA"
        [sum_warn]="COMPLETADO CON ADVERTENCIAS"
        [sum_fail]="VERIFICACIÓN DETECTÓ ERRORES"
        [sum_uninst_ok]="DESINSTALACIÓN COMPLETADA"
        [sum_stats]="Resumen de verificación:"
        [sum_notice_t]="IMPORTANTE PARA INICIAR SESIÓN EN HYPRLAND"
        [sum_notice_1]="Iniciá sesión eligiendo:  Hyprland  (comando: hyprland)"
        [sum_notice_2]="NO uses:                   Hyprland (uwsm-managed) / hyprland-uwsm"
        [sum_notice_3]="CripertoShell, dbus y servicios de usuario ya se gestionan directo."
        [sum_hypr_cd]="Cerrando sesión de Hyprland en %2ds... ([Enter] ahora / cualquier tecla cancela)"
        [sum_hypr_keep]="Sesión mantenida. Podés cerrar sesión manualmente cuando quieras."
        [uninst_title]="DESINSTALACIÓN DE CRIPERTOSHELL"
        [uninst_keep]="✓ CONSERVA TODOS los paquetes instalados (hyprland, quickshell, kitty...)"
        [uninst_rest]="↺ Restaura backups previos desde ~/.local/state/criperto-os/"
        [uninst_del]="✗ Elimina CripertoShell, Hyprland-config, temas, symlinks, caché y rembg"
        [uninst_gtk4]="Quitar parche gtk4-live-css y volver a gtk4 oficial"
        [uninst_users]="Limpiar también otros usuarios locales detectados"
        [uninst_hypr]="Cerrar sesión activa de Hyprland al terminar"
        [uninst_btn_go]="⚠ CONFIRMAR DESINSTALACIÓN"
        [verify_title]="VERIFICACIÓN DEL ENTORNO (SOLO LECTURA)"
        [press_enter]="Presioná [Enter] para continuar..."
        [done_yes]="Sí"
        [done_no]="No"
        [on_label]="ACTIVADO"
        [off_label]="OMITIDO"
        [decstbm_yes]="Fijo (DECSTBM)"
        [decstbm_no]="Scroll estándar"
    )

    _TUI_EN=(
        [tagline]="Your Hyprland desktop, tuned to perfection."
        [beta]="BETA"
        [lang_hint]="[L] Lang"
        [nav_home]="[↑/↓] Move  [Enter] Select  [L] Language  [q] Quit"
        [nav_wiz]="[↑/↓] Move  [Space/Enter] Toggle  [?] Info  [L] Language  [Esc] Back"
        [nav_conf]="[Enter] Start  [b/Esc] Back  [L] Language  [q] Quit"
        [nav_modal]="[↑/↓] Scroll  [O] Open link  [R] Fetch README  [Esc/Enter] Close"
        [nav_sum]="[Enter] Finish  [L] Language"
        [home_title]="ARCH + HYPRLAND INTERACTIVE INSTALLER"
        [home_intro]="Full setup: Quickshell, Hyprland Lua config, matugen, GTK/Qt themes & multi-user."
        [menu_install]="Install / Update CripertoOS"
        [menu_verify]="Verify environment (read-only)"
        [menu_uninstall]="Uninstall CripertoOS (restore prior state)"
        [menu_quit]="Exit"
        [sys_env]="Env"
        [small_term]="Terminal too small (%dx%d). Resize to >= 76x22 or pass --no-tui. [q] Quit"
        [diag_title]="SYSTEM DIAGNOSTICS"
        [diag_distro]="Distro"
        [diag_de]="Session/DE"
        [diag_paru]="AUR (paru)"
        [diag_mons]="Monitors"
        [diag_kbd]="Keyboard"
        [diag_wp]="Wallpaper"
        [diag_pkgs]="Packages"
        [paru_ok]="Installed"
        [paru_miss]="Not found (will install if enabled)"
        [wp_default]="No prior DE wallpaper (will use CripertoOS default)"
        [opt_title]="INSTALLATION OPTIONS"
        [opt_qs]="Quickshell package"
        [opt_qs_bin]="pacman: quickshell (prebuilt, recommended)"
        [opt_qs_git]="AUR: quickshell-git (compiles latest git)"
        [opt_pkgs]="Install pending packages (paquetes.txt)"
        [opt_paru]="Install/compile paru if missing"
        [opt_mon]="Primary monitor"
        [opt_gtk4]="gtk4-live-css patch (instant GTK4 CSS reload)"
        [opt_gtk4_hint]="[? README/warning]"
        [opt_gtk4_done]="Already installed (live GTK4 reload active)"
        [opt_rembg]="rembg Python venv for Lockscreen depth effect"
        [opt_rembg_done]="rembg venv already configured"
        [opt_wp]="Inherit current DE wallpaper (if detected)"
        [opt_sys]="System-wide deploy (/usr/local/bin, /etc/skel, users)"
        [opt_svc]="Enable systemd services (NetworkManager, bluetooth...)"
        [opt_hypr]="Restart Hyprland session when done"
        [btn_continue]="CONTINUE TO CONFIRMATION →"
        [btn_back]="← BACK TO HOME"
        [gtk4_title]="INFO: GTK4-LIVE-CSS (OPTIONAL)"
        [gtk4_desc1]="Stock GTK4 apps like Nautilus only read theme colors at launch."
        [gtk4_desc2]="gtk4-live-css patches GTK4 to live-reload colors whenever wallpaper changes."
        [gtk4_desc3]="NOTE: Adds external unsigned [saneaspect] repo to /etc/pacman.conf."
        [gtk4_desc4]="Fully reversible anytime by running: sudo pacman -S gtk4"
        [gtk4_loading]="Fetching README.md..."
        [gtk4_err]="No browser or network available. Open manually:"
        [conf_banner]="READY TO INSTALL — REVIEW PLAN"
        [conf_paths]="Target paths:"
        [conf_pkgs_line]="Pending packages:"
        [conf_conflict]="Conflict detected: noctalia-qs will be removed & added to IgnorePkg."
        [conf_notes_hint]="criperto-notes GitHub release will be checked during install."
        [conf_btn_go]="▶ START INSTALLATION"
        [conf_btn_back]="← BACK TO OPTIONS"
        [sudo_prep]="Authenticating administrator privileges before execution..."
        [exec_running]="INSTALLING CRIPERTOSHELL"
        [exec_uninstall]="UNINSTALLING CRIPERTOSHELL"
        [exec_phase]="Current step:"
        [exec_log]="Live output (scrolling log below):"
        [exec_step]="STEP"
        [sum_ok]="INSTALLATION COMPLETE"
        [sum_warn]="COMPLETED WITH WARNINGS"
        [sum_fail]="VERIFICATION REPORTED ERRORS"
        [sum_uninst_ok]="UNINSTALL COMPLETE"
        [sum_stats]="Verification summary:"
        [sum_notice_t]="IMPORTANT FOR HYPRLAND LOGIN"
        [sum_notice_1]="Log in by choosing:       Hyprland  (command: hyprland)"
        [sum_notice_2]="DO NOT choose:            Hyprland (uwsm-managed) / hyprland-uwsm"
        [sum_notice_3]="CripertoShell, dbus and user services are already started directly."
        [sum_hypr_cd]="Exiting Hyprland session in %2ds... ([Enter] now / any key cancels)"
        [sum_hypr_keep]="Current session kept. Log out manually whenever ready."
        [uninst_title]="UNINSTALL CRIPERTOSHELL"
        [uninst_keep]="✓ PRESERVES ALL installed packages (hyprland, quickshell, kitty...)"
        [uninst_rest]="↺ Restores previous config backups from ~/.local/state/criperto-os/"
        [uninst_del]="✗ Removes CripertoShell, Hyprland-config, themes, symlinks, cache & rembg"
        [uninst_gtk4]="Remove gtk4-live-css patch and restore official gtk4"
        [uninst_users]="Clean CripertoOS from other detected local users too"
        [uninst_hypr]="Exit active Hyprland session after uninstall"
        [uninst_btn_go]="⚠ CONFIRM UNINSTALL"
        [verify_title]="ENVIRONMENT VERIFICATION (READ-ONLY)"
        [press_enter]="Press [Enter] to continue..."
        [done_yes]="Yes"
        [done_no]="No"
        [on_label]="ENABLED"
        [off_label]="SKIPPED"
        [decstbm_yes]="Sticky (DECSTBM)"
        [decstbm_no]="Standard scroll"
    )
}

_t() {
    local k="$1"
    if [[ "$TUI_LANG" == "es" ]]; then
        printf '%s' "${_TUI_ES[$k]:-$k}"
    else
        printf '%s' "${_TUI_EN[$k]:-$k}"
    fi
}

_tui_init_colors() {
    local ct="${COLORTERM:-}"
    local tm="${TERM:-xterm}"
    local cols=8
    if command -v tput >/dev/null 2>&1; then
        cols="$(tput colors 2>/dev/null || printf '8')"
    fi

    if [[ "$ct" == *truecolor* || "$ct" == *24bit* || "$tm" == *direct* || "$tm" == *kitty* || "$tm" == *ghostty* || "$tm" == *foot* || "$tm" == *alacritty* || "$tm" == *wezterm* ]]; then
        TUI_COLOR_TIER="truecolor"
        TC_BG=$'\033[48;2;10;10;11m'
        TC_SURF=$'\033[48;2;18;18;21m'
        TC_ELEV=$'\033[48;2;26;26;31m'
        TC_BORDER=$'\033[38;2;74;74;82m'
        TC_TXT=$'\033[38;2;245;239;232m'
        TC_MUTED=$'\033[38;2;184;179;173m'
        TC_ACC=$'\033[38;2;255;90;36m'
        TC_ACC_BG=$'\033[48;2;255;90;36m'
        TC_INK=$'\033[38;2;9;9;10m'
        TC_OK=$'\033[38;2;34;197;94m'
        TC_WARN=$'\033[38;2;245;158;11m'
        TC_FAIL=$'\033[38;2;239;68;68m'
    elif [[ "$tm" != "linux" && "$tm" != "dumb" && "${cols:-8}" -ge 256 ]]; then
        TUI_COLOR_TIER="256"
        TC_BG=$'\033[48;5;232m'
        TC_SURF=$'\033[48;5;233m'
        TC_ELEV=$'\033[48;5;234m'
        TC_BORDER=$'\033[38;5;240m'
        TC_TXT=$'\033[38;5;255m'
        TC_MUTED=$'\033[38;5;249m'
        TC_ACC=$'\033[38;5;202m'
        TC_ACC_BG=$'\033[48;5;202m'
        TC_INK=$'\033[38;5;16m'
        TC_OK=$'\033[38;5;71m'
        TC_WARN=$'\033[38;5;214m'
        TC_FAIL=$'\033[38;5;203m'
    else
        TUI_COLOR_TIER="16"
        TC_BG=$'\033[40m'
        TC_SURF=$'\033[40m'
        TC_ELEV=$'\033[40m'
        TC_BORDER=$'\033[90m'
        TC_TXT=$'\033[97m'
        TC_MUTED=$'\033[37m'
        TC_ACC=$'\033[1;33m'
        TC_ACC_BG=$'\033[43m'
        TC_INK=$'\033[30m'
        TC_OK=$'\033[1;32m'
        TC_WARN=$'\033[1;33m'
        TC_FAIL=$'\033[1;31m'
    fi
    TC_BOLD=$'\033[1m'
    TC_RST=$'\033[0m'
}

_tui_sync_term_size() {
    _TUI_RESIZED=0
    local sz=""
    sz="$(stty size 2>/dev/null || true)"
    if [[ "$sz" =~ ^([0-9]+)[[:space:]]+([0-9]+)$ ]]; then
        TUI_ROWS="${BASH_REMATCH[1]}"
        TUI_COLS="${BASH_REMATCH[2]}"
    else
        TUI_ROWS="$(tput lines 2>/dev/null || printf '24')"
        TUI_COLS="$(tput cols 2>/dev/null || printf '80')"
    fi
    [[ "$TUI_ROWS" =~ ^[0-9]+$ ]] || TUI_ROWS=24
    [[ "$TUI_COLS" =~ ^[0-9]+$ ]] || TUI_COLS=80
}

_tui_supports_decstbm() {
    if [[ -n "${TUI_FORCE_DECSTBM:-}" ]]; then
        [[ "${TUI_FORCE_DECSTBM}" == "1" ]]
        return $?
    fi
    [[ -t 0 || -t 1 ]] || return 1
    local tm="${TERM:-}"
    case "$tm" in
        ""|dumb|linux) return 1 ;;
    esac
    _tui_sync_term_size
    [[ "$TUI_ROWS" -ge 20 && "$TUI_COLS" -ge 76 ]]
}

_tui_enter_alt_screen() {
    if [[ -z "$_TUI_ORIG_STTY" ]]; then
        _TUI_ORIG_STTY="$(stty -g 2>/dev/null || true)"
    fi
    stty -echo 2>/dev/null || true
    _TUI_LAST_SCREEN=""
    _TUI_PREV_ROWS=0
    _TUI_PREV_COLS=0
    if [[ "$_TUI_ALT_ACTIVE" -eq 0 ]]; then
        printf '\033[?1049h\033[?25l'
        _TUI_ALT_ACTIVE=1
    fi
}

_tui_leave_alt_screen() {
    if [[ "${_TUI_IN_SYNC:-0}" -eq 1 ]]; then
        printf '\033[?2026l'
        _TUI_IN_SYNC=0
    fi
    if [[ "$TUI_DECSTBM_ACTIVE" -eq 1 ]]; then
        printf '\033[r'
        TUI_DECSTBM_ACTIVE=0
    fi
    if [[ "$_TUI_ALT_ACTIVE" -eq 1 ]]; then
        printf '\033[0m\033[?25h\033[?1049l'
        _TUI_ALT_ACTIVE=0
    fi
    _TUI_LAST_SCREEN=""
    if [[ -n "$_TUI_ORIG_STTY" ]]; then
        stty "$_TUI_ORIG_STTY" 2>/dev/null || true
        _TUI_ORIG_STTY=""
    else
        stty echo 2>/dev/null || true
    fi
}

_tui_cleanup() {
    _tui_leave_alt_screen
}

_tui_on_winch() {
    _TUI_RESIZED=1
}

_tui_read_key() {
    local k="" k2="" k3="" k4="" rrc=0
    _TUI_KEY=""
    while true; do
        if [[ "$_TUI_RESIZED" -eq 1 ]]; then
            _TUI_KEY="RESIZE"
            return 0
        fi
        rrc=0
        IFS= read -rsn1 -t 0.25 k || rrc=$?
        if [[ "$_TUI_RESIZED" -eq 1 ]]; then
            _TUI_KEY="RESIZE"
            return 0
        fi
        if [[ "$rrc" -eq 0 ]]; then
            break
        elif [[ "$rrc" -le 128 ]]; then
            _TUI_KEY="QUIT"
            return 0
        fi
    done
    if [[ "$k" == $'\033' ]]; then
        IFS= read -rsn1 -t 0.04 k2 || true
        if [[ -z "$k2" ]]; then
            _TUI_KEY="ESC"
            return 0
        fi
        if [[ "$k2" == "[" || "$k2" == "O" ]]; then
            IFS= read -rsn1 -t 0.04 k3 || true
            case "$k3" in
                A) _TUI_KEY="UP" ;;
                B) _TUI_KEY="DOWN" ;;
                C) _TUI_KEY="RIGHT" ;;
                D) _TUI_KEY="LEFT" ;;
                H) _TUI_KEY="HOME" ;;
                F) _TUI_KEY="END" ;;
                5) IFS= read -rsn1 -t 0.04 k4 || true; _TUI_KEY="PGUP" ;;
                6) IFS= read -rsn1 -t 0.04 k4 || true; _TUI_KEY="PGDN" ;;
                *) _TUI_KEY="ESC" ;;
            esac
        else
            _TUI_KEY="ESC"
        fi
        return 0
    fi
    case "$k" in
        ""|$'\n'|$'\r') _TUI_KEY="ENTER" ;;
        " ")            _TUI_KEY="SPACE" ;;
        $'\t')          _TUI_KEY="TAB" ;;
        $'\x7f'|$'\b')  _TUI_KEY="BACKSPACE" ;;
        *)              _TUI_KEY="CHAR:$k" ;;
    esac
}

_tui_repeat() {
    local ch="$1" n="$2"
    if [[ "$n" -le 0 ]]; then
        return 0
    fi
    local s=""
    printf -v s '%*s' "$n" ''
    printf '%s' "${s// /$ch}"
}

_tui_trunc() {
    local s="$1" max="$2"
    if [[ "$max" -le 0 ]]; then
        return 0
    fi
    if [[ "${#s}" -gt "$max" ]]; then
        if [[ "$max" -gt 1 ]]; then
            printf '%s…' "${s:0:$((max - 1))}"
        else
            printf '%s' "${s:0:1}"
        fi
    else
        printf '%s' "$s"
    fi
}

_tui_goto() {
    printf '\033[%d;%dH' "$1" "$2"
}

_tui_paint_bg() {
    local screen_id="${1:-${FUNCNAME[1]:-tui}}"
    [[ "$TUI_ROWS" -le 0 || "$TUI_COLS" -le 0 ]] && _tui_sync_term_size
    if [[ "$TUI_COLOR_TIER" != "16" ]]; then
        printf '\033[?2026h'
        _TUI_IN_SYNC=1
    fi
    if [[ "$screen_id" != "$_TUI_LAST_SCREEN" || "$TUI_ROWS" -ne "$_TUI_PREV_ROWS" || "$TUI_COLS" -ne "$_TUI_PREV_COLS" ]]; then
        printf '%s%s\033[H\033[2J' "$TC_BG" "$TC_TXT"
        _TUI_LAST_SCREEN="$screen_id"
        _TUI_PREV_ROWS="$TUI_ROWS"
        _TUI_PREV_COLS="$TUI_COLS"
    else
        printf '%s%s\033[H' "$TC_BG" "$TC_TXT"
    fi
}

_tui_end_frame() {
    if [[ "${_TUI_IN_SYNC:-0}" -eq 1 ]]; then
        printf '\033[?2026l'
        _TUI_IN_SYNC=0
    fi
}

_tui_draw_topbar() {
    local bw="$1" left="$2" top="${3:-2}"
    local badge=""
    if [[ "$TUI_LANG" == "es" ]]; then
        badge="${TC_ACC_BG}${TC_INK}${TC_BOLD} ES ${TC_RST}${TC_SURF}${TC_MUTED}│en ${TC_RST}"
    else
        badge="${TC_SURF}${TC_MUTED} es│${TC_RST}${TC_ACC_BG}${TC_INK}${TC_BOLD} EN ${TC_RST}"
    fi
    local brand="CRIPERTOSHELL"
    local beta=" $(_t beta) "
    local lhint="$(_t lang_hint): "
    local fill=$(( bw - 15 - ${#brand} - ${#beta} - ${#lhint} ))
    [[ "$fill" -lt 1 ]] && fill=1

    _tui_goto "$top" "$left"
    printf '%s%s┌%s┐%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
    _tui_goto "$((top + 1))" "$left"
    printf '%s%s│%s %s▌%s %s%s%s %s%s%s%s%s%s%s %s│%s' \
        "$TC_SURF" "$TC_BORDER" "$TC_TXT" \
        "$TC_ACC" "$TC_TXT" \
        "$TC_BOLD" "$brand" "$TC_RST$TC_SURF" \
        "$TC_ACC_BG$TC_INK$TC_BOLD" "$beta" "$TC_RST$TC_SURF" \
        "$(_tui_repeat ' ' "$fill")" \
        "$TC_MUTED" "$lhint" \
        "$badge" \
        "$TC_SURF$TC_BORDER" "$TC_RST"
    _tui_goto "$((top + 2))" "$left"
    printf '%s%s└%s┘%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
}

_tui_draw_footer_bar() {
    local bw="$1" left="$2" text="$3"
    local row=$((TUI_ROWS - 1))
    local inner=$((bw - 2))
    local txt="$(_tui_trunc "$text" "$inner")"
    local pad=$((inner - ${#txt}))
    [[ "$pad" -lt 0 ]] && pad=0
    _tui_goto "$row" "$left"
    printf '%s%s %s%s %s' "$TC_ELEV" "$TC_MUTED" "$txt" "$(_tui_repeat ' ' "$pad")" "$TC_RST"
    _tui_end_frame
}

_tui_check_min_size() {
    _tui_sync_term_size
    if [[ "$TUI_COLS" -ge 76 && "$TUI_ROWS" -ge 22 ]]; then
        return 0
    fi
    _tui_paint_bg "small"
    _tui_goto 2 3
    printf '%s%s%s' "$TC_ACC$TC_BOLD" "$(_tui_trunc "$(printf "$(_t small_term)" "$TUI_COLS" "$TUI_ROWS")" $((TUI_COLS - 4)))" "$TC_RST"
    _tui_end_frame
    return 1
}

# ── Diagnóstico cacheado para TUI ─────────────────────────────────────────────
TUI_DIAG_READY=0
TUI_DIAG_DISTRO="Arch Linux"
TUI_DIAG_DE="TTY"
TUI_DIAG_PARU=0
TUI_DIAG_MON_COUNT=0
TUI_DIAG_MON_SUMMARY="-"
TUI_DIAG_KBD="-"
TUI_DIAG_WP=""
TUI_DIAG_GTK4=0
TUI_DIAG_REMBG=0
TUI_DIAG_HYPR=0
TUI_DIAG_REPO_CNT=0
TUI_DIAG_AUR_CNT=0
TUI_DIAG_INST_CNT=0
TUI_DIAG_NOCTALIA=0
declare -a TUI_DIAG_MON_ROWS=()

_tui_refresh_pkg_preview() {
    TUI_DIAG_REPO_CNT=0
    TUI_DIAG_AUR_CNT=0
    TUI_DIAG_INST_CNT=0
    TUI_DIAG_NOCTALIA=0
    [[ -f "$PAQUETES_FILE" ]] || return 0

    local qs_spec
    qs_spec="$(_resolve_quickshell_pkg_spec)"

    local -A _inst_set=()
    local -A _repo_set=()
    local p
    while IFS= read -r p; do
        [[ -n "$p" ]] && _inst_set["$p"]=1
    done < <(pacman -Qq 2>/dev/null || true)

    if [[ -n "${_inst_set[noctalia-qs]:-}" ]]; then
        TUI_DIAG_NOCTALIA=1
    elif _detect_noctalia_conflict; then
        TUI_DIAG_NOCTALIA=1
    fi

    while IFS= read -r p; do
        [[ -n "$p" ]] && _repo_set["$p"]=1
    done < <(pacman -Slq 2>/dev/null || true)
    while IFS= read -r p; do
        [[ -n "$p" ]] && _repo_set["$p"]=1
    done < <(pacman -Sgq 2>/dev/null || true)

    local has_qs_bin=0
    command -v qs >/dev/null 2>&1 && has_qs_bin=1

    local tok installed_flag pkg base_pkg
    while IFS= read -r tok; do
        [[ -z "$tok" || "$tok" == "paru" ]] && continue
        if [[ "$tok" == "quickshell" || "$tok" == "quickshell-git" || "$tok" == "aur/quickshell-git" || "$tok" == "extra/quickshell" ]]; then
            pkg="$qs_spec"
        else
            pkg="$tok"
        fi
        base_pkg="${pkg#*/}"
        installed_flag=0
        if [[ "$pkg" == "quickshell" || "$pkg" == "extra/quickshell" ]]; then
            if [[ "$has_qs_bin" -eq 1 && -z "${_inst_set[noctalia-qs]:-}" ]]; then
                installed_flag=1
            fi
        elif [[ "$pkg" == "aur/quickshell-git" ]]; then
            if [[ "$has_qs_bin" -eq 1 && -n "${_inst_set[quickshell-git]:-}" ]]; then
                installed_flag=1
            fi
        elif [[ -n "${_inst_set[$base_pkg]:-}" ]]; then
            installed_flag=1
        fi
        if [[ "$installed_flag" -eq 1 ]]; then
            TUI_DIAG_INST_CNT=$((TUI_DIAG_INST_CNT + 1))
        elif [[ "$pkg" != aur/* && -n "${_repo_set[$base_pkg]:-}" ]]; then
            TUI_DIAG_REPO_CNT=$((TUI_DIAG_REPO_CNT + 1))
        else
            TUI_DIAG_AUR_CNT=$((TUI_DIAG_AUR_CNT + 1))
        fi
    done < <(awk '
        /^paru -S --needed/ { in_list=1; next }
        in_list && /^[[:space:]]*$/ { in_list=0; next }
        in_list {
            gsub(/\\/, "");
            gsub(/^[[:space:]]+|[[:space:]]+$/, "");
            if ($0 != "" && substr($0, 1, 1) != "#") print $0;
        }
    ' "$PAQUETES_FILE")
}

_tui_collect_diagnostics() {
    if [[ "$TUI_DIAG_READY" -eq 1 ]]; then
        return 0
    fi
    TUI_DIAG_READY=1

    if [[ -r /etc/os-release ]]; then
        local pname=""
        pname="$(awk -F= '$1=="PRETTY_NAME"{gsub(/"/, "", $2); print $2; exit}' /etc/os-release 2>/dev/null || true)"
        [[ -n "$pname" ]] && TUI_DIAG_DISTRO="$pname"
    fi

    TUI_DIAG_DE="${XDG_CURRENT_DESKTOP:-${DESKTOP_SESSION:-TTY}}"
    if command -v paru >/dev/null 2>&1; then
        TUI_DIAG_PARU=1
    else
        TUI_DIAG_PARU=0
    fi

    TUI_DIAG_MON_ROWS=()
    TUI_DIAG_MON_COUNT=0
    local tmp_mon
    tmp_mon="$(mktemp)"
    _detect_monitors >"$tmp_mon" || true
    while IFS= read -r line; do
        [[ -n "$line" ]] && TUI_DIAG_MON_ROWS+=("$line")
    done < "$tmp_mon"
    rm -f "$tmp_mon"
    TUI_DIAG_MON_COUNT="${#TUI_DIAG_MON_ROWS[@]}"
    if [[ "$TUI_DIAG_MON_COUNT" -gt 0 ]]; then
        local _n _w _h _hz _sc _x _y _pri
        IFS=$'\t' read -r _n _w _h _hz _sc _x _y _pri <<< "${TUI_DIAG_MON_ROWS[0]}"
        if [[ "$TUI_DIAG_MON_COUNT" -eq 1 ]]; then
            TUI_DIAG_MON_SUMMARY="$_n (${_w}x${_h}@${_hz})"
        else
            TUI_DIAG_MON_SUMMARY="$TUI_DIAG_MON_COUNT screens (1: $_n)"
        fi
    else
        TUI_DIAG_MON_SUMMARY="0"
    fi

    local kbd=""
    kbd="$(_detect_keyboard_layout || true)"
    if [[ -n "$kbd" ]]; then
        local kl="${kbd%%|*}"
        local kv="${kbd#*|}"
        TUI_DIAG_KBD="$kl${kv:+ ($kv)}"
    else
        TUI_DIAG_KBD="us (fallback)"
    fi

    TUI_DIAG_WP="$(_detect_de_wallpaper "$HOME" "$(id -un)" 1 || true)"

    if pacman -Qq gtk4-live-css >/dev/null 2>&1; then
        TUI_DIAG_GTK4=1
    else
        TUI_DIAG_GTK4=0
    fi

    local rembg_script="$XDG_CONFIG_HOME/quickshell/CripertoShell/scripts/rembg/setup_rembg.sh"
    if [[ -x "$XDG_DATA_HOME/quickshell/rembg_venv/bin/python" ]] || { [[ -f "$rembg_script" ]] && "$rembg_script" --check >/dev/null 2>&1; }; then
        TUI_DIAG_REMBG=1
    else
        TUI_DIAG_REMBG=0
    fi

    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
        TUI_DIAG_HYPR=1
    else
        TUI_DIAG_HYPR=0
    fi

    if [[ -z "$QS_PKG_MODE" ]]; then
        QS_PKG_MODE="bin"
    fi
    _tui_refresh_pkg_preview
}

# ── Modales y Pantallas TUI ───────────────────────────────────────────────────
_tui_modal_gtk4_info() {
    local readme_lines=()
    local readme_loaded=0
    local scroll=0

    while true; do
        if ! _tui_check_min_size; then
            _tui_read_key; local k="$_TUI_KEY"
            [[ "$k" == "RESIZE" ]] && continue
            [[ "$k" == "ESC" || "$k" == "CHAR:q" || "$k" == "CHAR:Q" || "$k" == "QUIT" ]] && return 0
            continue
        fi

        _tui_paint_bg
        local bw=$((TUI_COLS - 6))
        [[ "$bw" -gt 88 ]] && bw=88
        local left=$(( (TUI_COLS - bw) / 2 + 1 ))
        local inner=$((bw - 4))
        local r=2

        _tui_goto "$r" "$left"
        printf '%s%s┌%s┐%s' "$TC_SURF" "$TC_ACC" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))
        local tstr="▌ $(_t gtk4_title)"
        tstr="$(_tui_trunc "$tstr" "$inner")"
        _tui_goto "$r" "$left"
        printf '%s│%s %s%s%s %s│%s' \
            "$TC_ACC_BG$TC_INK" "$TC_ACC_BG$TC_INK$TC_BOLD" \
            "$tstr" \
            "$(_tui_repeat ' ' $((inner - ${#tstr})))" \
            "$TC_RST" "$TC_ACC_BG$TC_INK" "$TC_RST"
        r=$((r + 1))

        local rowtxt
        for rowtxt in "$(_t gtk4_desc1)" "$(_t gtk4_desc2)" "$(_t gtk4_desc3)" "$(_t gtk4_desc4)" "$GTK4_LIVE_CSS_URL"; do
            local tline="$(_tui_trunc "$rowtxt" "$inner")"
            _tui_goto "$r" "$left"
            printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_BORDER" "$TC_TXT" "$tline" "$(_tui_repeat ' ' $((inner - ${#tline})))" "$TC_SURF" "$TC_BORDER" "$TC_RST"
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s├%s┤%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local max_body=$((TUI_ROWS - r - 4))
        [[ "$max_body" -lt 4 ]] && max_body=4
        local i
        for ((i = 0; i < max_body; i++)); do
            local idx=$((scroll + i))
            local line=""
            if [[ "$readme_loaded" -eq 1 && "$idx" -lt "${#readme_lines[@]}" ]]; then
                line="${readme_lines[$idx]}"
                line="${line//$'\r'/}"
                line="${line//$'\t'/  }"
            elif [[ "$i" -eq 1 && "$readme_loaded" -eq 0 ]]; then
                line="$(_t nav_modal)"
            fi
            line="$(_tui_trunc "$line" "$inner")"
            _tui_goto "$r" "$left"
            printf '%s%s│%s %s%s%s %s│%s' "$TC_ELEV" "$TC_BORDER" "$TC_MUTED" "$line" "$(_tui_repeat ' ' $((inner - ${#line})))" "$TC_ELEV" "$TC_BORDER" "$TC_RST"
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        _tui_draw_footer_bar "$bw" "$left" "$(_t nav_modal)"

        local key
        _tui_read_key; key="$_TUI_KEY"
        case "$key" in
            RESIZE) ;;
            ESC|ENTER|SPACE|CHAR:q|CHAR:Q) return 0 ;;
            UP|CHAR:k) [[ "$scroll" -gt 0 ]] && scroll=$((scroll - 1)) ;;
            DOWN|CHAR:j) [[ "$readme_loaded" -eq 1 && $((scroll + max_body)) -lt "${#readme_lines[@]}" ]] && scroll=$((scroll + 1)) ;;
            PGUP) scroll=$((scroll > max_body ? scroll - max_body : 0)) ;;
            PGDN)
                if [[ "$readme_loaded" -eq 1 ]]; then
                    local lim=$(( ${#readme_lines[@]} - max_body ))
                    [[ "$lim" -lt 0 ]] && lim=0
                    scroll=$((scroll + max_body))
                    [[ "$scroll" -gt "$lim" ]] && scroll="$lim"
                fi
                ;;
            CHAR:o|CHAR:O)
                if [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && command -v xdg-open >/dev/null 2>&1; then
                    setsid -f xdg-open "$GTK4_LIVE_CSS_URL" >/dev/null 2>&1 || true
                fi
                ;;
            CHAR:r|CHAR:R)
                if command -v curl >/dev/null 2>&1; then
                    local raw=""
                    raw="$(curl -fsSL --max-time 6 "$GTK4_LIVE_CSS_README_RAW" 2>/dev/null || true)"
                    if [[ -n "$raw" ]]; then
                        readme_lines=()
                        while IFS= read -r rl; do
                            readme_lines+=("$rl")
                        done <<< "$raw"
                        readme_loaded=1
                        scroll=0
                    else
                        readme_lines=("$(_t gtk4_err) $GTK4_LIVE_CSS_URL")
                        readme_loaded=1
                        scroll=0
                    fi
                fi
                ;;
        esac
    done
}

# Opciones configurables del Wizard
TUI_OPT_QS_MODE="bin"
TUI_OPT_INSTALL_PKGS=1
TUI_OPT_INSTALL_PARU=1
TUI_OPT_MON_IDX=0
TUI_OPT_GTK4=0
TUI_OPT_REMBG=0
TUI_OPT_INHERIT_WP=1
TUI_OPT_SYSWIDE=1
TUI_OPT_SERVICES=1
TUI_OPT_HYPR_EXIT=0
TUI_WIZ_INIT=0

_tui_init_wizard_defaults() {
    if [[ "$TUI_WIZ_INIT" -eq 1 ]]; then
        return 0
    fi
    TUI_WIZ_INIT=1
    TUI_OPT_QS_MODE="${QS_PKG_MODE:-bin}"
    TUI_OPT_INSTALL_PKGS=$(( SKIP_PKGS == 1 ? 0 : 1 ))
    TUI_OPT_INSTALL_PARU=$(( TUI_DIAG_PARU == 0 ? 1 : 0 ))
    TUI_OPT_MON_IDX=0
    if [[ "$TUI_DIAG_MON_COUNT" -gt 1 ]]; then
        local idx
        for ((idx = 0; idx < TUI_DIAG_MON_COUNT; idx++)); do
            local _n _w _h _hz _sc _x _y _pri
            IFS=$'\t' read -r _n _w _h _hz _sc _x _y _pri <<< "${TUI_DIAG_MON_ROWS[$idx]}"
            if [[ "$_pri" -eq 1 ]]; then
                TUI_OPT_MON_IDX="$idx"
                break
            fi
        done
    fi
    TUI_OPT_GTK4="$WITH_GTK4_LIVE_CSS"
    TUI_OPT_REMBG=$(( SKIP_REMBG == 1 ? 0 : (TUI_DIAG_REMBG == 1 ? 1 : 0) ))
    TUI_OPT_INHERIT_WP=$(( DEFAULT_WALLPAPER_ONLY == 1 ? 0 : 1 ))
    TUI_OPT_SYSWIDE=$(( NO_SYSTEM_WIDE == 1 ? 0 : 1 ))
    TUI_OPT_SERVICES=$(( SKIP_SERVICES == 1 ? 0 : 1 ))
    TUI_OPT_HYPR_EXIT=$(( TUI_DIAG_HYPR == 1 && NO_HYPR_EXIT == 0 ? 1 : 0 ))
}

_tui_apply_wizard_choices() {
    QS_PKG_MODE="$TUI_OPT_QS_MODE"
    if [[ "$SKIP_PKGS" -eq 0 ]]; then
        TUI_INSTALL_PKGS="$TUI_OPT_INSTALL_PKGS"
        if [[ "$TUI_DIAG_PARU" -eq 0 ]]; then
            TUI_INSTALL_PARU="$TUI_OPT_INSTALL_PARU"
        fi
        if [[ "$TUI_OPT_GTK4" -eq 1 ]]; then
            WITH_GTK4_LIVE_CSS=1
            TUI_SKIP_GTK4_PROMPT=0
        else
            WITH_GTK4_LIVE_CSS=0
            TUI_SKIP_GTK4_PROMPT=1
        fi
    fi
    if [[ "$TUI_DIAG_MON_COUNT" -gt 1 ]]; then
        TUI_PRIMARY_MON_IDX="$TUI_OPT_MON_IDX"
    fi
    if [[ "$SKIP_REMBG" -eq 0 ]]; then
        TUI_INSTALL_REMBG="$TUI_OPT_REMBG"
    fi
    DEFAULT_WALLPAPER_ONLY=$(( TUI_OPT_INHERIT_WP == 1 ? 0 : 1 ))
    if [[ "$TUI_OPT_SYSWIDE" -eq 1 ]]; then
        NO_SYSTEM_WIDE=0
        TUI_DEPLOY_EXISTING_USERS=1
    else
        NO_SYSTEM_WIDE=1
        TUI_DEPLOY_EXISTING_USERS=0
    fi
    SKIP_SERVICES=$(( TUI_OPT_SERVICES == 1 ? 0 : 1 ))
    NO_HYPR_EXIT=$(( TUI_OPT_HYPR_EXIT == 1 ? 0 : 1 ))
}

_tui_screen_confirm_install() {
    local sel=0
    while true; do
        if ! _tui_check_min_size; then
            _tui_read_key; local k="$_TUI_KEY"
            [[ "$k" == "RESIZE" ]] && continue
            [[ "$k" == "ESC" || "$k" == "CHAR:q" || "$k" == "CHAR:Q" ]] && return 2
            continue
        fi

        _tui_paint_bg
        local bw=$((TUI_COLS - 6))
        [[ "$bw" -gt 90 ]] && bw=90
        local left=$(( (TUI_COLS - bw) / 2 + 1 ))
        local inner=$((bw - 4))
        _tui_draw_topbar "$bw" "$left" 2

        local r=6
        # Orange Accent Confirmation Card matching CripertoShellWebsite #instalacion
        _tui_goto "$r" "$left"
        printf '%s%s┌%s┐%s' "$TC_ACC" "$TC_BOLD" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local banner_t="$(_tui_trunc "▌ $(_t conf_banner)" "$inner")"
        _tui_goto "$r" "$left"
        printf '%s %s%s %s' \
            "$TC_ACC_BG$TC_INK$TC_BOLD" \
            "$banner_t" \
            "$(_tui_repeat ' ' $((bw - 2 - ${#banner_t})))" \
            "$TC_RST"
        r=$((r + 1))

        local -a rows=()
        local pkgs_txt=""
        if [[ "$SKIP_PKGS" -eq 1 || "$TUI_OPT_INSTALL_PKGS" -eq 0 ]]; then
            pkgs_txt="$(_t off_label)"
        else
            pkgs_txt="pacman: $TUI_DIAG_REPO_CNT | AUR: $TUI_DIAG_AUR_CNT | Quickshell: $TUI_OPT_QS_MODE"
        fi
        rows+=("$(_t conf_pkgs_line) $pkgs_txt")
        if [[ "$TUI_DIAG_NOCTALIA" -eq 1 && "$TUI_OPT_INSTALL_PKGS" -eq 1 ]]; then
            rows+=("⚠ $(_t conf_conflict)")
        fi
        rows+=("$(_t conf_paths) ~/.config/quickshell/CripertoShell, ~/.config/hypr, ~/.local/state/criperto-os")
        rows+=("$(_t opt_gtk4): $([[ "$TUI_OPT_GTK4" -eq 1 || "$TUI_DIAG_GTK4" -eq 1 ]] && _t done_yes || _t done_no)")
        rows+=("$(_t opt_rembg): $([[ "$TUI_OPT_REMBG" -eq 1 || "$TUI_DIAG_REMBG" -eq 1 ]] && _t done_yes || _t done_no)")
        rows+=("$(_t opt_wp): $([[ "$TUI_OPT_INHERIT_WP" -eq 1 ]] && _t done_yes || _t done_no)")
        rows+=("$(_t opt_sys): $([[ "$TUI_OPT_SYSWIDE" -eq 1 ]] && _t on_label || _t off_label)")
        rows+=("$(_t opt_svc): $([[ "$TUI_OPT_SERVICES" -eq 1 ]] && _t on_label || _t off_label)")
        if [[ "$TUI_DIAG_HYPR" -eq 1 ]]; then
            rows+=("$(_t opt_hypr): $([[ "$TUI_OPT_HYPR_EXIT" -eq 1 ]] && _t done_yes || _t done_no)")
        fi
        rows+=("• $(_t conf_notes_hint)")

        local line
        for line in "${rows[@]}"; do
            local tline="$(_tui_trunc "$line" "$inner")"
            _tui_goto "$r" "$left"
            printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_ACC" "$TC_TXT" "$tline" "$(_tui_repeat ' ' $((inner - ${#tline})))" "$TC_SURF" "$TC_ACC" "$TC_RST"
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s├%s┤%s' "$TC_SURF" "$TC_ACC" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local b0="$(_t conf_btn_go)"
        local b1="$(_t conf_btn_back)"
        local idx label
        for idx in 0 1; do
            label="$([[ "$idx" -eq 0 ]] && printf '%s' "$b0" || printf '%s' "$b1")"
            label="$(_tui_trunc "$label" "$inner")"
            _tui_goto "$r" "$left"
            if [[ "$sel" -eq "$idx" ]]; then
                printf '%s│%s %s %s%s%s %s│%s' \
                    "$TC_SURF$TC_ACC" "$TC_RST" \
                    "$TC_ACC_BG$TC_INK$TC_BOLD" \
                    "$label" "$(_tui_repeat ' ' $((inner - ${#label} - 1)))" \
                    "$TC_RST" "$TC_SURF$TC_ACC" "$TC_RST"
            else
                printf '%s%s│%s  %s%s %s│%s' \
                    "$TC_SURF" "$TC_ACC" "$TC_MUTED" \
                    "$label" "$(_tui_repeat ' ' $((inner - ${#label} - 1)))" \
                    "$TC_SURF$TC_ACC" "$TC_RST"
            fi
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$TC_ACC" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        _tui_draw_footer_bar "$bw" "$left" "$(_t nav_conf)"

        local key
        _tui_read_key; key="$_TUI_KEY"
        case "$key" in
            RESIZE) ;;
            UP|CHAR:k|LEFT)   sel=0 ;;
            DOWN|CHAR:j|RIGHT) sel=1 ;;
            TAB) sel=$(( 1 - sel )) ;;
            CHAR:l|CHAR:L) _tui_toggle_lang ;;
            ESC|CHAR:b|CHAR:B) return 1 ;;
            CHAR:q|CHAR:Q|QUIT) return 2 ;;
            ENTER|SPACE)
                if [[ "$sel" -eq 0 ]]; then
                    return 0
                else
                    return 1
                fi
                ;;
        esac
    done
}

_tui_screen_install_wizard() {
    _tui_collect_diagnostics
    _tui_init_wizard_defaults
    local cursor=0

    while true; do
        # Build dynamic interactive list
        local -a item_ids=()
        if [[ "$SKIP_PKGS" -eq 0 ]]; then
            item_ids+=("qs_mode" "install_pkgs")
            if [[ "$TUI_DIAG_PARU" -eq 0 ]]; then
                item_ids+=("install_paru")
            fi
            item_ids+=("gtk4_live")
        fi
        if [[ "$TUI_DIAG_MON_COUNT" -gt 1 ]]; then
            item_ids+=("primary_mon")
        fi
        if [[ "$SKIP_REMBG" -eq 0 ]]; then
            item_ids+=("rembg")
        fi
        if [[ "$NO_WALLPAPER" -eq 0 ]]; then
            item_ids+=("inherit_wp")
        fi
        item_ids+=("system_wide" "services")
        if [[ "$TUI_DIAG_HYPR" -eq 1 ]]; then
            item_ids+=("hypr_exit")
        fi
        item_ids+=("act_continue" "act_back")

        local total_items="${#item_ids[@]}"
        [[ "$cursor" -ge "$total_items" ]] && cursor=$((total_items - 1))
        [[ "$cursor" -lt 0 ]] && cursor=0

        if ! _tui_check_min_size; then
            _tui_read_key; local k="$_TUI_KEY"
            [[ "$k" == "RESIZE" ]] && continue
            [[ "$k" == "ESC" || "$k" == "CHAR:q" || "$k" == "CHAR:Q" ]] && return 1
            continue
        fi

        _tui_paint_bg
        local bw=$((TUI_COLS - 6))
        [[ "$bw" -gt 92 ]] && bw=92
        local left=$(( (TUI_COLS - bw) / 2 + 1 ))
        local inner=$((bw - 4))
        _tui_draw_topbar "$bw" "$left" 2

        local r=5
        # Card 1: System Diagnostics
        local dtitle="$(_t diag_title)"
        _tui_goto "$r" "$left"
        printf '%s%s┌─ %s%s%s%s┐%s' \
            "$TC_SURF" "$TC_BORDER" \
            "$TC_ACC$TC_BOLD" "$dtitle" "$TC_RST$TC_SURF$TC_BORDER" \
            "$(_tui_repeat '─' $((bw - 5 - ${#dtitle})))" "$TC_RST"
        r=$((r + 1))

        local paru_str="$([[ "$TUI_DIAG_PARU" -eq 1 ]] && _t paru_ok || _t paru_miss)"
        local wp_str="${TUI_DIAG_WP:-$(_t wp_default)}"
        [[ "${#wp_str}" -gt 48 ]] && wp_str="…${wp_str: -47}"
        local pkg_diag="repo: $TUI_DIAG_REPO_CNT | AUR: $TUI_DIAG_AUR_CNT | ok: $TUI_DIAG_INST_CNT"

        local -a dlines=(
            "$(_t diag_distro): $TUI_DIAG_DISTRO   │   $(_t diag_de): $TUI_DIAG_DE"
            "$(_t diag_paru): $paru_str   │   $(_t diag_kbd): $TUI_DIAG_KBD"
            "$(_t diag_mons): $TUI_DIAG_MON_SUMMARY   │   $(_t diag_pkgs): $pkg_diag"
            "$(_t diag_wp): $wp_str"
        )
        local dl
        for dl in "${dlines[@]}"; do
            local td="$(_tui_trunc "$dl" "$inner")"
            _tui_goto "$r" "$left"
            printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_BORDER" "$TC_MUTED" "$td" "$(_tui_repeat ' ' $((inner - ${#td})))" "$TC_SURF" "$TC_BORDER" "$TC_RST"
            r=$((r + 1))
        done
        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        # Card 2: Interactive Options
        local otitle="$(_t opt_title)"
        _tui_goto "$r" "$left"
        printf '%s%s┌─ %s%s%s%s┐%s' \
            "$TC_SURF" "$TC_BORDER" \
            "$TC_ACC$TC_BOLD" "$otitle" "$TC_RST$TC_SURF$TC_BORDER" \
            "$(_tui_repeat '─' $((bw - 5 - ${#otitle})))" "$TC_RST"
        r=$((r + 1))

        local idx id row_label prefix is_btn
        for ((idx = 0; idx < total_items; idx++)); do
            id="${item_ids[$idx]}"
            is_btn=0
            case "$id" in
                qs_mode)
                    local qdesc="$([[ "$TUI_OPT_QS_MODE" == "git" ]] && _t opt_qs_git || _t opt_qs_bin)"
                    row_label="  $(_t opt_qs): ‹ $qdesc ›"
                    ;;
                install_pkgs)
                    prefix="$([[ "$TUI_OPT_INSTALL_PKGS" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    row_label="  $prefix $(_t opt_pkgs)"
                    ;;
                install_paru)
                    prefix="$([[ "$TUI_OPT_INSTALL_PARU" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    row_label="  $prefix $(_t opt_paru)"
                    ;;
                primary_mon)
                    local _mn _mw _mh _mhz _msc _mx _my _mpri
                    IFS=$'\t' read -r _mn _mw _mh _mhz _msc _mx _my _mpri <<< "${TUI_DIAG_MON_ROWS[$TUI_OPT_MON_IDX]}"
                    row_label="  $(_t opt_mon): ‹ $((TUI_OPT_MON_IDX + 1))/$TUI_DIAG_MON_COUNT: $_mn (${_mw}x${_mh}@${_mhz}) ›"
                    ;;
                gtk4_live)
                    if [[ "$TUI_DIAG_GTK4" -eq 1 ]]; then
                        row_label="  [✓] $(_t opt_gtk4_done)  $(_t opt_gtk4_hint)"
                    else
                        prefix="$([[ "$TUI_OPT_GTK4" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                        row_label="  $prefix $(_t opt_gtk4)  $(_t opt_gtk4_hint)"
                    fi
                    ;;
                rembg)
                    if [[ "$TUI_DIAG_REMBG" -eq 1 ]]; then
                        row_label="  [✓] $(_t opt_rembg_done)"
                    else
                        prefix="$([[ "$TUI_OPT_REMBG" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                        row_label="  $prefix $(_t opt_rembg)"
                    fi
                    ;;
                inherit_wp)
                    prefix="$([[ "$TUI_OPT_INHERIT_WP" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    row_label="  $prefix $(_t opt_wp)"
                    ;;
                system_wide)
                    prefix="$([[ "$TUI_OPT_SYSWIDE" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    row_label="  $prefix $(_t opt_sys)"
                    ;;
                services)
                    prefix="$([[ "$TUI_OPT_SERVICES" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    row_label="  $prefix $(_t opt_svc)"
                    ;;
                hypr_exit)
                    prefix="$([[ "$TUI_OPT_HYPR_EXIT" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    row_label="  $prefix $(_t opt_hypr)"
                    ;;
                act_continue)
                    is_btn=1
                    row_label="  $(_t btn_continue)"
                    ;;
                act_back)
                    is_btn=2
                    row_label="  $(_t btn_back)"
                    ;;
            esac

            local tr="$(_tui_trunc "$row_label" "$inner")"
            _tui_goto "$r" "$left"
            if [[ "$idx" -eq "$cursor" ]]; then
                if [[ "$is_btn" -eq 1 ]]; then
                    printf '%s│%s %s%s%s %s│%s' \
                        "$TC_SURF$TC_BORDER" "$TC_ACC_BG$TC_INK$TC_BOLD" \
                        "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" \
                        "$TC_RST" "$TC_SURF$TC_BORDER" "$TC_RST"
                else
                    printf '%s│%s%s▌%s%s%s%s %s│%s' \
                        "$TC_ELEV$TC_BORDER" "$TC_ELEV$TC_ACC" "$TC_BOLD" "$TC_TXT" \
                        "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" \
                        "$TC_RST" "$TC_ELEV$TC_BORDER" "$TC_RST"
                fi
            else
                local fg="$TC_TXT"
                [[ "$is_btn" -eq 1 ]] && fg="$TC_ACC"
                [[ "$is_btn" -eq 2 ]] && fg="$TC_MUTED"
                printf '%s%s│%s %s%s%s %s│%s' \
                    "$TC_SURF" "$TC_BORDER" "$fg" \
                    "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" \
                    "$TC_SURF" "$TC_BORDER" "$TC_RST"
            fi
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        _tui_draw_footer_bar "$bw" "$left" "$(_t nav_wiz)"

        local key
        _tui_read_key; key="$_TUI_KEY"
        local cur_id="${item_ids[$cursor]}"
        case "$key" in
            RESIZE) ;;
            UP|CHAR:k)
                cursor=$(( (cursor - 1 + total_items) % total_items ))
                ;;
            DOWN|CHAR:j|TAB)
                cursor=$(( (cursor + 1) % total_items ))
                ;;
            CHAR:l|CHAR:L)
                _tui_toggle_lang
                ;;
            "CHAR:?"|CHAR:h|CHAR:H)
                _tui_modal_gtk4_info
                ;;
            ESC|CHAR:q|CHAR:Q)
                return 1
                ;;
            LEFT|RIGHT|SPACE|ENTER)
                case "$cur_id" in
                    qs_mode)
                        if [[ "$TUI_OPT_QS_MODE" == "bin" ]]; then
                            TUI_OPT_QS_MODE="git"
                        else
                            TUI_OPT_QS_MODE="bin"
                        fi
                        QS_PKG_MODE="$TUI_OPT_QS_MODE"
                        _tui_refresh_pkg_preview
                        ;;
                    install_pkgs) TUI_OPT_INSTALL_PKGS=$((1 - TUI_OPT_INSTALL_PKGS)) ;;
                    install_paru) TUI_OPT_INSTALL_PARU=$((1 - TUI_OPT_INSTALL_PARU)) ;;
                    primary_mon)
                        if [[ "$key" == "LEFT" ]]; then
                            TUI_OPT_MON_IDX=$(( (TUI_OPT_MON_IDX - 1 + TUI_DIAG_MON_COUNT) % TUI_DIAG_MON_COUNT ))
                        else
                            TUI_OPT_MON_IDX=$(( (TUI_OPT_MON_IDX + 1) % TUI_DIAG_MON_COUNT ))
                        fi
                        ;;
                    gtk4_live)
                        [[ "$TUI_DIAG_GTK4" -eq 0 ]] && TUI_OPT_GTK4=$((1 - TUI_OPT_GTK4))
                        ;;
                    rembg)
                        [[ "$TUI_DIAG_REMBG" -eq 0 ]] && TUI_OPT_REMBG=$((1 - TUI_OPT_REMBG))
                        ;;
                    inherit_wp)  TUI_OPT_INHERIT_WP=$((1 - TUI_OPT_INHERIT_WP)) ;;
                    system_wide) TUI_OPT_SYSWIDE=$((1 - TUI_OPT_SYSWIDE)) ;;
                    services)    TUI_OPT_SERVICES=$((1 - TUI_OPT_SERVICES)) ;;
                    hypr_exit)   TUI_OPT_HYPR_EXIT=$((1 - TUI_OPT_HYPR_EXIT)) ;;
                    act_continue)
                        if [[ "$key" == "ENTER" || "$key" == "SPACE" ]]; then
                            _tui_apply_wizard_choices
                            local crc=0
                            _tui_screen_confirm_install || crc=$?
                            if [[ "$crc" -eq 0 ]]; then
                                return 0
                            elif [[ "$crc" -eq 2 ]]; then
                                return 1
                            fi
                        fi
                        ;;
                    act_back)
                        if [[ "$key" == "ENTER" || "$key" == "SPACE" ]]; then
                            return 1
                        fi
                        ;;
                esac
                ;;
        esac
    done
}

# ── Cabecera Fija DECSTBM + Barra de Progreso ─────────────────────────────────
_tui_render_exec_header() {
    local phase_label="${1:-$TUI_EXEC_MODE_LABEL}"
    _TUI_HEADER_TITLE="$phase_label"
    _tui_sync_term_size
    local bw="$TUI_COLS"
    local inner=$((bw - 4))
    [[ "$inner" -lt 20 ]] && inner=20

    local cur="$TUI_STEP_CURRENT"
    local tot="$TUI_STEP_TOTAL"
    [[ "$tot" -lt 1 ]] && tot=1
    local pct=$(( cur * 100 / tot ))
    [[ "$pct" -gt 100 ]] && pct=100

    local bar_w=$((inner - 24))
    [[ "$bar_w" -lt 10 ]] && bar_w=10
    [[ "$bar_w" -gt 48 ]] && bar_w=48
    local filled=$(( bar_w * pct / 100 ))
    local empty=$(( bar_w - filled ))

    local lang_tag="${TUI_LANG^^}"
    local step_str="$(_t exec_step) $(printf '%02d/%02d' "$cur" "$tot")  [$lang_tag]"
    local title_left="▌ CRIPERTOSHELL  $(_t beta)  —  $TUI_EXEC_MODE_LABEL"
    title_left="$(_tui_trunc "$title_left" $((bw - ${#step_str} - 4)))"
    local gap1=$((bw - 3 - ${#title_left} - ${#step_str}))
    [[ "$gap1" -lt 1 ]] && gap1=1

    local ptxt="  $(_t exec_phase) $phase_label"
    ptxt="$(_tui_trunc "$ptxt" "$inner")"
    local gap2=$((bw - 2 - ${#ptxt}))
    [[ "$gap2" -lt 0 ]] && gap2=0

    local prog_line="  "
    local p_suffix="$(printf ' %3d%%' "$pct")"
    local gap3=$((bw - 4 - bar_w - ${#p_suffix}))
    [[ "$gap3" -lt 0 ]] && gap3=0

    # Save cursor (DECSC), draw rows 1..7, restore cursor (DECRC)
    printf '\0337\033[0m'
    printf '\033[1;1H%s%s\033[K' "$TC_ACC_BG" "$(_tui_repeat '▀' "$bw")"
    printf '\033[2;1H%s %s%s%s%s%s%s%s\033[K' \
        "$TC_SURF" "$TC_ACC$TC_BOLD" "$title_left" "$TC_RST$TC_SURF" \
        "$(_tui_repeat ' ' "$gap1")" "$TC_MUTED" "$step_str" "$TC_RST"
    printf '\033[3;1H%s%s%s%s\033[K' \
        "$TC_SURF$TC_TXT" "$ptxt" "$(_tui_repeat ' ' "$gap2")" "$TC_RST"
    printf '\033[4;1H%s  %s%s%s%s%s%s%s\033[K' \
        "$TC_SURF" \
        "$TC_ACC" "$(_tui_repeat '█' "$filled")" \
        "$TC_BORDER" "$(_tui_repeat '░' "$empty")" \
        "$TC_TXT$TC_BOLD" "$p_suffix" "$(_tui_repeat ' ' "$gap3")$TC_RST"
    printf '\033[5;1H%s%s%s\033[K' "$TC_BG$TC_BORDER" "$(_tui_repeat '─' "$bw")" "$TC_RST"
    printf '\033[6;1H%s  %s%s\033[K' "$TC_BG$TC_MUTED" "$(_tui_trunc "$(_t exec_log)" "$inner")" "$TC_RST"
    printf '\033[7;1H\033[K'
    printf '\0338'
}

_tui_prepare_sudo_before_exec() {
    # Si el comando necesita elevación y sudo aún no tiene ticket en caché,
    # autenticamos fuera de DECSTBM para un prompt limpio.
    if _user_can_sudo && ! sudo -n true 2>/dev/null && [[ -z "${SUDO_ASKPASS:-}" ]]; then
        _tui_leave_alt_screen
        printf '\n  %s%s%s\n\n' "$TC_ACC" "$(_t sudo_prep)" "$TC_RST"
        _init_privilege_escalation || true
        _tui_enter_alt_screen
    fi
}

_tui_start_exec_surface() {
    TUI_EXEC_MODE_LABEL="$1"
    TUI_STEP_CURRENT=0
    TUI_STEP_TOTAL="${2:-9}"

    if _tui_supports_decstbm; then
        _tui_enter_alt_screen
        printf '\033[0m\033[H\033[2J\033[?25h'
        TUI_DECSTBM_ACTIVE=1
        _tui_sync_term_size
        printf '\033[8;%dr' "$TUI_ROWS"
        printf '\033[8;1H'
        _tui_render_exec_header "$TUI_EXEC_MODE_LABEL"
        printf '\033[8;1H'
    else
        _tui_leave_alt_screen
        TUI_DECSTBM_ACTIVE=0
        printf '\n%s▌ CRIPERTOSHELL [%s] — %s (%s)%s\n\n' \
            "$TC_ACC$TC_BOLD" "$(_t beta)" "$TUI_EXEC_MODE_LABEL" "$(_t decstbm_no)" "$TC_RST"
    fi
}

_tui_finish_exec_surface() {
    if [[ "$TUI_DECSTBM_ACTIVE" -eq 1 ]]; then
        printf '\033[r'
        TUI_DECSTBM_ACTIVE=0
    fi
}

_tui_screen_summary() {
    local mode="${1:-install}"
    local rc="${2:-0}"
    local ask_hypr="${3:-0}"

    _tui_enter_alt_screen
    while true; do
        if ! _tui_check_min_size; then
            _tui_read_key; local k="$_TUI_KEY"
            [[ "$k" == "RESIZE" ]] && continue
            break
        fi

        _tui_paint_bg
        local bw=$((TUI_COLS - 6))
        [[ "$bw" -gt 88 ]] && bw=88
        local left=$(( (TUI_COLS - bw) / 2 + 1 ))
        local inner=$((bw - 4))
        _tui_draw_topbar "$bw" "$left" 2

        local r=6
        local hcol="$TC_OK"
        local htxt=""
        if [[ "$mode" == "uninstall" ]]; then
            htxt="$(_t sum_uninst_ok)"
            [[ "$rc" -ne 0 ]] && { hcol="$TC_WARN"; htxt="$(_t sum_warn)"; }
        elif [[ "$FAIL_COUNT" -gt 0 || "$rc" -ne 0 ]]; then
            hcol="$TC_FAIL"
            htxt="$(_t sum_fail)"
        elif [[ "$WARN_COUNT" -gt 0 ]]; then
            hcol="$TC_WARN"
            htxt="$(_t sum_warn)"
        else
            htxt="$(_t sum_ok)"
        fi

        _tui_goto "$r" "$left"
        printf '%s%s┌%s┐%s' "$TC_SURF" "$hcol" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local banner="$(_tui_trunc "▌ $htxt" "$inner")"
        _tui_goto "$r" "$left"
        printf '%s%s│%s %s%s%s%s %s│%s' \
            "$TC_SURF" "$hcol" "$hcol$TC_BOLD" "$banner" \
            "$(_tui_repeat ' ' $((inner - ${#banner})))" "$TC_RST" "$TC_SURF" "$hcol" "$TC_RST"
        r=$((r + 1))

        local stats="$(_t sum_stats) OK | WARN: $WARN_COUNT | FAIL: $FAIL_COUNT"
        stats="$(_tui_trunc "$stats" "$inner")"
        _tui_goto "$r" "$left"
        printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$hcol" "$TC_TXT" "$stats" "$(_tui_repeat ' ' $((inner - ${#stats})))" "$TC_SURF" "$hcol" "$TC_RST"
        r=$((r + 1))

        if [[ "$mode" != "uninstall" ]]; then
            _tui_goto "$r" "$left"
            printf '%s%s├%s┤%s' "$TC_SURF" "$hcol" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
            r=$((r + 1))
            local nl
            for nl in "$(_t sum_notice_t)" "$(_t sum_notice_1)" "$(_t sum_notice_2)" "$(_t sum_notice_3)"; do
                local nlt="$(_tui_trunc "$nl" "$inner")"
                local fg="$TC_TXT"
                [[ "$nl" == "$(_t sum_notice_t)" ]] && fg="$TC_WARN$TC_BOLD"
                [[ "$nl" == "$(_t sum_notice_2)" ]] && fg="$TC_FAIL"
                _tui_goto "$r" "$left"
                printf '%s%s│%s %s%s%s %s│%s' "$TC_ELEV" "$hcol" "$fg" "$nlt" "$(_tui_repeat ' ' $((inner - ${#nlt})))" "$TC_ELEV" "$hcol" "$TC_RST"
                r=$((r + 1))
            done
        fi

        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$hcol" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 2))

        if [[ "$ask_hypr" -eq 1 && "$TUI_DIAG_HYPR" -eq 1 && "$NO_HYPR_EXIT" -eq 0 ]]; then
            local wait_s="${HYPR_EXIT_WAIT_SECONDS:-10}"
            local sec k="" rrc=0 cancelled=0
            for ((sec = wait_s; sec > 0; sec--)); do
                local cmsg="$(printf "$(_t sum_hypr_cd)" "$sec")"
                cmsg="$(_tui_trunc "$cmsg" "$inner")"
                _tui_goto "$r" "$left"
                printf '%s %s%s %s' "$TC_ACC_BG$TC_INK$TC_BOLD" "$cmsg" "$(_tui_repeat ' ' $((bw - 2 - ${#cmsg})))" "$TC_RST"
                _tui_draw_footer_bar "$bw" "$left" "$(_t nav_sum)"
                k=""
                rrc=0
                IFS= read -rsn1 -t 1 k || rrc=$?
                if [[ "$rrc" -eq 0 ]]; then
                    if [[ "$k" == "" || "$k" == $'\n' || "$k" == $'\r' ]]; then
                        break
                    else
                        cancelled=1
                        break
                    fi
                fi
            done
            if [[ "$cancelled" -eq 0 ]]; then
                _tui_leave_alt_screen
                hyprctl dispatch exit >/dev/null 2>&1 || true
                return 0
            else
                ask_hypr=0
                local kmsg="$(_tui_trunc "$(_t sum_hypr_keep)" "$inner")"
                _tui_goto "$r" "$left"
                printf '%s%s%s%s' "$TC_BG$TC_MUTED" "$kmsg" "$(_tui_repeat ' ' $((bw - ${#kmsg})))" "$TC_RST"
            fi
        fi

        local ptxt="  $(_t press_enter)"
        _tui_goto "$((r + 1))" "$left"
        printf '%s%s%s' "$TC_ACC_BG$TC_INK$TC_BOLD" "$ptxt" " $(_tui_repeat ' ' 2)$TC_RST"
        _tui_draw_footer_bar "$bw" "$left" "$(_t nav_sum)"

        local key
        _tui_read_key; key="$_TUI_KEY"
        case "$key" in
            RESIZE) ;;
            CHAR:l|CHAR:L) _tui_toggle_lang ;;
            ENTER|SPACE|ESC|CHAR:q|CHAR:Q|QUIT) break ;;
        esac
    done
    _tui_leave_alt_screen
}

_tui_screen_uninstall() {
    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
        TUI_DIAG_HYPR=1
    else
        TUI_DIAG_HYPR=0
    fi
    local has_gtk4=0
    local conf="${PACMAN_CONF:-/etc/pacman.conf}"
    if pacman -Qq gtk4-live-css >/dev/null 2>&1 || { [[ -r "$conf" ]] && grep -qE '^\[saneaspect\]' "$conf" 2>/dev/null; }; then
        has_gtk4=1
    fi

    local has_other_users=0
    local passwd_file="${PASSWD_FILE:-/etc/passwd}"
    if [[ -r "$passwd_file" ]]; then
        local current_user="$(id -un)"
        local u_name u_pass u_uid u_gid u_gecos u_home u_shell
        while IFS=: read -r u_name u_pass u_uid u_gid u_gecos u_home u_shell; do
            [[ -z "$u_name" || "$u_name" == "$current_user" || "$u_name" == "nobody" ]] && continue
            [[ "$u_uid" =~ ^[0-9]+$ ]] || continue
            (( u_uid >= 1000 && u_uid < 65000 )) || continue
            if [[ -f "$u_home/.local/state/criperto-os/initialized" || -d "$u_home/.config/quickshell/CripertoShell" ]]; then
                has_other_users=1
                break
            fi
        done < "$passwd_file"
    fi

    local opt_gtk4="$REMOVE_GTK4_LIVE_CSS"
    local opt_users=1
    local opt_hypr=$(( TUI_DIAG_HYPR == 1 ? 1 : 0 ))
    local cursor=0

    while true; do
        local -a u_items=()
        [[ "$has_gtk4" -eq 1 ]] && u_items+=("u_gtk4")
        [[ "$has_other_users" -eq 1 ]] && u_items+=("u_users")
        [[ "$TUI_DIAG_HYPR" -eq 1 ]] && u_items+=("u_hypr")
        u_items+=("u_go" "u_back")

        local utot="${#u_items[@]}"
        [[ "$cursor" -ge "$utot" ]] && cursor=$((utot - 1))

        if ! _tui_check_min_size; then
            _tui_read_key; local k="$_TUI_KEY"
            [[ "$k" == "RESIZE" ]] && continue
            [[ "$k" == "ESC" || "$k" == "CHAR:q" || "$k" == "CHAR:Q" ]] && return 1
            continue
        fi

        _tui_paint_bg
        local bw=$((TUI_COLS - 6))
        [[ "$bw" -gt 88 ]] && bw=88
        local left=$(( (TUI_COLS - bw) / 2 + 1 ))
        local inner=$((bw - 4))
        _tui_draw_topbar "$bw" "$left" 2

        local r=6
        local ut="$(_t uninst_title)"
        _tui_goto "$r" "$left"
        printf '%s%s┌─ %s%s%s%s┐%s' \
            "$TC_SURF" "$TC_FAIL" "$TC_FAIL$TC_BOLD" "$ut" "$TC_RST$TC_SURF$TC_FAIL" \
            "$(_tui_repeat '─' $((bw - 5 - ${#ut})))" "$TC_RST"
        r=$((r + 1))

        local info
        for info in "$(_t uninst_keep)" "$(_t uninst_rest)" "$(_t uninst_del)"; do
            local tinf="$(_tui_trunc "$info" "$inner")"
            local col="$TC_TXT"
            [[ "$info" == ✓* ]] && col="$TC_OK"
            [[ "$info" == ✗* ]] && col="$TC_WARN"
            _tui_goto "$r" "$left"
            printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_FAIL" "$col" "$tinf" "$(_tui_repeat ' ' $((inner - ${#tinf})))" "$TC_SURF" "$TC_FAIL" "$TC_RST"
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s├%s┤%s' "$TC_SURF" "$TC_FAIL" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local idx id rlbl pfx
        for ((idx = 0; idx < utot; idx++)); do
            id="${u_items[$idx]}"
            case "$id" in
                u_gtk4)
                    pfx="$([[ "$opt_gtk4" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    rlbl="  $pfx $(_t uninst_gtk4)"
                    ;;
                u_users)
                    pfx="$([[ "$opt_users" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    rlbl="  $pfx $(_t uninst_users)"
                    ;;
                u_hypr)
                    pfx="$([[ "$opt_hypr" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    rlbl="  $pfx $(_t uninst_hypr)"
                    ;;
                u_go)   rlbl="  $(_t uninst_btn_go)" ;;
                u_back) rlbl="  $(_t btn_back)" ;;
            esac
            local tr="$(_tui_trunc "$rlbl" "$inner")"
            _tui_goto "$r" "$left"
            if [[ "$idx" -eq "$cursor" ]]; then
                if [[ "$id" == "u_go" ]]; then
                    printf '%s│%s %s%s%s %s│%s' "$TC_SURF$TC_FAIL" "$TC_ACC_BG$TC_INK$TC_BOLD" "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" "$TC_RST" "$TC_SURF$TC_FAIL" "$TC_RST"
                else
                    printf '%s│%s%s▌%s%s%s%s %s│%s' "$TC_ELEV$TC_FAIL" "$TC_ELEV$TC_ACC" "$TC_BOLD" "$TC_TXT" "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" "$TC_RST" "$TC_ELEV$TC_FAIL" "$TC_RST"
                fi
            else
                printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_FAIL" "$TC_TXT" "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" "$TC_SURF" "$TC_FAIL" "$TC_RST"
            fi
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$TC_FAIL" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        _tui_draw_footer_bar "$bw" "$left" "$(_t nav_wiz)"

        local key
        _tui_read_key; key="$_TUI_KEY"
        local cur_id="${u_items[$cursor]}"
        case "$key" in
            RESIZE) ;;
            UP|CHAR:k) cursor=$(( (cursor - 1 + utot) % utot )) ;;
            DOWN|CHAR:j|TAB) cursor=$(( (cursor + 1) % utot )) ;;
            CHAR:l|CHAR:L) _tui_toggle_lang ;;
            ESC|CHAR:q|CHAR:Q) return 1 ;;
            ENTER|SPACE)
                case "$cur_id" in
                    u_gtk4) opt_gtk4=$((1 - opt_gtk4)) ;;
                    u_users) opt_users=$((1 - opt_users)) ;;
                    u_hypr) opt_hypr=$((1 - opt_hypr)) ;;
                    u_back) return 1 ;;
                    u_go)
                        TUI_UNINSTALL_CONFIRMED=1
                        REMOVE_GTK4_LIVE_CSS="$opt_gtk4"
                        TUI_UNINSTALL_GTK4_DECIDED=1
                        TUI_UNINSTALL_OTHER_USERS="$opt_users"
                        TUI_UNINSTALL_EXIT_HYPR="$opt_hypr"
                        NO_HYPR_EXIT=$(( opt_hypr == 1 ? 0 : 1 ))

                        _tui_prepare_sudo_before_exec
                        _tui_start_exec_surface "$(_t exec_uninstall)" 2
                        local urc=0
                        phase_uninstall || urc=$?
                        _tui_finish_exec_surface
                        _tui_screen_summary "uninstall" "$urc" "$opt_hypr"
                        return "$urc"
                        ;;
                esac
                ;;
        esac
    done
}

_tui_run_install_pipeline() {
    _tui_prepare_sudo_before_exec
    _tui_start_exec_surface "$(_t exec_running)" 9

    local irc=0
    phase_pkgs || irc=$?
    if [[ "$irc" -eq 0 ]]; then
        phase_repos || irc=$?
    fi
    if [[ "$irc" -eq 0 ]]; then
        _configure_hypr_monitors_and_workspaces || irc=$?
        _configure_hypr_input_layout || irc=$?
        phase_dotfiles || irc=$?
        phase_themes || irc=$?
        phase_post || irc=$?
        phase_system_multiuser || irc=$?
        phase_raiz || irc=$?
    fi
    local verify_rc=0
    phase_verify || verify_rc=$?
    [[ "$irc" -ne 0 ]] && verify_rc="$irc"

    _tui_finish_exec_surface
    local ask_exit=$(( TUI_OPT_HYPR_EXIT == 1 ? 1 : 0 ))
    _tui_screen_summary "install" "$verify_rc" "$ask_exit"
    _print_session_notice
    return "$verify_rc"
}

_tui_run_verify_pipeline() {
    _tui_start_exec_surface "$(_t verify_title)" 2
    local vrc=0
    FAIL_COUNT=0
    WARN_COUNT=0
    phase_verify || vrc=$?
    _tui_finish_exec_surface
    _tui_screen_summary "verify" "$vrc" 0
    return "$vrc"
}

_tui_screen_home() {
    local sel=0
    while true; do
        if ! _tui_check_min_size; then
            _tui_read_key; local k="$_TUI_KEY"
            [[ "$k" == "RESIZE" ]] && continue
            [[ "$k" == "ESC" || "$k" == "CHAR:q" || "$k" == "CHAR:Q" || "$k" == "QUIT" ]] && return 0
            continue
        fi

        _tui_paint_bg
        local bw=$((TUI_COLS - 6))
        [[ "$bw" -gt 84 ]] && bw=84
        local left=$(( (TUI_COLS - bw) / 2 + 1 ))
        local inner=$((bw - 4))
        _tui_draw_topbar "$bw" "$left" 2

        local r=6
        _tui_goto "$r" "$left"
        printf '%s%s┌%s┐%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        # Wordmark ASCII Cine-Bloques
        local -a logo=(
            " ██████╗██████╗ ██╗██████╗ ███████╗██████╗ ████████╗ ██████╗ "
            "██╔════╝██╔══██╗██║██╔══██╗██╔════╝██╔══██╗╚══██╔══╝██╔═══██╗"
            "██║     ██████╔╝██║██████╔╝█████╗  ██████╔╝   ██║   ██║   ██║"
            "██║     ██╔══██╗██║██╔═══╝ ██╔══╝  ██╔══██╗   ██║   ██║   ██║"
            "╚██████╗██║  ██║██║██║     ███████╗██║  ██║   ██║   ╚██████╔╝"
        )
        local lline
        for lline in "${logo[@]}"; do
            local tl="$(_tui_trunc "$lline" "$inner")"
            _tui_goto "$r" "$left"
            printf '%s%s│%s %s%s%s%s %s│%s' "$TC_SURF" "$TC_BORDER" "$TC_ACC$TC_BOLD" "$tl" "$(_tui_repeat ' ' $((inner - ${#tl})))" "$TC_RST" "$TC_SURF" "$TC_BORDER" "$TC_RST"
            r=$((r + 1))
        done

        local sub="▌ $(_t home_title) — $(_t tagline)"
        sub="$(_tui_trunc "$sub" "$inner")"
        _tui_goto "$r" "$left"
        printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_BORDER" "$TC_TXT$TC_BOLD" "$sub" "$(_tui_repeat ' ' $((inner - ${#sub})))" "$TC_SURF" "$TC_BORDER" "$TC_RST"
        r=$((r + 1))

        local intro="$(_tui_trunc "  $(_t home_intro)" "$inner")"
        _tui_goto "$r" "$left"
        printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_BORDER" "$TC_MUTED" "$intro" "$(_tui_repeat ' ' $((inner - ${#intro})))" "$TC_SURF" "$TC_BORDER" "$TC_RST"
        r=$((r + 1))

        _tui_goto "$r" "$left"
        printf '%s%s├%s┤%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local -a opts=(
            "1) $(_t menu_install)"
            "2) $(_t menu_verify)"
            "3) $(_t menu_uninstall)"
            "4) $(_t menu_quit)"
        )
        local i
        for ((i = 0; i < 4; i++)); do
            local ot="$(_tui_trunc "  ${opts[$i]}" "$inner")"
            _tui_goto "$r" "$left"
            if [[ "$i" -eq "$sel" ]]; then
                if [[ "$i" -eq 0 ]]; then
                    printf '%s│%s %s%s%s %s│%s' \
                        "$TC_SURF$TC_BORDER" "$TC_ACC_BG$TC_INK$TC_BOLD" \
                        "$ot" "$(_tui_repeat ' ' $((inner - ${#ot})))" \
                        "$TC_RST" "$TC_SURF$TC_BORDER" "$TC_RST"
                else
                    printf '%s│%s%s▌%s%s%s%s %s│%s' \
                        "$TC_ELEV$TC_BORDER" "$TC_ELEV$TC_ACC" "$TC_BOLD" "$TC_TXT" \
                        "$ot" "$(_tui_repeat ' ' $((inner - ${#ot})))" \
                        "$TC_RST" "$TC_ELEV$TC_BORDER" "$TC_RST"
                fi
            else
                printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_BORDER" "$TC_TXT" "$ot" "$(_tui_repeat ' ' $((inner - ${#ot})))" "$TC_SURF" "$TC_BORDER" "$TC_RST"
            fi
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s├%s┤%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local dmode="$(_tui_supports_decstbm && _t decstbm_yes || _t decstbm_no)"
        local sinfo="$(_t sys_env): ${TUI_COLOR_TIER} | $dmode | TERM=${TERM:-unknown} | ${TUI_COLS}x${TUI_ROWS}"
        sinfo="$(_tui_trunc "$sinfo" "$inner")"
        _tui_goto "$r" "$left"
        printf '%s%s│%s %s%s%s %s│%s' "$TC_ELEV" "$TC_BORDER" "$TC_MUTED" "$sinfo" "$(_tui_repeat ' ' $((inner - ${#sinfo})))" "$TC_ELEV" "$TC_BORDER" "$TC_RST"
        r=$((r + 1))

        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        _tui_draw_footer_bar "$bw" "$left" "$(_t nav_home)"

        local key
        _tui_read_key; key="$_TUI_KEY"
        case "$key" in
            RESIZE) ;;
            UP|CHAR:k)       sel=$(( (sel + 3) % 4 )) ;;
            DOWN|CHAR:j|TAB) sel=$(( (sel + 1) % 4 )) ;;
            CHAR:l|CHAR:L)   _tui_toggle_lang ;;
            CHAR:1) sel=0; key="ENTER" ;;
            CHAR:2) sel=1; key="ENTER" ;;
            CHAR:3) sel=2; key="ENTER" ;;
            CHAR:4|ESC|CHAR:q|CHAR:Q|QUIT) return 0 ;;
        esac

        if [[ "$key" == "ENTER" || "$key" == "SPACE" ]]; then
            case "$sel" in
                0)
                    if _tui_screen_install_wizard; then
                        _tui_run_install_pipeline
                        return $?
                    fi
                    ;;
                1)
                    _tui_run_verify_pipeline || true
                    ;;
                2)
                    if _tui_screen_uninstall; then
                        return 0
                    fi
                    ;;
                3)
                    return 0
                    ;;
            esac
        fi
    done
}

_tui_entry() {
    local start_screen="${1:-home}"
    TUI_ACTIVE=1
    _tui_detect_lang
    _tui_init_i18n
    _tui_init_colors
    _tui_sync_term_size

    trap _cleanup_on_exit EXIT INT TERM
    trap _tui_on_winch WINCH

    _tui_enter_alt_screen
    local rc=0
    if [[ "$start_screen" == "uninstall" ]]; then
        _tui_screen_uninstall || rc=$?
        if [[ "$rc" -eq 1 && "${TUI_UNINSTALL_CONFIRMED:-0}" -eq 0 ]]; then
            rc=0
        fi
    else
        _tui_screen_home || rc=$?
    fi
    _tui_cleanup
    return "$rc"
}

_tui_can_run() {
    [[ "$NO_TUI" -eq 0 && "$AUTO_YES" -eq 0 && "$CHECK_ONLY" -eq 0 && -t 0 && -t 1 ]]
}

# ── Flujo principal ───────────────────────────────────────────────────────────
main() {
    if _tui_can_run; then
        if [[ "$UNINSTALL" -eq 1 ]]; then
            _tui_entry "uninstall"
            exit $?
        else
            _tui_entry "home"
            exit $?
        fi
    fi

    if [[ "$UNINSTALL" -eq 1 ]]; then
        phase_uninstall
        exit $?
    fi
    if [[ "$CHECK_ONLY" -eq 1 ]]; then
        phase_verify
        exit $?
    fi

    phase_pkgs
    phase_repos
    _configure_hypr_monitors_and_workspaces
    _configure_hypr_input_layout
    phase_dotfiles
    phase_themes
    phase_post
    phase_system_multiuser
    phase_raiz
    local verify_rc=0
    phase_verify || verify_rc=$?
    _print_session_notice
    _prompt_hyprland_session_restart "$verify_rc"
    return "$verify_rc"
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
