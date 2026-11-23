#!/usr/bin/env bash
# CripertoOS module: Gestión de paquetes (pacman / paru / AUR / repos) (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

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
    for k in gtk-theme icon-theme cursor-theme color-scheme font-name document-font-name monospace-font-name; do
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

_set_criperto_notes_default_mime() {
    local desk_id="io.github.criperto.notes.desktop"
    if [[ ! -f "/usr/share/applications/$desk_id" && ! -f "$XDG_DATA_HOME/applications/$desk_id" ]]; then
        log_warn "No se encontró $desk_id para asociar archivos de texto"
        return 0
    fi

    _snapshot_path ".config/mimeapps.list" "$XDG_CONFIG_HOME/mimeapps.list"

    local -a text_mimes=(
        text/markdown
        text/x-markdown
        text/plain
        text/x-lua
        text/x-log
        text/csv
        text/tab-separated-values
        application/x-zerosize
    )

    local m
    if command -v xdg-mime >/dev/null 2>&1; then
        for m in "${text_mimes[@]}"; do
            xdg-mime default "$desk_id" "$m" 2>/dev/null || true
        done
    fi

    local mime_file="$XDG_CONFIG_HOME/mimeapps.list"
    mkdir -p "$(dirname "$mime_file")"
    touch "$mime_file"
    local tmp_m
    tmp_m="$(mktemp)"
    awk -v desk="$desk_id" -v mlist="${text_mimes[*]}" '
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
    log_ok "criperto-notes fijada como predeterminada para .md, .txt y texto plano"
}

_install_criperto_notes() {
    if [[ "${SKIP_NOTES:-0}" -eq 1 || "${TUI_INSTALL_NOTES:-}" == "0" ]]; then
        log_info "criperto-notes y asociación MIME omitidas por configuración"
        return 0
    fi

    local notes_choice=0
    if [[ "${TUI_INSTALL_NOTES:-}" == "1" ]]; then
        notes_choice=1
    elif confirm "¿Instalar criperto-notes y configurarla como app predeterminada para .md, .txt y texto?" "Y"; then
        notes_choice=1
    fi

    if [[ "$notes_choice" -ne 1 ]]; then
        log_info "criperto-notes omitida por el usuario"
        return 0
    fi

    local cur_ver=""
    if pacman -Qq criperto-notes >/dev/null 2>&1; then
        cur_ver="$(pacman -Q criperto-notes 2>/dev/null | awk '{print $2}' | cut -d- -f1 || true)"
    fi

    if [[ -z "$NOTES_PKG_URL" ]]; then
        _fetch_criperto_notes_release || true
    fi

    if [[ -z "$NOTES_PKG_URL" ]]; then
        if [[ -n "$cur_ver" ]] || command -v criperto-notes >/dev/null 2>&1; then
            log_ok "criperto-notes (${cur_ver:-local}) ya disponible localmente"
            _set_criperto_notes_default_mime
        else
            log_warn "No se pudo descargar criperto-notes desde GitHub Releases (¿sin internet?)"
        fi
        return 0
    fi

    if [[ -n "$cur_ver" && -n "$NOTES_REMOTE_TAG" && "$cur_ver" == "$NOTES_REMOTE_TAG" ]]; then
        log_ok "criperto-notes ($NOTES_REMOTE_TAG) ya está instalado"
        _set_criperto_notes_default_mime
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
        _set_criperto_notes_default_mime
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

    if ! command -v magick >/dev/null 2>&1 && ! pacman -Qq imagemagick >/dev/null 2>&1; then
        _sudo pacman -S --needed --noconfirm imagemagick >/dev/null 2>&1 || true
    fi
    if ! command -v jq >/dev/null 2>&1 && ! pacman -Qq jq >/dev/null 2>&1; then
        _sudo pacman -S --needed --noconfirm jq >/dev/null 2>&1 || true
    fi
    if ! command -v git >/dev/null 2>&1 && ! pacman -Qq git >/dev/null 2>&1; then
        _sudo pacman -S --needed --noconfirm git >/dev/null 2>&1 || true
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

    local run_syu=0
    if [[ "${DO_PACMAN_SYU:-}" == "1" || "${TUI_PACMAN_SYU:-}" == "1" ]]; then
        run_syu=1
    elif [[ "${DO_PACMAN_SYU:-}" == "0" || "${TUI_PACMAN_SYU:-}" == "0" ]]; then
        run_syu=0
    elif [[ "$AUTO_YES" -eq 1 ]] || confirm "¿Actualizar repositorios y sistema completo antes (sudo pacman -Syu, recomendado)?" "Y"; then
        run_syu=1
    fi

    if [[ "$run_syu" -eq 1 ]]; then
        _init_privilege_escalation || return 1
        log_info "Sincronizando repositorios y actualizando el sistema (pacman -Syu)..."
        if _sudo pacman -Syu --noconfirm; then
            log_ok "Sistema actualizado (pacman -Syu)"
        else
            log_warn "pacman -Syu devolvió error; continuando con instalación de paquetes"
        fi
    else
        log_info "Actualización previa (pacman -Syu) omitida por el usuario"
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
    if [[ "${SKIP_NOTES:-0}" -eq 0 && "${TUI_INSTALL_NOTES:-1}" != "0" ]]; then
        if pacman -Qq criperto-notes >/dev/null 2>&1; then
            notes_cur_ver="$(pacman -Q criperto-notes 2>/dev/null | awk '{print $2}' | cut -d- -f1 || true)"
        fi
        if _fetch_criperto_notes_release; then
            if [[ -z "$notes_cur_ver" || ( -n "$NOTES_REMOTE_TAG" && "$notes_cur_ver" != "$NOTES_REMOTE_TAG" ) ]]; then
                notes_pending=1
            fi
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
    if [[ "${SKIP_NOTES:-0}" -eq 1 || "${TUI_INSTALL_NOTES:-1}" == "0" ]]; then
        log_info "GitHub Release: criperto-notes omitido por configuración"
    elif [[ "$notes_pending" -eq 1 ]]; then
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
                log_info "Batch pacman incompleto; reintentando paquetes oficiales uno por uno..."
                local rpkg
                for rpkg in "${to_install_repo[@]}"; do
                    [[ "$rpkg" == "quickshell" && "$QS_PKG_MODE" == "bin" ]] && pacman -Si extra/quickshell >/dev/null 2>&1 && rpkg="extra/quickshell"
                    pacman -Qq "${rpkg#*/}" >/dev/null 2>&1 && continue
                    _sudo pacman -S --needed --noconfirm "${ignore_args[@]}" "$rpkg" || \
                        log_warn "No se pudo instalar paquete oficial: $rpkg"
                done
            fi
        fi

        if [[ "${#to_install_aur[@]}" -gt 0 ]]; then
            _paru_exec -S --needed --noconfirm --skipreview --noprovides "${ignore_args[@]}" "${to_install_aur[@]}" || \
                log_warn "paru devolvió código distinto de cero en algún paquete AUR; verificando paquetes críticos..."
        fi

        _verify_critical_packages
        log_ok "Paquetes procesados"
    else
        log_warn "Instalación de paquetes omitida por el usuario"
    fi

    _install_criperto_notes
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
        log_ok "CripertoShell desplegado limpio desde paquete local ($local_fallback)"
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
        log_info "$label desplegándose desde copia local incluida ($local_fallback)..."
        cp -a "$local_fallback" "$dest"
        log_ok "$label desplegado limpio desde copia local"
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

