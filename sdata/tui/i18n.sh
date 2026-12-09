#!/usr/bin/env bash
# CripertoOS tui/i18n — Textos ES/EN de la interfaz TUI (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

declare -A _TUI_ES=()
declare -A _TUI_EN=()

_read_system_locale() {
    if [[ -n "${CRIPERTO_ORIG_LOCALE:-}" ]]; then
        printf '%s' "$CRIPERTO_ORIG_LOCALE"
        return 0
    fi
    local cand="" clean="" low="" lang_list="${LANGUAGE:-}"
    for cand in \
        "${LC_ALL:-}" \
        "${LC_MESSAGES:-}" \
        "${lang_list%%:*}" \
        "${LANG:-}"
    do
        clean="${cand%%.*}"
        clean="${clean%%@*}"
        clean="${clean//-/_}"
        clean="${clean//[[:space:]]/}"
        low="${clean,,}"
        if [[ -n "$low" && "$low" != "c" && "$low" != "posix" ]]; then
            CRIPERTO_ORIG_LOCALE="$clean"
            printf '%s' "$clean"
            return 0
        fi
    done

    local locale_conf="${CRIPERTO_LOCALE_CONF:-/etc/locale.conf}"
    if [[ -r "$locale_conf" ]]; then
        cand="$(sed -n -E 's/^[[:space:]]*(LC_ALL|LC_MESSAGES|LANG)[[:space:]]*=[[:space:]]*["'\'']?([^"'\''#[:space:]]+).*/\2/p' "$locale_conf" 2>/dev/null | head -n1 || true)"
        clean="${cand%%.*}"
        clean="${clean%%@*}"
        clean="${clean//-/_}"
        low="${clean,,}"
        if [[ -n "$low" && "$low" != "c" && "$low" != "posix" ]]; then
            CRIPERTO_ORIG_LOCALE="$clean"
            printf '%s' "$clean"
            return 0
        fi
    fi
    return 0
}

_ensure_utf8_ctype() {
    # Guardar locale original antes de normalizar LC_CTYPE/LC_ALL para slicing UTF-8 en bash
    _read_system_locale >/dev/null 2>&1 || true

    local cm=""
    if command -v locale >/dev/null 2>&1; then
        cm="$(locale charmap 2>/dev/null || true)"
        if [[ "$cm" == "UTF-8" ]]; then
            return 0
        fi
    fi

    # Si LC_ALL apunta a un locale aún no generado (ej. ja_JP.UTF-8 sin locale-gen),
    # glibc degrada LC_CTYPE a ANSI_X3.4-1968 y corta glifos UTF-8 a la mitad.
    if [[ -n "${LC_ALL:-}" ]]; then
        if [[ -z "${LC_MESSAGES:-}" ]]; then
            export LC_MESSAGES="$LC_ALL"
        fi
        unset LC_ALL
    fi

    local cand="" found=""
    for cand in C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8; do
        if [[ "$(LC_ALL="$cand" locale charmap 2>/dev/null || true)" == "UTF-8" ]]; then
            found="$cand"
            break
        fi
    done

    if [[ -z "$found" ]] && command -v locale >/dev/null 2>&1; then
        while IFS= read -r cand; do
            [[ -z "$cand" ]] && continue
            if [[ "$(LC_ALL="$cand" locale charmap 2>/dev/null || true)" == "UTF-8" ]]; then
                found="$cand"
                break
            fi
        done < <(locale -a 2>/dev/null | grep -iE 'utf-?8$' | head -n 5 || true)
    fi

    if [[ -n "$found" ]]; then
        export LC_CTYPE="$found"
    fi
}

_tui_detect_lang() {
    if [[ "${TUI_LANG,,}" == "es" || "${TUI_LANG,,}" == "en" ]]; then
        TUI_LANG="${TUI_LANG,,}"
        return 0
    fi
    local loc
    loc="$(_read_system_locale)"
    case "${loc,,}" in
        es|es_*) TUI_LANG="es" ;;
        *)       TUI_LANG="en" ;;
    esac
}

