#!/usr/bin/env bash
# CripertoOS module: Hardware Hyprland, dotfiles, matugen, rembg y multi-usuario (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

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

    mkdir -p "$hypr_dir/local"
    _backup_and_replace_lua "$tmp_mon" "$hypr_dir/local/monitors.local.lua"
    _backup_and_replace_lua "$tmp_ws"  "$hypr_dir/local/workspaces.local.lua"
    log_ok "Generado $hypr_dir/local/monitors.local.lua y $hypr_dir/local/workspaces.local.lua ($count monitor(es))"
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
    local hypr_dir="$XDG_CONFIG_HOME/hypr"
    local input_base="$hypr_dir/input.lua"
    local input_lua="$hypr_dir/local/input.local.lua"
    if [[ ! -f "$input_lua" ]]; then
        if [[ ! -f "$input_base" ]]; then
            log_warn "No se encontró $input_base; omitiendo actualización de teclado"
            return 0
        fi
        mkdir -p "$hypr_dir/local"
        cp -f "$input_base" "$input_lua"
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
        log_ok "local/input.local.lua ya coincide con teclado detectado (${DETECTED_KBD_BACKEND}): kb_layout=\"$lay\" kb_variant=\"$var\""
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
    log_ok "Teclado actualizado en local/input.local.lua (${DETECTED_KBD_BACKEND}): kb_layout=\"$lay\" kb_variant=\"$var\""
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

    # Construir o verificar binario precompilado qs-helper
    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    if [[ -x "$qs_dir/tools/qs-helper/target/release/qs-helper" || -x "$qs_dir/bin/qs-helper" ]]; then
        log_ok "Binario precompilado qs-helper disponible"
    elif [[ -x "$qs_dir/scripts/build-helper.sh" ]]; then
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

        local mon_lua=""
        if [[ -f "$XDG_CONFIG_HOME/hypr/local/monitors.local.lua" ]]; then
            mon_lua="$XDG_CONFIG_HOME/hypr/local/monitors.local.lua"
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
        gsettings set org.gnome.desktop.interface color-scheme "prefer-dark" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface font-name "Google Sans 12" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface document-font-name "Google Sans 12" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface monospace-font-name "Google Sans Code 12" 2>/dev/null || true
    fi

    if command -v kvantummanager >/dev/null 2>&1; then
        kvantummanager --set pywal >/dev/null 2>&1 || true
    fi
}

# ── Fase 5: Post-instalación y servicios ──────────────────────────────────────
_generate_initial_rembg_mask() {
    if [[ "${NO_WALLPAPER:-0}" -eq 1 ]]; then
        log_info "Máscara rembg inicial omitida (--no-wallpaper)"
        return 0
    fi

    local qs_dir="$XDG_CONFIG_HOME/quickshell/CripertoShell"
    local wp_cache="$XDG_CACHE_HOME/qs-wallpaper"
    local rembg_runner="$qs_dir/scripts/rembg/rembg_runner.py"
    local rembg_py="$XDG_DATA_HOME/quickshell/rembg_venv/bin/python3"

    if [[ ! -f "$rembg_runner" || ! -x "$rembg_py" ]]; then
        log_warn "No se pudo ejecutar rembg inicial (falta rembg_runner.py o venv en $rembg_py)"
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
        [[ -f "$default_wp" ]] || default_wp="$SCRIPT_DIR/default-wallpaper.jpg"
        [[ -f "$default_wp" ]] && chosen_wp="$default_wp"
    fi
    if [[ -z "$chosen_wp" || ! -f "$chosen_wp" ]]; then
        log_warn "Sin imagen de wallpaper disponible para generar máscara rembg inicial"
        return 0
    fi

    [[ -s "$wp_cache/current" ]] || printf '%s\n' "$chosen_wp" > "$wp_cache/current"
    [[ -s "$wp_cache/type" ]]    || printf 'image\n' > "$wp_cache/type"

    local rembg_model="" rembg_choke="1.5"
    local active_preset="$qs_dir/presets/lockscreens/active.json"
    [[ -f "$active_preset" ]] || active_preset="$qs_dir/modules/lockscreen/presets/default.json"

    if [[ "${chosen_wp,,}" =~ (anime|konachan|yande\.re|danbooru|pixiv|manga|draw|illustration) ]]; then
        rembg_model="isnet-anime"
    fi
    if [[ -f "$active_preset" ]] && command -v jq >/dev/null 2>&1; then
        local _pm="" _pc=""
        _pm="$(jq -r '[.objects[] | select(.type == "wallpaper_mask") | .maskModelName // empty] | last // empty' "$active_preset" 2>/dev/null || true)"
        _pc="$(jq -r '[.objects[] | select(.type == "wallpaper_mask") | .maskChoke // empty] | last // empty' "$active_preset" 2>/dev/null || true)"
        [[ -z "$rembg_model" && -n "$_pm" ]] && rembg_model="$_pm"
        [[ -n "$_pc" ]] && rembg_choke="$_pc"
    fi
    [[ -z "$rembg_model" ]] && rembg_model="birefnet-general"

    log_info "Ejecutando rembg inicial sobre $(basename "$chosen_wp") (modelo: $rembg_model)..."
    local out_json="" mask_path=""
    out_json="$(nice -n 19 "$rembg_py" -B "$rembg_runner" \
        --image "$chosen_wp" \
        --model "$rembg_model" \
        --choke "$rembg_choke" \
        --no-notify 2>>"$wp_cache/rembg.log" || true)"

    if command -v jq >/dev/null 2>&1 && [[ -n "$out_json" ]]; then
        mask_path="$(printf '%s' "$out_json" | jq -r '.mask_path // empty' 2>/dev/null || true)"
    fi

    if [[ -n "$mask_path" && -f "$mask_path" ]]; then
        printf '%s\n' "$mask_path" > "$wp_cache/current_mask"
        local mon_list=""
        local mon_lua=""
        if [[ -f "$XDG_CONFIG_HOME/hypr/local/monitors.local.lua" ]]; then
            mon_lua="$XDG_CONFIG_HOME/hypr/local/monitors.local.lua"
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
        log_ok "Máscara rembg inicial lista ($(basename "$mask_path")) — activa para próximos wallpapers"
    else
        log_warn "No se pudo generar máscara rembg inicial (ver $wp_cache/rembg.log); se generará al cambiar wallpaper"
    fi
}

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
    elif confirm "¿Configurar entorno virtual de rembg para el efecto de profundidad del Lockscreen (descarga rembg + onnxruntime)?"; then
        rembg_choice=1
    fi

    if [[ "$rembg_choice" -eq 1 ]]; then
        if "$rembg_script"; then
            log_ok "Entorno rembg para Lockscreen configurado correctamente"
            _generate_initial_rembg_mask
        else
            log_warn "Falló setup_rembg.sh (podés reintentarlo luego con: $rembg_script)"
        fi
    else
        mkdir -p "$XDG_CACHE_HOME/qs-wallpaper"
        : > "$XDG_CACHE_HOME/qs-wallpaper/rembg.disabled"
        log_info "Setup de rembg omitido por el usuario (podés activarlo luego con: $rembg_script)"
    fi
}

