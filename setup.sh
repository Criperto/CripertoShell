#!/usr/bin/env bash
set -euo pipefail

# ─────────────────────────────────────────────────────────────────────────────
# CripertoOS setup.sh — Instalador unificado de dotfiles (Arch + Hyprland)
# Entrypoint liviano que orquesta sdata/{lib,steps,tui} + sdata/manifests/.
# ─────────────────────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOME_SRC="$SCRIPT_DIR/dots"
ASSETS_DIR="$SCRIPT_DIR/assets"
PAQUETES_FILE="$SCRIPT_DIR/sdata/manifests/packages.txt"
PATHS_FILE="$SCRIPT_DIR/sdata/manifests/dots.txt"

QUICKSHELL_REPO="${QUICKSHELL_REPO:-https://github.com/Criperto/Quickshell-config.git}"
HYPRLAND_REPO="${HYPRLAND_REPO:-https://github.com/Criperto/Hyprland-config.git}"
NOTES_REPO="${NOTES_REPO:-https://github.com/Criperto/notes.git}"
OS_REPO="${OS_REPO:-https://github.com/Criperto/CripertoShell.git}"
REPO_BRANCH="${REPO_BRANCH:-main}"
CHANNEL_BRANCH="${CHANNEL_BRANCH:-}"
OS_BRANCH="${OS_BRANCH:-}"
QUICKSHELL_BRANCH="${QUICKSHELL_BRANCH:-}"
HYPRLAND_BRANCH="${HYPRLAND_BRANCH:-}"
_REPO_BRANCH_EXPLICIT="${_REPO_BRANCH_EXPLICIT:-0}"
[[ "$REPO_BRANCH" != "main" ]] && _REPO_BRANCH_EXPLICIT=1

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

CRIPERTO_STATE_DIR="${CRIPERTO_STATE_DIR:-$XDG_STATE_HOME/criperto-os}"
BASELINE_DIR="$CRIPERTO_STATE_DIR/baseline"
MANIFEST_FILE="$CRIPERTO_STATE_DIR/manifest.tsv"
REPOS_STATE_FILE="$CRIPERTO_STATE_DIR/repos-state.env"
DOTS_HASHES_FILE="$CRIPERTO_STATE_DIR/dots-hashes.tsv"
HYPR_TRACKED_FILE="$CRIPERTO_STATE_DIR/hypr-tracked.manifest"
UPDATE_BACKUPS_DIR="$CRIPERTO_STATE_DIR/update-backups"
SYSTEM_CHANGES_FILE="$CRIPERTO_STATE_DIR/system-changes.env"
PREV_GSETTINGS_FILE="$CRIPERTO_STATE_DIR/prev-gsettings.env"

