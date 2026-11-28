#!/usr/bin/env bash
# CripertoOS tui/modals — Modales informativos y visor de advertencias (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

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
            ENTER|SPACE|ESC|CHAR:q|CHAR:Q|QUIT|MOUSE_LEFT) return 0 ;;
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
            MOUSE_LEFT)
                # Click en footer o fuera del modal lo cierra
                if (( _TUI_MOUSE_Y >= TUI_ROWS - 1 || _TUI_MOUSE_Y < 2 || _TUI_MOUSE_Y > r || _TUI_MOUSE_X < left || _TUI_MOUSE_X >= left + bw )); then
                    return 0
                fi
                ;;
            UP|CHAR:k|WHEEL_UP) [[ "$scroll" -gt 0 ]] && scroll=$((scroll - 1)) ;;
            DOWN|CHAR:j|WHEEL_DOWN) [[ "$readme_loaded" -eq 1 && $((scroll + max_body)) -lt "${#readme_lines[@]}" ]] && scroll=$((scroll + 1)) ;;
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

        local list_start_row="$r"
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
            UP|CHAR:k|WHEEL_UP)   (( sel > 0 )) && sel=$((sel - 1)) ;;
            DOWN|CHAR:j|WHEEL_DOWN) (( sel < total - 1 )) && sel=$((sel + 1)) ;;
            PGUP)        sel=$(( sel > list_rows ? sel - list_rows : 0 )) ;;
            PGDN)        sel=$(( sel + list_rows < total ? sel + list_rows : total - 1 )) ;;
            HOME)        sel=0 ;;
            END)         sel=$((total - 1)) ;;
            MOUSE_LEFT)
                if (( _TUI_MOUSE_Y >= list_start_row && _TUI_MOUSE_Y < list_start_row + list_rows && _TUI_MOUSE_X >= left && _TUI_MOUSE_X < left + bw )); then
                    local clicked_idx=$(( scroll + _TUI_MOUSE_Y - list_start_row ))
                    if (( clicked_idx >= 0 && clicked_idx < total )); then
                        sel="$clicked_idx"
                    fi
                elif (( _TUI_MOUSE_Y >= TUI_ROWS - 1 || _TUI_MOUSE_Y < 2 || _TUI_MOUSE_Y > r || _TUI_MOUSE_X < left || _TUI_MOUSE_X >= left + bw )); then
                    return 0
                fi
                ;;
        esac
    done
}
