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
SKIP_NOTES="${SKIP_NOTES:-0}"
NO_SYSTEM_WIDE="${NO_SYSTEM_WIDE:-0}"
NO_HYPR_EXIT="${NO_HYPR_EXIT:-0}"
WITH_GTK4_LIVE_CSS="${WITH_GTK4_LIVE_CSS:-0}"
NO_TUI="${NO_TUI:-0}"
TEST_MODE="${TEST_MODE:-0}"
DO_PACMAN_SYU="${DO_PACMAN_SYU:-}"
TUI_PACMAN_SYU="${TUI_PACMAN_SYU:-}"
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
TUI_INSTALL_NOTES="${TUI_INSTALL_NOTES:-}"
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
SUDO_ASKPASS_LABEL=""
SUDO_ASKPASS_TMP=""
DISTRO_PRETTY="Desconocida"
DISTRO_ID=""
DISTRO_ID_LIKE=""
DISTRO_IS_ARCH=0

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
      --skip-notes    Omite la instalación/asociación MIME de criperto-notes
      --no-system-wide Omite instalación global (/usr/local/bin, /etc/skel y otros usuarios)
      --with-raiz     Instala hooks/archivos de sistema opcionales definidos en raiz-paths.txt vía elevación
      --with-gtk4-live-css Instala gtk4-live-css sin preguntar (recarga CSS GTK4 en vivo)
      --default-wallpaper Ignora wallpaper previo del DE y usa el default de CripertoOS
      --no-wallpaper  Omite generación inicial de paleta matugen / wallpaper cache
      --no-exit       No solicita reiniciar sesión de Hyprland al finalizar
      --no-tui        Ejecuta en modo terminal clásico sin interfaz interactiva TUI
      --syu           Actualiza el sistema completo con pacman -Syu antes de instalar
      --no-syu        Omite la actualización previa con pacman -Syu
      --test          Modo simulación (dry-run): probá la TUI completa sin modificar tu sistema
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
            --skip-notes)       SKIP_NOTES=1; shift ;;
            --no-system-wide)   NO_SYSTEM_WIDE=1; shift ;;
            --with-raiz)        WITH_RAIZ=1; shift ;;
            --with-gtk4-live-css) WITH_GTK4_LIVE_CSS=1; shift ;;
            --default-wallpaper) DEFAULT_WALLPAPER_ONLY=1; shift ;;
            --no-wallpaper)     NO_WALLPAPER=1; shift ;;
            --no-exit)          NO_HYPR_EXIT=1; shift ;;
            --no-tui)           NO_TUI=1; shift ;;
            --syu)              DO_PACMAN_SYU=1; shift ;;
            --no-syu)           DO_PACMAN_SYU=0; shift ;;
            --test)             TEST_MODE=1; shift ;;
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

# ── Validación de distribución basada en Arch (/etc/os-release) ───────────────
_detect_distro_info() {
    local os_rel="${OS_RELEASE_FILE:-/etc/os-release}"
    DISTRO_PRETTY="Desconocida"
    DISTRO_ID=""
    DISTRO_ID_LIKE=""
    DISTRO_IS_ARCH=0

    [[ -r "$os_rel" ]] || return 1

    local pname="" name="" id_val="" id_like_val=""
    local line k v
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" || "$line" == \#* || "$line" != *=* ]] && continue
        k="${line%%=*}"
        v="${line#*=}"
        v="${v%$'\r'}"
        if [[ "$v" == \"*\" && "$v" == *\" ]]; then
            v="${v:1:${#v}-2}"
        elif [[ "$v" == \'*\' && "$v" == *\' ]]; then
            v="${v:1:${#v}-2}"
        fi
        case "$k" in
            PRETTY_NAME) pname="$v" ;;
            NAME)        name="$v" ;;
            ID)          id_val="${v,,}" ;;
            ID_LIKE)     id_like_val="${v,,}" ;;
        esac
    done < "$os_rel"

    DISTRO_ID="$id_val"
    DISTRO_ID_LIKE="$id_like_val"
    DISTRO_PRETTY="${pname:-${name:-${id_val:-Desconocida}}}"

    case " $id_val $id_like_val " in
        *" arch "*|*" archlinux "*|*" archarm "*|*" arch32 "*)
            DISTRO_IS_ARCH=1
            return 0
            ;;
    esac
    case "$id_val" in
        arch|archlinux|archarm|arch32|cachyos|endeavouros|manjaro|manjaro-arm|garuda|artix|arcolinux|archcraft|rebornos|parabola|hyperbola|archbang|blackarch|xerolinux|blendos)
            DISTRO_IS_ARCH=1
            return 0
            ;;
    esac
    return 1
}

_assert_arch_distro() {
    if _detect_distro_info; then
        return 0
    fi
    printf "\n  ${C_RED}[ERROR]${C_RST} Distribución no compatible: %s\n" "$DISTRO_PRETTY" >&2
    printf "  Verificado en %s → ID=%s%s\n" \
        "${OS_RELEASE_FILE:-/etc/os-release}" \
        "${DISTRO_ID:-desconocido}" \
        "${DISTRO_ID_LIKE:+, ID_LIKE=$DISTRO_ID_LIKE}" >&2
    printf "  CripertoOS requiere Arch Linux o una distribución basada en Arch (pacman).\n" >&2
    printf "  Instalación cancelada.\n\n" >&2
    return 1
}