AUTO_YES="${AUTO_YES:-0}"
CHECK_ONLY="${CHECK_ONLY:-0}"
UPDATE_MODE="${UPDATE_MODE:-0}"
REINSTALL="${REINSTALL:-0}"
CHECK_UPDATES="${CHECK_UPDATES:-0}"
LIST_BRANCHES="${LIST_BRANCHES:-0}"
REPAIR_MODE="${REPAIR_MODE:-0}"
CHECK_JSON="${CHECK_JSON:-0}"
STARTUP_CHECK="${STARTUP_CHECK:-0}"
PAUSE_ON_EXIT="${PAUSE_ON_EXIT:-0}"
ROLLBACK_UPDATE="${ROLLBACK_UPDATE:-0}"
ROLLBACK_TARGET="${ROLLBACK_TARGET:-}"
SKIP_OS_SELF_UPDATE="${SKIP_OS_SELF_UPDATE:-0}"
USE_LOCAL_REPOS="${USE_LOCAL_REPOS:-0}"
UPDATE_DOTS="${UPDATE_DOTS:-ask}"
CONFLICT_POLICY="${CONFLICT_POLICY:-ask}"
_UPDATE_DOTS_EXPLICIT="${_UPDATE_DOTS_EXPLICIT:-0}"
_CONFLICT_POLICY_EXPLICIT="${_CONFLICT_POLICY_EXPLICIT:-0}"
_SKIP_PKGS_EXPLICIT="${_SKIP_PKGS_EXPLICIT:-0}"
_NO_SYSWIDE_EXPLICIT="${_NO_SYSWIDE_EXPLICIT:-0}"
UNINSTALL="${UNINSTALL:-0}"
_ORIG_ARGS=("$@")
REMOVE_GTK4_LIVE_CSS="${REMOVE_GTK4_LIVE_CSS:-0}"
SKIP_PKGS="${SKIP_PKGS:-0}"
SKIP_CLONE="${SKIP_CLONE:-0}"
SKIP_SERVICES="${SKIP_SERVICES:-0}"
NO_WALLPAPER="${NO_WALLPAPER:-0}"
DEFAULT_WALLPAPER_ONLY="${DEFAULT_WALLPAPER_ONLY:-0}"
QS_PKG_MODE="${QS_PKG_MODE:-}"
NOTES_PKG_MODE="${NOTES_PKG_MODE:-}"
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
TUI_NOTES_MODE="${TUI_NOTES_MODE:-}"
TUI_DEPLOY_EXISTING_USERS="${TUI_DEPLOY_EXISTING_USERS:-}"
TUI_UNINSTALL_CONFIRMED="${TUI_UNINSTALL_CONFIRMED:-0}"
TUI_UNINSTALL_GTK4_DECIDED="${TUI_UNINSTALL_GTK4_DECIDED:-0}"
TUI_UNINSTALL_OTHER_USERS="${TUI_UNINSTALL_OTHER_USERS:-}"
TUI_UNINSTALL_EXIT_HYPR="${TUI_UNINSTALL_EXIT_HYPR:-}"
PARU_AUR_URL="${PARU_AUR_URL:-https://aur.archlinux.org/paru.git}"
CRIPERTO_PACMAN_SERVER="${CRIPERTO_PACMAN_SERVER:-https://github.com/Criperto/notes/releases/download/repo}"
GTK4_LIVE_CSS_URL="https://github.com/saneaspect/gtk4-live-css"
GTK4_LIVE_CSS_README_RAW="https://raw.githubusercontent.com/saneaspect/gtk4-live-css/main/README.md"
GTK4_LIVE_CSS_SERVER="https://github.com/saneaspect/gtk4-live-css/releases/download/repo"

SKEL_DIR="${SKEL_DIR:-/etc/skel}"
SYS_LOCAL_BIN="${SYS_LOCAL_BIN:-/usr/local/bin}"
SYS_WALL_DIR="${SYS_WALL_DIR:-/usr/share/wallpapers/criperto}"

PRIV_MODE=""
SUDO_KEEPALIVE_PID=""
SUDO_ASKPASS_TMP=""
NO_CAFFEINE="${NO_CAFFEINE:-0}"
CAFFEINE_INHIBIT_PID=""
CAFFEINE_ACTIVE=0
CAFFEINE_BACKEND=""
CRIPERTO_ORIG_LOCALE="${CRIPERTO_ORIG_LOCALE:-}"
DISTRO_PRETTY="Desconocida"
DISTRO_ID=""
DISTRO_ID_LIKE=""
DISTRO_IS_ARCH=0

