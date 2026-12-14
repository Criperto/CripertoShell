#!/usr/bin/env bash
# CripertoOS step 01 — Repos pacman, paru, criperto-notes y paquetes (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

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
_ensure_pacman_ignorepkg() {
    local pkg="$1"
    local conf="${2:-${PACMAN_CONF:-/etc/pacman.conf}}"
    if [[ ! -f "$conf" ]]; then
        log_warn "$(_m "No se encontró $conf; no se pudo configurar IgnorePkg = $pkg" "$conf not found; could not set IgnorePkg = $pkg")"
        return 0
    fi
    if _pacman_conf_has_ignorepkg "$pkg" "$conf"; then
        log_info "$(_m "IgnorePkg en $conf ya incluye '$pkg'" "IgnorePkg in $conf already includes '$pkg'")"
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
    log_ok "$(_m "Agregado 'IgnorePkg = $pkg' en $conf para evitar sustituciones de CachyOS" "Added 'IgnorePkg = $pkg' in $conf to prevent CachyOS replacements")"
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
    log_ok "$(_m "Quitado '$pkg' de IgnorePkg en $conf" "Removed '$pkg' from IgnorePkg in $conf")"
}

_pacman_conf_has_repo() {
    local repo_name="$1"
    local conf="${2:-${PACMAN_CONF:-/etc/pacman.conf}}"
    [[ -f "$conf" ]] && grep -qE "^[[:space:]]*\\[$repo_name\\][[:space:]]*$" "$conf"
}

_ensure_pacman_saneaspect_repo() {
    local conf="${1:-${PACMAN_CONF:-/etc/pacman.conf}}"
    if [[ ! -f "$conf" ]]; then
        log_fail "$(_m "No se encontró $conf" "$conf not found")"
        return 1
    fi
    if _pacman_conf_has_repo "saneaspect" "$conf"; then
        log_info "$(_m "Repositorio [saneaspect] ya presente en $conf" "Repository [saneaspect] already present in $conf")"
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
    log_ok "$(_m "Repositorio [saneaspect] agregado en $conf" "Repository [saneaspect] added to $conf")"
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
    log_ok "$(_m "Repositorio [saneaspect] removido de $conf" "Repository [saneaspect] removed from $conf")"
}

_criperto_pacman_repo_reachable() {
    local server="${1:-$CRIPERTO_PACMAN_SERVER}"
    command -v curl >/dev/null 2>&1 || return 1
    [[ -n "$server" ]] || return 1
    curl -fsIL --connect-timeout 4 --max-time 8 "${server%/}/criperto.db" >/dev/null 2>&1
}

_ensure_pacman_criperto_repo() {
    local conf="${1:-${PACMAN_CONF:-/etc/pacman.conf}}"
    if [[ ! -f "$conf" ]]; then
        return 1
    fi
    if _pacman_conf_has_repo "criperto" "$conf"; then
        return 0
    fi
    if [[ "${FORCE_CRIPERTO_REPO:-0}" -ne 1 ]] && ! _criperto_pacman_repo_reachable "$CRIPERTO_PACMAN_SERVER"; then
        return 1
    fi

    local tmp
    tmp="$(mktemp)"
    cp "$conf" "$tmp"
    {
        printf '\n# >>> criperto-notes (criperto)\n'
        printf '[criperto]\n'
        printf 'SigLevel = Optional TrustAll\n'
        printf 'Server = %s\n' "$CRIPERTO_PACMAN_SERVER"
        printf '# <<< criperto-notes (criperto)\n'
    } >> "$tmp"

    if [[ "$conf" == "/etc/pacman.conf" ]]; then
        _sudo install -m644 "$tmp" "$conf"
    else
        install -m644 "$tmp" "$conf"
    fi
    rm -f "$tmp"
    _record_system_change "ADDED_CRIPERTO_REPO" "1"
    log_ok "$(_m "Repositorio [criperto] agregado en $conf" "Repository [criperto] added to $conf")"
    return 0
}

