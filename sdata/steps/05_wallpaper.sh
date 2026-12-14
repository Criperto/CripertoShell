#!/usr/bin/env bash
# CripertoOS step 05 — Wallpaper DE, paleta matugen inicial y rembg (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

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

_wp_kde_dbus_query() {
    local target_home="$1"
    local prefer_dark="$2"
    local out="" cand="" resolved="" cmd=""

    for cmd in qdbus6 qdbus; do
        if command -v "$cmd" >/dev/null 2>&1; then
            out="$(timeout 2 "$cmd" org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.wallpaper 0 2>/dev/null || true)"
            if [[ -n "$out" ]]; then
                cand="$(sed -nE 's/^Image:[[:space:]]*(.+)$/\1/p' <<<"$out" | head -n1 | tr -d '\r' || true)"
                if [[ -n "$cand" ]]; then
                    resolved="$(_wp_resolve_candidate "$cand" "$target_home" "$prefer_dark" || true)"
                    if [[ -n "$resolved" ]]; then
                        printf '%s\n' "$resolved"
                        return 0
                    fi
                fi
            fi
            break
        fi
    done

    if command -v gdbus >/dev/null 2>&1; then
        out="$(timeout 2 gdbus call --session --dest org.kde.plasmashell --object-path /PlasmaShell --method org.kde.PlasmaShell.wallpaper 0 2>/dev/null || true)"
        if [[ -n "$out" ]]; then
            cand="$(sed -nE "s/.*'Image':[[:space:]]*<'([^']+)'>.*/\\1/p" <<<"$out" | head -n1 || true)"
            if [[ -n "$cand" ]]; then
                resolved="$(_wp_resolve_candidate "$cand" "$target_home" "$prefer_dark" || true)"
                if [[ -n "$resolved" ]]; then
                    printf '%s\n' "$resolved"
                    return 0
                fi
            fi
        fi
    fi

    return 1
}