usage() {
    if [[ "${TUI_LANG:-en}" == "es" ]]; then
        cat <<EOF
Uso: $(basename "$0") [opciones]

Opciones:
  -y, --yes           Acepta confirmaciones automáticamente
      --lang=es|en    Fija idioma de interfaz y mensajes (auto si se omite)
      --no-mouse      Deshabilita soporte de clicks con mouse en la TUI
      --no-caffeine   No inhibe la suspensión/apagado de pantalla durante la instalación
      --check-only    Solo verifica entorno, repos y enlaces (sin modificar archivos)
      --update        Actualiza CripertoShell, defaults/scripts de Hyprland y dotfiles opcionales
      --reinstall     Fuerza reinstalación completa aunque CripertoShell ya esté instalado
      --repair        Fuerza reparación completa de archivos base, enlaces y meta-paquete de dependencias
      --check-updates Comprueba si hay actualizaciones remotas (usar --json para salida JSON)
      --list-branches Lista ramas remotas disponibles en GitHub (usar --json para salida JSON)
      --rollback[=TS] Restaura el respaldo de actualización más reciente (o TS en update-backups/)
      --local         Permite usar repositorios hermanos locales (../Quickshell-config, ../Hyprland-config)
      --update-dots=MODO  Modo para OS/dots/: none | infra | all | <csv> (default: ask)
      --conflict-policy=P Política de conflictos en OS/dots/: ask | keep | new | backup-overwrite
      --pause-on-exit Espera Enter al finalizar --update (útil en ventanas de terminal)
      --uninstall     Desinstala CripertoOS restaurando estado previo (sin quitar paquetes generales)
      --remove-gtk4-live-css Con --uninstall, revierte gtk4-live-css a gtk4 oficial sin preguntar
      --skip-pkgs     Omite instalación de paquetes (sdata/manifests/packages.txt)
      --qs-bin        Usa quickshell precompilado desde repositorios pacman
      --qs-git        Compila aur/quickshell-git desde AUR
      --notes-bin     Instala criperto-notes precompilada desde GitHub Releases
      --notes-git     Clona y compila criperto-notes al final de todos los pasos
      --os-branch=RAMA   Rama git para CripertoOS (setup.sh / dots / packages.txt)
      --qs-branch=RAMA   Rama git para Quickshell-config (omite copia local)
      --hypr-branch=RAMA Rama git para Hyprland-config (omite copia local)
      --channel=RAMA     Canal unificado para betas (usa main si un repo no tiene esa rama)
      --branch=RAMA      Rama git por defecto para todos los repos (default: main)
      --skip-clone    Omite git clone/pull de Quickshell-config y Hyprland-config
      --skip-services Omite habilitación de servicios systemd (NetworkManager, bluetooth, etc.)
      --skip-rembg    Omite la configuración interactiva de rembg para el Lockscreen
      --skip-notes    Omite la instalación/asociación MIME de criperto-notes
      --no-system-wide Omite instalación global (/usr/local/bin, /etc/skel y otros usuarios)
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
  QUICKSHELL_BRANCH   Rama de Quickshell-config (default: $REPO_BRANCH)
  HYPRLAND_BRANCH     Rama de Hyprland-config (default: $REPO_BRANCH)
  REPO_BRANCH         Rama por defecto a clonar/actualizar (default: $REPO_BRANCH)
  QS_PKG_MODE         Modo de paquete Quickshell: bin | git
  NOTES_PKG_MODE      Modo de instalación criperto-notes: bin | git
EOF
    else
        cat <<EOF
Usage: $(basename "$0") [options]

Options:
  -y, --yes           Automatically accept confirmations
      --lang=es|en    Set interface and log language (auto-detected if omitted)
      --no-mouse      Disable mouse click support in the TUI
      --no-caffeine   Do not inhibit system sleep/idle during installation
      --check-only    Verify environment, repos and symlinks only (no file changes)
      --update        Update CripertoShell, Hyprland defaults/scripts and optional dotfiles
      --reinstall     Force full clean reinstall even when CripertoShell is already installed
      --repair        Force full repair of core files, symlinks and dependency meta-package
      --check-updates Check for available upstream updates (--json for machine output)
      --list-branches List available remote branches on GitHub (--json for machine output)
      --rollback[=TS] Restore the most recent update backup (or TS from update-backups/)
      --local         Allow local sibling repositories (../Quickshell-config, ../Hyprland-config)
      --update-dots=MODE  Optional OS/dots/ mode: none | infra | all | <csv> (default: ask)
      --conflict-policy=P Conflict handling for OS/dots/: ask | keep | new | backup-overwrite
      --pause-on-exit Wait for Enter after --update finishes (useful in terminal popups)
      --uninstall     Uninstall CripertoOS and restore previous state (keeps general packages)
      --remove-gtk4-live-css With --uninstall, revert gtk4-live-css to official gtk4 without prompting
      --skip-pkgs     Skip package installation (sdata/manifests/packages.txt)
      --qs-bin        Use prebuilt quickshell from pacman repositories
      --qs-git        Build aur/quickshell-git from AUR
      --notes-bin     Install prebuilt criperto-notes from GitHub Releases
      --notes-git     Clone and compile criperto-notes at the very end of setup
      --os-branch=BRANCH   Git branch for CripertoOS (setup.sh / dots / packages.txt)
      --qs-branch=BRANCH   Git branch for Quickshell-config (skips local bundle)
      --hypr-branch=BRANCH Git branch for Hyprland-config (skips local bundle)
      --channel=BRANCH     Unified channel branch (falls back to main if absent in a repo)
      --branch=BRANCH      Default git branch for all repos (default: main)
      --skip-clone    Skip git clone/pull for Quickshell-config and Hyprland-config
      --skip-services Skip enabling systemd services (NetworkManager, bluetooth, etc.)
      --skip-rembg    Skip rembg Lockscreen setup
      --skip-notes    Skip criperto-notes install and MIME association
      --no-system-wide Skip system-wide install (/usr/local/bin, /etc/skel and other users)
      --with-gtk4-live-css Install gtk4-live-css without prompting (live GTK4 CSS reload)
      --default-wallpaper Ignore current DE wallpaper and use CripertoOS default
      --no-wallpaper  Skip initial matugen palette / wallpaper cache generation
      --no-exit       Do not prompt to exit Hyprland session when done
      --no-tui        Run in classic terminal mode without interactive TUI
      --syu           Run pacman -Syu before installing packages
      --no-syu        Skip pre-install pacman -Syu
      --test          Simulation mode (dry-run): preview full TUI without modifying the system
  -h, --help          Show this help

Optional environment variables:
  QUICKSHELL_REPO     Git URL for CripertoShell (default: $QUICKSHELL_REPO)
  HYPRLAND_REPO       Git URL for Hyprland-config (default: $HYPRLAND_REPO)
  QUICKSHELL_BRANCH   Branch for Quickshell-config (default: $REPO_BRANCH)
  HYPRLAND_BRANCH     Branch for Hyprland-config (default: $REPO_BRANCH)
  REPO_BRANCH         Default branch to clone/pull (default: $REPO_BRANCH)
  QS_PKG_MODE         Quickshell package mode: bin | git
  NOTES_PKG_MODE      criperto-notes install mode: bin | git
EOF
    fi
}

_parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -y|--yes)           AUTO_YES=1; shift ;;
            --lang=es|--lang=en) TUI_LANG="${1#--lang=}"; shift ;;
            --lang)             TUI_LANG="${2:-}"; shift 2 ;;
            --no-mouse)         TUI_MOUSE=0; shift ;;
            --no-caffeine)      NO_CAFFEINE=1; shift ;;
            --check-only)       CHECK_ONLY=1; shift ;;
            --update)           UPDATE_MODE=1; shift ;;
            --reinstall)        REINSTALL=1; shift ;;
            --repair)           UPDATE_MODE=1; REPAIR_MODE=1; shift ;;
            --check-updates|--check) CHECK_UPDATES=1; shift ;;
            --list-branches)    LIST_BRANCHES=1; shift ;;
            --json)             CHECK_JSON=1; shift ;;
            --startup)          STARTUP_CHECK=1; shift ;;
            --pause-on-exit)    PAUSE_ON_EXIT=1; shift ;;
            --rollback=*)       ROLLBACK_UPDATE=1; ROLLBACK_TARGET="${1#*=}"; shift ;;
            --rollback)         ROLLBACK_UPDATE=1; shift ;;
            --local)            USE_LOCAL_REPOS=1; shift ;;
            --skip-os-self-update) SKIP_OS_SELF_UPDATE=1; shift ;;
            --update-dots=*)    UPDATE_DOTS="${1#*=}"; _UPDATE_DOTS_EXPLICIT=1; shift ;;
            --update-dots)      [[ $# -ge 2 ]] || { echo "Missing value for $1" >&2; exit 1; }; UPDATE_DOTS="$2"; _UPDATE_DOTS_EXPLICIT=1; shift 2 ;;
            --conflict-policy=*) CONFLICT_POLICY="${1#*=}"; _CONFLICT_POLICY_EXPLICIT=1; shift ;;
            --conflict-policy)  [[ $# -ge 2 ]] || { echo "Missing value for $1" >&2; exit 1; }; CONFLICT_POLICY="$2"; _CONFLICT_POLICY_EXPLICIT=1; shift 2 ;;
            --uninstall)        UNINSTALL=1; shift ;;
            --remove-gtk4-live-css) REMOVE_GTK4_LIVE_CSS=1; shift ;;
            --skip-pkgs)        SKIP_PKGS=1; _SKIP_PKGS_EXPLICIT=1; shift ;;
            --qs-bin)           QS_PKG_MODE="bin"; shift ;;
            --qs-git)           QS_PKG_MODE="git"; shift ;;
            --notes-bin)        NOTES_PKG_MODE="bin"; shift ;;
            --notes-git)        NOTES_PKG_MODE="git"; shift ;;
            --channel=*)
                CHANNEL_BRANCH="${1#*=}"
                [[ -n "$CHANNEL_BRANCH" ]] || { echo "$(_m "Valor vacío para" "Empty value for") --channel" >&2; exit 1; }
                shift ;;
            --channel)
                [[ $# -ge 2 && -n "${2:-}" ]] || { echo "$(_m "Falta valor para" "Missing value for") $1" >&2; exit 1; }
                CHANNEL_BRANCH="$2"; shift 2 ;;
            --os-branch=*)
                OS_BRANCH="${1#*=}"
                [[ -n "$OS_BRANCH" ]] || { echo "$(_m "Valor vacío para" "Empty value for") ${1%%=*}" >&2; exit 1; }
                shift ;;
            --os-branch)
                [[ $# -ge 2 && -n "${2:-}" ]] || { echo "$(_m "Falta valor para" "Missing value for") $1" >&2; exit 1; }
                OS_BRANCH="$2"; shift 2 ;;
            --qs-branch=*|--quickshell-branch=*)
                QUICKSHELL_BRANCH="${1#*=}"
                [[ -n "$QUICKSHELL_BRANCH" ]] || { echo "$(_m "Valor vacío para" "Empty value for") ${1%%=*}" >&2; exit 1; }
                shift ;;
            --qs-branch|--quickshell-branch)
                [[ $# -ge 2 && -n "${2:-}" ]] || { echo "$(_m "Falta valor para" "Missing value for") $1" >&2; exit 1; }
                QUICKSHELL_BRANCH="$2"; shift 2 ;;
            --hypr-branch=*|--hyprland-branch=*)
                HYPRLAND_BRANCH="${1#*=}"
                [[ -n "$HYPRLAND_BRANCH" ]] || { echo "$(_m "Valor vacío para" "Empty value for") ${1%%=*}" >&2; exit 1; }
                shift ;;
            --hypr-branch|--hyprland-branch)
                [[ $# -ge 2 && -n "${2:-}" ]] || { echo "$(_m "Falta valor para" "Missing value for") $1" >&2; exit 1; }
                HYPRLAND_BRANCH="$2"; shift 2 ;;
            --branch=*)
                REPO_BRANCH="${1#*=}"
                [[ -n "$REPO_BRANCH" ]] || { echo "$(_m "Valor vacío para" "Empty value for") --branch" >&2; exit 1; }
                _REPO_BRANCH_EXPLICIT=1; shift ;;
            --branch)
                [[ $# -ge 2 && -n "${2:-}" ]] || { echo "$(_m "Falta valor para" "Missing value for") $1" >&2; exit 1; }
                REPO_BRANCH="$2"; _REPO_BRANCH_EXPLICIT=1; shift 2 ;;
            --skip-clone)       SKIP_CLONE=1; shift ;;
            --skip-services)    SKIP_SERVICES=1; shift ;;
            --skip-rembg)       SKIP_REMBG=1; shift ;;
            --skip-notes)       SKIP_NOTES=1; shift ;;
            --no-system-wide)   NO_SYSTEM_WIDE=1; _NO_SYSWIDE_EXPLICIT=1; shift ;;
            --with-gtk4-live-css) WITH_GTK4_LIVE_CSS=1; shift ;;
            --default-wallpaper) DEFAULT_WALLPAPER_ONLY=1; shift ;;
            --no-wallpaper)     NO_WALLPAPER=1; shift ;;
            --no-exit)          NO_HYPR_EXIT=1; shift ;;
            --no-tui)           NO_TUI=1; shift ;;
            --syu)              DO_PACMAN_SYU=1; shift ;;
            --no-syu)           DO_PACMAN_SYU=0; shift ;;
            --test)             TEST_MODE=1; shift ;;
            -h|--help)          _tui_detect_lang; usage; exit 0 ;;
            *) echo "$(_m "Opción desconocida:" "Unknown option:") $1" >&2; _tui_detect_lang; usage; exit 1 ;;
        esac
    done
}