_resolve_shell_i18n_lang() {
    local qs_dir="${1:-}"
    local loc="" low="" code="en"
    loc="$(_read_system_locale)"
    low="${loc,,}"

    case "$low" in
        es_ar|es_uy|es_py|es_bo|es_cl|es_419|es_mx|es_pe|es_ec|es_co|es_ve)
            code="es_ar" ;;
        es*) code="es_es" ;;
        en_ca) code="en_ca" ;;
        en*) code="en" ;;
        pt*) code="pt" ;;
        ja*) code="ja" ;;
        zh*) code="zh" ;;
        de*) code="de" ;;
        fr*) code="fr" ;;
        ru*) code="ru" ;;
        hi*) code="hi" ;;
        ko*) code="ko" ;;
        vi*) code="vi" ;;
        th*) code="th" ;;
        *)   code="en" ;;
    esac

    if [[ -n "$qs_dir" && -d "$qs_dir/languages" && ! -d "$qs_dir/languages/$code" ]]; then
        code="en"
    fi
    printf '%s' "$code"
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
        [nav_sum]="[Enter] Confirmar  [←/→] Cambiar  [L] Idioma"
        [nav_sum_issues]="[↑/↓·←/→] Elegir  [Enter] Confirmar  [V] Ver avisos  [L] Idioma"
        [nav_issues]="[↑/↓·WASD] Elegir  [PgUp/PgDn] Pág  [Esc/Enter] Cerrar"
        [hero_title]="Un entorno de escritorio completo y personalizable basado en Quickshell + Hyprland para sistemas basados en Arch."
        [menu_install]="Instalar CripertoOS"
        [menu_update]="Actualizar CripertoOS (recomendado — conserva configs)"
        [menu_reinstall]="Reinstalar CripertoOS desde cero"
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
        [opt_pkgs]="Instalar paquetes pendientes (packages.txt)"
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
        [opt_notes_mode]="Aplicación criperto-notes"
        [opt_notes_bin]="GitHub Release: binario (recomendado)"
        [opt_notes_git]="GitHub Repo: clonar y compilar al final"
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
        [conf_v_notes_bin]="GitHub Release (.pkg.tar.zst) + predeterminada .md/texto"
        [conf_v_notes_git]="Clona repo y compila al final (tras rembg) + .md/texto"
        [conf_v_notes_off]="Omitido (no instala ni cambia app de texto)"
        [conf_v_wp_inh]="Hereda wallpaper activo del DE"
        [conf_v_wp_def]="Usa default-wallpaper.jpg de CripertoOS"
        [conf_v_gtk4]="Recarga colores GTK4 en vivo al instante"
        [conf_v_rembg]="Entorno Python para profundidad del Lockscreen"
        [conf_k_sys]="Multi-usuario"
        [conf_k_svc]="Systemd"
        [conf_v_sys]="Instala /usr/local/bin, /etc/skel y usuarios"
        [conf_v_svc]="Habilita NetworkManager, bluetooth y servicios"
        [conf_v_hypr]="Cuenta regresiva para reiniciar sesión Hyprland"
        [conf_conflict]="noctalia-qs se removerá y bloqueará en IgnorePkg"
        [conf_btn_go]="▶ INICIAR INSTALACIÓN"
        [conf_btn_back]="← VOLVER A OPCIONES"
        [exec_running]="EJECUTANDO INSTALACIÓN"
        [exec_update]="ACTUALIZANDO CRIPERTOSHELL"
        [exec_uninstall]="EJECUTANDO DESINSTALACIÓN"
        [exec_phase]="Fase actual:"
        [exec_log]="Registro en vivo (output estándar debajo):"
        [exec_step]="PASO"
        [sum_ok]="INSTALACIÓN COMPLETADA"
        [sum_upd_ok]="ACTUALIZACIÓN COMPLETADA"
        [sum_warn]="COMPLETADO CON ADVERTENCIAS"
        [sum_fail]="VERIFICACIÓN DETECTÓ ERRORES"
        [sum_uninst_ok]="DESINSTALACIÓN COMPLETADA"
        [sum_stats]="Resumen de verificación:"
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
        [upd_title]="ACTUALIZAR CRIPERTOOS (CONSERVA TUS AJUSTES)"
        [upd_keep]="✓ Conserva ~/.config/cripertoshell/*.conf y Hyprland local/*.local.lua"
        [upd_repos]="↻ Actualiza CripertoShell, defaults/scripts de Hyprland y temas GTK/Qt"
        [upd_opt_dots]="Incluir otros .confs opcionales (OS/dots, protección 3-way con backup)"
        [upd_opt_pkgs]="Instalar paquetes faltantes o nuevos (packages.txt + quickshell-deps)"
        [upd_opt_syswide]="Sincronizar /etc/skel y binarios compartidos globales"
        [upd_btn_go]="▶ INICIAR ACTUALIZACIÓN"
        [verify_title]="VERIFICACIÓN DEL ENTORNO (SOLO LECTURA)"
        [press_enter]="Presioná [Enter] para continuar..."
        [press_enter_logout]="Presioná [Enter] para cerrar sesión..."
        [btn_keep_session]="Mantener sesión"
        [btn_logout_de]="Cerrar sesión"
        [sum_logout_sim]="Simulación (--test): cierre de sesión omitido para proteger el entorno actual."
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
        [nav_sum]="[Enter] Confirm  [←/→] Switch  [L] Language"
        [nav_sum_issues]="[↑/↓·←/→] Select  [Enter] Confirm  [V] View issues  [L] Language"
        [nav_issues]="[↑/↓·WASD] Select  [PgUp/PgDn] Page  [Esc/Enter] Close"
        [hero_title]="A complete, customizable desktop environment powered by Quickshell + Hyprland for Arch-based systems."
        [menu_install]="Install CripertoOS"
        [menu_update]="Update CripertoOS (recommended — keeps configs)"
        [menu_reinstall]="Reinstall CripertoOS from scratch"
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
        [opt_pkgs]="Install pending packages (packages.txt)"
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
        [opt_notes_mode]="criperto-notes app"
        [opt_notes_bin]="GitHub Release: prebuilt binary (recommended)"
        [opt_notes_git]="GitHub Repo: clone & compile at the end"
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
        [conf_v_notes_bin]="GitHub Release (.pkg.tar.zst) + default for .md/text"
        [conf_v_notes_git]="Clones repo & compiles at the end (after rembg)"
        [conf_v_notes_off]="Skipped (leaves text file defaults unchanged)"
        [conf_v_wp_inh]="Inherits active DE wallpaper"
        [conf_v_wp_def]="Uses CripertoOS default-wallpaper.jpg"
        [conf_v_gtk4]="Instant GTK4 CSS live-reload"
        [conf_v_rembg]="Python venv for Lockscreen depth effect"
        [conf_k_sys]="Multi-user"
        [conf_k_svc]="Systemd"
        [conf_v_sys]="Deploys /usr/local/bin, /etc/skel & users"
        [conf_v_svc]="Enables NetworkManager, bluetooth & services"
        [conf_v_hypr]="Countdown to exit active Hyprland session"
        [conf_conflict]="noctalia-qs will be removed & added to IgnorePkg"
        [conf_btn_go]="▶ START INSTALLATION"
        [conf_btn_back]="← BACK TO OPTIONS"
        [exec_running]="INSTALLING CRIPERTOSHELL"
        [exec_update]="UPDATING CRIPERTOSHELL"
        [exec_uninstall]="UNINSTALLING CRIPERTOSHELL"
        [exec_phase]="Current step:"
        [exec_log]="Live output (scrolling log below):"
        [exec_step]="STEP"
        [sum_ok]="INSTALLATION COMPLETE"
        [sum_upd_ok]="UPDATE COMPLETE"
        [sum_warn]="COMPLETED WITH WARNINGS"
        [sum_fail]="VERIFICATION REPORTED ERRORS"
        [sum_uninst_ok]="UNINSTALL COMPLETE"
        [sum_stats]="Verification summary:"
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
        [upd_title]="UPDATE CRIPERTOOS (PRESERVES YOUR SETTINGS)"
        [upd_keep]="✓ Preserves ~/.config/cripertoshell/*.conf & Hyprland local/*.local.lua"
        [upd_repos]="↻ Updates CripertoShell, Hyprland defaults/scripts & GTK/Qt themes"
        [upd_opt_dots]="Include optional dotfiles (OS/dots, 3-way protection + backup)"
        [upd_opt_pkgs]="Install missing or new packages (packages.txt + quickshell-deps)"
        [upd_opt_syswide]="Sync /etc/skel and global shared binaries"
        [upd_btn_go]="▶ START UPDATE"
        [verify_title]="ENVIRONMENT VERIFICATION (READ-ONLY)"
        [press_enter]="Press [Enter] to continue..."
        [press_enter_logout]="Press [Enter] to log out..."
        [btn_keep_session]="Keep session"
        [btn_logout_de]="Log out"
        [sum_logout_sim]="Simulation (--test): session logout skipped to keep current environment safe."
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
    if [[ "${TUI_LANG:-en}" == "es" ]]; then
        printf '%s' "${_TUI_ES[$k]:-$k}"
    else
        printf '%s' "${_TUI_EN[$k]:-$k}"
    fi
}

_m() {
    if [[ "${TUI_LANG:-en}" == "es" ]]; then
        printf '%s' "$1"
    else
        printf '%s' "${2:-$1}"
    fi
}