_wp_detect_kde() {
    local target_home="$1"
    local use_active_env="${2:-0}"
    local applets="$target_home/.config/plasma-org.kde.plasma.desktop-appletsrc"
    local kdeglobals="$target_home/.config/kdeglobals"
    local has_kde=0
    _wp_test_flag "$target_home" -s "$applets" && has_kde=1
    _wp_test_flag "$target_home" -s "$kdeglobals" && has_kde=1
    [[ "$has_kde" -eq 1 ]] || return 1

    local prefer_dark=0
    _wp_kde_is_dark "$target_home" && prefer_dark=1

    # 0) Sesión Plasma viva vía D-Bus (refleja el wallpaper exacto en pantalla 0 aunque haya múltiples containments)
    if [[ "$use_active_env" -eq 1 ]]; then
        local dbus_wp=""
        dbus_wp="$(_wp_kde_dbus_query "$target_home" "$prefer_dark" || true)"
        if [[ -n "$dbus_wp" ]]; then
            printf '%s\n' "$dbus_wp"
            return 0
        fi
    fi

    local content=""
    content="$(_wp_read_file "$target_home" "$applets")"

    # 1) Imagen explícita en containments priorizando pantalla primaria activa (lastScreen=0, formfactor=0)
    local val resolved
    while IFS= read -r val; do
        [[ -n "$val" ]] || continue
        resolved="$(_wp_resolve_candidate "$val" "$target_home" "$prefer_dark" || true)"
        if [[ -n "$resolved" ]]; then
            printf '%s\n' "$resolved"
            return 0
        fi
    done < <(awk '
        function flush_rank() { }
        /^\[/ {
            sec = $0
            cur_c = ""
            wp_plug = ""
            if (match(sec, /^\[Containments\]\[([0-9]+)\]/, m)) {
                cur_c = m[1]
                c_seen[cur_c] = 1
                if (sec ~ /\[Wallpaper\]\[[^]]+\]\[General\]$/) {
                    match(sec, /\[Wallpaper\]\[([^]]+)\]\[General\]$/, pm)
                    wp_plug = pm[1]
                }
            }
            next
        }
        cur_c != "" && index($0, "=") > 0 {
            k = $0; sub(/=.*/, "", k)
            v = $0; sub(/^[^=]+=/, "", v)
            gsub(/\r$/, "", v)
            if (sec ~ /^\[Containments\]\[[0-9]+\]$/) {
                if (k == "lastScreen") ls[cur_c] = int(v + 0)
                else if (k == "formfactor") ff[cur_c] = int(v + 0)
                else if (k == "activityId") act[cur_c] = v
                else if (k == "wallpaperplugin") defplug[cur_c] = v
            } else if (wp_plug != "" && k == "Image" && v != "") {
                img[cur_c SUBSEP wp_plug] = v
                if (first_img[cur_c] == "") first_img[cur_c] = v
            }
        }
        END {
            n = 0
            for (c in c_seen) {
                scr = (c in ls) ? ls[c] : -99
                frm = (c in ff) ? ff[c] : 99
                dp = (c in defplug) ? defplug[c] : "org.kde.image"
                im = ((c SUBSEP dp) in img) ? img[c SUBSEP dp] : (((c SUBSEP "org.kde.image") in img) ? img[c SUBSEP "org.kde.image"] : first_img[c])
                if (im == "") continue
                if (scr == 0 && frm == 0 && act[c] != "") tier = 1
                else if (scr == 0 && frm == 0) tier = 2
                else if (scr >= 0 && frm == 0) tier = 3
                else if (frm == 0) tier = 4
                else tier = 5
                # Preferir tier menor, y containment ID mayor en empate (último configurado)
                key = sprintf("%d\t%09d\t%s", tier, 999999999 - int(c + 0), im)
                out[++n] = key
            }
            # Bubble sort simple (pocos containments)
            for (i = 1; i <= n; i++) {
                for (j = i + 1; j <= n; j++) {
                    if (out[j] < out[i]) { tmp = out[i]; out[i] = out[j]; out[j] = tmp }
                }
            }
            for (i = 1; i <= n; i++) {
                split(out[i], parts, "\t")
                print parts[3]
            }
        }
    ' <<<"$content" 2>/dev/null || true)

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

_wp_detect_hyprland() {
    local target_home="$1"
    local use_active_env="$2"
    local cand="" resolved=""

    if [[ "$use_active_env" -eq 1 ]]; then
        local tool
        for tool in awww swww; do
            if command -v "$tool" >/dev/null 2>&1; then
                cand="$("$tool" query 2>/dev/null | sed -nE 's/.*currently displaying: image: *([^[:cntrl:]]+).*/\1/p' | head -n1 || true)"
                if [[ -n "$cand" ]]; then
                    resolved="$(_wp_resolve_candidate "$cand" "$target_home" 0 || true)"
                    if [[ -n "$resolved" ]]; then
                        printf '%s\n' "$resolved"
                        return 0
                    fi
                fi
            fi
        done
    fi

    # CripertoShell wallpaper activo (recents primero + colors.json de matugen/wal)
    local cs_wp="$target_home/.config/cripertoshell/wallpaper.conf"
    if _wp_test_flag "$target_home" -s "$cs_wp"; then
        cand="$(_wp_read_file "$target_home" "$cs_wp" | sed -nE 's/^[[:space:]]*recents[[:space:]]*=[[:space:]]*([^|]+).*/\1/p' | head -n1 || true)"
        cand="${cand#"${cand%%[![:space:]]*}"}"
        cand="${cand%"${cand##*[![:space:]]}"}"
        if [[ -n "$cand" ]]; then
            resolved="$(_wp_resolve_candidate "$cand" "$target_home" 0 || true)"
            if [[ -n "$resolved" ]]; then
                printf '%s\n' "$resolved"
                return 0
            fi
        fi
    fi

    local wal_json="$target_home/.cache/wal/colors.json"
    if _wp_test_flag "$target_home" -s "$wal_json"; then
        cand="$(_wp_read_file "$target_home" "$wal_json" | sed -nE 's/.*"wallpaper"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' | head -n1 || true)"
        if [[ -n "$cand" ]]; then
            resolved="$(_wp_resolve_candidate "$cand" "$target_home" 0 || true)"
            if [[ -n "$resolved" ]]; then
                printf '%s\n' "$resolved"
                return 0
            fi
        fi
    fi

    local hp_conf="$target_home/.config/hypr/hyprpaper.conf"
    if _wp_test_flag "$target_home" -s "$hp_conf"; then
        cand="$(_wp_read_file "$target_home" "$hp_conf" | sed -nE 's/^[[:space:]]*wallpaper[[:space:]]*=[^,]*,[[:space:]]*([^#]+).*/\1/p' | head -n1 || true)"
        cand="${cand#"${cand%%[![:space:]]*}"}"
        cand="${cand%"${cand##*[![:space:]]}"}"
        if [[ -n "$cand" ]]; then
            resolved="$(_wp_resolve_candidate "$cand" "$target_home" 0 || true)"
            if [[ -n "$resolved" ]]; then
                printf '%s\n' "$resolved"
                return 0
            fi
        fi
    fi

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
            *hyprland*)             first="hyprland" ;;
            *kde*|*plasma*)         first="kde" ;;
            *cosmic*)               first="cosmic" ;;
            *cinnamon*|*x-cinnamon*) first="cinnamon" ;;
            *gnome*|*budgie*|*ubuntu*) first="gnome" ;;
            *xfce*)                 first="xfce" ;;
            *mate*)                 first="mate" ;;
            *lxqt*)                 first="lxqt" ;;
        esac
        if [[ -z "$first" && -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
            first="hyprland"
        fi
        # Si ya conocemos el escritorio/compositor activo, no leer configs viejos de otros DEs sin usar
        if [[ "$first" == "hyprland" ]]; then
            order=(hyprland)
        elif [[ -n "$first" ]]; then
            order=("$first")
        fi
    fi

    local d wp=""
    for d in "${order[@]}"; do
        case "$d" in
            hyprland) wp="$(_wp_detect_hyprland "$target_home" "$use_active_env" || true)" ;;
            kde)      wp="$(_wp_detect_kde "$target_home" "$use_active_env" || true)" ;;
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
        log_info "$(_m "Semilla inicial de wallpaper/paleta omitida (--no-wallpaper)" "Initial wallpaper/palette seed skipped (--no-wallpaper)")"
        return 0
    fi

    local wp_cache="$XDG_CACHE_HOME/qs-wallpaper"
    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local default_wp="$qs_dir/assets/default-wallpaper.jpg"
    [[ -f "$default_wp" ]] || default_wp="$ASSETS_DIR/default-wallpaper.jpg"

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
            log_ok "$(_m "Wallpaper heredado del entorno gráfico actual:" "Inherited active desktop wallpaper:") $chosen_wp"
        elif [[ -f "$default_wp" ]]; then
            chosen_wp="$default_wp"
            log_info "$(_m "Sin wallpaper de DE compatible detectado; usando fallback:" "No compatible DE wallpaper detected; using fallback:") $chosen_wp"
        fi
    fi

    if [[ -n "$chosen_wp" && -f "$chosen_wp" ]]; then
        [[ -s "$wp_cache/current" ]] || printf '%s\n' "$chosen_wp" > "$wp_cache/current"
        [[ -s "$wp_cache/type" ]]    || printf 'image\n' > "$wp_cache/type"

        local mon_lua=""
        if [[ -f "$XDG_CONFIG_HOME/hypr/local/monitors.local.lua" ]]; then
            mon_lua="$XDG_CONFIG_HOME/hypr/local/monitors.local.lua"
        elif [[ -f "$XDG_CONFIG_HOME/hypr/defaults/monitors.lua" ]]; then
            mon_lua="$XDG_CONFIG_HOME/hypr/defaults/monitors.lua"
        elif [[ -f "$XDG_CONFIG_HOME/hypr/monitors.lua" ]]; then
            mon_lua="$XDG_CONFIG_HOME/hypr/monitors.lua"
        fi
        if [[ -n "$mon_lua" ]]; then
            local mon_out
            while IFS= read -r mon_out; do
                [[ -n "$mon_out" ]] || continue
                [[ -s "$wp_cache/current_$mon_out" ]] || printf '%s\n' "$chosen_wp" > "$wp_cache/current_$mon_out"
            done < <(sed -nE 's/.*(^|[[:space:]\{,])output[[:space:]]*=[[:space:]]*"([^"]+)".*/\2/p' "$mon_lua" || true)
        fi

        if [[ ! -s "$XDG_CACHE_HOME/wal/colors.json" || ! -s "$XDG_CACHE_HOME/wal/pywal.kvconfig" || ! -s "$XDG_CACHE_HOME/wal/pywal.svg" || ! -s "$XDG_CACHE_HOME/wal/colors-hyprland.conf" ]]; then
            local helper_bin="$qs_dir/bin/qs-helper"
            [[ -x "$helper_bin" ]] || helper_bin="$HOME/.local/bin/qs-helper"
            [[ -x "$helper_bin" ]] || helper_bin="$(command -v qs-helper 2>/dev/null || echo "")"
            if [[ -n "$helper_bin" && -x "$helper_bin" ]] && command -v matugen >/dev/null 2>&1; then
                log_info "$(_m "Generando paleta matugen inicial desde $(basename "$chosen_wp")..." "Generating initial matugen palette from $(basename "$chosen_wp")...")"
                if "$helper_bin" theme image "$chosen_wp" --config "$XDG_CONFIG_HOME/matugen/config.toml" --out-dir "$XDG_CACHE_HOME/wal" >/dev/null 2>&1; then
                    log_ok "$(_m "Paleta matugen generada" "Matugen palette generated")"
                else
                    log_warn "$(_m "qs-helper theme image falló al generar paleta inicial" "qs-helper theme image failed to generate initial palette")"
                fi
            fi
        fi
    fi

    for post_script in "$XDG_CONFIG_HOME/matugen/postrun/gtk-pywal.sh" "$XDG_CONFIG_HOME/matugen/postrun/qt6ct-helium-pywal.sh"; do
        if [[ -x "$post_script" && -s "$XDG_CACHE_HOME/wal/colors" ]]; then
            log_info "$(_m "Ejecutando" "Running") $(basename "$post_script")..."
            "$post_script" >/dev/null 2>&1 || log_warn "$(basename "$post_script") $(_m "devolvió advertencia en modo headless" "returned a warning in headless mode")"
        fi
    done
}