_remove_pacman_criperto_repo() {
    local conf="${1:-${PACMAN_CONF:-/etc/pacman.conf}}"
    [[ -f "$conf" ]] || return 0
    _pacman_conf_has_repo "criperto" "$conf" || return 0

    local tmp
    tmp="$(mktemp)"
    awk '
        BEGIN { skip=0; in_cr=0 }
        /^[[:space:]]*# >>> criperto-notes \(criperto\)/ { skip=1; next }
        skip && /^[[:space:]]*# <<< criperto-notes \(criperto\)/ { skip=0; next }
        skip { next }
        /^[[:space:]]*\[criperto\][[:space:]]*$/ { in_cr=1; next }
        in_cr && /^[[:space:]]*\[/ { in_cr=0 }
        in_cr { next }
        { print }
    ' "$conf" > "$tmp"

    sed -i -e :a -e '/^\n*$/{$d;N;ba' -e '}' "$tmp" 2>/dev/null || true

    if [[ "$conf" == "/etc/pacman.conf" ]]; then
        _sudo install -m644 "$tmp" "$conf"
    else
        install -m644 "$tmp" "$conf"
    fi
    rm -f "$tmp"
    log_ok "$(_m "Repositorio [criperto] removido de $conf" "Repository [criperto] removed from $conf")"
}

_show_gtk4_live_css_info() {
    printf "\n  ${C_BLU}%s${C_RST} %s\n" "$(_m "Proyecto:" "Project:")" "$GTK4_LIVE_CSS_URL"

    local opened_browser=0
    if [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && command -v xdg-open >/dev/null 2>&1; then
        local browser_handler=""
        if command -v xdg-mime >/dev/null 2>&1; then
            browser_handler="$(xdg-mime query default x-scheme-handler/https 2>/dev/null || true)"
        fi
        if [[ -n "$browser_handler" ]]; then
            nohup xdg-open "$GTK4_LIVE_CSS_URL" >/dev/null 2>&1 </dev/null &
            opened_browser=1
            log_ok "$(_m "Abriendo repositorio y README en el navegador ($browser_handler)..." "Opening repository & README in browser ($browser_handler)...")"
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
        log_warn "$(_m "No hay navegador configurado ni conexión para descargar el README. Abrí manualmente:" "No browser configured or network connection to fetch README. Open manually:")"
        printf "  %s\n\n" "$GTK4_LIVE_CSS_URL"
    fi
}

_install_gtk4_live_css() {
    local conf="${PACMAN_CONF:-/etc/pacman.conf}"

    if pacman -Qq gtk4-live-css >/dev/null 2>&1; then
        log_ok "$(_m "gtk4-live-css ya está instalado (recarga en vivo GTK4 activa)" "gtk4-live-css is already installed (live GTK4 reload active)")"
        return 0
    fi

    if [[ "${TUI_LANG:-es}" == "es" ]]; then
        printf "\n${C_BLU}==> Opcional: gtk4-live-css (colores en vivo para Nautilus / apps GTK4)${C_RST}\n"
        printf "  • Qué hace: en GTK4 normal, apps como Nautilus leen el tema una sola vez al\n"
        printf "    abrirse. gtk4-live-css reemplaza 'gtk4' con un parche que recarga los colores\n"
        printf "    al instante cuando cambiás de wallpaper.\n"
        printf "  • A tener en cuenta: agrega el repo externo [saneaspect] en pacman.conf\n"
        printf "    (paquete compilado en GitHub Actions sin firma GPG).\n"
        printf "  • Reversible: volvés al oficial en cualquier momento con 'sudo pacman -S gtk4'.\n"
        printf "  • Enlace: %s\n" "$GTK4_LIVE_CSS_URL"
    else
        printf "\n${C_BLU}==> Optional: gtk4-live-css (live colors for Nautilus / GTK4 apps)${C_RST}\n"
        printf "  • What it does: in stock GTK4, apps like Nautilus only read theme colors at launch.\n"
        printf "    gtk4-live-css replaces 'gtk4' with a patch that reloads colors live on wallpaper change.\n"
        printf "  • Important: adds external [saneaspect] repo to pacman.conf\n"
        printf "    (GitHub Actions prebuilt package without GPG signature).\n"
        printf "  • Reversible: revert to official package anytime with 'sudo pacman -S gtk4'.\n"
        printf "  • Link: %s\n" "$GTK4_LIVE_CSS_URL"
    fi

    if [[ "$WITH_GTK4_LIVE_CSS" -ne 1 ]]; then
        if [[ "${TUI_SKIP_GTK4_PROMPT:-0}" -eq 1 ]]; then
            log_info "$(_m "gtk4-live-css omitido por elección (las apps GTK4 tomarán los colores al reabrirse)" "gtk4-live-css skipped by choice (GTK4 apps update colors on relaunch)")"
            return 0
        fi
        if [[ "$AUTO_YES" -eq 1 ]]; then
            log_info "$(_m "gtk4-live-css omitido por defecto (pasá --with-gtk4-live-css para instalarlo automático)" "gtk4-live-css skipped by default (pass --with-gtk4-live-css to install automatically)")"
            return 0
        fi

        local ans=""
        while true; do
            read -r -p "  $(_m "¿Instalar gtk4-live-css? [y/N/? para ver README/enlace]:" "Install gtk4-live-css? [y/N/? for README/link]:") " ans || { ans="n"; break; }
            case "${ans,,}" in
                "?"|"h"|"help")
                    _show_gtk4_live_css_info
                    ;;
                s|si|sí|y|yes)
                    break
                    ;;
                ""|n|no)
                    log_info "$(_m "gtk4-live-css omitido (las apps GTK4 tomarán los colores al reabrirse)" "gtk4-live-css skipped (GTK4 apps update colors on relaunch)")"
                    return 0
                    ;;
                *)
                    printf "  %s\n" "$(_m "Escribí 'y' (sí), 'n' (no) o '?' para abrir el enlace / README." "Type 'y' (yes), 'n' (no), or '?' to open the link / README.")"
                    ;;
            esac
        done
    fi

    _init_privilege_escalation || return 1
    _ensure_pacman_saneaspect_repo "$conf" || return 1

    local pac_op="-Syu"
    [[ "${DO_PACMAN_SYU:-}" == "0" || "${TUI_PACMAN_SYU:-}" == "0" ]] && pac_op="-Sy"
    log_info "$(_m "Sincronizando e instalando gtk4-live-css (reemplaza gtk4)..." "Syncing and installing gtk4-live-css (replaces gtk4)...")"
    if _sudo pacman "$pac_op" --noconfirm --ask=4 gtk4-live-css; then
        log_ok "$(_m "gtk4-live-css instalado correctamente (Nautilus y apps GTK4 recargarán colores en vivo)" "gtk4-live-css installed successfully (Nautilus and GTK4 apps will reload colors live)")"
    else
        log_warn "$(_m "No se pudo instalar gtk4-live-css desde [saneaspect]; se mantiene gtk4 estándar" "Could not install gtk4-live-css from [saneaspect]; keeping standard gtk4")"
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
        log_warn "$(_m "No se encontró $desk_id para asociar archivos de texto" "$desk_id not found to associate text files")"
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
    _criperto_upsert_mime_defaults "$mime_file" "$desk_id" "${text_mimes[@]}"
    log_ok "$(_m "criperto-notes fijada como predeterminada para .md, .txt y texto plano" "criperto-notes set as default app for .md, .txt & plain text")"
}

_install_criperto_notes() {
    if [[ "${SKIP_NOTES:-0}" -eq 1 || "${TUI_INSTALL_NOTES:-1}" == "0" ]]; then
        log_info "$(_m "criperto-notes y asociación MIME omitidas por configuración" "criperto-notes and MIME association skipped by configuration")"
        return 0
    fi
    if [[ "${NOTES_PKG_MODE:-bin}" == "git" ]]; then
        log_info "$(_m "criperto-notes se clonará y compilará al final de todos los pasos (tras rembg)" "criperto-notes will be cloned and compiled at the end of all steps (after rembg)")"
        return 0
    fi

    local cur_ver=""
    if pacman -Qq criperto-notes >/dev/null 2>&1; then
        cur_ver="$(pacman -Q criperto-notes 2>/dev/null | awk '{print $2}' | cut -d- -f1 || true)"
    fi

    # Registrar repo [criperto] en pacman.conf para futuros pacman -Syu del usuario.
    # Solo instalar directo desde [criperto] si la DB ya está sincronizada (nunca hacer pacman -Sy parcial).
    if [[ "${SKIP_CRIPERTO_REPO:-0}" -eq 0 ]] && _ensure_pacman_criperto_repo "${PACMAN_CONF:-/etc/pacman.conf}"; then
        if pacman -Si criperto/criperto-notes >/dev/null 2>&1; then
            if _sudo pacman -S --needed --noconfirm criperto/criperto-notes; then
                log_ok "$(_m "criperto-notes instalado/actualizado vía pacman ([criperto])" "criperto-notes installed/updated via pacman ([criperto])")"
                _set_criperto_notes_default_mime
                return 0
            fi
        fi
    fi

    if [[ -z "$NOTES_PKG_URL" ]]; then
        _fetch_criperto_notes_release || true
    fi

    if [[ -z "$NOTES_PKG_URL" ]]; then
        if [[ -n "$cur_ver" ]] || command -v criperto-notes >/dev/null 2>&1; then
            log_ok "$(_m "criperto-notes (${cur_ver:-local}) ya disponible localmente" "criperto-notes (${cur_ver:-local}) already available locally")"
            _set_criperto_notes_default_mime
        else
            log_warn "$(_m "No se pudo descargar criperto-notes desde GitHub Releases (¿sin internet?)" "Could not download criperto-notes from GitHub Releases (offline?)")"
        fi
        return 0
    fi

    if [[ -n "$cur_ver" && -n "$NOTES_REMOTE_TAG" && "$cur_ver" == "$NOTES_REMOTE_TAG" ]]; then
        log_ok "$(_m "criperto-notes ($NOTES_REMOTE_TAG) ya está instalado" "criperto-notes ($NOTES_REMOTE_TAG) is already installed")"
        _set_criperto_notes_default_mime
        return 0
    fi

    local tmp_dir pkg_name sha_name
    tmp_dir="$(mktemp -d)"
    pkg_name="$(basename "$NOTES_PKG_URL")"
    log_info "$(_m "Descargando $pkg_name desde GitHub Releases..." "Downloading $pkg_name from GitHub Releases...")"
    if ! curl -fsSL --connect-timeout 10 --max-time 120 "$NOTES_PKG_URL" -o "$tmp_dir/$pkg_name"; then
        rm -rf "$tmp_dir"
        log_warn "$(_m "Falló la descarga de $pkg_name (¿sin internet?)" "Download failed for $pkg_name (offline?)")"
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
                log_warn "$(_m "Checksum SHA256 inválido para $pkg_name; instalación cancelada por seguridad" "Invalid SHA256 checksum for $pkg_name; install aborted for safety")"
                return 0
            fi
        fi
    fi

    if _sudo pacman -U --needed --noconfirm "$tmp_dir/$pkg_name"; then
        log_ok "$(_m "criperto-notes (${NOTES_REMOTE_TAG:-última versión}) instalado correctamente" "criperto-notes (${NOTES_REMOTE_TAG:-latest}) installed successfully")"
        _set_criperto_notes_default_mime
    else
        log_warn "$(_m "Falló 'pacman -U' para criperto-notes" "'pacman -U' failed for criperto-notes")"
    fi
    rm -rf "$tmp_dir"
}

