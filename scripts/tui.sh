#!/usr/bin/env bash
# CripertoOS module: Motor TUI Cine-Bloques, i18n ES/EN y pantallas (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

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
        [nav_home]="[↑/↓·WASD] Mover  [Enter] Elegir  [L] Idioma  [q] Salir"
        [nav_wiz]="[↑/↓·WASD] Mover  [Space/Enter] Cambiar  [?] Info  [L] Idioma  [Esc] Volver"
        [loading_title]="ANALIZANDO SISTEMA"
        [loading_msg]="Detectando monitores, teclado, wallpaper y paquetes pacman/AUR..."
        [loading_sub]="Un instante por favor"
        [nav_conf]="[Enter] Iniciar  [b/Esc] Volver  [L] Idioma  [q] Salir"
        [nav_modal]="[↑/↓] Scroll  [O] Abrir enlace  [R] Ver README  [Esc/Enter] Cerrar"
        [nav_sum]="[Enter] Finalizar  [L] Idioma"
        [nav_sum_issues]="[↑/↓] Elegir  [Enter] Confirmar  [V] Ver avisos  [L] Idioma"
        [nav_issues]="[↑/↓·WASD] Elegir  [PgUp/PgDn] Pág  [Esc/Enter] Cerrar"
        [hero_title]="Un entorno de escritorio completo y personalizable basado en Quickshell + Hyprland para sistemas basados en Arch."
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
        [diag_sudo]="Sudo"
        [paru_ok]="Instalado"
        [paru_miss]="No detectado (se instalará si se activa)"
        [sudo_mode_askpass]="sudo -A (%s)"
        [sudo_mode_tty]="sudo (terminal)"
        [sudo_mode_pkexec]="pkexec (Polkit)"
        [sudo_mode_none]="No disponible"
        [non_arch_title]="INSTALACIÓN CANCELADA — DISTRO NO COMPATIBLE"
        [non_arch_body1]="CripertoOS requiere Arch Linux o una distribución basada en Arch (pacman)."
        [non_arch_body2]="Detectado en /etc/os-release:"
        [non_arch_body3]="No se realizaron cambios. Solo es compatible con Arch / CachyOS / EndeavourOS / etc."
        [arch_bad_tag]="[NO ARCH]"
        [wp_default]="Sin wallpaper previo (usará default CripertoOS)"
        [opt_title]="OPCIONES DE INSTALACIÓN"
        [opt_qs]="Paquete Quickshell"
        [opt_qs_bin]="pacman: quickshell (precompilado, recomendado)"
        [opt_qs_git]="AUR: quickshell-git (compila desarrollo)"
        [opt_pkgs]="Instalar paquetes pendientes (paquetes.txt)"
        [opt_syu]="Actualizar sistema antes (pacman -Syu, recomendado)"
        [opt_paru]="Instalar/compilar paru si falta"
        [opt_mon]="Monitor principal"
        [opt_gtk4]="Parche gtk4-live-css (recarga CSS GTK4 al instante)"
        [opt_gtk4_hint]="[? Ver README/aviso]"
        [opt_gtk4_done]="Ya instalado (recarga en vivo activa)"
        [opt_rembg]="Entorno rembg para profundidad del Lockscreen"
        [opt_rembg_done]="Entorno rembg ya configurado"
        [opt_notes]="Instalar criperto-notes (predeterminada para .md y texto)"
        [opt_notes_done]="criperto-notes ya instalada (fijar predeterminada .md/texto)"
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
        [conf_banner]="PLAN DE INSTALACIÓN — REVISÁ ANTES DE CONTINUAR"
        [conf_k_pkgs]="Paquetes"
        [conf_k_syu]="Sistema (-Syu)"
        [conf_v_syu_on]="Actualiza sistema y repos antes (pacman -Syu)"
        [conf_v_syu_off]="Omitido (instala directo con DB actual)"
        [conf_k_paths]="Destino"
        [conf_k_notes]="criperto-notes"
        [conf_v_notes]="Instala y la fija predeterminada para .md, .txt y texto"
        [conf_v_notes_off]="Omitido (no instala ni cambia app de texto)"
        [conf_v_wp_inh]="Hereda wallpaper activo del DE"
        [conf_v_wp_def]="Usa default-wallpaper.jpg de CripertoOS"
        [conf_v_gtk4]="Recarga colores GTK4 en vivo al instante"
        [conf_v_rembg]="Entorno Python para profundidad del Lockscreen"
        [conf_v_sys]="Instala /usr/local/bin, /etc/skel y usuarios"
        [conf_v_svc]="Habilita NetworkManager, bluetooth y servicios"
        [conf_v_hypr]="Cuenta regresiva para reiniciar sesión Hyprland"
        [conf_conflict]="noctalia-qs se removerá y bloqueará en IgnorePkg"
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
        [sum_btn_issues]="[V] Ver advertencias / errores"
        [sum_btn_finish]="Continuar / Finalizar"
        [issues_title]="DETALLE DE ADVERTENCIAS Y ERRORES"
        [issues_detail]="Detalle completo"
        [issues_none]="No se registraron advertencias ni errores."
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
        [dry_notice]="MODO SIMULACIÓN (--test): ningún archivo, paquete o servicio será modificado."
        [dry_done]="Simulación finalizada: cero cambios aplicados al sistema."
    )

    _TUI_EN=(
        [tagline]="Your Hyprland desktop, tuned to perfection."
        [beta]="BETA"
        [lang_hint]="[L] Lang"
        [nav_home]="[↑/↓·WASD] Move  [Enter] Select  [L] Language  [q] Quit"
        [nav_wiz]="[↑/↓·WASD] Move  [Space/Enter] Toggle  [?] Info  [L] Language  [Esc] Back"
        [loading_title]="SCANNING SYSTEM"
        [loading_msg]="Detecting monitors, keyboard, wallpaper and pacman/AUR packages..."
        [loading_sub]="Please wait a moment"
        [nav_conf]="[Enter] Start  [b/Esc] Back  [L] Language  [q] Quit"
        [nav_modal]="[↑/↓] Scroll  [O] Open link  [R] Fetch README  [Esc/Enter] Close"
        [nav_sum]="[Enter] Finish  [L] Language"
        [nav_sum_issues]="[↑/↓] Select  [Enter] Confirm  [V] View issues  [L] Language"
        [nav_issues]="[↑/↓·WASD] Select  [PgUp/PgDn] Page  [Esc/Enter] Close"
        [hero_title]="A complete, customizable desktop environment powered by Quickshell + Hyprland for Arch-based systems."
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
        [diag_sudo]="Sudo"
        [paru_ok]="Installed"
        [paru_miss]="Not found (will install if enabled)"
        [sudo_mode_askpass]="sudo -A (%s)"
        [sudo_mode_tty]="sudo (terminal)"
        [sudo_mode_pkexec]="pkexec (Polkit)"
        [sudo_mode_none]="Unavailable"
        [non_arch_title]="INSTALL CANCELLED — UNSUPPORTED DISTRO"
        [non_arch_body1]="CripertoOS requires Arch Linux or an Arch-based distribution (pacman)."
        [non_arch_body2]="Detected in /etc/os-release:"
        [non_arch_body3]="No changes were made. Only Arch / CachyOS / EndeavourOS / etc. are supported."
        [arch_bad_tag]="[NOT ARCH]"
        [wp_default]="No prior DE wallpaper (will use CripertoOS default)"
        [opt_title]="INSTALLATION OPTIONS"
        [opt_qs]="Quickshell package"
        [opt_qs_bin]="pacman: quickshell (prebuilt, recommended)"
        [opt_qs_git]="AUR: quickshell-git (compiles latest git)"
        [opt_pkgs]="Install pending packages (paquetes.txt)"
        [opt_syu]="Full system update first (pacman -Syu, recommended)"
        [opt_paru]="Install/compile paru if missing"
        [opt_mon]="Primary monitor"
        [opt_gtk4]="gtk4-live-css patch (instant GTK4 CSS reload)"
        [opt_gtk4_hint]="[? README/warning]"
        [opt_gtk4_done]="Already installed (live GTK4 reload active)"
        [opt_rembg]="rembg Python venv for Lockscreen depth effect"
        [opt_rembg_done]="rembg venv already configured"
        [opt_notes]="Install criperto-notes (default app for .md & text files)"
        [opt_notes_done]="criperto-notes already installed (set default for .md/text)"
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
        [conf_banner]="INSTALLATION PLAN — REVIEW BEFORE STARTING"
        [conf_k_pkgs]="Packages"
        [conf_k_syu]="System (-Syu)"
        [conf_v_syu_on]="Updates repos & system first (pacman -Syu)"
        [conf_v_syu_off]="Skipped (uses current package DB)"
        [conf_k_paths]="Targets"
        [conf_k_notes]="criperto-notes"
        [conf_v_notes]="Installs & sets default app for .md, .txt & plain text"
        [conf_v_notes_off]="Skipped (leaves text file defaults unchanged)"
        [conf_v_wp_inh]="Inherits active DE wallpaper"
        [conf_v_wp_def]="Uses CripertoOS default-wallpaper.jpg"
        [conf_v_gtk4]="Instant GTK4 CSS live-reload"
        [conf_v_rembg]="Python venv for Lockscreen depth effect"
        [conf_v_sys]="Deploys /usr/local/bin, /etc/skel & users"
        [conf_v_svc]="Enables NetworkManager, bluetooth & services"
        [conf_v_hypr]="Countdown to exit active Hyprland session"
        [conf_conflict]="noctalia-qs will be removed & added to IgnorePkg"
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
        [sum_btn_issues]="[V] View warnings / errors"
        [sum_btn_finish]="Continue / Finish"
        [issues_title]="WARNINGS & ERRORS DETAILS"
        [issues_detail]="Full detail"
        [issues_none]="No warnings or errors were recorded."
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
        [dry_notice]="SIMULATION MODE (--test): no files, packages, or services will be modified."
        [dry_done]="Simulation complete: zero changes applied to your system."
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

_TUI_LOADER_PID=""
_TUI_LOADER_TMP=""

_tui_cleanup() {
    local was_tui="${TUI_ACTIVE:-0}"
    if [[ -n "${_TUI_LOADER_PID:-}" ]]; then
        kill "$_TUI_LOADER_PID" 2>/dev/null || true
        _TUI_LOADER_PID=""
    fi
    if [[ -n "${_TUI_LOADER_TMP:-}" ]]; then
        rm -f "$_TUI_LOADER_TMP" 2>/dev/null || true
        _TUI_LOADER_TMP=""
    fi
    if [[ "$_TUI_ALT_ACTIVE" -eq 1 ]]; then
        printf '\033[0m\033[H\033[2J'
    fi
    _tui_leave_alt_screen
    if [[ "$was_tui" -eq 1 && -t 1 ]]; then
        # Limpiar viewport y scrollback de la terminal al cerrar la TUI (no solo restaurar TTY)
        printf '\033[0m\033[H\033[2J\033[3J\033[?25h'
        TUI_ACTIVE=0
    fi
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
        w|W)            _TUI_KEY="UP" ;;
        s|S)            _TUI_KEY="DOWN" ;;
        a|A)            _TUI_KEY="LEFT" ;;
        d|D)            _TUI_KEY="RIGHT" ;;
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
        badge="${TC_ACC_BG}${TC_INK}${TC_BOLD} ES ${TC_RST}${TC_SURF}${TC_MUTED}│en ${TC_SURF}"
    else
        badge="${TC_SURF}${TC_MUTED} es│${TC_RST}${TC_ACC_BG}${TC_INK}${TC_BOLD} EN ${TC_SURF}"
    fi
    local brand="CRIPERTOSHELL"
    local beta=" $(_t beta) "
    if [[ "${TEST_MODE:-0}" -eq 1 ]]; then
        beta=" $(_t beta)│TEST "
    fi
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
TUI_DIAG_ARCH_OK=1
TUI_DIAG_PRIV_STR="sudo (terminal)"
TUI_DIAG_DE="TTY"
TUI_DIAG_PARU=0
TUI_DIAG_MON_COUNT=0
TUI_DIAG_MON_SUMMARY="-"
TUI_DIAG_KBD="-"
TUI_DIAG_WP=""
TUI_DIAG_GTK4=0
TUI_DIAG_REMBG=0
TUI_DIAG_NOTES=0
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