# Cargar librerías, pasos y motor TUI en top-level para preservar declare -a / -A globales
for _crip_mod in \
    sdata/lib/core.sh \
    sdata/lib/distro.sh \
    sdata/lib/priv.sh \
    sdata/steps/01_packages.sh \
    sdata/steps/02_repos.sh \
    sdata/steps/03_hardware.sh \
    sdata/steps/04_dotfiles.sh \
    sdata/steps/05_wallpaper.sh \
    sdata/steps/06_themes.sh \
    sdata/steps/07_post.sh \
    sdata/steps/08_multiuser.sh \
    sdata/steps/90_uninstall.sh \
    sdata/steps/99_verify.sh \
    sdata/steps/10_update.sh \
    sdata/tui/i18n.sh \
    sdata/tui/draw.sh \
    sdata/tui/diagnostics.sh \
    sdata/tui/modals.sh \
    sdata/tui/screens.sh \
    sdata/tui/runner.sh
do
    _crip_mod_path="$SCRIPT_DIR/$_crip_mod"
    if [[ ! -r "$_crip_mod_path" ]]; then
        printf "\n  \033[1;31m[ERROR]\033[0m Falta módulo requerido: %s\n" "$_crip_mod_path" >&2
        exit 1
    fi
    # shellcheck source=/dev/null
    source "$_crip_mod_path"