_install_criperto_notes_from_git() {
    if [[ "${SKIP_NOTES:-0}" -eq 1 || "${TUI_INSTALL_NOTES:-1}" == "0" ]]; then
        return 0
    fi

    _init_privilege_escalation || return 1

    log_info "$(_m "Instalando dependencias de compilación para criperto-notes (git, rust, clang, cmake, zstd)..." "Installing build dependencies for criperto-notes (git, rust, clang, cmake, zstd)...")"
    if ! _sudo pacman -S --needed --noconfirm git rust clang cmake zstd; then
        log_warn "$(_m "No se pudieron instalar las dependencias de compilación de criperto-notes" "Could not install criperto-notes build dependencies")"
        return 0
    fi

    local repo_url="${NOTES_REPO:-https://github.com/Criperto/notes.git}"
    local build_dir="$XDG_CACHE_HOME/criperto-notes-src"
    rm -rf "$build_dir"
    mkdir -p "$(dirname "$build_dir")"

    log_info "$(_m "Clonando $repo_url en $build_dir..." "Cloning $repo_url into $build_dir...")"
    if ! GIT_TERMINAL_PROMPT=0 git clone --depth=1 "$repo_url" "$build_dir"; then
        rm -rf "$build_dir"
        log_warn "$(_m "No se pudo clonar $repo_url (¿sin conexión?)" "Failed to clone $repo_url (offline?)")"
        return 0
    fi

    local build_rc=0
    log_info "$(_m "Compilando criperto-notes desde fuente (cargo build --release --locked)..." "Compiling criperto-notes from source (cargo build --release --locked)...")"
    (
        cd "$build_dir"
        cargo build --release --locked && bash packaging/arch/build-arch.sh
    ) || build_rc=$?

    if [[ "$build_rc" -ne 0 ]]; then
        rm -rf "$build_dir"
        log_warn "$(_m "Falló la compilación de criperto-notes desde fuente" "Building criperto-notes from source failed")"
        return 0
    fi

    local -a built_pkgs=()
    while IFS= read -r -d '' p; do
        built_pkgs+=("$p")
    done < <(find "$build_dir/dist" -maxdepth 1 -type f -name 'criperto-notes-*.pkg.tar.zst' -print0 2>/dev/null)

    if [[ "${#built_pkgs[@]}" -eq 0 ]]; then
        rm -rf "$build_dir"
        log_warn "$(_m "No se generó paquete .pkg.tar.zst tras compilar criperto-notes" "No .pkg.tar.zst package produced after building criperto-notes")"
        return 0
    fi

    if _sudo pacman -U --noconfirm "${built_pkgs[@]}"; then
        log_ok "$(_m "criperto-notes compilado e instalado correctamente desde fuente" "criperto-notes compiled and installed cleanly from source")"
        _set_criperto_notes_default_mime
    else
        log_warn "$(_m "Falló 'pacman -U' al instalar criperto-notes compilado" "'pacman -U' failed installing built criperto-notes")"
    fi
    rm -rf "$build_dir"
}

phase_notes_git() {
    log_step "$(_m "Fase final extra: Compilando criperto-notes desde repositorio" "Extra final phase: Compiling criperto-notes from repository")"
    _install_criperto_notes_from_git
}

