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

AUTO_YES=0
CHECK_ONLY=0
SKIP_PKGS=0
SKIP_CLONE=0
SKIP_SERVICES=0
WITH_RAIZ=0
NO_WALLPAPER=0

FAIL_COUNT=0
WARN_COUNT=0

C_RST=$'\033[0m'
C_DIM=$'\033[2m'
C_RED=$'\033[1;31m'
C_GRN=$'\033[1;32m'
C_YLW=$'\033[1;33m'
C_BLU=$'\033[1;34m'

log_step() { printf "\n${C_BLU}==> %s${C_RST}\n" "$*"; }
log_ok()   { printf "  ${C_GRN}[OK]${C_RST}   %s\n" "$*"; }
log_warn() { printf "  ${C_YLW}[WARN]${C_RST} %s\n" "$*"; WARN_COUNT=$((WARN_COUNT + 1)); }
log_fail() { printf "  ${C_RED}[FAIL]${C_RST} %s\n" "$*"; FAIL_COUNT=$((FAIL_COUNT + 1)); }
log_info() { printf "  ${C_DIM}%s${C_RST}\n" "$*"; }

confirm() {
    local prompt="$1"
    if [[ "$AUTO_YES" -eq 1 ]]; then
        return 0
    fi
    local ans
    read -r -p "  $prompt [y/N]: " ans || true
    [[ "$ans" =~ ^[yYsS]$ ]]
}

usage() {
    cat <<EOF
Uso: $(basename "$0") [opciones]

Opciones:
  -y, --yes           Acepta confirmaciones automáticamente
      --check-only    Solo verifica entorno, repos y enlaces (sin modificar archivos)
      --skip-pkgs     Omite instalación de paquetes (paquetes.txt)
      --skip-clone    Omite git clone/pull de Quickshell-config y Hyprland-config
      --skip-services Omite habilitación de servicios systemd (NetworkManager, bluetooth, etc.)
      --with-raiz     Instala hooks/archivos de sistema (pacman hook + matugen.py vía sudo)
      --no-wallpaper  Omite generación inicial de paleta pywal / wallpaper cache
  -h, --help          Muestra esta ayuda

Variables opcionales:
  QUICKSHELL_REPO     URL git de CripertoShell (default: $QUICKSHELL_REPO)
  HYPRLAND_REPO       URL git de Hyprland-config (default: $HYPRLAND_REPO)
  REPO_BRANCH         Rama a clonar/actualizar (default: $REPO_BRANCH)
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -y|--yes)       AUTO_YES=1; shift ;;
        --check-only)   CHECK_ONLY=1; shift ;;
        --skip-pkgs)     SKIP_PKGS=1; shift ;;
        --skip-clone)    SKIP_CLONE=1; shift ;;
        --skip-services) SKIP_SERVICES=1; shift ;;
        --with-raiz)     WITH_RAIZ=1; shift ;;
        --no-wallpaper) NO_WALLPAPER=1; shift ;;
        -h|--help)      usage; exit 0 ;;
        *) echo "Opción desconocida: $1" >&2; usage; exit 1 ;;
    esac
done