_generate_initial_rembg_mask() {
    if [[ "${NO_WALLPAPER:-0}" -eq 1 ]]; then
        log_info "$(_m "Máscara rembg inicial omitida (--no-wallpaper)" "Initial rembg mask skipped (--no-wallpaper)")"
        return 0
    fi

    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local wp_cache="$XDG_CACHE_HOME/qs-wallpaper"
    local rembg_runner="$qs_dir/scripts/rembg/rembg_runner.py"
    local rembg_py="$XDG_DATA_HOME/quickshell/rembg_venv/bin/python3"

    if [[ ! -f "$rembg_runner" || ! -x "$rembg_py" ]]; then
        log_warn "$(_m "No se pudo ejecutar rembg inicial (falta rembg_runner.py o venv en $rembg_py)" "Could not run initial rembg (missing rembg_runner.py or venv in $rembg_py)")"
        return 0
    fi

    mkdir -p "$wp_cache/masks"
    rm -f "$wp_cache/rembg.disabled"

    local chosen_wp=""
    if [[ -s "$wp_cache/current" ]]; then
        local existing_wp=""
        existing_wp="$(head -n1 "$wp_cache/current" | tr -d '\r')"
        [[ -f "$existing_wp" ]] && chosen_wp="$existing_wp"
    fi
    if [[ -z "$chosen_wp" ]]; then
        local default_wp="$qs_dir/assets/default-wallpaper.jpg"
        [[ -f "$default_wp" ]] || default_wp="$ASSETS_DIR/default-wallpaper.jpg"
        [[ -f "$default_wp" ]] && chosen_wp="$default_wp"
    fi
    if [[ -z "$chosen_wp" || ! -f "$chosen_wp" ]]; then
        log_warn "$(_m "Sin imagen de wallpaper disponible para generar máscara rembg inicial" "No wallpaper image available to generate initial rembg mask")"
        return 0
    fi

    [[ -s "$wp_cache/current" ]] || printf '%s\n' "$chosen_wp" > "$wp_cache/current"
    [[ -s "$wp_cache/type" ]]    || printf 'image\n' > "$wp_cache/type"

    local mem_total_mib=0 mem_avail_mib=0
    if [[ -r /proc/meminfo ]]; then
        mem_total_mib="$(awk '/^MemTotal:/ {print int($2/1024); exit}' /proc/meminfo 2>/dev/null || echo 0)"
        mem_avail_mib="$(awk '/^MemAvailable:/ {print int($2/1024); exit}' /proc/meminfo 2>/dev/null || echo 0)"
    fi

    if [[ "$mem_avail_mib" -gt 0 && "$mem_avail_mib" -lt 700 ]]; then
        log_warn "$(_m "RAM disponible insuficiente (${mem_avail_mib} MiB) para ejecutar rembg inicial; omitido para proteger el sistema (se generará al usar el Lockscreen)." "Insufficient available RAM (${mem_avail_mib} MiB) for initial rembg; skipped safely (will generate on demand).")"
        return 0
    fi

    local rembg_model="" rembg_choke="1.5"
    local active_preset="$XDG_CONFIG_HOME/cripertoshell/presets/lockscreens/active.json"
    [[ -f "$active_preset" ]] || active_preset="$qs_dir/modules/lockscreen/presets/default.json"

    if [[ -f "$active_preset" ]] && command -v jq >/dev/null 2>&1; then
        local _pc=""
        _pc="$(jq -r '[.objects[] | select(.type == "wallpaper_mask") | .maskChoke // empty] | last // empty' "$active_preset" 2>/dev/null || true)"
        [[ -n "$_pc" ]] && rembg_choke="$_pc"
    fi

    # En la instalación inicial usar modelos livianos (nunca birefnet-general, cuyo pico ~6-8 GiB provoca OOM en <=8 GiB RAM)
    if [[ "$mem_avail_mib" -gt 0 && "$mem_avail_mib" -lt 1400 ]]; then
        rembg_model="u2netp"
    elif [[ "${chosen_wp,,}" =~ (anime|konachan|yande\.re|danbooru|pixiv|manga|draw|illustration) ]]; then
        rembg_model="isnet-anime"
    elif [[ "$mem_total_mib" -gt 0 && "$mem_total_mib" -lt 6000 ]] || [[ "$mem_avail_mib" -gt 0 && "$mem_avail_mib" -lt 2200 ]]; then
        rembg_model="u2net"
    else
        rembg_model="isnet-general-use"
    fi

    log_info "$(_m "Ejecutando rembg inicial sobre $(basename "$chosen_wp") (modelo seguro: $rembg_model, RAM disp: ${mem_avail_mib} MiB)..." "Running initial rembg on $(basename "$chosen_wp") (safe model: $rembg_model, free RAM: ${mem_avail_mib} MiB)...")"
    local out_json="" mask_path=""
    local mem_cap_mib=2560
    if [[ "$mem_avail_mib" -gt 0 ]]; then
        mem_cap_mib=$(( mem_avail_mib * 60 / 100 ))
        [[ "$mem_cap_mib" -lt 1024 ]] && mem_cap_mib=1024
        [[ "$mem_cap_mib" -gt 4096 ]] && mem_cap_mib=4096
    fi
    local -a rembg_cmd=(
        env OMP_NUM_THREADS=2 OPENBLAS_NUM_THREADS=2 MKL_NUM_THREADS=2 NUMEXPR_NUM_THREADS=2
        nice -n 19
        "$rembg_py" -B "$rembg_runner"
        --image "$chosen_wp"
        --model "$rembg_model"
        --choke "$rembg_choke"
        --no-notify
    )
    if command -v timeout >/dev/null 2>&1; then
        rembg_cmd=(timeout 180 "${rembg_cmd[@]}")
    fi
    if command -v systemd-run >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
        out_json="$(systemd-run --user --scope --quiet \
            -p "MemoryHigh=${mem_cap_mib}M" \
            -p "MemoryMax=$(( mem_cap_mib + 512 ))M" \
            -p "CPUQuota=150%" \
            "${rembg_cmd[@]}" 2>>"$wp_cache/rembg.log" || true)"
    else
        out_json="$("${rembg_cmd[@]}" 2>>"$wp_cache/rembg.log" || true)"
    fi

    if command -v jq >/dev/null 2>&1 && [[ -n "$out_json" ]]; then
        mask_path="$(printf '%s' "$out_json" | jq -r '.mask_path // empty' 2>/dev/null || true)"
    fi

    if [[ -n "$mask_path" && -f "$mask_path" ]]; then
        printf '%s\n' "$mask_path" > "$wp_cache/current_mask"
        local mon_list=""
        local mon_lua=""
        if [[ -f "$XDG_CONFIG_HOME/hypr/local/monitors.local.lua" ]]; then
            mon_lua="$XDG_CONFIG_HOME/hypr/local/monitors.local.lua"
        elif [[ -f "$XDG_CONFIG_HOME/hypr/defaults/monitors.lua" ]]; then
            mon_lua="$XDG_CONFIG_HOME/hypr/defaults/monitors.lua"
        elif [[ -f "$XDG_CONFIG_HOME/hypr/monitors.lua" ]]; then
            mon_lua="$XDG_CONFIG_HOME/hypr/monitors.lua"
        fi
        if [[ -n "$mon_lua" ]]; then
            local mon_out
            while IFS= read -r mon_out; do
                [[ -n "$mon_out" ]] || continue
                printf '%s\n' "$mask_path" > "$wp_cache/current_mask_$mon_out"
                mon_list="${mon_list:+$mon_list }$mon_out"
            done < <(sed -nE 's/.*(^|[[:space:]\{,])output[[:space:]]*=[[:space:]]*"([^"]+)".*/\2/p' "$mon_lua" || true)
        fi

        local w_conf="$XDG_CONFIG_HOME/cripertoshell/wallpaper.conf"
        local helper_bin="$qs_dir/bin/qs-helper"
        [[ -x "$helper_bin" ]] || helper_bin="$HOME/.local/bin/qs-helper"
        [[ -x "$helper_bin" ]] || helper_bin="$(command -v qs-helper 2>/dev/null || echo "")"
        if [[ -f "$w_conf" && -n "$helper_bin" && -x "$helper_bin" ]]; then
            local -a conf_args=(wallpaper-conf --conf "$w_conf" --wallpaper "$chosen_wp" --mask "$mask_path" --all)
            [[ -n "$mon_list" ]] && conf_args+=(--monitors "$mon_list")
            "$helper_bin" "${conf_args[@]}" 2>/dev/null || true
        fi
        log_ok "$(_m "Máscara rembg inicial lista ($(basename "$mask_path")) — activa para próximos wallpapers" "Initial rembg mask ready ($(basename "$mask_path")) — active for upcoming wallpapers")"
    else
        log_warn "$(_m "No se pudo generar máscara rembg inicial (ver $wp_cache/rembg.log); se generará al cambiar wallpaper" "Could not generate initial rembg mask (see $wp_cache/rembg.log); it will generate on next wallpaper change")"
    fi
}