_tui_collect_diagnostics_probes() {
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

    if command -v criperto-notes >/dev/null 2>&1 || pacman -Qq criperto-notes >/dev/null 2>&1; then
        TUI_DIAG_NOTES=1
    else
        TUI_DIAG_NOTES=0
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

_tui_collect_diagnostics() {
    if [[ "$TUI_DIAG_READY" -eq 1 ]]; then
        return 0
    fi

    _detect_distro_info || true
    TUI_DIAG_DISTRO="$DISTRO_PRETTY"
    TUI_DIAG_ARCH_OK="$DISTRO_IS_ARCH"

    if _user_can_sudo; then
        if _detect_sudo_askpass; then
            TUI_DIAG_PRIV_STR="$(printf "$(_t sudo_mode_askpass)" "${SUDO_ASKPASS_LABEL:-askpass}")"
        else
            TUI_DIAG_PRIV_STR="$(_t sudo_mode_tty)"
        fi
    elif command -v pkexec >/dev/null 2>&1; then
        TUI_DIAG_PRIV_STR="$(_t sudo_mode_pkexec)"
    else
        TUI_DIAG_PRIV_STR="$(_t sudo_mode_none)"
    fi

    if [[ "${TUI_ACTIVE:-0}" -eq 1 && -t 1 && "${TUI_SKIP_SPINNER:-0}" -eq 0 ]]; then
        _TUI_LOADER_TMP="$(mktemp)"
        (
            _tui_collect_diagnostics_probes
            declare -p \
                TUI_DIAG_DE TUI_DIAG_PARU TUI_DIAG_MON_ROWS TUI_DIAG_MON_COUNT \
                TUI_DIAG_MON_SUMMARY TUI_DIAG_KBD TUI_DIAG_WP TUI_DIAG_GTK4 \
                TUI_DIAG_REMBG TUI_DIAG_NOTES TUI_DIAG_HYPR QS_PKG_MODE TUI_DIAG_REPO_CNT \
                TUI_DIAG_AUR_CNT TUI_DIAG_INST_CNT TUI_DIAG_NOCTALIA \
                2>/dev/null | sed 's/^declare -- /declare -g /; s/^declare -a /declare -ga /' > "$_TUI_LOADER_TMP" || true
        ) &
        _TUI_LOADER_PID=$!
        local bg_pid="$_TUI_LOADER_PID"
        local diag_env="$_TUI_LOADER_TMP"

        local -a sp_frames=("⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏")
        local bw=$((TUI_COLS - 6))
        [[ "$bw" -gt 84 ]] && bw=84
        local left=$(( (TUI_COLS - bw) / 2 + 1 ))
        local inner=$((bw - 4))
        local bar_w=$((inner - 8))
        [[ "$bar_w" -gt 48 ]] && bar_w=48
        [[ "$bar_w" -lt 16 ]] && bar_w=16
        local seg_w=8
        local r_top=$(( (TUI_ROWS - 7) / 2 ))
        [[ "$r_top" -lt 6 ]] && r_top=6

        _tui_paint_bg "loading"
        _tui_draw_topbar "$bw" "$left" 2

        local tick=0
        local ltitle="$(_t loading_title)"
        local lmsg="$(_tui_trunc "$(_t loading_msg)" $((inner - 3)))"
        local lsub="$(_tui_trunc "$(_t loading_sub)" "$inner")"
        local span=$((bar_w - seg_w))
        while kill -0 "$bg_pid" 2>/dev/null; do
            local sp="${sp_frames[$((tick % ${#sp_frames[@]}))]}"
            local cyc=$(( tick % (span * 2) ))
            local pos="$cyc"
            [[ "$cyc" -gt "$span" ]] && pos=$((span * 2 - cyc))
            local post_w=$((bar_w - seg_w - pos))
            local bar_str="${TC_BORDER}$(_tui_repeat '─' "$pos")${TC_ACC}$(_tui_repeat '━' "$seg_w")${TC_BORDER}$(_tui_repeat '─' "$post_w")"
            local bar_gap=$((inner - bar_w - 2))
            [[ "$bar_gap" -lt 0 ]] && bar_gap=0

            if [[ "$TUI_COLOR_TIER" != "16" ]]; then
                printf '\033[?2026h'
            fi
            local rr="$r_top"
            _tui_goto "$rr" "$left"
            printf '%s%s┌─ %s%s%s%s┐%s' "$TC_SURF" "$TC_BORDER" "$TC_ACC$TC_BOLD" "$ltitle" "$TC_RST$TC_SURF$TC_BORDER" "$(_tui_repeat '─' $((bw - 5 - ${#ltitle})))" "$TC_RST"
            rr=$((rr + 1))
            _tui_goto "$rr" "$left"
            printf '%s%s│%s %s%s %s%s%s %s│%s' "$TC_SURF" "$TC_BORDER" "$TC_ACC$TC_BOLD" "$sp" "$TC_TXT" "$lmsg" "$(_tui_repeat ' ' $((inner - 2 - ${#lmsg})))" "$TC_SURF" "$TC_BORDER" "$TC_RST"
            rr=$((rr + 1))
            _tui_goto "$rr" "$left"
            printf '%s%s│%s   %s%s %s│%s' "$TC_SURF" "$TC_BORDER" "$bar_str" "$TC_SURF" "$(_tui_repeat ' ' "$bar_gap")" "$TC_BORDER" "$TC_RST"
            rr=$((rr + 1))
            _tui_goto "$rr" "$left"
            printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_BORDER" "$TC_MUTED" "$lsub" "$(_tui_repeat ' ' $((inner - ${#lsub})))" "$TC_SURF" "$TC_BORDER" "$TC_RST"
            rr=$((rr + 1))
            _tui_goto "$rr" "$left"
            printf '%s%s└%s┘%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
            if [[ "$TUI_COLOR_TIER" != "16" ]]; then
                printf '\033[?2026l'
            fi

            tick=$((tick + 1))
            sleep 0.06
        done
        wait "$bg_pid" 2>/dev/null || true
        if [[ -s "$diag_env" ]]; then
            # shellcheck source=/dev/null
            source "$diag_env"
        else
            _tui_collect_diagnostics_probes
        fi
        rm -f "$diag_env"
        _TUI_LOADER_PID=""
        _TUI_LOADER_TMP=""
        TUI_DIAG_READY=1
        return 0
    fi

    _tui_collect_diagnostics_probes
    TUI_DIAG_READY=1
}

_tui_modal_non_arch() {
    _detect_distro_info || true
    while true; do
        if ! _tui_check_min_size; then
            _tui_read_key; local k="$_TUI_KEY"
            [[ "$k" == "RESIZE" ]] && continue
            return 0
        fi
        _tui_paint_bg "nonarch"
        local bw=$((TUI_COLS - 8))
        [[ "$bw" -gt 84 ]] && bw=84
        local left=$(( (TUI_COLS - bw) / 2 + 1 ))
        local inner=$((bw - 4))
        local r=6

        _tui_goto "$r" "$left"
        printf '%s%s┌%s┐%s' "$TC_SURF" "$TC_FAIL" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local title="$(_tui_trunc "✖ $(_t non_arch_title)" "$inner")"
        _tui_goto "$r" "$left"
        printf '%s│%s %s%s%s %s│%s' \
            "$TC_SURF$TC_FAIL" "$TC_FAIL$TC_BOLD" "$title" \
            "$(_tui_repeat ' ' $((inner - ${#title})))" \
            "$TC_RST$TC_SURF" "$TC_FAIL" "$TC_RST"
        r=$((r + 1))

        _tui_goto "$r" "$left"
        printf '%s%s├%s┤%s' "$TC_SURF" "$TC_FAIL" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local det="${DISTRO_PRETTY:-?} (ID=${DISTRO_ID:-?}${DISTRO_ID_LIKE:+, ID_LIKE=$DISTRO_ID_LIKE})"
        local -a body=(
            ""
            "$(_t non_arch_body1)"
            ""
            "$(_t non_arch_body2) $det"
            ""
            "$(_t non_arch_body3)"
            ""
        )
        local bl col
        for bl in "${body[@]}"; do
            local tbl="$(_tui_trunc "$bl" "$inner")"
            col="$TC_TXT"
            [[ "$bl" == *"$det"* && -n "$det" ]] && col="$TC_WARN$TC_BOLD"
            _tui_goto "$r" "$left"
            printf '%s%s│%s %s%s%s %s│%s' \
                "$TC_SURF" "$TC_FAIL" "$col" "$tbl" \
                "$(_tui_repeat ' ' $((inner - ${#tbl})))" \
                "$TC_SURF" "$TC_FAIL" "$TC_RST"
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$TC_FAIL" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        _tui_draw_footer_bar "$bw" "$left" "$(_t nav_issues)"

        local key
        _tui_read_key; key="$_TUI_KEY"
        case "$key" in
            RESIZE) ;;
            ENTER|SPACE|ESC|CHAR:q|CHAR:Q|QUIT) return 0 ;;
        esac
    done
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
        printf '%s│%s %s%s%s │%s' \
            "$TC_SURF$TC_ACC" "$TC_ACC_BG$TC_INK$TC_BOLD" \
            "$tstr" \
            "$(_tui_repeat ' ' $((inner - ${#tstr})))" \
            "$TC_SURF$TC_ACC" "$TC_RST"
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
TUI_OPT_PACMAN_SYU=1
TUI_OPT_INSTALL_PARU=1
TUI_OPT_MON_IDX=0
TUI_OPT_GTK4=0
TUI_OPT_REMBG=0
TUI_OPT_NOTES=1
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
    if [[ "${DO_PACMAN_SYU:-}" == "0" ]]; then
        TUI_OPT_PACMAN_SYU=0
    else
        TUI_OPT_PACMAN_SYU=1
    fi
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
    TUI_OPT_NOTES=$(( SKIP_NOTES == 1 ? 0 : 1 ))
    TUI_OPT_INHERIT_WP=$(( DEFAULT_WALLPAPER_ONLY == 1 ? 0 : 1 ))
    TUI_OPT_SYSWIDE=$(( NO_SYSTEM_WIDE == 1 ? 0 : 1 ))
    TUI_OPT_SERVICES=$(( SKIP_SERVICES == 1 ? 0 : 1 ))
    TUI_OPT_HYPR_EXIT=$(( TUI_DIAG_HYPR == 1 && NO_HYPR_EXIT == 0 ? 1 : 0 ))
}

_tui_apply_wizard_choices() {
    QS_PKG_MODE="$TUI_OPT_QS_MODE"
    if [[ "$SKIP_PKGS" -eq 0 ]]; then
        TUI_INSTALL_PKGS="$TUI_OPT_INSTALL_PKGS"
        if [[ "$TUI_OPT_INSTALL_PKGS" -eq 1 ]]; then
            TUI_PACMAN_SYU="$TUI_OPT_PACMAN_SYU"
            DO_PACMAN_SYU="$TUI_OPT_PACMAN_SYU"
        else
            TUI_PACMAN_SYU=0
            DO_PACMAN_SYU=0
        fi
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
    if [[ "$SKIP_NOTES" -eq 0 ]]; then
        TUI_INSTALL_NOTES="$TUI_OPT_NOTES"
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

_tui_draw_plan_row() {
    local r="$1" left="$2" inner="$3" lbl="$4" badge="$5" bcol="$6" desc="$7"
    local lbl_w=17 bdg_w=11
    local klbl="$(_tui_trunc "$lbl" "$lbl_w")"
    local kpad=$((lbl_w - ${#klbl}))
    local kbdg="$(_tui_trunc "$badge" "$bdg_w")"
    local bpad=$((bdg_w - ${#kbdg}))
    local desc_max=$((inner - lbl_w - bdg_w - 2))
    [[ "$desc_max" -lt 4 ]] && desc_max=4
    local kdesc="$(_tui_trunc "$desc" "$desc_max")"
    local dpad=$((desc_max - ${#kdesc}))
    _tui_goto "$r" "$left"
    printf '%s%s│%s %s%s %s%s%s%s %s%s%s %s│%s' \
        "$TC_SURF" "$TC_ACC" \
        "$TC_MUTED" "$klbl" "$(_tui_repeat ' ' "$kpad")" \
        "$bcol$TC_BOLD" "$kbdg" "$TC_RST$TC_SURF" "$(_tui_repeat ' ' "$bpad")" \
        "$TC_TXT" "$kdesc" "$(_tui_repeat ' ' "$dpad")" \
        "$TC_SURF$TC_ACC" "$TC_RST"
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
        [[ "$bw" -gt 94 ]] && bw=94
        local left=$(( (TUI_COLS - bw) / 2 + 1 ))
        local inner=$((bw - 4))
        _tui_draw_topbar "$bw" "$left" 2

        local r=6
        _tui_goto "$r" "$left"
        printf '%s%s┌%s┐%s' "$TC_SURF" "$TC_ACC" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local banner_t="$(_tui_trunc "▌ $(_t conf_banner)" "$inner")"
        _tui_goto "$r" "$left"
        printf '%s│%s %s%s%s %s│%s' \
            "$TC_SURF$TC_ACC" "$TC_ACC_BG$TC_INK$TC_BOLD" \
            "$banner_t" "$(_tui_repeat ' ' $((inner - ${#banner_t})))" \
            "$TC_SURF" "$TC_ACC" "$TC_RST"
        r=$((r + 1))

        _tui_goto "$r" "$left"
        printf '%s%s├%s┤%s' "$TC_SURF" "$TC_ACC" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        if [[ "${TEST_MODE:-0}" -eq 1 ]]; then
            local dmsg="$(_tui_trunc "ℹ $(_t dry_notice)" "$inner")"
            _tui_goto "$r" "$left"
            printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_ACC" "$TC_WARN$TC_BOLD" "$dmsg" "$(_tui_repeat ' ' $((inner - ${#dmsg})))" "$TC_SURF" "$TC_ACC" "$TC_RST"
            r=$((r + 1))
        fi

        local b_yes="[ $(_t done_yes) ]"
        local b_no="[ - ]"
        local b_on="[ ON ]"
        local b_off="[ OFF ]"

        if [[ "$SKIP_PKGS" -eq 1 || "$TUI_OPT_INSTALL_PKGS" -eq 0 ]]; then
            _tui_draw_plan_row "$r" "$left" "$inner" "$(_t conf_k_pkgs)" "$b_off" "$TC_MUTED" "$(_t off_label)"
        else
            _tui_draw_plan_row "$r" "$left" "$inner" "$(_t conf_k_pkgs)" "[ $TUI_OPT_QS_MODE ]" "$TC_ACC" "$TUI_DIAG_REPO_CNT pacman + $TUI_DIAG_AUR_CNT AUR"
            r=$((r + 1))
            if [[ "$TUI_OPT_PACMAN_SYU" -eq 1 ]]; then
                _tui_draw_plan_row "$r" "$left" "$inner" "$(_t conf_k_syu)" "$b_yes" "$TC_OK" "$(_t conf_v_syu_on)"
            else
                _tui_draw_plan_row "$r" "$left" "$inner" "$(_t conf_k_syu)" "$b_no" "$TC_MUTED" "$(_t conf_v_syu_off)"
            fi
        fi
        r=$((r + 1))

        if [[ "$TUI_DIAG_NOCTALIA" -eq 1 && "$TUI_OPT_INSTALL_PKGS" -eq 1 ]]; then
            _tui_draw_plan_row "$r" "$left" "$inner" "⚠ Conflicto" "[ WARN ]" "$TC_WARN" "$(_t conf_conflict)"
            r=$((r + 1))
        fi

        _tui_draw_plan_row "$r" "$left" "$inner" "$(_t conf_k_paths)" "[ CONFIG ]" "$TC_MUTED" "~/.config/quickshell/CripertoShell • ~/.config/hypr"
        r=$((r + 1))
        _tui_draw_plan_row "$r" "$left" "$inner" "" "[ STATE ]" "$TC_MUTED" "~/.local/state/criperto-os (backups / manifest)"
        r=$((r + 1))

        _tui_goto "$r" "$left"
        printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_ACC" "$TC_BORDER" "$(_tui_repeat '─' "$inner")" "" "$TC_SURF" "$TC_ACC" "$TC_RST"
        r=$((r + 1))

        if [[ "$TUI_OPT_GTK4" -eq 1 || "$TUI_DIAG_GTK4" -eq 1 ]]; then
            _tui_draw_plan_row "$r" "$left" "$inner" "gtk4-live-css" "$b_yes" "$TC_OK" "$(_t conf_v_gtk4)"
        else
            _tui_draw_plan_row "$r" "$left" "$inner" "gtk4-live-css" "$b_no" "$TC_MUTED" "$(_t conf_v_gtk4)"
        fi
        r=$((r + 1))

        if [[ "$TUI_OPT_REMBG" -eq 1 || "$TUI_DIAG_REMBG" -eq 1 ]]; then
            _tui_draw_plan_row "$r" "$left" "$inner" "rembg Lockscreen" "$b_yes" "$TC_OK" "$(_t conf_v_rembg)"
        else
            _tui_draw_plan_row "$r" "$left" "$inner" "rembg Lockscreen" "$b_no" "$TC_MUTED" "$(_t conf_v_rembg)"
        fi
        r=$((r + 1))

        local wp_desc="$(_t conf_v_wp_def)"
        [[ "$TUI_OPT_INHERIT_WP" -eq 1 && -n "$TUI_DIAG_WP" ]] && wp_desc="$(basename "$TUI_DIAG_WP") ($(_t conf_v_wp_inh))"
        [[ "$TUI_OPT_INHERIT_WP" -eq 1 && -z "$TUI_DIAG_WP" ]] && wp_desc="$(_t wp_default)"
        _tui_draw_plan_row "$r" "$left" "$inner" "Wallpaper" "$([[ "$TUI_OPT_INHERIT_WP" -eq 1 ]] && printf '%s' "$b_yes" || printf '%s' "$b_no")" "$([[ "$TUI_OPT_INHERIT_WP" -eq 1 ]] && printf '%s' "$TC_OK" || printf '%s' "$TC_MUTED")" "$wp_desc"
        r=$((r + 1))

        _tui_draw_plan_row "$r" "$left" "$inner" "Multi-usuario" "$([[ "$TUI_OPT_SYSWIDE" -eq 1 ]] && printf '%s' "$b_on" || printf '%s' "$b_off")" "$([[ "$TUI_OPT_SYSWIDE" -eq 1 ]] && printf '%s' "$TC_OK" || printf '%s' "$TC_MUTED")" "$(_t conf_v_sys)"
        r=$((r + 1))

        _tui_draw_plan_row "$r" "$left" "$inner" "Systemd" "$([[ "$TUI_OPT_SERVICES" -eq 1 ]] && printf '%s' "$b_on" || printf '%s' "$b_off")" "$([[ "$TUI_OPT_SERVICES" -eq 1 ]] && printf '%s' "$TC_OK" || printf '%s' "$TC_MUTED")" "$(_t conf_v_svc)"
        r=$((r + 1))

        if [[ "$TUI_DIAG_HYPR" -eq 1 ]]; then
            _tui_draw_plan_row "$r" "$left" "$inner" "Hyprland" "$([[ "$TUI_OPT_HYPR_EXIT" -eq 1 ]] && printf '%s' "$b_yes" || printf '%s' "$b_no")" "$([[ "$TUI_OPT_HYPR_EXIT" -eq 1 ]] && printf '%s' "$TC_WARN" || printf '%s' "$TC_MUTED")" "$(_t conf_v_hypr)"
            r=$((r + 1))
        fi

        if [[ "$TUI_OPT_NOTES" -eq 1 ]]; then
            _tui_draw_plan_row "$r" "$left" "$inner" "$(_t conf_k_notes)" "$b_yes" "$TC_OK" "$(_t conf_v_notes)"
        else
            _tui_draw_plan_row "$r" "$left" "$inner" "$(_t conf_k_notes)" "$b_no" "$TC_MUTED" "$(_t conf_v_notes_off)"
        fi
        r=$((r + 1))

        local priv_bdg="[ TTY ]" priv_col="$TC_MUTED"
        if [[ "$TUI_DIAG_PRIV_STR" == *"sudo -A"* ]]; then
            priv_bdg="[ sudo -A ]"
            priv_col="$TC_OK"
        elif [[ "$TUI_DIAG_PRIV_STR" == *"pkexec"* ]]; then
            priv_bdg="[ pkexec ]"
            priv_col="$TC_WARN"
        fi
        _tui_draw_plan_row "$r" "$left" "$inner" "$(_t diag_sudo)" "$priv_bdg" "$priv_col" "$TUI_DIAG_PRIV_STR"
        r=$((r + 1))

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
                printf '%s│%s %s%s%s%s │%s' \
                    "$TC_SURF$TC_ACC" "$TC_ACC_BG$TC_INK$TC_BOLD" \
                    "$label" "$(_tui_repeat ' ' $((inner - ${#label})))" \
                    "$TC_RST$TC_SURF" "$TC_ACC" "$TC_RST"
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
            if [[ "$TUI_OPT_INSTALL_PKGS" -eq 1 ]]; then
                item_ids+=("pacman_syu")
            fi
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
        if [[ "$SKIP_NOTES" -eq 0 ]]; then
            item_ids+=("install_notes")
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
        [[ "${#wp_str}" -gt 32 ]] && wp_str="…${wp_str: -31}"
        local pkg_diag="repo: $TUI_DIAG_REPO_CNT | AUR: $TUI_DIAG_AUR_CNT | ok: $TUI_DIAG_INST_CNT"

        local -a dlines=(
            "$(_t diag_distro): $TUI_DIAG_DISTRO   │   $(_t diag_de): $TUI_DIAG_DE"
            "$(_t diag_paru): $paru_str   │   $(_t diag_kbd): $TUI_DIAG_KBD"
            "$(_t diag_mons): $TUI_DIAG_MON_SUMMARY   │   $(_t diag_pkgs): $pkg_diag"
            "$(_t diag_sudo): $TUI_DIAG_PRIV_STR   │   $(_t diag_wp): $wp_str"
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
                pacman_syu)
                    prefix="$([[ "$TUI_OPT_PACMAN_SYU" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    row_label="  $prefix $(_t opt_syu)"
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
                install_notes)
                    prefix="$([[ "$TUI_OPT_NOTES" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    if [[ "$TUI_DIAG_NOTES" -eq 1 ]]; then
                        row_label="  $prefix $(_t opt_notes_done)"
                    else
                        row_label="  $prefix $(_t opt_notes)"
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
                    printf '%s│%s %s%s%s │%s' \
                        "$TC_SURF$TC_BORDER" "$TC_ACC_BG$TC_INK$TC_BOLD" \
                        "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" \
                        "$TC_RST$TC_SURF$TC_BORDER" "$TC_RST"
                else
                    printf '%s│%s%s▌%s%s%s%s %s│%s' \
                        "$TC_ELEV$TC_BORDER" "$TC_ELEV$TC_ACC" "$TC_BOLD" "$TC_TXT" \
                        "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" \
                        "$TC_RST$TC_ELEV" "$TC_BORDER" "$TC_RST"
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
                    pacman_syu)   TUI_OPT_PACMAN_SYU=$((1 - TUI_OPT_PACMAN_SYU)) ;;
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
                    install_notes)
                        TUI_OPT_NOTES=$((1 - TUI_OPT_NOTES))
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
    # Si hay askpass gráfico disponible, intentamos sudo -A primero sin abandonar alt-screen.
    # Solo salimos al prompt clásico de terminal si no hay askpass gráfico o si fue cancelado.
    if _user_can_sudo; then
        if _detect_sudo_askpass; then
            if sudo -A -v 2>/dev/null; then
                PRIV_MODE="sudo-askpass"
                _start_sudo_keepalive
                return 0
            fi
        fi
        if ! sudo -n true 2>/dev/null; then
            _tui_leave_alt_screen
            printf '\n  %s%s%s\n\n' "$TC_ACC" "$(_t sudo_prep)" "$TC_RST"
            sudo -v || true
            if sudo -n true 2>/dev/null; then
                PRIV_MODE="sudo"
                _start_sudo_keepalive
            else
                _init_privilege_escalation || true
            fi
            _tui_enter_alt_screen
        else
            _init_privilege_escalation || true
        fi
    else
        _init_privilege_escalation || true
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

_tui_modal_issues() {
    local -a entries=()
    local -a colors=()
    local m
    for m in "${_LOG_FAILS[@]}"; do
        entries+=("[FAIL] $m")
        colors+=("$TC_FAIL")
    done
    for m in "${_LOG_WARNS[@]}"; do
        entries+=("[WARN] $m")
        colors+=("$TC_WARN")
    done
    if [[ "${#entries[@]}" -eq 0 ]]; then
        entries+=("$(_t issues_none)")
        colors+=("$TC_OK")
    fi

    local sel=0 scroll=0
    local total="${#entries[@]}"
    while true; do
        if ! _tui_check_min_size; then
            _tui_read_key; local k="$_TUI_KEY"
            [[ "$k" == "RESIZE" ]] && continue
            [[ "$k" == "ESC" || "$k" == "CHAR:q" || "$k" == "CHAR:Q" || "$k" == "QUIT" ]] && return 0
            continue
        fi

        _tui_paint_bg
        local bw=$((TUI_COLS - 6))
        [[ "$bw" -gt 94 ]] && bw=94
        local left=$(( (TUI_COLS - bw) / 2 + 1 ))
        local inner=$((bw - 4))
        local r=2

        local bcol="$TC_WARN"
        [[ "${#_LOG_FAILS[@]}" -gt 0 ]] && bcol="$TC_FAIL"

        _tui_goto "$r" "$left"
        printf '%s%s┌%s┐%s' "$TC_SURF" "$bcol" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local tstr="▌ $(_t issues_title) (WARN: $WARN_COUNT | FAIL: $FAIL_COUNT)"
        local pos_badge=" [$((sel + 1))/$total]"
        tstr="$(_tui_trunc "$tstr" $((inner - ${#pos_badge})))"
        local tgap=$((inner - ${#tstr} - ${#pos_badge}))
        [[ "$tgap" -lt 0 ]] && tgap=0
        _tui_goto "$r" "$left"
        printf '%s│%s %s%s%s%s │%s' \
            "$TC_SURF$bcol" "$TC_ACC_BG$TC_INK$TC_BOLD" \
            "$tstr" "$(_tui_repeat ' ' "$tgap")" "$pos_badge" \
            "$TC_SURF$bcol" "$TC_RST"
        r=$((r + 1))

        local detail_rows=3
        [[ "$TUI_ROWS" -lt 25 ]] && detail_rows=2
        local list_rows=$((TUI_ROWS - r - detail_rows - 5))
        [[ "$list_rows" -lt 4 ]] && list_rows=4

        (( sel >= total )) && sel=$((total - 1))
        (( sel < 0 )) && sel=0
        (( sel < scroll )) && scroll=$sel
        (( sel >= scroll + list_rows )) && scroll=$((sel - list_rows + 1))
        local max_scroll=$((total - list_rows))
        (( max_scroll < 0 )) && max_scroll=0
        (( scroll > max_scroll )) && scroll=$max_scroll

        local i
        for ((i = 0; i < list_rows; i++)); do
            local idx=$((scroll + i))
            local line="" lcol="$TC_TXT"
            _tui_goto "$r" "$left"
            if [[ "$idx" -lt "$total" ]]; then
                line="$(_tui_trunc "${entries[$idx]}" $((inner - 2)))"
                lcol="${colors[$idx]}"
                if [[ "$idx" -eq "$sel" ]]; then
                    printf '%s│%s%s▌%s%s %s%s %s│%s' \
                        "$TC_ELEV$bcol" "$TC_ELEV$TC_ACC" "$TC_BOLD" "$lcol$TC_BOLD" \
                        "$line" "$(_tui_repeat ' ' $((inner - 1 - ${#line})))" \
                        "$TC_RST$TC_ELEV" "$bcol" "$TC_RST"
                else
                    printf '%s%s│%s  %s%s%s %s│%s' \
                        "$TC_SURF" "$bcol" "$lcol" \
                        "$line" "$(_tui_repeat ' ' $((inner - 1 - ${#line})))" \
                        "$TC_SURF" "$bcol" "$TC_RST"
                fi
            else
                printf '%s%s│%s %s %s│%s' "$TC_SURF" "$bcol" "$TC_SURF" "$(_tui_repeat ' ' "$inner")" "$bcol" "$TC_RST"
            fi
            r=$((r + 1))
        done

        # Caja inferior con el texto completo (sin truncar) del ítem seleccionado
        local dlbl=" $(_t issues_detail) ($((sel + 1))/$total) "
        dlbl="$(_tui_trunc "$dlbl" $((bw - 4)))"
        _tui_goto "$r" "$left"
        printf '%s%s├─%s%s%s%s┤%s' \
            "$TC_SURF" "$bcol" "$TC_ACC$TC_BOLD" "$dlbl" "$TC_RST$TC_SURF$bcol" \
            "$(_tui_repeat '─' $((bw - 3 - ${#dlbl})))" "$TC_RST"
        r=$((r + 1))

        local -a dlines=()
        local cur_dl="" word full_entry="${entries[$sel]}"
        for word in $full_entry; do
            if [[ -z "$cur_dl" ]]; then
                cur_dl="$word"
            elif (( ${#cur_dl} + 1 + ${#word} <= inner )); then
                cur_dl="$cur_dl $word"
            else
                dlines+=("$cur_dl")
                cur_dl="$word"
            fi
        done
        [[ -n "$cur_dl" ]] && dlines+=("$cur_dl")

        local di dtxt dcol="${colors[$sel]}"
        for ((di = 0; di < detail_rows; di++)); do
            dtxt="${dlines[$di]:-}"
            dtxt="$(_tui_trunc "$dtxt" "$inner")"
            _tui_goto "$r" "$left"
            printf '%s%s│%s %s%s%s %s│%s' \
                "$TC_ELEV" "$bcol" "$dcol" "$dtxt" \
                "$(_tui_repeat ' ' $((inner - ${#dtxt})))" \
                "$TC_ELEV" "$bcol" "$TC_RST"
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$bcol" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        _tui_draw_footer_bar "$bw" "$left" "$(_t nav_issues)"

        local key
        _tui_read_key; key="$_TUI_KEY"
        case "$key" in
            RESIZE) ;;
            ESC|ENTER|SPACE|CHAR:q|CHAR:Q|CHAR:v|CHAR:V) return 0 ;;
            UP|CHAR:k)   (( sel > 0 )) && sel=$((sel - 1)) ;;
            DOWN|CHAR:j) (( sel < total - 1 )) && sel=$((sel + 1)) ;;
            PGUP)        sel=$(( sel > list_rows ? sel - list_rows : 0 )) ;;
            PGDN)        sel=$(( sel + list_rows < total ? sel + list_rows : total - 1 )) ;;
            HOME)        sel=0 ;;
            END)         sel=$((total - 1)) ;;
        esac
    done
}

_tui_screen_summary() {
    local mode="${1:-install}"
    local rc="${2:-0}"
    local ask_hypr="${3:-0}"
    local btn_sel=0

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

        local has_issues=0
        if [[ "$((WARN_COUNT + FAIL_COUNT))" -gt 0 || "${#_LOG_WARNS[@]}" -gt 0 || "${#_LOG_FAILS[@]}" -gt 0 ]]; then
            has_issues=1
        fi

        if [[ "$has_issues" -eq 1 ]]; then
            local b_iss="$(_tui_trunc "$(_t sum_btn_issues) (WARN: $WARN_COUNT | FAIL: $FAIL_COUNT)" "$inner")"
            local b_fin="$(_tui_trunc "$(_t sum_btn_finish)" "$inner")"
            local bi blabel
            for bi in 0 1; do
                blabel="$([[ "$bi" -eq 0 ]] && printf '%s' "$b_iss" || printf '%s' "$b_fin")"
                _tui_goto "$((r + 1 + bi))" "$left"
                if [[ "$btn_sel" -eq "$bi" ]]; then
                    printf '%s %s%s %s' "$TC_ACC_BG$TC_INK$TC_BOLD" "$blabel" "$(_tui_repeat ' ' $((inner - ${#blabel})))" "$TC_RST"
                else
                    printf '%s  %s%s%s' "$TC_ELEV$TC_TXT" "$blabel" "$(_tui_repeat ' ' $((inner - ${#blabel} - 1)))" "$TC_RST"
                fi
            done
            _tui_draw_footer_bar "$bw" "$left" "$(_t nav_sum_issues)"
        else
            local ptxt="  $(_t press_enter)"
            _tui_goto "$((r + 1))" "$left"
            printf '%s%s%s' "$TC_ACC_BG$TC_INK$TC_BOLD" "$ptxt" " $(_tui_repeat ' ' 2)$TC_RST"
            _tui_draw_footer_bar "$bw" "$left" "$(_t nav_sum)"
        fi

        local key
        _tui_read_key; key="$_TUI_KEY"
        case "$key" in
            RESIZE) ;;
            CHAR:l|CHAR:L) _tui_toggle_lang ;;
            UP|CHAR:k) [[ "$has_issues" -eq 1 ]] && btn_sel=0 ;;
            DOWN|CHAR:j|TAB) [[ "$has_issues" -eq 1 ]] && btn_sel=$(( 1 - btn_sel )) ;;
            CHAR:v|CHAR:V)
                if [[ "$has_issues" -eq 1 ]]; then
                    _tui_modal_issues
                fi
                ;;
            ENTER|SPACE)
                if [[ "$has_issues" -eq 1 && "$btn_sel" -eq 0 ]]; then
                    _tui_modal_issues
                else
                    break
                fi
                ;;
            ESC|CHAR:q|CHAR:Q|QUIT) break ;;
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
        if [[ "${TEST_MODE:-0}" -eq 1 ]]; then
            local dmsg="$(_tui_trunc "ℹ $(_t dry_notice)" "$inner")"
            _tui_goto "$r" "$left"
            printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_FAIL" "$TC_WARN$TC_BOLD" "$dmsg" "$(_tui_repeat ' ' $((inner - ${#dmsg})))" "$TC_SURF" "$TC_FAIL" "$TC_RST"
            r=$((r + 1))
        fi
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
                    printf '%s│%s %s%s%s │%s' "$TC_SURF$TC_FAIL" "$TC_ACC_BG$TC_INK$TC_BOLD" "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" "$TC_RST$TC_SURF$TC_FAIL" "$TC_RST"
                else
                    printf '%s│%s%s▌%s%s%s%s %s│%s' "$TC_ELEV$TC_FAIL" "$TC_ELEV$TC_ACC" "$TC_BOLD" "$TC_TXT" "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" "$TC_RST$TC_ELEV" "$TC_FAIL" "$TC_RST"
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
                        _reset_log_counters
                        TUI_UNINSTALL_CONFIRMED=1
                        REMOVE_GTK4_LIVE_CSS="$opt_gtk4"
                        TUI_UNINSTALL_GTK4_DECIDED=1
                        TUI_UNINSTALL_OTHER_USERS="$opt_users"
                        TUI_UNINSTALL_EXIT_HYPR="$opt_hypr"
                        NO_HYPR_EXIT=$(( opt_hypr == 1 ? 0 : 1 ))

                        if [[ "${TEST_MODE:-0}" -eq 1 ]]; then
                            _tui_start_exec_surface "[TEST] $(_t exec_uninstall)" 4
                            _tui_sim_uninstall_pipeline
                            _tui_finish_exec_surface
                            _tui_screen_summary "uninstall" 0 0
                            printf '\n  [TEST] %s\n\n' "$(_t dry_done)"
                            return 0
                        fi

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

_tui_sim_pause() {
    local delay="${TUI_TEST_STEP_DELAY:-0.35}"
    [[ "$delay" == "0" || -z "$delay" ]] || sleep "$delay"
}

_tui_sim_install_pipeline() {
    FAIL_COUNT=0
    WARN_COUNT=0
    log_step "[DRY-RUN] Fase 1: Paquetes (paquetes.txt)"
    if [[ "$SKIP_PKGS" -eq 1 || "${TUI_INSTALL_PKGS:-1}" -eq 0 ]]; then
        log_info "Simulado: instalación de paquetes omitida por configuración"
    else
        if [[ "${DO_PACMAN_SYU:-1}" -eq 1 ]]; then
            log_ok "Simulado: actualización previa del sistema (pacman -Syu)"
        else
            log_info "Simulado: pacman -Syu previo omitido por configuración"
        fi
        log_info "Simulado: preview → pacman: ${TUI_DIAG_REPO_CNT:-0} | AUR: ${TUI_DIAG_AUR_CNT:-0} | Quickshell: ${QS_PKG_MODE:-bin}"
        log_ok "Simulado: paquetes sincronizados sin modificar el sistema"
        if [[ "${WITH_GTK4_LIVE_CSS:-0}" -eq 1 ]]; then
            log_ok "Simulado: [saneaspect] + gtk4-live-css (recarga GTK4 en vivo)"
        else
            log_info "Simulado: gtk4-live-css omitido (se conserva gtk4 oficial)"
        fi
    fi
    if [[ "${TUI_INSTALL_NOTES:-1}" -eq 1 ]]; then
        log_ok "Simulado: criperto-notes instalada y fijada como app predeterminada (.md, .txt, texto)"
    else
        log_info "Simulado: criperto-notes omitida"
    fi
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 2: Repositorios (CripertoShell & Hyprland-config)"
    log_ok "Simulado: ~/.config/quickshell/CripertoShell (solo árbol CripertoShell + bin/qs-helper)"
    log_ok "Simulado: ~/.config/hypr actualizado sin sobrescribir local/*.local.lua"
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 2b: Monitores y distribución de teclado"
    log_ok "Simulado: local/monitors.local.lua / local/workspaces.local.lua (primario índice ${TUI_PRIMARY_MON_IDX:-0})"
    log_ok "Simulado: local/input.local.lua alineado con teclado detectado (${TUI_DIAG_KBD:-auto})"
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 3: Dotfiles y enlaces simbólicos"
    log_ok "Simulado: backup preventivo en ~/.local/state/criperto-os/"
    log_ok "Simulado: symlinks de ~/.local/bin y configuraciones base"
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 4: Temas GTK/Qt, fuentes y matugen"
    if [[ "${NO_WALLPAPER:-0}" -eq 1 ]]; then
        log_info "Simulado: paleta inicial omitida (--no-wallpaper)"
    elif [[ "${DEFAULT_WALLPAPER_ONLY:-0}" -eq 1 ]]; then
        log_ok "Simulado: matugen aplicado con default-wallpaper.jpg"
    else
        log_ok "Simulado: matugen aplicado heredando wallpaper del DE"
    fi
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 5: Post-instalación y servicios"
    if [[ "${TUI_INSTALL_REMBG:-0}" -eq 1 ]]; then
        log_ok "Simulado: entorno rembg + máscara inicial para wallpaper activo (y en futuros cambios)"
    else
        log_info "Simulado: setup rembg omitido"
    fi
    if [[ "${SKIP_SERVICES:-0}" -eq 1 ]]; then
        log_info "Simulado: servicios systemd omitidos"
    else
        log_ok "Simulado: servicios NetworkManager / bluetooth verificados"
    fi
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 5.5: Capa compartida, /etc/skel y multi-usuario"
    if [[ "${NO_SYSTEM_WIDE:-0}" -eq 1 ]]; then
        log_info "Simulado: despliegue global /etc/skel omitido"
    else
        log_ok "Simulado: /usr/local/bin y /etc/skel actualizados"
    fi
    _tui_sim_pause

    log_step "[DRY-RUN] Fase 6: Archivos opcionales /raiz"
    log_info "Simulado: sin cambios en /"
    _tui_sim_pause

    log_step "[DRY-RUN] Verificación final (simulada)"
    log_ok "Simulado: binarios, CripertoShell, Hyprland, caché de paleta y 0 symlinks rotos"
    _tui_sim_pause
    return 0
}

_tui_sim_uninstall_pipeline() {
    FAIL_COUNT=0
    WARN_COUNT=0
    log_step "[DRY-RUN] Paso 1: Deteniendo procesos simulados de Quickshell"
    log_ok "Simulado: sesión viva intacta (no se detuvo ningún proceso)"
    _tui_sim_pause

    log_step "[DRY-RUN] Paso 2: Parche GTK4 y capa global"
    if [[ "${REMOVE_GTK4_LIVE_CSS:-0}" -eq 1 ]]; then
        log_ok "Simulado: revertiría gtk4-live-css → gtk4 oficial (paquetes conservados)"
    else
        log_info "Simulado: gtk4-live-css conservado"
    fi
    if [[ "${TUI_UNINSTALL_OTHER_USERS:-1}" -eq 1 ]]; then
        log_ok "Simulado: limpieza de /etc/skel y otros usuarios locales"
        if [[ "${TUI_INSTALL_NOTES:-1}" -eq 1 ]]; then
            log_ok "Simulado: criperto-notes instalada y fijada como app predeterminada (.md, .txt, texto)"
        else
            log_info "Simulado: criperto-notes omitida"
        fi
        _verify_critical_packages_sim 2>/dev/null || true
    fi
    _tui_sim_pause

    log_step "[DRY-RUN] Paso 3: Restauración de backups en \$HOME"
    log_ok "Simulado: restauraría dotfiles previos y removería CripertoShell/caché/rembg"
    _tui_sim_pause

    log_step "[DRY-RUN] Paso 4: Finalización"
    log_ok "Simulado: desinstalación completada sin tocar el disco (paquetes conservados)"
    _tui_sim_pause
    return 0
}

_tui_run_install_pipeline() {
    _reset_log_counters
    if [[ "${TEST_MODE:-0}" -ne 1 ]] && ! _detect_distro_info; then
        _tui_modal_non_arch
        return 1
    fi
    if [[ "${TEST_MODE:-0}" -eq 1 ]]; then
        _tui_start_exec_surface "[TEST] $(_t exec_running)" 9
        _tui_sim_install_pipeline
        _tui_finish_exec_surface
        _tui_screen_summary "install" 0 0
        printf '\n  [TEST] %s\n\n' "$(_t dry_done)"
        return 0
    fi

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
    _reset_log_counters
    _tui_start_exec_surface "$(_t verify_title)" 2
    local vrc=0
    phase_verify || vrc=$?
    _tui_finish_exec_surface
    _tui_screen_summary "verify" "$vrc" 0
    return "$vrc"
}

_tui_is_installed() {
    if [[ -f "$XDG_STATE_HOME/criperto-os/manifest.tsv" || \
          -f "$XDG_STATE_HOME/criperto-os/initialized" || \
          -d "$XDG_STATE_HOME/criperto-os/baseline" || \
          -f "$XDG_CONFIG_HOME/quickshell/CripertoShell/shell.qml" || \
          -x "$SYS_LOCAL_BIN/criperto-user-init" ]]; then
        return 0
    fi
    return 1
}

# ── Animación Intro SVG→ASCII ("CripertoShell" -> caída de la C -> menú) ─────
declare -a _TUI_LOGO_C_UPRIGHT=(
    "  ▄▄▄▄▄▄▄    "
    " ▄██▀▀▀██▄   "
    " ██     ▀█   "
    " ██          "
    " ██     ▄█   "
    " ▀███████▀   "
)
declare -a _TUI_LOGO_C_TILT1=(
    "   ▄▄▄▄▄▄▄   "
    "  ▄██▀▀▀██▄  "
    "  ███        "
    "   ▀██   ▄   "
    "    ███ ███  "
    "     ▀████▀  "
)
declare -a _TUI_LOGO_C_SVG=(
    "    ▄▄▄▄▄    "
    "  ▄██████▄   "
    "  ██    ▀█▀  "
    "  ███      ▄ "
    "   ▀██▄   ███"
    "     ▀█████▀ "
)

declare -a _TUI_WORD_RIPERTOSHELL=(
    "     ▄▄                            ▄▄▄▄ ██        ██ ██ "
    "                         ██       ██▀▀▀ ██        ██ ██ "
    "█▄█▀ ██ ██▀█ ▄██▄ █▄█▀ ▀██▀ ▄██▄  ▀██▄  ██▀█ ▄██▄ ██ ██ "
    "██   ██ ██▄█ ██▄█ ██    ██  ██ ██   ▀██ ██ █ ██▄█ ██ ██ "
    "██   ██ ██   ▀█▄▄ ██    ██▄ ▀██▀  ▄▄▄█▀ ██ █ ▀█▄▄ ██ ██ "
    "▀▀   ▀▀ ▀▀    ▀▀▀ ▀▀    ▀▀▀  ▀▀   ▀▀▀▀  ▀▀ ▀  ▀▀▀ ▀▀ ▀▀ "
)

declare -a _TUI_LOGO_C_MED=(
    " ▄▄▄ "
    "██  ▀"
    " ▀██▀"
)

declare -a _TUI_WORD_MED=(
    "    ▄              █      ▄█▀ █       █ █ "
    "█▄▀ █ █▀█ █▀█ █▄▀ ▀█▀ ▄█▄ ▀█▄ █▀▄ █▀█ █ █ "
    "█   █ █▀▀ ▀▄▄ █    ▀▄ ▀█▀ ▄▄▀ █ █ ▀▄▄ █ █ "
)

_tui_intro_wait() {
    local dt="${TUI_INTRO_STEP_DELAY:-$1}"
    if [[ "$dt" == "0" || -z "$dt" ]]; then
        return 0
    fi
    local rrc=0 dummy=""
    IFS= read -rsn1 -t "$dt" dummy || rrc=$?
    if [[ "$rrc" -eq 0 ]]; then
        return 1
    fi
    return 0
}

_tui_draw_intro_lockup() {
    local c_r="$1" w_r="$2" col="$3" pose="$4" c_col="$5" vis_w="$6" w_col="$7" erase_from="$8" erase_to="$9"

    if [[ "$TUI_COLOR_TIER" != "16" ]]; then
        printf '\033[?2026h'
    fi

    local er
    if [[ "$erase_from" -le "$erase_to" ]]; then
        for ((er = erase_from; er <= erase_to; er++)); do
            _tui_goto "$er" 1
            printf '%s\033[K' "$TC_BG"
        done
    fi

    local max_w=$((TUI_COLS - col - 15))
    [[ "$max_w" -lt 0 ]] && max_w=0
    local slice_w="$vis_w"
    [[ "$slice_w" -gt "$max_w" ]] && slice_w="$max_w"

    local i wline
    for ((i = 0; i < 6; i++)); do
        if [[ "$slice_w" -gt 0 ]]; then
            wline="${_TUI_WORD_RIPERTOSHELL[$i]:0:$slice_w}"
            _tui_goto "$((w_r + i))" "$((col + 14))"
            printf '%s%s%s%s' "$TC_BG" "$w_col$TC_BOLD" "$wline" "$TC_BG"
        fi
    done

    local cline
    for ((i = 0; i < 6; i++)); do
        case "$pose" in
            0) cline="${_TUI_LOGO_C_UPRIGHT[$i]}" ;;
            1) cline="${_TUI_LOGO_C_TILT1[$i]}" ;;
            *) cline="${_TUI_LOGO_C_SVG[$i]}" ;;
        esac
        _tui_goto "$((c_r + i))" "$col"
        printf '%s%s%s%s' "$TC_BG" "$c_col$TC_BOLD" "$cline" "$TC_BG"
    done

    if [[ "$TUI_COLOR_TIER" != "16" ]]; then
        printf '\033[?2026l'
    fi
}

_tui_draw_intro_scaled() {
    local scale="$1" row="$2" col="$3" erase_from="$4" erase_to="$5"

    if [[ "$TUI_COLOR_TIER" != "16" ]]; then
        printf '\033[?2026h'
    fi

    local er
    if [[ "$erase_from" -le "$erase_to" ]]; then
        for ((er = erase_from; er <= erase_to; er++)); do
            _tui_goto "$er" 1
            printf '%s\033[K' "$TC_BG"
        done
    fi

    local i
    case "$scale" in
        2)
            # Mediano (3 filas): C chiquita en bloque naranja + ripertoShell en bloque blanco
            local max_w=$((TUI_COLS - col - 8))
            [[ "$max_w" -lt 0 ]] && max_w=0
            local sw=42
            [[ "$sw" -gt "$max_w" ]] && sw="$max_w"
            for ((i = 0; i < 3; i++)); do
                _tui_goto "$((row + i))" "$col"
                printf '%s%s%s%s' "$TC_BG" "$TC_ACC$TC_BOLD" "${_TUI_LOGO_C_MED[$i]}" "$TC_BG"
                if [[ "$sw" -gt 0 ]]; then
                    _tui_goto "$((row + i))" "$((col + 7))"
                    printf '%s%s%s%s' "$TC_BG" "$TC_TXT$TC_BOLD" "${_TUI_WORD_MED[$i]:0:$sw}" "$TC_BG"
                fi
            done
            ;;
        1)
            # Chico espaciado (1 fila): "C r i p e r t o S h e l l"
            _tui_goto "$row" "$col"
            printf '%s%sC%s%s r i p e r t o S h e l l%s' \
                "$TC_BG" "$TC_ACC$TC_BOLD" "$TC_BG" "$TC_TXT$TC_BOLD" "$TC_BG"
            ;;
        0)
            # Final compacto (1 fila): "CripertoShell" sin C agrandada
            _tui_goto "$row" "$col"
            printf '%s%sC%s%sripertoShell%s' \
                "$TC_BG" "$TC_ACC$TC_BOLD" "$TC_BG" "$TC_TXT$TC_BOLD" "$TC_BG"
            ;;
    esac

    if [[ "$TUI_COLOR_TIER" != "16" ]]; then
        printf '\033[?2026l'
    fi
}

_tui_play_intro() {
    if [[ "${TUI_SKIP_INTRO:-0}" -eq 1 || "${TUI_INTRO_STEP_DELAY:-}" == "0" || "${TUI_COLOR_TIER}" == "16" ]]; then
        return 0
    fi
    _tui_sync_term_size
    if [[ "$TUI_COLS" -lt 76 || "$TUI_ROWS" -lt 22 ]]; then
        return 0
    fi

    local total_w=70
    local col=$(( (TUI_COLS - total_w) / 2 + 1 ))
    [[ "$col" -lt 3 ]] && col=3
    local center_r=$(( (TUI_ROWS - 6) / 2 ))
    [[ "$center_r" -lt 6 ]] && center_r=6

    local bw=$((TUI_COLS - 6))
    [[ "$bw" -gt 92 ]] && bw=92
    local home_left=$(( (TUI_COLS - bw) / 2 + 1 ))
    local dock_col=$((home_left + 2))

    printf '%s%s\033[H\033[2J' "$TC_BG" "$TC_TXT"

    # Paso 1: Aparece "CripertoShell" completo en bloques de 6 filas
    local -a reveal_cols=(0 5 8 13 18 23 28 34 40 45 50 56)
    local vw
    for vw in "${reveal_cols[@]}"; do
        _tui_draw_intro_lockup "$center_r" "$center_r" "$col" 0 "$TC_TXT" "$vw" "$TC_TXT" 1 0
        _tui_intro_wait 0.035 || { _TUI_LAST_SCREEN=""; return 0; }
    done
    _tui_intro_wait 0.14 || { _TUI_LAST_SCREEN=""; return 0; }

    # Paso 2: La C se tiñe naranja, cae e inclina manteniendo ripertoShell en su lugar
    _tui_draw_intro_lockup "$center_r" "$center_r" "$col" 0 "$TC_ACC" 56 "$TC_TXT" 1 0
    _tui_intro_wait 0.07 || { _TUI_LAST_SCREEN=""; return 0; }

    _tui_draw_intro_lockup "$((center_r + 1))" "$center_r" "$col" 1 "$TC_ACC" 56 "$TC_TXT" "$center_r" "$center_r"
    _tui_intro_wait 0.09 || { _TUI_LAST_SCREEN=""; return 0; }

    _tui_draw_intro_lockup "$((center_r + 2))" "$center_r" "$col" 2 "$TC_ACC" 56 "$TC_TXT" "$center_r" "$((center_r + 1))"
    _tui_intro_wait 0.09 || { _TUI_LAST_SCREEN=""; return 0; }

    _tui_draw_intro_lockup "$center_r" "$center_r" "$col" 2 "$TC_ACC" 56 "$TC_TXT" "$((center_r + 6))" "$((center_r + 7))"
    _tui_intro_wait 0.16 || { _TUI_LAST_SCREEN=""; return 0; }

    # Paso 3: Sube hacia el encabezado mientras se achica (6 filas -> 3 filas -> 1 fila espaciado -> CripertoShell compacto)
    local dist=$((center_r - 3))
    local col_med=$(( (TUI_COLS - 49) / 2 + 1 ))
    [[ "$col_med" -lt 3 ]] && col_med=3
    local col_sm_cen=$(( (TUI_COLS - 25) / 2 + 1 ))
    local col_sm=$(( (col_sm_cen + dock_col) / 2 ))
    [[ "$col_sm" -lt "$dock_col" ]] && col_sm="$dock_col"

    local prev_top="$center_r" prev_bot="$((center_r + 5))"
    local step cur_r r_step=1 scale draw_r draw_col pct
    [[ "$dist" -gt 10 ]] && r_step=2

    cur_r="$center_r"
    while [[ "$cur_r" -gt 3 ]]; do
        cur_r=$((cur_r - r_step))
        [[ "$cur_r" -lt 3 ]] && cur_r=3
        step=$((center_r - cur_r))
        pct=$((step * 100 / dist))

        if [[ "$cur_r" -eq 3 ]]; then
            scale=0
            draw_r=3
            draw_col="$dock_col"
        elif [[ "$pct" -le 22 && "$dist" -ge 8 ]]; then
            scale=3
            draw_r="$cur_r"
            draw_col="$col"
        elif [[ "$pct" -le 58 ]]; then
            scale=2
            draw_r="$cur_r"
            draw_col="$col_med"
        elif [[ "$pct" -le 82 ]]; then
            scale=1
            draw_r="$cur_r"
            draw_col="$col_sm"
        else
            scale=0
            draw_r="$cur_r"
            draw_col="$(( (col_sm + dock_col) / 2 ))"
        fi

        case "$scale" in
            3)
                _tui_draw_intro_lockup "$draw_r" "$draw_r" "$draw_col" 2 "$TC_ACC" 56 "$TC_TXT" "$prev_top" "$prev_bot"
                prev_top="$draw_r"
                prev_bot="$((draw_r + 5))"
                ;;
            2)
                _tui_draw_intro_scaled 2 "$draw_r" "$draw_col" "$prev_top" "$prev_bot"
                prev_top="$draw_r"
                prev_bot="$((draw_r + 2))"
                ;;
            1)
                _tui_draw_intro_scaled 1 "$draw_r" "$draw_col" "$prev_top" "$prev_bot"
                prev_top="$draw_r"
                prev_bot="$draw_r"
                ;;
            0)
                _tui_draw_intro_scaled 0 "$draw_r" "$draw_col" "$prev_top" "$prev_bot"
                prev_top="$draw_r"
                prev_bot="$draw_r"
                ;;
        esac
        _tui_intro_wait 0.06 || { _TUI_LAST_SCREEN=""; return 0; }
    done
    _tui_intro_wait 0.10 || true

    _TUI_LAST_SCREEN=""
    return 0
}

_tui_screen_home() {
    local sel=0
    while true; do
        local -a opt_ids=()
        local -a opt_labels=()
        if _tui_is_installed; then
            opt_ids=("install" "verify" "uninstall" "quit")
            opt_labels=("1) $(_t menu_install)" "2) $(_t menu_verify)" "3) $(_t menu_uninstall)" "4) $(_t menu_quit)")
        else
            opt_ids=("install" "quit")
            opt_labels=("1) $(_t menu_install)" "2) $(_t menu_quit)")
        fi
        local opt_cnt="${#opt_ids[@]}"
        [[ "$sel" -ge "$opt_cnt" ]] && sel=$((opt_cnt - 1))

        if ! _tui_check_min_size; then
            _tui_read_key; local k="$_TUI_KEY"
            [[ "$k" == "RESIZE" ]] && continue
            [[ "$k" == "ESC" || "$k" == "CHAR:q" || "$k" == "CHAR:Q" || "$k" == "QUIT" ]] && return 0
            continue
        fi

        _tui_paint_bg
        local bw=$((TUI_COLS - 6))
        [[ "$bw" -gt 92 ]] && bw=92
        local left=$(( (TUI_COLS - bw) / 2 + 1 ))
        local inner=$((bw - 4))

        # Topbar compacto donde aterriza "CripertoShell" ya achicado (sin C agrandada)
        local r=2
        local badge=""
        if [[ "$TUI_LANG" == "es" ]]; then
            badge="${TC_ACC_BG}${TC_INK}${TC_BOLD} ES ${TC_RST}${TC_SURF}${TC_MUTED}│en ${TC_SURF}"
        else
            badge="${TC_SURF}${TC_MUTED} es│${TC_RST}${TC_ACC_BG}${TC_INK}${TC_BOLD} EN ${TC_SURF}"
        fi
        local beta=" $(_t beta) "
        [[ "${TEST_MODE:-0}" -eq 1 ]] && beta=" $(_t beta)│TEST "
        local lhint="$(_t lang_hint): "
        local fill=$(( bw - 26 - ${#beta} - ${#lhint} ))
        [[ "$fill" -lt 1 ]] && fill=1

        _tui_goto "$r" "$left"
        printf '%s%s┌%s┐%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))
        _tui_goto "$r" "$left"
        printf '%s%s│%s %sC%sripertoShell%s %s%s%s%s%s%s%s %s│%s' \
            "$TC_SURF" "$TC_BORDER" \
            "$TC_ACC$TC_BOLD" "$TC_TXT$TC_BOLD" "$TC_RST$TC_SURF" \
            "$TC_ACC_BG$TC_INK$TC_BOLD" "$beta" "$TC_RST$TC_SURF" \
            "$(_tui_repeat ' ' "$fill")" \
            "$TC_MUTED" "$lhint" \
            "$badge" \
            "$TC_SURF$TC_BORDER" "$TC_RST"
        r=$((r + 1))
        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 2))

        # Tarjeta Hero compacta con descripción completa (wrap limpio)
        local -a hlines=()
        local wrap_w=$((inner - 2))
        local cur_line="" w
        for w in $(_t hero_title); do
            if [[ -z "$cur_line" ]]; then
                cur_line="$w"
            elif (( ${#cur_line} + 1 + ${#w} <= wrap_w )); then
                cur_line="$cur_line $w"
            else
                hlines+=("$cur_line")
                cur_line="$w"
            fi
        done
        [[ -n "$cur_line" ]] && hlines+=("$cur_line")

        _tui_goto "$r" "$left"
        printf '%s%s┌%s┐%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local hi hline hpad
        for ((hi = 0; hi < ${#hlines[@]}; hi++)); do
            hline="$(_tui_trunc "${hlines[$hi]}" "$wrap_w")"
            hpad=$((wrap_w - ${#hline}))
            _tui_goto "$r" "$left"
            if [[ "$hi" -eq 0 ]]; then
                printf '%s%s│%s %s▌%s %s%s%s %s│%s' \
                    "$TC_SURF" "$TC_BORDER" "$TC_TXT" \
                    "$TC_ACC" "$TC_TXT" "$hline" \
                    "$(_tui_repeat ' ' "$hpad")" \
                    "$TC_SURF" "$TC_BORDER" "$TC_RST"
            else
                printf '%s%s│%s   %s%s%s %s│%s' \
                    "$TC_SURF" "$TC_BORDER" "$TC_TXT" \
                    "$hline" "$(_tui_repeat ' ' "$hpad")" \
                    "$TC_SURF" "$TC_BORDER" "$TC_RST"
            fi
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 2))

        _tui_goto "$r" "$left"
        printf '%s%s┌%s┐%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local i
        for ((i = 0; i < opt_cnt; i++)); do
            local ot="$(_tui_trunc "  ${opt_labels[$i]}" "$inner")"
            _tui_goto "$r" "$left"
            if [[ "$i" -eq "$sel" ]]; then
                if [[ "$i" -eq 0 ]]; then
                    printf '%s│%s %s%s%s%s %s│%s' \
                        "$TC_SURF$TC_BORDER" "$TC_ACC_BG$TC_INK$TC_BOLD" \
                        "$ot" "$(_tui_repeat ' ' $((inner - ${#ot})))" \
                        "$TC_RST$TC_SURF" "" "$TC_BORDER" "$TC_RST"
                else
                    printf '%s│%s%s▌%s%s%s%s %s│%s' \
                        "$TC_ELEV$TC_BORDER" "$TC_ELEV$TC_ACC" "$TC_BOLD" "$TC_TXT" \
                        "$ot" "$(_tui_repeat ' ' $((inner - ${#ot})))" \
                        "$TC_RST$TC_ELEV" "$TC_BORDER" "$TC_RST"
                fi
            else
                printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_BORDER" "$TC_TXT" "$ot" "$(_tui_repeat ' ' $((inner - ${#ot})))" "$TC_SURF" "$TC_BORDER" "$TC_RST"
            fi
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        _tui_draw_footer_bar "$bw" "$left" "$(_t nav_home)"

        local key
        _tui_read_key; key="$_TUI_KEY"
        case "$key" in
            RESIZE) ;;
            UP|CHAR:k)       sel=$(( (sel + opt_cnt - 1) % opt_cnt )) ;;
            DOWN|CHAR:j|TAB) sel=$(( (sel + 1) % opt_cnt )) ;;
            CHAR:l|CHAR:L)   _tui_toggle_lang ;;
            CHAR:1) sel=0; key="ENTER" ;;
            CHAR:2) [[ "$opt_cnt" -ge 2 ]] && { sel=1; key="ENTER"; } ;;
            CHAR:3) [[ "$opt_cnt" -ge 3 ]] && { sel=2; key="ENTER"; } ;;
            CHAR:4) [[ "$opt_cnt" -ge 4 ]] && { sel=3; key="ENTER"; } ;;
            ESC|CHAR:q|CHAR:Q|QUIT) return 0 ;;
        esac

        if [[ "$key" == "ENTER" || "$key" == "SPACE" ]]; then
            case "${opt_ids[$sel]}" in
                install)
                    if ! _detect_distro_info; then
                        _tui_modal_non_arch
                        continue
                    fi
                    if _tui_screen_install_wizard; then
                        _tui_run_install_pipeline
                        return $?
                    fi
                    ;;
                verify)
                    _tui_run_verify_pipeline || true
                    ;;
                uninstall)
                    if _tui_screen_uninstall; then
                        return 0
                    fi
                    ;;
                quit)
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

    _register_cleanup_traps
    trap _tui_on_winch WINCH

    _tui_enter_alt_screen
    local rc=0
    if [[ "$start_screen" == "uninstall" ]]; then
        _tui_screen_uninstall || rc=$?
        if [[ "$rc" -eq 1 && "${TUI_UNINSTALL_CONFIRMED:-0}" -eq 0 ]]; then
            rc=0
        fi
    else
        _tui_play_intro || true
        _tui_screen_home || rc=$?
    fi
    _tui_cleanup
    return "$rc"
}

_tui_can_run() {
    [[ "$NO_TUI" -eq 0 && "$AUTO_YES" -eq 0 && "$CHECK_ONLY" -eq 0 && -t 0 && -t 1 ]]
}