_verify_critical_packages() {
    log_info "$(_m "Verificando paquetes y binarios críticos..." "Verifying critical packages & binaries...")"
    local -a ignore_args=()
    if _detect_noctalia_conflict; then
        ignore_args=(--ignore noctalia-qs)
    fi

    if ! command -v qs >/dev/null 2>&1; then
        if [[ "${QS_PKG_MODE:-bin}" == "git" ]]; then
            log_warn "$(_m "'qs' no detectado tras instalación batch; reintentando aur/quickshell-git..." "'qs' not found after batch install; retrying aur/quickshell-git...")"
            _paru_exec -S --needed --noconfirm --skipreview --noprovides "${ignore_args[@]}" aur/quickshell-git || true
            if ! command -v qs >/dev/null 2>&1; then
                log_warn "$(_m "aur/quickshell-git no instaló 'qs'; intentando fallback oficial extra/quickshell..." "aur/quickshell-git did not install 'qs'; trying official extra/quickshell fallback...")"
                _sudo pacman -S --needed --noconfirm "${ignore_args[@]}" extra/quickshell || log_warn "$(_m "Falló fallback extra/quickshell" "extra/quickshell fallback failed")"
            fi
        else
            log_warn "$(_m "'qs' no detectado tras instalación batch; intentando fallback oficial extra/quickshell..." "'qs' not found after batch install; trying official extra/quickshell fallback...")"
            _sudo pacman -S --needed --noconfirm "${ignore_args[@]}" extra/quickshell || true
            if ! command -v qs >/dev/null 2>&1; then
                log_warn "$(_m "extra/quickshell no instaló 'qs'; reintentando aur/quickshell-git..." "extra/quickshell did not install 'qs'; retrying aur/quickshell-git...")"
                _paru_exec -S --needed --noconfirm --skipreview --noprovides "${ignore_args[@]}" aur/quickshell-git || log_warn "$(_m "Falló fallback aur/quickshell-git" "aur/quickshell-git fallback failed")"
            fi
        fi
    fi
    if command -v qs >/dev/null 2>&1; then
        log_ok "$(_m "Crítico disponible:" "Critical available:") qs ($(command -v qs))"
    else
        log_fail "$(_m "Falta binario crítico: qs (quickshell)" "Missing critical binary: qs (quickshell)")"
    fi

    if ! command -v hyprctl >/dev/null 2>&1 && ! pacman -Qq hyprland >/dev/null 2>&1; then
        log_warn "$(_m "hyprland faltante tras batch; intentando instalar hyprland..." "hyprland missing after batch; trying to install hyprland...")"
        _sudo pacman -S --needed --noconfirm hyprland || true
    fi
    if command -v hyprctl >/dev/null 2>&1 || pacman -Qq hyprland >/dev/null 2>&1; then
        log_ok "$(_m "Crítico disponible: hyprland" "Critical available: hyprland")"
    else
        log_fail "$(_m "Falta paquete/binario crítico: hyprland" "Missing critical package/binary: hyprland")"
    fi

    if ! command -v matugen >/dev/null 2>&1 && ! pacman -Qq matugen >/dev/null 2>&1 && ! pacman -Qq matugen-bin >/dev/null 2>&1; then
        log_warn "$(_m "matugen faltante tras batch; reintentando..." "matugen missing after batch; retrying...")"
        _sudo pacman -S --needed --noconfirm matugen || _paru_exec -S --needed --noconfirm --skipreview --noprovides matugen-bin || true
    fi
    if command -v matugen >/dev/null 2>&1 || pacman -Qq matugen >/dev/null 2>&1 || pacman -Qq matugen-bin >/dev/null 2>&1; then
        log_ok "$(_m "Crítico disponible: matugen" "Critical available: matugen")"
    else
        log_fail "$(_m "Falta paquete/binario crítico: matugen" "Missing critical package/binary: matugen")"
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

_build_aur_pkg_from_url() {
    local url="$1"
    local cache_dir="$2"
    local pkg_glob="$3"
    local label="$4"

    rm -rf "$cache_dir"
    mkdir -p "$(dirname "$cache_dir")"
    log_info "$(_m "Clonando $url en $cache_dir..." "Cloning $url into $cache_dir...")"
    if ! git clone --depth=1 "$url" "$cache_dir"; then
        log_warn "$(_m "No se pudo clonar $url" "Failed to clone $url")"
        return 1
    fi

    log_info "$(_m "Compilando paquete '$label' en caché (makepkg)..." "Building '$label' package in cache (makepkg)...")"
    local makepkg_rc=0
    (
        cd "$cache_dir"
        makepkg -s --noconfirm
    ) || makepkg_rc=$?
    if [[ "$makepkg_rc" -ne 0 ]]; then
        log_warn "$(_m "Falló makepkg al compilar '$label'" "makepkg failed while building '$label'")"
        return 1
    fi

    local -a built_pkgs=()
    local p
    while IFS= read -r -d '' p; do
        [[ "$p" == *-debug-* ]] && continue
        built_pkgs+=("$p")
    done < <(find "$cache_dir" -maxdepth 1 -type f -name "$pkg_glob" -print0)

    if [[ "${#built_pkgs[@]}" -eq 0 ]]; then
        log_warn "$(_m "makepkg terminó sin generar .pkg.tar* en $cache_dir" "makepkg finished without producing .pkg.tar* in $cache_dir")"
        return 1
    fi

    _sudo pacman -U --noconfirm "${built_pkgs[@]}"
}

_ensure_paru() {
    if command -v paru >/dev/null 2>&1; then
        return 0
    fi
    if command -v yay >/dev/null 2>&1; then
        log_ok "$(_m "Helper AUR detectado: yay (se usará en lugar de paru)" "AUR helper detected: yay (will be used instead of paru)")"
        return 0
    fi

    log_warn "$(_m "No se detectó helper AUR ('paru' o 'yay')." "No AUR helper detected ('paru' or 'yay').")"
    if [[ "${TUI_INSTALL_PARU:-}" == "0" ]]; then
        log_warn "$(_m "Instalación de 'paru' omitida por el usuario." "'paru' installation skipped by user.")"
        return 1
    elif [[ "${TUI_INSTALL_PARU:-}" != "1" ]] && ! confirm "$(_m "¿Intentar instalar 'paru' ahora automáticamente?" "Try installing 'paru' automatically now?")" "Y"; then
        log_warn "$(_m "Instalación de 'paru' omitida por el usuario." "'paru' installation skipped by user.")"
        return 1
    fi

    # Método 1: repositorio pacman (disponible en CachyOS / repos de terceros)
    if pacman -Si paru >/dev/null 2>&1; then
        log_info "$(_m "Método 1: intentando instalar 'paru' vía pacman..." "Method 1: trying to install 'paru' via pacman...")"
        if _sudo pacman -S --needed --noconfirm paru; then
            hash -r 2>/dev/null || true
            if command -v paru >/dev/null 2>&1; then
                log_ok "$(_m "'paru' instalado correctamente vía pacman" "'paru' installed successfully via pacman")"
                return 0
            fi
        fi
        log_warn "$(_m "Falló la instalación de 'paru' vía pacman." "Failed to install 'paru' via pacman.")"
    else
        log_info "$(_m "'paru' no está disponible en los repositorios pacman configurados." "'paru' is not available in configured pacman repositories.")"
    fi

    if [[ "${TUI_INSTALL_PARU:-}" == "0" ]]; then
        log_warn "$(_m "Instalación de 'paru' desde AUR omitida por el usuario." "Installing 'paru' from AUR skipped by user.")"
        return 1
    elif [[ "${TUI_INSTALL_PARU:-}" != "1" ]] && ! confirm "$(_m "¿Instalar 'paru-bin' / 'paru' desde AUR?" "Install 'paru-bin' / 'paru' from AUR?")" "Y"; then
        log_warn "$(_m "Instalación de 'paru' desde AUR omitida por el usuario." "Installing 'paru' from AUR skipped by user.")"
        return 1
    fi

    local -a base_deps=(base-devel git)
    log_info "$(_m "Instalando dependencias base de compilación (${base_deps[*]})..." "Installing base build dependencies (${base_deps[*]})...")"
    if ! _sudo pacman -S --needed --noconfirm "${base_deps[@]}"; then
        log_warn "$(_m "No se pudieron instalar dependencias (base-devel/git) para AUR" "Could not install dependencies (base-devel/git) for AUR")"
        return 1
    fi

    # Método 2: preferir paru-bin precompilado (evita compilar Rust)
    local paru_bin_cache="$XDG_CACHE_HOME/paru-bin-aur"
    local paru_bin_url="${PARU_BIN_AUR_URL:-https://aur.archlinux.org/paru-bin.git}"
    if _build_aur_pkg_from_url "$paru_bin_url" "$paru_bin_cache" 'paru-bin-*.pkg.tar*' "paru-bin"; then
        hash -r 2>/dev/null || true
        if command -v paru >/dev/null 2>&1; then
            log_ok "$(_m "'paru-bin' instalado correctamente desde AUR" "'paru-bin' installed successfully from AUR")"
            return 0
        fi
    fi

    # Método 3: compilar paru desde fuente
    if ! command -v cargo >/dev/null 2>&1 && ! pacman -T rust >/dev/null 2>&1; then
        log_info "$(_m "Instalando 'rust' para compilar 'paru'..." "Installing 'rust' to build 'paru'...")"
        if ! _sudo pacman -S --needed --noconfirm rust; then
            log_fail "$(_m "No se pudo instalar 'rust' para compilar 'paru'" "Could not install 'rust' to build 'paru'")"
            return 1
        fi
    fi

    local paru_cache="$XDG_CACHE_HOME/paru-aur"
    if _build_aur_pkg_from_url "$PARU_AUR_URL" "$paru_cache" 'paru-*.pkg.tar*' "paru"; then
        hash -r 2>/dev/null || true
        if command -v paru >/dev/null 2>&1; then
            log_ok "$(_m "'paru' compilado e instalado correctamente desde AUR" "'paru' built and installed successfully from AUR")"
            return 0
        fi
    fi

    log_fail "$(_m "No se pudo instalar 'paru-bin' ni compilar 'paru' desde AUR" "Could not install 'paru-bin' or build 'paru' from AUR")"
    return 1
}

_collect_declared_packages() {
    local qs_spec="${1:-quickshell}"
    local -n _out_pkgs="$2"
    _out_pkgs=()
    [[ -f "$PAQUETES_FILE" ]] || return 1

    local tok
    while IFS= read -r tok; do
        [[ -z "$tok" || "$tok" == "paru" ]] && continue
        if [[ "$tok" == "quickshell" || "$tok" == "quickshell-git" || "$tok" == "aur/quickshell-git" || "$tok" == "extra/quickshell" ]]; then
            _out_pkgs+=("$qs_spec")
        else
            _out_pkgs+=("$tok")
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

_is_xdg_replaceable_default_pkg() {
    case "${1:-}" in
        nautilus|kitty|xdg-desktop-portal-gtk) return 0 ;;
        *) return 1 ;;
    esac
}

