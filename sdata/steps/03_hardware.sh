#!/usr/bin/env bash
# CripertoOS step 03 — Detección de monitores y teclado para Hyprland (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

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
                desc = (NF >= 9 ? $9 : "")
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", desc)
                gsub(/["\\]/, "", desc)
                printf "%s\t%d\t%d\t%s\t%s\t%d\t%d\t%d\t%s\n", name, w, h, hz_str, sc_str, x, y, pri, desc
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
            (if .focused == true then 1 else 0 end),
            (.description // "" | gsub("[\\t\\r\\n]"; " "))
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
            log_info "$(_m "Respaldo de $(basename "$dest") guardado en $bak" "Backup of $(basename "$dest") saved to $bak")"
            local -a old_baks=()
            local d
            while IFS= read -r d; do
                [[ -n "$d" ]] && old_baks+=("$d")
            done < <(find "$(dirname "$dest")" -maxdepth 1 -type f -name "$(basename "$dest").bak.*" 2>/dev/null | LC_ALL=C sort)
            local total="${#old_baks[@]}"
            if (( total > 3 )); then
                local excess=$(( total - 3 ))
                local i
                for (( i = 0; i < excess; i++ )); do
                    rm -f "${old_baks[$i]}" 2>/dev/null || true
                done
            fi
        fi
    fi
    mv -f "$tmp_src" "$dest"
}

_configure_hypr_monitors_and_workspaces() {
    log_step "$(_m "Configurando monitores y workspaces para Hyprland" "Configuring monitors & workspaces for Hyprland")"
    local hypr_dir="$XDG_CONFIG_HOME/hypr"
    mkdir -p "$hypr_dir"

    DETECTED_MON_BACKEND=""
    local tmp_raw
    tmp_raw="$(mktemp)"
    _detect_monitors >"$tmp_raw" || true
    if [[ ! -s "$tmp_raw" ]]; then
        rm -f "$tmp_raw"
        log_warn "$(_m "No se detectaron monitores conectados; se conserva local/monitors.local.lua y local/workspaces.local.lua actual" "No connected monitors detected; keeping existing local/monitors.local.lua and local/workspaces.local.lua")"
        return 0
    fi

    local -a mons=()
    while IFS= read -r line; do
        [[ -n "$line" ]] && mons+=("$line")
    done <"$tmp_raw"
    rm -f "$tmp_raw"

    local count="${#mons[@]}"
    if [[ "$count" -eq 0 ]]; then
        log_warn "$(_m "Lista de monitores vacía; se conserva configuración actual" "Empty monitor list; keeping existing configuration")"
        return 0
    fi
    log_info "$(_m "Monitores detectados vía '${DETECTED_MON_BACKEND:-desconocido}': $count" "Detected monitors via '${DETECTED_MON_BACKEND:-unknown}': $count")"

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
            printf "  %s\n" "$(_m "Se detectaron $count monitores sin primario único:" "Detected $count monitors with no unique primary:")"
            for ((i = 0; i < count; i++)); do
                local _n _w _h _hz _sc _x _y _pri
                IFS=$'\t' read -r _n _w _h _hz _sc _x _y _pri <<<"${mons[$i]}"
                printf "    %d) %s (%sx%s@%s, pos %sx%s, scale %s)\n" "$((i + 1))" "$_n" "$_w" "$_h" "$_hz" "$_x" "$_y" "$_sc"
            done
            local choice=""
            read -r -p "  $(_m "Seleccioná el monitor principal [1-$count] (default 1):" "Select primary monitor [1-$count] (default 1):") " choice || true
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
            local name w h hz sc x y pri desc="" mon_id
            IFS=$'\t' read -r name w h hz sc x y pri desc <<<"$row"
            mon_id="$name"
            [[ -n "$desc" ]] && mon_id="desc:$desc"
            printf "hl.monitor({\n"
            printf "    output    = \"%s\",\n" "$mon_id"
            printf "    mode      = \"%sx%s@%s\",\n" "$w" "$h" "$hz"
            printf "    position  = \"%sx%s\",\n" "$x" "$y"
            printf "    scale     = %s,\n" "$sc"
            printf "})\n"
        done
    } >"$tmp_mon"

    {
        printf -- "-- Auto-generated by CripertoOS setup.sh on %s.\n" "$ts"
        local m w_idx ws_num name w h hz sc x y pri desc="" mon_id
        for ((m = 0; m < count; m++)); do
            IFS=$'\t' read -r name w h hz sc x y pri desc <<<"${ordered[$m]}"
            mon_id="$name"
            [[ -n "$desc" ]] && mon_id="desc:$desc"
            for ((w_idx = 1; w_idx <= 10; w_idx++)); do
                ws_num=$((m * 10 + w_idx))
                if [[ "$w_idx" -eq 1 ]]; then
                    printf "hl.workspace_rule({ workspace = \"%d\", monitor = \"%s\", default = true })\n" "$ws_num" "$mon_id"
                else
                    printf "hl.workspace_rule({ workspace = \"%d\", monitor = \"%s\" })\n" "$ws_num" "$mon_id"
                fi
            done
        done
    } >"$tmp_ws"

    mkdir -p "$hypr_dir/local"
    _backup_and_replace_lua "$tmp_mon" "$hypr_dir/local/monitors.local.lua"
    _backup_and_replace_lua "$tmp_ws"  "$hypr_dir/local/workspaces.local.lua"
    log_ok "$(_m "Generado $hypr_dir/local/monitors.local.lua y $hypr_dir/local/workspaces.local.lua ($count monitor(es))" "Generated $hypr_dir/local/monitors.local.lua and $hypr_dir/local/workspaces.local.lua ($count monitor(s))")"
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

_check_nvidia_and_vm_hardware() {
    local is_vm=0
    if command -v systemd-detect-virt >/dev/null 2>&1 && systemd-detect-virt --vm --quiet 2>/dev/null; then
        is_vm=1
        log_info "$(_m "Máquina virtual detectada: se activará cursor.no_hardware_cursors = true" "Virtual machine detected: enabling cursor.no_hardware_cursors = true")"
    fi

    local has_nvidia=0
    if [[ -d /proc/driver/nvidia ]] || { command -v lspci >/dev/null 2>&1 && lspci 2>/dev/null | grep -qiE 'vga|3d|display' && lspci 2>/dev/null | grep -qi 'nvidia'; }; then
        has_nvidia=1
    fi
    if [[ "$has_nvidia" -eq 1 ]]; then
        log_info "$(_m "GPU NVIDIA detectada" "NVIDIA GPU detected")"
        if [[ "${SKIP_PKGS:-0}" -eq 0 ]] && command -v pacman >/dev/null 2>&1 && ! pacman -Qq nvidia-utils >/dev/null 2>&1; then
            if confirm "$(_m "GPU NVIDIA detectada: ¿instalar 'nvidia-utils' para estadísticas GPU y soporte Vulkan/Wayland?" "NVIDIA GPU detected: install 'nvidia-utils' for GPU stats and Vulkan/Wayland support?")" "Y"; then
                _sudo pacman -S --needed --noconfirm nvidia-utils || \
                    log_warn "$(_m "No se pudo instalar nvidia-utils" "Could not install nvidia-utils")"
            fi
        fi
        local drm_modeset=""
        [[ -r /sys/module/nvidia_drm/parameters/modeset ]] && drm_modeset="$(< /sys/module/nvidia_drm/parameters/modeset)"
        if [[ "$drm_modeset" != "Y" ]] && ! grep -qw 'nvidia-drm.modeset=1' /proc/cmdline 2>/dev/null; then
            log_warn "$(_m "NVIDIA: 'nvidia-drm.modeset=1' no está activo en parámetros del kernel; agregalo en tu bootloader para evitar pantalla negra en Hyprland." "NVIDIA: 'nvidia-drm.modeset=1' is not active in kernel parameters; add it to your bootloader to avoid black screens in Hyprland.")"
        fi
    fi
    return "$is_vm"
}

_configure_hypr_input_layout() {
    log_step "$(_m "Detectando distribución de teclado y hardware para Hyprland" "Detecting keyboard layout & hardware for Hyprland")"
    local hypr_dir="$XDG_CONFIG_HOME/hypr"
    local input_lua="$hypr_dir/local/input.local.lua"

    local is_vm=0
    _check_nvidia_and_vm_hardware || is_vm=$?

    DETECTED_KBD_BACKEND=""
    local tmp_kbd detected lay var
    tmp_kbd="$(mktemp)"
    _detect_keyboard_layout >"$tmp_kbd" || true
    detected="$(<"$tmp_kbd")"
    rm -f "$tmp_kbd"
    if [[ -z "$detected" ]]; then
        log_warn "$(_m "No se pudo detectar distribución de teclado; se conserva $input_lua sin cambios" "Could not detect keyboard layout; keeping $input_lua unchanged")"
        return 0
    fi
    IFS='|' read -r lay var <<<"$detected"
    if [[ -z "$lay" ]]; then
        log_warn "$(_m "Layout de teclado vacío; se conserva $input_lua sin cambios" "Empty keyboard layout; keeping $input_lua unchanged")"
        return 0
    fi

    if [[ ! -f "$input_lua" ]]; then
        mkdir -p "$hypr_dir/local"
        {
            printf -- '-- Overrides locales (CripertoOS)\n'
            printf 'hl.config({\n'
            if [[ "$is_vm" -eq 1 ]]; then
                printf '    cursor = {\n'
                printf '        no_hardware_cursors = true,\n'
                printf '    },\n'
            fi
            printf '    input = {\n'
            printf '        kb_layout = "%s",\n' "$lay"
            printf '        kb_variant = "%s",\n' "$var"
            printf '    },\n'
            printf '})\n'
        } > "$input_lua"
        log_ok "$(_m "Teclado configurado en local/input.local.lua (${DETECTED_KBD_BACKEND}): kb_layout=\"$lay\" kb_variant=\"$var\"" "Keyboard configured in local/input.local.lua (${DETECTED_KBD_BACKEND}): kb_layout=\"$lay\" kb_variant=\"$var\"")"
        return 0
    fi

    local cur_lay cur_var has_nohw=0
    cur_lay="$(awk -F'"' '/^[[:space:]]*kb_layout[[:space:]]*=/ { print $2; exit }' "$input_lua")"
    cur_var="$(awk -F'"' '/^[[:space:]]*kb_variant[[:space:]]*=/ { print $2; exit }' "$input_lua")"
    grep -q 'no_hardware_cursors' "$input_lua" 2>/dev/null && has_nohw=1
    if [[ "$cur_lay" == "$lay" && "$cur_var" == "$var" && ( "$is_vm" -eq 0 || "$has_nohw" -eq 1 ) ]]; then
        log_ok "$(_m "local/input.local.lua ya coincide con teclado detectado (${DETECTED_KBD_BACKEND}): kb_layout=\"$lay\" kb_variant=\"$var\"" "local/input.local.lua already matches detected keyboard (${DETECTED_KBD_BACKEND}): kb_layout=\"$lay\" kb_variant=\"$var\"")"
        return 0
    fi

    local tmp
    tmp="$(mktemp)"
    awk -v lay="$lay" -v var="$var" -v need_vm="$(( is_vm == 1 && has_nohw == 0 ? 1 : 0 ))" '
        BEGIN { done_lay=0; done_var=0; in_input=0; has_hl=0; inserted_vm=0 }
        /hl\.config\s*\(\s*\{/ {
            has_hl = 1
            print
            if (need_vm && !inserted_vm) {
                print "    cursor = {"
                print "        no_hardware_cursors = true,"
                print "    },"
                inserted_vm = 1
            }
            next
        }
        /^[[:space:]]*input[[:space:]]*=[[:space:]]*\{/ { in_input=1; print; next }
        in_input && /^[[:space:]]*\}/ {
            if (!done_lay) { print "        kb_layout = \"" lay "\","; done_lay=1 }
            if (!done_var) { print "        kb_variant = \"" var "\","; done_var=1 }
            in_input = 0
            print
            next
        }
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
        END {
            if (!has_hl && (!done_lay || !done_var || (need_vm && !inserted_vm))) {
                print ""
                print "-- Overrides locales (CripertoOS)"
                print "hl.config({"
                if (need_vm && !inserted_vm) {
                    print "    cursor = {"
                    print "        no_hardware_cursors = true,"
                    print "    },"
                }
                if (!done_lay || !done_var) {
                    print "    input = {"
                    if (!done_lay) print "        kb_layout = \"" lay "\","
                    if (!done_var) print "        kb_variant = \"" var "\","
                    print "    },"
                }
                print "})"
            }
        }
    ' "$input_lua" >"$tmp"
    mv -f "$tmp" "$input_lua"
    log_ok "$(_m "Teclado actualizado en local/input.local.lua (${DETECTED_KBD_BACKEND}): kb_layout=\"$lay\" kb_variant=\"$var\"" "Keyboard updated in local/input.local.lua (${DETECTED_KBD_BACKEND}): kb_layout=\"$lay\" kb_variant=\"$var\"")"
}