_configure_user_audio_services() {
    command -v systemctl >/dev/null 2>&1 || return 0
    if ! systemctl --user show-environment >/dev/null 2>&1; then
        log_info "Bus systemd de usuario no activo; sockets PipeWire se activarán al iniciar sesión"
        return 0
    fi

    local svc
    for svc in pipewire.socket pipewire-pulse.socket wireplumber.service; do
        if ! systemctl --user cat "$svc" >/dev/null 2>&1; then
            continue
        fi
        if systemctl --user is-enabled --quiet "$svc" 2>/dev/null \
            && systemctl --user is-active --quiet "$svc" 2>/dev/null; then
            log_ok "Servicio de usuario activo (autoskip): $svc"
            continue
        fi
        if systemctl --user enable --now "$svc" >/dev/null 2>&1; then
            log_ok "Servicio de usuario habilitado: $svc"
        else
            log_warn "No se pudo habilitar servicio de usuario: $svc"
        fi
    done
}

_ensure_user_hw_groups() {
    local cur_user cur_groups
    cur_user="$(id -un 2>/dev/null || true)"
    [[ -n "$cur_user" ]] || return 0
    cur_groups=" $(id -nG "$cur_user" 2>/dev/null || true) "

    local -a missing=()
    local grp
    for grp in video input; do
        getent group "$grp" >/dev/null 2>&1 || continue
        [[ "$cur_groups" == *" $grp "* ]] && continue
        missing+=("$grp")
    done

    if [[ "${#missing[@]}" -eq 0 ]]; then
        log_ok "Grupos de hardware ya asignados para '$cur_user' (video, input)"
        return 0
    fi

    local missing_csv
    missing_csv="$(IFS=,; echo "${missing[*]}")"
    if _sudo usermod -aG "$missing_csv" "$cur_user"; then
        log_ok "Usuario '$cur_user' añadido a grupos: $missing_csv (efectivo al reiniciar sesión)"
    else
        log_warn "No se pudo añadir '$cur_user' a grupos $missing_csv"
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

    _configure_user_audio_services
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

    _ensure_user_hw_groups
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
    for rel in fastfetch kitty ghostty alacritty foot wezterm matugen mpv fontconfig xdg-desktop-portal xsettingsd Kvantum qt5ct qt6ct gtk-3.0 gtk-4.0 wal; do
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
    gsettings set org.gnome.desktop.interface color-scheme "prefer-dark" 2>/dev/null || true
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

    # 3) Copiar Hyprland config sin .git ni overrides locales (local/, *.local.lua, user_settings.lua)
    if [[ -d "$hypr_src" ]]; then
        mkdir -p "$skel_cfg/hypr"
        tar -C "$hypr_src" \
            --exclude='.git' \
            --exclude='./local' \
            --exclude='./local/**' \
            --exclude='*.local.lua' \
            --exclude='./user_settings.lua' \
            --exclude='./monitors.lua' \
            --exclude='./workspaces.lua' \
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