_setup_rembg_lockscreen() {
    export TMPDIR="${XDG_CACHE_HOME:-$HOME/.cache}/tmp"
    mkdir -p "$TMPDIR"
    if [[ "$SKIP_REMBG" -eq 1 ]]; then
        log_info "$(_m "Configuración de rembg omitida (--skip-rembg)" "rembg setup skipped (--skip-rembg)")"
        return 0
    fi

    local rembg_script="$XDG_CONFIG_HOME/quickshell/CripertoShell/scripts/rembg/setup_rembg.sh"
    if [[ ! -f "$rembg_script" ]]; then
        log_warn "$(_m "No se encontró $rembg_script; omitiendo setup de rembg" "$rembg_script not found; skipping rembg setup")"
        return 0
    fi

    chmod +x "$rembg_script" 2>/dev/null || true
    if "$rembg_script" --check >/dev/null 2>&1; then
        log_ok "$(_m "Entorno rembg para Lockscreen ya está listo" "rembg venv for Lockscreen is already ready")"
        if [[ "${TUI_INSTALL_REMBG:-}" != "0" ]]; then
            _generate_initial_rembg_mask
        else
            mkdir -p "$XDG_CACHE_HOME/qs-wallpaper"
            : > "$XDG_CACHE_HOME/qs-wallpaper/rembg.disabled"
        fi
        return 0
    fi

    local rembg_choice=0
    if [[ "${TUI_INSTALL_REMBG:-}" == "1" ]]; then
        rembg_choice=1
    elif [[ "${TUI_INSTALL_REMBG:-}" == "0" ]]; then
        rembg_choice=0
    elif confirm "$(_m "¿Configurar entorno virtual de rembg para el efecto de profundidad del Lockscreen (descarga rembg + onnxruntime)?" "Set up rembg virtual environment for Lockscreen depth effect (downloads rembg + onnxruntime)?")" "Y"; then
        rembg_choice=1
    fi

    if [[ "$rembg_choice" -eq 1 ]]; then
        if "$rembg_script"; then
            log_ok "$(_m "Entorno rembg para Lockscreen configurado correctamente" "rembg venv for Lockscreen configured successfully")"
            _generate_initial_rembg_mask
        else
            log_warn "$(_m "Falló setup_rembg.sh (podés reintentarlo luego con: $rembg_script)" "setup_rembg.sh failed (you can retry later with: $rembg_script)")"
        fi
    else
        mkdir -p "$XDG_CACHE_HOME/qs-wallpaper"
        : > "$XDG_CACHE_HOME/qs-wallpaper/rembg.disabled"
        log_info "$(_m "Setup de rembg omitido por el usuario (podés activarlo luego con: $rembg_script)" "rembg setup skipped by user (you can enable it later with: $rembg_script)")"
    fi
}

phase_rembg() {
    log_step "$(_m "Fase final: Lockscreen rembg (efecto profundidad)" "Final phase: Lockscreen rembg (depth effect)")"
    _setup_rembg_lockscreen
}