_is_xdg_slot_satisfied() {
    local pkg="${1:-}"
    local alt
    case "$pkg" in
        nautilus)
            for alt in nautilus dolphin thunar pcmanfm pcmanfm-qt nemo yazi lf ranger; do
                pacman -Qq "$alt" >/dev/null 2>&1 && return 0
            done
            ;;
        kitty)
            for alt in kitty foot wezterm alacritty ghostty; do
                pacman -Qq "$alt" >/dev/null 2>&1 && return 0
            done
            ;;
        xdg-desktop-portal-gtk)
            for alt in xdg-desktop-portal-gtk xdg-desktop-portal-kde xdg-desktop-portal-termfilechooser; do
                pacman -Qq "$alt" >/dev/null 2>&1 && return 0
            done
            ;;
    esac
    return 1
}

_classify_missing_packages() {
    local qs_spec="${1:-quickshell}"
    local -n _out_all="$2"
    local -n _out_inst="$3"
    local -n _out_repo="$4"
    local -n _out_aur="$5"

    _collect_declared_packages "$qs_spec" _out_all || return 1
    _out_inst=()
    _out_repo=()
    _out_aur=()

    local pkg installed_flag
    for pkg in "${_out_all[@]}"; do
        installed_flag=0
        if [[ "$pkg" == "quickshell" || "$pkg" == "extra/quickshell" ]]; then
            if command -v qs >/dev/null 2>&1 && ! pacman -Qq noctalia-qs >/dev/null 2>&1; then
                installed_flag=1
            fi
        elif [[ "$pkg" == "aur/quickshell-git" ]]; then
            if command -v qs >/dev/null 2>&1 && pacman -Qq quickshell-git >/dev/null 2>&1; then
                installed_flag=1
            fi
        elif [[ "${pkg#*/}" == "rust" ]]; then
            if command -v cargo >/dev/null 2>&1 || pacman -T rust >/dev/null 2>&1; then
                installed_flag=1
            fi
        elif _is_xdg_replaceable_default_pkg "${pkg#*/}"; then
            # Si el usuario eligió otra app en Welcome/XDG (dolphin, ghostty, portal kde, etc.), no reinstalar el default
            if _is_xdg_slot_satisfied "${pkg#*/}"; then
                installed_flag=1
            fi
        else
            if pacman -Qq "${pkg#*/}" >/dev/null 2>&1 || pacman -T "${pkg#*/}" >/dev/null 2>&1; then
                installed_flag=1
            fi
        fi

        if [[ "$installed_flag" -eq 1 ]]; then
            _out_inst+=("$pkg")
        elif [[ "$pkg" != aur/* ]] && pacman -Si "$pkg" >/dev/null 2>&1; then
            _out_repo+=("$pkg")
        else
            _out_aur+=("$pkg")
        fi
    done
}

_collect_installed_meta_deps() {
    local -n _out_meta="$1"
    _out_meta=()
    command -v pacman >/dev/null 2>&1 || return 1

    local -a declared=() raw_deps=()
    _collect_declared_packages "quickshell" declared || return 1

    local tok dep
    for tok in "${declared[@]}"; do
        dep="${tok#*/}"
        [[ -n "$dep" && "$dep" != "paru" ]] || continue
        # Las apps reemplazables por XDG / Welcome (nautilus, kitty, xdg-desktop-portal-gtk) van en optdepends
        # para no bloquear al usuario si elige dolphin/ghostty/portal-kde y desinstala el default.
        if _is_xdg_replaceable_default_pkg "$dep"; then
            continue
        fi
        if [[ "$dep" == "quickshell" || "$dep" == "quickshell-git" ]]; then
            if pacman -T "quickshell" >/dev/null 2>&1; then
                raw_deps+=("quickshell")
            elif pacman -Qq "quickshell-git" >/dev/null 2>&1; then
                raw_deps+=("quickshell-git")
            fi
            continue
        fi
        if [[ "$dep" == "rust" ]] && ! pacman -T "rust" >/dev/null 2>&1; then
            continue
        fi
        if pacman -Qq "$dep" >/dev/null 2>&1 || pacman -T "$dep" >/dev/null 2>&1; then
            raw_deps+=("$dep")
        fi
    done

    if [[ "${#raw_deps[@]}" -gt 0 ]]; then
        while IFS= read -r dep; do
            [[ -n "$dep" ]] && _out_meta+=("$dep")
        done < <(printf '%s\n' "${raw_deps[@]}" | LC_ALL=C sort -u)
    fi
}

_quickshell_deps_meta_status() {
    command -v pacman >/dev/null 2>&1 || { printf 'unavailable\n'; return 0; }
    if ! pacman -Qq quickshell-deps >/dev/null 2>&1; then
        printf 'missing\n'
        return 0
    fi

    local -a target_deps=()
    _collect_installed_meta_deps target_deps || { printf 'synced\n'; return 0; }

    local target_str cur_str
    target_str="$(printf '%s\n' "${target_deps[@]}" | LC_ALL=C sort -u)"
    cur_str="$(LC_ALL=C pacman -Qi quickshell-deps 2>/dev/null \
        | awk '/^Depends On[[:space:]]*:/ { sub(/^[^:]*:[[:space:]]*/, ""); print; exit }' \
        | tr ' ' '\n' | grep -v '^None$' | grep -v '^$' | LC_ALL=C sort -u || true)"

    if [[ "$target_str" == "$cur_str" ]]; then
        printf 'synced\n'
    else
        printf 'outdated\n'
    fi
}

_build_quickshell_deps_pkg_file() {
    local build_dir="$1"
    local pkgver="$2"
    local pkgrel="$3"
    shift 3
    local -a deps=("$@")

    local dep_lines=""
    local d
    for d in "${deps[@]}"; do
        dep_lines+="  '${d}'"$'\n'
    done

    cat > "$build_dir/PKGBUILD" <<EOF
# Maintainer: Criperto (auto-synced from sdata/manifests/packages.txt)
pkgname=quickshell-deps
pkgver=${pkgver}
pkgrel=${pkgrel}
pkgdesc="Meta-paquete núcleo sincronizado con dependencias requeridas de CripertoShell (evita borrado por huérfanos sin bloquear apps XDG/Welcome)"
arch=('any')
url="https://github.com/Criperto/Quickshell-config"
license=('GPL-3.0-or-later')
depends=(
${dep_lines})
optdepends=(
  'nautilus: explorador de archivos por defecto (reemplazable vía Welcome)'
  'kitty: terminal por defecto (reemplazable vía Welcome)'
  'xdg-desktop-portal-gtk: portal XDG GTK (reemplazable por -kde o -termfilechooser)'
  'criperto-notes: editor de notas integrado de CripertoOS'
  'nvidia-utils: estadísticas de GPU NVIDIA en el panel de sistema'
)
EOF

    if [[ "$EUID" -ne 0 ]] && command -v makepkg >/dev/null 2>&1 && command -v fakeroot >/dev/null 2>&1; then
        if (cd "$build_dir" && makepkg -f --noconfirm --nodeps >/dev/null 2>&1); then
            local built
            built="$(find "$build_dir" -maxdepth 1 -type f -name 'quickshell-deps-*.pkg.tar*' | head -n1 || true)"
            if [[ -n "$built" && -f "$built" ]]; then
                printf '%s\n' "$built"
                return 0
            fi
        fi
    fi

    # Fallback puro sin makepkg/fakeroot: paquete Arch mínimo con .PKGINFO válido
    local bdate pkg_out
    bdate="$(date +%s)"
    {
        printf 'pkgname = quickshell-deps\n'
        printf 'pkgbase = quickshell-deps\n'
        printf 'pkgver = %s-%s\n' "$pkgver" "$pkgrel"
        printf 'pkgdesc = Meta-paquete sincronizado con dependencias requeridas de CripertoShell\n'
        printf 'url = https://github.com/Criperto/Quickshell-config\n'
        printf 'builddate = %s\n' "$bdate"
        printf 'packager = CripertoOS <https://github.com/Criperto/CripertoShell>\n'
        printf 'size = 0\n'
        printf 'arch = any\n'
        printf 'license = GPL-3.0-or-later\n'
        for d in "${deps[@]}"; do
            printf 'depend = %s\n' "$d"
        done
        printf 'optdepend = nautilus: explorador de archivos por defecto (reemplazable vía Welcome)\n'
        printf 'optdepend = kitty: terminal por defecto (reemplazable vía Welcome)\n'
        printf 'optdepend = xdg-desktop-portal-gtk: portal XDG GTK (reemplazable por -kde o -termfilechooser)\n'
        printf 'optdepend = criperto-notes: editor de notas integrado de CripertoOS\n'
        printf 'optdepend = nvidia-utils: estadísticas de GPU NVIDIA en el panel de sistema\n'
    } > "$build_dir/.PKGINFO"

    if command -v bsdtar >/dev/null 2>&1; then
        if command -v zstd >/dev/null 2>&1; then
            pkg_out="$build_dir/quickshell-deps-${pkgver}-${pkgrel}-any.pkg.tar.zst"
            (cd "$build_dir" && bsdtar --uid 0 --gid 0 -cf - .PKGINFO | zstd -q -T0 -o "$pkg_out") || return 1
        else
            pkg_out="$build_dir/quickshell-deps-${pkgver}-${pkgrel}-any.pkg.tar.gz"
            (cd "$build_dir" && bsdtar --uid 0 --gid 0 -czf "$pkg_out" .PKGINFO) || return 1
        fi
    elif command -v zstd >/dev/null 2>&1; then
        pkg_out="$build_dir/quickshell-deps-${pkgver}-${pkgrel}-any.pkg.tar.zst"
        (cd "$build_dir" && tar --format=gnu --owner=0 --group=0 -cf - .PKGINFO | zstd -q -T0 -o "$pkg_out") || return 1
    else
        pkg_out="$build_dir/quickshell-deps-${pkgver}-${pkgrel}-any.pkg.tar.gz"
        (cd "$build_dir" && tar --format=gnu --owner=0 --group=0 -czf "$pkg_out" .PKGINFO) || return 1
    fi
    printf '%s\n' "$pkg_out"
}

_sync_quickshell_deps_metapackage() {
    command -v pacman >/dev/null 2>&1 || return 0
    [[ -f "$PAQUETES_FILE" ]] || return 0

    local status
    status="$(_quickshell_deps_meta_status)"
    if [[ "$status" == "synced" && "${REPAIR_MODE:-0}" -eq 0 ]]; then
        log_ok "$(_m "Meta-paquete quickshell-deps sincronizado (dependencias protegidas contra limpieza de huérfanos)" "quickshell-deps meta-package synced (dependencies protected from orphan cleanup)")"
        return 0
    fi

    local -a meta_deps=()
    _collect_installed_meta_deps meta_deps || return 0
    if [[ "${#meta_deps[@]}" -eq 0 ]]; then
        return 0
    fi

    local pkgver
    pkgver="$(date +%Y.%m.%d)"
    local pkgrel
    pkgrel="$(date +%H%M%S)"

    local build_dir pkg_file
    build_dir="$(mktemp -d)"
    pkg_file="$(_build_quickshell_deps_pkg_file "$build_dir" "$pkgver" "$pkgrel" "${meta_deps[@]}" || true)"
    if [[ -z "$pkg_file" || ! -f "$pkg_file" ]]; then
        rm -rf "$build_dir"
        log_warn "$(_m "No se pudo generar el meta-paquete quickshell-deps" "Could not build quickshell-deps meta-package")"
        return 0
    fi

    if _sudo pacman -U --noconfirm --asexplicit "$pkg_file" >/dev/null 2>&1; then
        _record_system_change "INSTALLED_QUICKSHELL_DEPS" "1"
        log_ok "$(_m "Meta-paquete quickshell-deps instalado/actualizado (${#meta_deps[@]} dependencias protegidas contra huérfanos)" "quickshell-deps meta-package installed/updated (${#meta_deps[@]} dependencies protected from orphan cleanup)")"
    else
        log_warn "$(_m "No se pudo instalar el meta-paquete quickshell-deps (requiere sudo/pacman libre)" "Could not install quickshell-deps meta-package (requires sudo/unlocked pacman)")"
    fi
    rm -rf "$build_dir"
}

phase_pkgs() {
    if [[ "$SKIP_PKGS" -eq 1 ]]; then
        log_step "$(_m "Fase 1: Paquetes (omitido por --skip-pkgs)" "Phase 1: Packages (skipped via --skip-pkgs)")"
        return
    fi

    log_step "$(_m "Fase 1: Instalación de paquetes (sdata/manifests/packages.txt)" "Phase 1: Package installation (sdata/manifests/packages.txt)")"
    if [[ ! -f "$PAQUETES_FILE" ]]; then
        log_fail "$(_m "No se encontró $PAQUETES_FILE" "Package list not found: $PAQUETES_FILE")"
        return 1
    fi

    local run_syu=0
    if [[ "${DO_PACMAN_SYU:-}" == "1" || "${TUI_PACMAN_SYU:-}" == "1" ]]; then
        run_syu=1
    elif [[ "${DO_PACMAN_SYU:-}" == "0" || "${TUI_PACMAN_SYU:-}" == "0" ]]; then
        run_syu=0
    elif [[ "$AUTO_YES" -eq 1 ]] || confirm "$(_m "¿Actualizar repositorios y sistema completo antes (sudo pacman -Syu, recomendado)?" "Update repositories and full system first (sudo pacman -Syu, recommended)?")" "Y"; then
        run_syu=1
    fi

    if [[ "$run_syu" -eq 1 ]]; then
        _init_privilege_escalation || return 1
        log_info "$(_m "Sincronizando repositorios y actualizando el sistema (pacman -Syu)..." "Syncing repositories and upgrading system (pacman -Syu)...")"
        if _sudo pacman -Syu --noconfirm; then
            log_ok "$(_m "Sistema actualizado (pacman -Syu)" "System upgraded (pacman -Syu)")"
        else
            log_warn "$(_m "pacman -Syu devolvió error; continuando con instalación de paquetes" "pacman -Syu returned an error; continuing with package installation")"
        fi
    else
        log_info "$(_m "Actualización previa (pacman -Syu) omitida por el usuario" "Pre-upgrade (pacman -Syu) skipped by user")"
    fi

    local aur_helper_ok=1
    if ! _ensure_paru; then
        aur_helper_ok=0
        log_warn "$(_m "Helper AUR no disponible; se instalarán los paquetes oficiales de pacman y se omitirán los de AUR." "AUR helper unavailable; installing official pacman packages and skipping AUR packages.")"
    fi

    if [[ -z "$QS_PKG_MODE" ]]; then
        if [[ "$AUTO_YES" -eq 0 && -t 0 ]] && { ! command -v qs >/dev/null 2>&1 || pacman -Qq noctalia-qs >/dev/null 2>&1; }; then
            if [[ "${TUI_LANG:-es}" == "es" ]]; then
                printf "\n  ¿Cómo preferís instalar Quickshell?\n"
                printf "    1) quickshell precompilado desde pacman (recomendado, rápido)\n"
                printf "    2) aur/quickshell-git compilado desde AUR (última versión de desarrollo)\n"
            else
                printf "\n  How would you like to install Quickshell?\n"
                printf "    1) Prebuilt quickshell from pacman (recommended, fast)\n"
                printf "    2) aur/quickshell-git compiled from AUR (latest dev version)\n"
            fi
            local qs_choice=""
            read -r -p "  $(_m "Seleccioná una opción [1/2] (default: 1):" "Select an option [1/2] (default: 1):") " qs_choice || true
            if [[ "$qs_choice" == "2" ]]; then
                QS_PKG_MODE="git"
            else
                QS_PKG_MODE="bin"
            fi
        else
            QS_PKG_MODE="bin"
        fi
    fi

    if [[ -z "${NOTES_PKG_MODE:-}" ]]; then
        if [[ "${SKIP_NOTES:-0}" -eq 0 && "$AUTO_YES" -eq 0 && -t 0 ]]; then
            if [[ "${TUI_LANG:-es}" == "es" ]]; then
                printf "\n  ¿Cómo preferís instalar criperto-notes?\n"
                printf "    1) Precompilada desde GitHub Releases (recomendado, rápido)\n"
                printf "    2) Clonar repo y compilar desde fuente al final de todo (tras rembg)\n"
            else
                printf "\n  How would you like to install criperto-notes?\n"
                printf "    1) Prebuilt binary from GitHub Releases (recommended, fast)\n"
                printf "    2) Clone repo and compile from source at the very end (after rembg)\n"
            fi
            local n_choice=""
            read -r -p "  $(_m "Seleccioná una opción [1/2] (default: 1):" "Select an option [1/2] (default: 1):") " n_choice || true
            if [[ "$n_choice" == "2" ]]; then
                NOTES_PKG_MODE="git"
            else
                NOTES_PKG_MODE="bin"
            fi
        else
            NOTES_PKG_MODE="bin"
        fi
    fi

    local qs_spec
    qs_spec="$(_resolve_quickshell_pkg_spec)"

    local -a pkgs=()
    local -a already_installed=()
    local -a to_install_repo=()
    local -a to_install_aur=()
    _classify_missing_packages "$qs_spec" pkgs already_installed to_install_repo to_install_aur

    local noctalia_conflict=0
    if _detect_noctalia_conflict; then
        noctalia_conflict=1
    fi

    local notes_pending=0
    local notes_cur_ver=""
    if [[ "${SKIP_NOTES:-0}" -eq 0 && "${TUI_INSTALL_NOTES:-1}" != "0" && "${NOTES_PKG_MODE:-bin}" == "bin" ]]; then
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
    log_info "$(_m "Preview → Declarados: ${#pkgs[@]} | Ya instalados: ${#already_installed[@]} | Pendientes: $pending_total" "Preview → Declared: ${#pkgs[@]} | Installed: ${#already_installed[@]} | Pending: $pending_total")"
    if [[ "${#to_install_repo[@]}" -gt 0 ]]; then
        printf "  ${C_BLU}Pacman (${#to_install_repo[@]}):${C_RST} %s\n" "${to_install_repo[*]}"
    fi
    if [[ "${#to_install_aur[@]}" -gt 0 ]]; then
        printf "  ${C_YLW}AUR (${#to_install_aur[@]}):${C_RST}    %s\n" "${to_install_aur[*]}"
    fi
    if [[ "${SKIP_NOTES:-0}" -eq 1 || "${TUI_INSTALL_NOTES:-1}" == "0" ]]; then
        log_info "$(_m "GitHub Release: criperto-notes omitido por configuración" "GitHub Release: criperto-notes skipped by configuration")"
    elif [[ "${NOTES_PKG_MODE:-bin}" == "git" ]]; then
        log_info "$(_m "GitHub Repo: criperto-notes se clonará y compilará al final de todos los pasos (tras rembg)" "GitHub Repo: criperto-notes will be cloned & compiled at the end (after rembg)")"
    elif [[ "$notes_pending" -eq 1 ]]; then
        printf "  ${C_GRN}GitHub Release:${C_RST} criperto-notes (%s .pkg.tar.zst)\n" "${NOTES_REMOTE_TAG:-$(_m "última versión" "latest")}"
    elif [[ -n "$notes_cur_ver" ]]; then
        log_info "$(_m "GitHub Release: criperto-notes ($notes_cur_ver) ya instalado" "GitHub Release: criperto-notes ($notes_cur_ver) already installed")"
    else
        log_warn "$(_m "GitHub Release: criperto-notes omitido (sin conexión o release inaccesible)" "GitHub Release: criperto-notes skipped (offline or unreachable release)")"
    fi
    if [[ "$noctalia_conflict" -eq 1 ]]; then
        log_warn "$(_m "Conflicto detectado con noctalia-qs; se bloqueará vía IgnorePkg = noctalia-qs" "Conflict detected with noctalia-qs; blocking via IgnorePkg = noctalia-qs")"
    fi

    if [[ "$pending_total" -eq 0 && "$noctalia_conflict" -eq 0 ]]; then
        log_ok "$(_m "Todos los paquetes declarados ya están instalados" "All declared packages are already installed")"
    elif [[ "${TUI_INSTALL_PKGS:-}" == "0" ]]; then
        log_warn "$(_m "Instalación de paquetes omitida por el usuario" "Package installation skipped by user")"
    else
        _init_privilege_escalation || return 1

        local -a ignore_args=()
        if [[ "$noctalia_conflict" -eq 1 ]]; then
            _ensure_pacman_ignorepkg "noctalia-qs"
            if pacman -Qq noctalia-qs >/dev/null 2>&1; then
                log_warn "$(_m "Se detectó noctalia-qs instalado; removiéndolo para evitar conflicto con quickshell..." "Installed noctalia-qs detected; removing it to avoid conflict with quickshell...")"
                _sudo pacman -R --noconfirm noctalia-qs || _sudo pacman -Rdd --noconfirm noctalia-qs
            fi
            ignore_args=(--ignore noctalia-qs)
        fi

        if [[ "${#to_install_repo[@]}" -gt 0 ]]; then
            # Detectar conflictos conocidos antes de pacman --noconfirm
            local -a filtered_repo=()
            local rpkg_chk
            for rpkg_chk in "${to_install_repo[@]}"; do
                local base_chk="${rpkg_chk#*/}"
                if [[ "$base_chk" == "power-profiles-daemon" ]]; then
                    local pwr_conf=""
                    for pwr_conf in tlp auto-cpufreq tuned-ppd; do
                        if pacman -Qq "$pwr_conf" >/dev/null 2>&1; then
                            log_warn "$(_m "Conflicto detectado: '$pwr_conf' está instalado; omitiendo power-profiles-daemon" "Conflict detected: '$pwr_conf' is installed; skipping power-profiles-daemon")"
                            base_chk=""
                            break
                        fi
                    done
                    [[ -z "$base_chk" ]] && continue
                elif [[ "$base_chk" == "pipewire-pulse" ]] && pacman -Qq pulseaudio >/dev/null 2>&1; then
                    log_warn "$(_m "Conflicto detectado: 'pulseaudio' está instalado y choca con 'pipewire-pulse'. Omitiendo pipewire-pulse para no romper audio actual." "Conflict detected: 'pulseaudio' is installed and conflicts with 'pipewire-pulse'. Skipping pipewire-pulse to preserve current audio.")"
                    continue
                fi
                filtered_repo+=("$rpkg_chk")
            done
            to_install_repo=("${filtered_repo[@]}")
        fi

        if [[ "${#to_install_repo[@]}" -gt 0 ]]; then
            if ! _sudo pacman -S --needed --noconfirm "${ignore_args[@]}" "${to_install_repo[@]}"; then
                log_info "$(_m "Batch pacman incompleto; reintentando paquetes oficiales uno por uno..." "Pacman batch incomplete; retrying official packages one by one...")"
                local rpkg
                for rpkg in "${to_install_repo[@]}"; do
                    [[ "$rpkg" == "quickshell" && "$QS_PKG_MODE" == "bin" ]] && pacman -Si extra/quickshell >/dev/null 2>&1 && rpkg="extra/quickshell"
                    pacman -Qq "${rpkg#*/}" >/dev/null 2>&1 && continue
                    _sudo pacman -S --needed --noconfirm "${ignore_args[@]}" "$rpkg" || \
                        log_warn "$(_m "No se pudo instalar paquete oficial: $rpkg" "Failed to install official package: $rpkg")"
                done
            fi
        fi

        if [[ "${#to_install_aur[@]}" -gt 0 ]]; then
            if [[ "$aur_helper_ok" -eq 1 ]]; then
                _paru_exec -S --needed --noconfirm --skipreview --noprovides "${ignore_args[@]}" "${to_install_aur[@]}" || \
                    log_warn "$(_m "Helper AUR devolvió código distinto de cero en algún paquete AUR; verificando paquetes críticos..." "AUR helper returned a non-zero exit code for an AUR package; verifying critical packages...")"
            else
                log_warn "$(_m "Paquetes AUR omitidos (sin paru/yay): ${to_install_aur[*]}" "AUR packages skipped (no paru/yay): ${to_install_aur[*]}")"
            fi
        fi

        _verify_critical_packages
        _sync_quickshell_deps_metapackage
        log_ok "$(_m "Paquetes procesados" "Packages processed")"
    fi

    if [[ "$pending_total" -eq 0 && "$noctalia_conflict" -eq 0 && "${TUI_INSTALL_PKGS:-}" != "0" ]]; then
        if [[ "$(_quickshell_deps_meta_status)" != "synced" ]]; then
            _init_privilege_escalation && _sync_quickshell_deps_metapackage || true
        fi
    fi

    _install_criperto_notes
    _criperto_ensure_file_manager_mime "$XDG_CONFIG_HOME/mimeapps.list"
    _install_gtk4_live_css
}