done
unset _crip_mod _crip_mod_path
_tui_detect_lang
_ensure_utf8_ctype

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    _parse_args "$@"
    _tui_detect_lang
    _ensure_utf8_ctype
    _assert_non_root
fi

_init_persistent_log() {
    local mode="${1:-setup}"
    [[ "${TEST_MODE:-0}" -eq 1 || "${CHECK_ONLY:-0}" -eq 1 || "${CHECK_JSON:-0}" -eq 1 ]] && return 0
    [[ "${CRIPERTO_LOG_ACTIVE:-0}" -eq 1 ]] && return 0
    local log_dir="$CRIPERTO_STATE_DIR/logs"
    mkdir -p "$log_dir"
    local -a old_logs=()
    while IFS= read -r lf; do
        [[ -n "$lf" ]] && old_logs+=("$lf")
    done < <(find "$log_dir" -maxdepth 1 -type f -name '*.log' 2>/dev/null | LC_ALL=C sort)
    if (( ${#old_logs[@]} >= 10 )); then
        local excess=$(( ${#old_logs[@]} - 9 ))
        local i
        for (( i = 0; i < excess; i++ )); do
            rm -f "${old_logs[$i]}" 2>/dev/null || true
        done
    fi
    local log_file="$log_dir/${mode}-$(date +%Y%m%d_%H%M%S).log"
    export CRIPERTO_LOG_FILE="$log_file"
    export CRIPERTO_LOG_ACTIVE=1
    if [[ "${TUI_ACTIVE:-0}" -eq 0 ]]; then
        exec > >(tee -a "$log_file") 2>&1
    fi
}

_preflight_checks() {
    [[ "${TEST_MODE:-0}" -eq 1 ]] && return 0
    export TMPDIR="${XDG_CACHE_HOME:-$HOME/.cache}/tmp"
    mkdir -p "$TMPDIR"

    if [[ "${SKIP_PKGS:-0}" -eq 0 && -e /var/lib/pacman/db.lck ]]; then
        if pgrep -x pacman >/dev/null 2>&1 || pgrep -x paru >/dev/null 2>&1 || pgrep -x yay >/dev/null 2>&1; then
            log_fail "$(_m "Otro gestor de paquetes (pacman/paru/yay) está en ejecución (/var/lib/pacman/db.lck)." "Another package manager (pacman/paru/yay) is running (/var/lib/pacman/db.lck).")"
            return 1
        else
            log_warn "$(_m "Existe /var/lib/pacman/db.lck sin proceso activo; si pacman falla, ejecutá: sudo rm /var/lib/pacman/db.lck" "Stale /var/lib/pacman/db.lck found; if pacman fails, run: sudo rm /var/lib/pacman/db.lck")"
        fi
    fi

    if command -v df >/dev/null 2>&1; then
        local avail_kb=""
        avail_kb="$(df -Pk "${XDG_CACHE_HOME:-$HOME/.cache}" 2>/dev/null | awk 'NR==2 {print $4}' || true)"
        if [[ "$avail_kb" =~ ^[0-9]+$ ]] && (( avail_kb < 2097152 )); then
            local avail_mb=$(( avail_kb / 1024 ))
            log_warn "$(_m "Poco espacio libre en disco (${avail_mb} MiB en $HOME/.cache); se recomiendan al menos 2048 MiB." "Low free disk space (${avail_mb} MiB in $HOME/.cache); at least 2048 MiB recommended.")"
        fi
    fi
    return 0
}

main() {
    _tui_detect_lang
    _ensure_utf8_ctype
    if [[ "$LIST_BRANCHES" -eq 1 ]]; then
        phase_list_branches
        exit $?
    fi
    if [[ "$CHECK_UPDATES" -eq 1 ]]; then
        phase_check_updates
        exit $?
    fi
    if [[ "$ROLLBACK_UPDATE" -eq 1 ]]; then
        phase_update_rollback "$ROLLBACK_TARGET"
        exit $?
    fi
    if [[ "$UPDATE_MODE" -eq 1 ]]; then
        if [[ "$TEST_MODE" -eq 0 ]]; then
            mkdir -p "$CRIPERTO_STATE_DIR"
            printf '%s\n' "$SCRIPT_DIR" > "$CRIPERTO_STATE_DIR/installer-dir"
            _init_persistent_log "update"
            _preflight_checks || exit 1
            _start_caffeine_inhibit || true
        fi
        local upd_rc=0
        phase_update || upd_rc=$?
        if [[ "$PAUSE_ON_EXIT" -eq 1 && -t 0 ]]; then
            printf "\n  "
            read -r -p "$(_m "Presioná Enter para cerrar esta ventana..." "Press Enter to close this window...")" _ || true
        fi
        exit "$upd_rc"
    fi
    if [[ "$UNINSTALL" -eq 0 && "$CHECK_ONLY" -eq 0 && "$TEST_MODE" -eq 0 ]]; then
        mkdir -p "$CRIPERTO_STATE_DIR"
        printf '%s\n' "$SCRIPT_DIR" > "$CRIPERTO_STATE_DIR/installer-dir"
        _start_caffeine_inhibit || true
    fi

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

    # Si CripertoShell ya está instalado y no se pidió --reinstall, dirigir a actualización segura
    if [[ "$REINSTALL" -eq 0 ]] && _upd_is_criperto_installed; then
        local do_cli_update=0
        if [[ "$AUTO_YES" -eq 1 || ! -t 0 ]]; then
            do_cli_update=1
            log_info "$(_m "CripertoShell ya está instalado; ejecutando actualización (pasá --reinstall para reinstalar desde cero)." "CripertoShell is already installed; running update mode (pass --reinstall for a clean reinstall).")"
        else
            printf "\n  ${C_BLU}%s${C_RST}\n" "$(_m "CripertoShell ya está instalado en este equipo." "CripertoShell is already installed on this system.")"
            printf "    u) %s\n" "$(_m "Actualizar conservando tus ajustes (.conf y local/*.local.lua) [recomendado]" "Update preserving your settings (.conf & local/*.local.lua) [recommended]")"
            printf "    r) %s\n" "$(_m "Reinstalar completo desde cero" "Full clean reinstall from scratch")"
            local inst_ans=""
            read -r -p "  $(_m "Elegí [U/r] (default: U):" "Choice [U/r] (default: U):") " inst_ans || inst_ans="u"
            case "${inst_ans,,}" in
                r|reinstall) do_cli_update=0 ;;
                *)           do_cli_update=1 ;;
            esac
        fi

        if [[ "$do_cli_update" -eq 1 ]]; then
            UPDATE_MODE=1
            _upd_load_updates_conf_defaults
            if [[ "$TEST_MODE" -eq 1 ]]; then
                _tui_sim_update_pipeline
                exit $?
            fi
            local upd_rc=0
            phase_update || upd_rc=$?
            exit "$upd_rc"
        fi
    fi

    if [[ "$TEST_MODE" -eq 1 ]]; then
        _tui_sim_install_pipeline
        exit $?
    fi

    _assert_arch_distro || exit 1
    _detect_distro_info || true
    _init_persistent_log "install"
    _preflight_checks || exit 1
    mkdir -p "$CRIPERTO_STATE_DIR"
    printf 'started_at=%s\n' "$(date -Iseconds 2>/dev/null || date)" > "$CRIPERTO_STATE_DIR/installing"
    log_ok "$(_m "Distribución Arch compatible detectada (/etc/os-release):" "Compatible Arch-based distro detected (/etc/os-release):") $DISTRO_PRETTY"
    if [[ "${CAFFEINE_ACTIVE:-0}" -eq 1 ]]; then
        log_ok "$(_m "Modo cafeína activo (suspensión bloqueada durante la instalación)" "Caffeine mode active (auto-suspend inhibited during install)")"
    fi

    phase_pkgs
    phase_backup
    phase_repos
    _configure_hypr_monitors_and_workspaces
    _configure_hypr_input_layout
    phase_dotfiles
    phase_themes
    phase_post
    phase_system_multiuser
    local verify_rc=0
    phase_verify || verify_rc=$?
    phase_rembg || true
    if [[ "${NOTES_PKG_MODE:-bin}" == "git" && "${SKIP_NOTES:-0}" -eq 0 ]]; then
        phase_notes_git || true
    fi
    _prompt_hyprland_session_restart "$verify_rc" || true
    return "$verify_rc"
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