# ── Escalado de privilegios unificado (sudo -A / sudo / pkexec) ──────────────
_detect_sudo_askpass() {
    [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] || return 1
    command -v sudo >/dev/null 2>&1 || return 1

    if [[ -n "${SUDO_ASKPASS:-}" && -x "${SUDO_ASKPASS:-}" ]]; then
        [[ -z "$SUDO_ASKPASS_LABEL" ]] && SUDO_ASKPASS_LABEL="$(basename "$SUDO_ASKPASS")"
        return 0
    fi

    local sudo_conf="${SUDO_CONF_FILE:-/etc/sudo.conf}"
    if [[ -r "$sudo_conf" ]]; then
        local conf_ap=""
        conf_ap="$(awk '/^[[:space:]]*Path[[:space:]]+askpass[[:space:]]+/ { print $3; exit }' "$sudo_conf" 2>/dev/null || true)"
        if [[ -n "$conf_ap" && -x "$conf_ap" ]]; then
            export SUDO_ASKPASS="$conf_ap"
            SUDO_ASKPASS_LABEL="$(basename "$conf_ap")"
            return 0
        fi
    fi

    local cand resolved=""
    for cand in \
        ksshaskpass \
        /usr/lib/ssh/ksshaskpass \
        /usr/bin/ksshaskpass \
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
            SUDO_ASKPASS_LABEL="$(basename "$resolved")"
            return 0
        fi
    done

    # Fallback gráfico liviano cuando kdialog / zenity / yad están instalados
    if [[ -n "${SUDO_ASKPASS_TMP:-}" && -x "${SUDO_ASKPASS_TMP:-}" ]]; then
        export SUDO_ASKPASS="$SUDO_ASKPASS_TMP"
        return 0
    fi
    local gui_tool="" gui_bin=""
    for gui_tool in kdialog zenity yad; do
        gui_bin="$(command -v "$gui_tool" 2>/dev/null || true)"
        if [[ -n "$gui_bin" && -x "$gui_bin" ]]; then
            local wrapper=""
            wrapper="$(mktemp /tmp/criperto-askpass.XXXXXX 2>/dev/null || true)"
            if [[ -n "$wrapper" ]]; then
                case "$gui_tool" in
                    kdialog)
                        printf '#!/usr/bin/env bash\nexec %q --password "${1:-Contraseña de administrador (sudo):}" --title "CripertoOS — sudo"\n' "$gui_bin" > "$wrapper"
                        ;;
                    zenity)
                        printf '#!/usr/bin/env bash\nexec %q --password --title="CripertoOS — sudo"\n' "$gui_bin" > "$wrapper"
                        ;;
                    yad)
                        printf '#!/usr/bin/env bash\nexec %q --entry --hide-text --title="CripertoOS — sudo" --text="${1:-Contraseña de administrador (sudo):}"\n' "$gui_bin" > "$wrapper"
                        ;;
                esac
                chmod 700 "$wrapper"
                SUDO_ASKPASS_TMP="$wrapper"
                SUDO_ASKPASS_LABEL="$gui_tool"
                export SUDO_ASKPASS="$wrapper"
                _register_cleanup_traps
                return 0
            fi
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
    if [[ -n "${SUDO_ASKPASS_TMP:-}" ]]; then
        rm -f "$SUDO_ASKPASS_TMP" 2>/dev/null || true
        SUDO_ASKPASS_TMP=""
    fi
    if declare -F _tui_cleanup >/dev/null 2>&1; then
        _tui_cleanup
    fi
}

_register_cleanup_traps() {
    trap _cleanup_on_exit EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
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
    _register_cleanup_traps
}

_init_privilege_escalation() {
    if [[ -n "${PRIV_MODE:-}" ]]; then
        return 0
    fi

    if _user_can_sudo; then
        if _detect_sudo_askpass; then
            log_info "Askpass gráfico disponible → usando 'sudo -A' (${SUDO_ASKPASS_LABEL:-$SUDO_ASKPASS})"
            if sudo -A -v 2>/dev/null; then
                PRIV_MODE="sudo-askpass"
                _start_sudo_keepalive
                log_ok "Autenticación sudo (-A askpass: ${SUDO_ASKPASS_LABEL:-$SUDO_ASKPASS}) activa"
                return 0
            else
                log_warn "sudo -A cancelado o falló; usando sudo interactivo en terminal"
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

# ── Carga de sub-módulos (top-level para preservar declare -a / -A globales) ─
for _crip_mod in packages.sh hardware_and_themes.sh uninstall_verify.sh tui.sh; do
    _crip_mod_path="$SCRIPT_DIR/scripts/$_crip_mod"
    if [[ ! -r "$_crip_mod_path" ]]; then
        printf "\n  ${C_RED}[ERROR]${C_RST} Falta módulo requerido: %s\n" "$_crip_mod_path" >&2
        exit 1
    fi
    # shellcheck source=/dev/null
    source "$_crip_mod_path"
done
unset _crip_mod _crip_mod_path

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
        if [[ "$TEST_MODE" -eq 1 ]]; then
            _tui_sim_uninstall_pipeline
            exit $?
        fi
        phase_uninstall
        exit $?
    fi
    if [[ "$CHECK_ONLY" -eq 1 ]]; then
        phase_verify
        exit $?
    fi
    if [[ "$TEST_MODE" -eq 1 ]]; then
        _tui_sim_install_pipeline
        exit $?
    fi

    _assert_arch_distro || exit 1
    _detect_distro_info || true
    log_ok "Distribución Arch compatible detectada (/etc/os-release): $DISTRO_PRETTY"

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