if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    printf "\n  ${C_RED}[ERROR]${C_RST} No ejecutes %s con sudo ni como root.\n" "$(basename "$0")" >&2
    printf "  Ejecutalo como tu usuario normal: ./%s\n" "$(basename "$0")" >&2
    printf "  (El instalador pedirá sudo solo cuando sea necesario para paquetes o sistema.)\n\n" >&2
    exit 1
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

    mkdir -p "$local_bin" "$XDG_CONFIG_HOME/Kvantum/pywal" "$XDG_CONFIG_HOME/wal/postrun"

    # 1) Kvantum dinámico → ~/.cache/wal/*
    _link_rel "$XDG_CACHE_HOME/wal/pywal.kvconfig" "$XDG_CONFIG_HOME/Kvantum/pywal/pywal.kvconfig"
    _link_rel "$XDG_CACHE_HOME/wal/pywal.svg"      "$XDG_CONFIG_HOME/Kvantum/pywal/pywal.svg"

    # 2) Postrun GTK, Qt QSS y utilidades CLI si CripertoShell está presente
    if [[ -d "$qs_dir" ]]; then
        if [[ -f "$qs_dir/scripts/theme/gtk/gtk-pywal.sh" ]]; then
            _link_rel "$qs_dir/scripts/theme/gtk/gtk-pywal.sh" "$XDG_CONFIG_HOME/wal/postrun/gtk-pywal.sh"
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
        fi
        if [[ -d "$hypr_dir/scripts" && -f "$qs_dir/scripts/wallpaper.sh" && ! -e "$hypr_dir/scripts/wallpaper.sh" ]]; then
            _link_rel "$qs_dir/scripts/wallpaper.sh" "$hypr_dir/scripts/wallpaper.sh"
        fi
    fi

    # 3) Verificar que no queden symlinks rotos en carpetas gestionadas
    local broken
    broken=$(find "$XDG_CONFIG_HOME/Kvantum" "$XDG_CONFIG_HOME/wal" "$XDG_CONFIG_HOME/gtk-3.0" "$XDG_CONFIG_HOME/gtk-4.0" "$XDG_CONFIG_HOME/qt5ct" "$XDG_CONFIG_HOME/qt6ct" "$local_bin" \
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
_pacman_conf_add_ignorepkg() {
    local pkg="$1"
    local src="${2:-/etc/pacman.conf}"
    awk -v pkg="$pkg" '
        BEGIN { done=0; in_opts=0 }
        /^[[:space:]]*\[options\][[:space:]]*$/ { in_opts=1; print; next }
        /^[[:space:]]*\[/ {
            if (in_opts && !done) { print "IgnorePkg   = " pkg; done=1 }
            in_opts=0
            print
            next
        }
        !done && /^[[:space:]]*IgnorePkg[[:space:]]*=/ {
            print $0 " " pkg
            done=1
            next
        }
        !done && in_opts && /^[[:space:]]*#IgnorePkg[[:space:]]*=/ {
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

_ensure_pacman_ignorepkg() {
    local pkg="$1"
    local conf="/etc/pacman.conf"
    [[ -f "$conf" ]] || return 0
    if grep -qE "^[[:space:]]*IgnorePkg[[:space:]]*=.*\b${pkg}\b" "$conf"; then
        return 0
    fi
    local tmp
    tmp="$(mktemp)"
    _pacman_conf_add_ignorepkg "$pkg" "$conf" > "$tmp"
    sudo install -m644 "$tmp" "$conf"
    rm -f "$tmp"
    log_ok "Agregado 'IgnorePkg = $pkg' en $conf para evitar sustituciones de CachyOS"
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

    if ! command -v paru >/dev/null 2>&1; then
        log_warn "'paru' no está instalado. Instalalo primero para continuar con AUR + pacman."
        return 1
    fi

    local -a pkgs=()
    while IFS= read -r tok; do
        [[ -z "$tok" || "$tok" == "paru" ]] && continue
        pkgs+=("$tok")
    done < <(awk '
        /^paru -S --needed/ { in_list=1; next }
        in_list && /^[[:space:]]*$/ { in_list=0; next }
        in_list {
            gsub(/\\/, "");
            gsub(/^[[:space:]]+|[[:space:]]+$/, "");
            if ($0 != "" && substr($0, 1, 1) != "#") print $0;
        }
    ' "$PAQUETES_FILE")

    log_info "Paquetes declarados: ${#pkgs[@]}"
    if confirm "¿Configurar pacman.conf (IgnorePkg noctalia-qs) y ejecutar 'paru -S --needed --noprovides' para los ${#pkgs[@]} paquetes?"; then
        _ensure_pacman_ignorepkg "noctalia-qs"
        if pacman -Qq noctalia-qs >/dev/null 2>&1; then
            log_warn "Se detectó noctalia-qs instalado; removiéndolo para instalar quickshell-git exacto..."
            sudo pacman -R --noconfirm noctalia-qs || sudo pacman -Rdd --noconfirm noctalia-qs
        fi
        paru -S --needed --noprovides --ignore noctalia-qs "${pkgs[@]}"
        log_ok "Paquetes procesados"
    else
        log_warn "Instalación de paquetes omitida por el usuario"
    fi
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

_sync_repo() {
    local url="$1"
    local dest="$2"
    local label="$3"
    local name="$4"
    local local_fallback=""
    local_fallback="$(_find_local_repo_fallback "$name" || true)"

    if [[ "$SKIP_CLONE" -eq 1 ]]; then
        if [[ ! -d "$dest" && -n "$local_fallback" ]]; then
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
        log_step "Fase 2: Sincronización de Quickshell-config y Hyprland-config"
    fi

    _sync_repo "$QUICKSHELL_REPO" "$XDG_CONFIG_HOME/quickshell" "Quickshell-config" "quickshell"
    _sync_repo "$HYPRLAND_REPO"   "$XDG_CONFIG_HOME/hypr"       "Hyprland-config"   "hypr"
}

# ── Fase 3: Dotfiles genéricos y symlinks dinámicos ───────────────────────────
phase_dotfiles() {
    log_step "Fase 3: Dotfiles genéricos en $HOME"
    if [[ ! -d "$HOME_SRC" ]]; then
        log_fail "No se encontró $HOME_SRC"
        return 1
    fi

    mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$HOME/.local/bin"

    # Respaldar dotfiles críticos si ya existen y no son symlinks del instalador
    local backup_dir="$HOME/.config-backup-$(date +%Y%m%d_%H%M%S)"
    local backed_up=0
    for rel in .config/fastfetch .config/kitty .config/Kvantum .config/qt5ct .config/qt6ct .config/gtk-3.0 .config/gtk-4.0 .config/wal; do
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

    # Asegurar archivos reales (no symlinks) para gtk-4.0 y wal/templates
    for f in "$XDG_CONFIG_HOME/wal/templates/pywal.kvconfig" "$XDG_CONFIG_HOME/wal/templates/pywal.svg"; do
        if [[ -L "$f" ]]; then
            local src_name
            src_name="$(basename "$f")"
            rm -f "$f"
            if [[ -f "$HOME_SRC/.config/wal/templates/$src_name" ]]; then
                cp -f "$HOME_SRC/.config/wal/templates/$src_name" "$f"
            fi
        fi
    done

    # Sustitución quirúrgica de placeholder __HOME__ (cero sed global sobre ~/.config)
    for target in \
        "$XDG_CONFIG_HOME/qt5ct/qt5ct.conf" \
        "$XDG_CONFIG_HOME/qt6ct/qt6ct.conf" \
        "$XDG_CONFIG_HOME/wal/backends/pywal-matugen.hook"
    do
        if [[ -f "$target" ]]; then
            sed -i "s|__HOME__|$HOME|g" "$target"
        fi
    done

    # Instalar backend matugen en pywal si es escribible o avisar
    if [[ -f "$XDG_CONFIG_HOME/wal/backends/matugen.py" ]]; then
        local pywal_installed=0
        for d in /usr/lib/python3.*/site-packages/pywal/backends; do
            [[ -d "$d" ]] || continue
            if [[ -w "$d" ]]; then
                cp -f "$XDG_CONFIG_HOME/wal/backends/matugen"*.py "$d/"
                pywal_installed=1
            fi
        done
        if [[ "$pywal_installed" -eq 0 ]]; then
            log_info "Backend matugen.py pendiente en /usr/lib/python3.*/site-packages/pywal/backends/ (usar --with-raiz para instalarlo con sudo)."
        fi
    fi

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

    _fix_symlinks
    log_ok "Dotfiles genéricos y symlinks dinámicos aplicados"
}

# ── Fase 4: Temas GTK/Qt, permisos y paleta pywal inicial ─────────────────────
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

    if [[ -f "$default_wp" ]]; then
        [[ -s "$wp_cache/current" ]] || echo "$default_wp" > "$wp_cache/current"
        [[ -s "$wp_cache/type" ]]    || echo "image" > "$wp_cache/type"

        if [[ ! -s "$XDG_CACHE_HOME/wal/colors.json" ]] && command -v wal >/dev/null 2>&1; then
            log_info "Generando paleta pywal inicial desde $(basename "$default_wp")..."
            if ! wal -i "$default_wp" -n -s -t -q --backend matugen >/dev/null 2>&1; then
                wal -i "$default_wp" -n -s -t -q --backend wal >/dev/null 2>&1 || true
            fi
        fi
    fi

    if [[ -x "$XDG_CONFIG_HOME/wal/postrun/gtk-pywal.sh" && -s "$XDG_CACHE_HOME/wal/colors" ]]; then
        log_info "Ejecutando gtk-pywal.sh para generar estilos GTK3/GTK4 iniciales..."
        "$XDG_CONFIG_HOME/wal/postrun/gtk-pywal.sh" >/dev/null 2>&1 || log_warn "gtk-pywal.sh devolvió advertencia en modo headless"
    fi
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

    if [[ "$SKIP_SERVICES" -eq 0 ]] && command -v systemctl >/dev/null 2>&1; then
        if confirm "¿Habilitar servicios systemd recomendados (NetworkManager, bluetooth, power-profiles-daemon)?"; then
            for svc in NetworkManager bluetooth power-profiles-daemon; do
                if systemctl list-unit-files "${svc}.service" >/dev/null 2>&1; then
                    sudo systemctl enable --now "${svc}.service" || log_warn "No se pudo habilitar ${svc}.service"
                fi
            done
        else
            log_info "Servicios systemd no modificados"
        fi
    fi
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
            sudo install -Dm644 "$f" "/$rel"
            log_ok "Instalado /$rel"
        done < <(find "$RAIZ_SRC" -type f -print0)
    fi

    local hook_src="$XDG_CONFIG_HOME/wal/backends/pywal-matugen.hook"
    if [[ -f "$hook_src" ]]; then
        sudo install -Dm644 "$hook_src" "/etc/pacman.d/hooks/pywal-matugen.hook"
        log_ok "Instalado /etc/pacman.d/hooks/pywal-matugen.hook"
    fi

    if [[ -f "$XDG_CONFIG_HOME/wal/backends/matugen.py" ]]; then
        for d in /usr/lib/python3.*/site-packages/pywal/backends; do
            [[ -d "$d" ]] || continue
            sudo install -Dm644 "$XDG_CONFIG_HOME/wal/backends/matugen"*.py "$d/"
            log_ok "Instalado matugen backends en $d"
        done
    fi
}

# ── Verificación ──────────────────────────────────────────────────────────────
phase_verify() {
    log_step "Verificación final"

    for cmd in qs hyprctl wal magick jq; do
        if command -v "$cmd" >/dev/null 2>&1; then
            log_ok "Binario disponible: $cmd"
        else
            log_warn "Binario faltante: $cmd"
        fi
    done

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

    if command -v fc-list >/dev/null 2>&1 && [[ -n "$(fc-list "Google Sans" file 2>/dev/null || true)" ]]; then
        log_ok "Fuente disponible: Google Sans"
    else
        log_warn "Fuente Google Sans no detectada en fc-list (instalar ttf-google-sans vía AUR)"
    fi

    for f in colors colors.json pywal.kvconfig pywal.svg; do
        if [[ -s "$XDG_CACHE_HOME/wal/$f" ]]; then
            log_ok "Cache pywal: $f"
        else
            if [[ "$NO_WALLPAPER" -eq 1 || "$CHECK_ONLY" -eq 1 ]]; then
                log_warn "Cache pywal pendiente: $XDG_CACHE_HOME/wal/$f"
            else
                log_fail "Falta cache pywal: $XDG_CACHE_HOME/wal/$f"
            fi
        fi
    done

    local broken_after=""
    for d in "$XDG_CONFIG_HOME/Kvantum" "$XDG_CONFIG_HOME/wal" "$XDG_CONFIG_HOME/gtk-3.0" "$XDG_CONFIG_HOME/gtk-4.0" "$XDG_CONFIG_HOME/qt5ct" "$XDG_CONFIG_HOME/qt6ct" "$HOME/.local/bin"; do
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

# ── Flujo principal ───────────────────────────────────────────────────────────
main() {
    if [[ "$CHECK_ONLY" -eq 1 ]]; then
        phase_verify
        exit $?
    fi

    phase_pkgs
    phase_repos
    phase_dotfiles
    phase_themes
    phase_post
    phase_raiz
    phase_verify
}

main "$@"
