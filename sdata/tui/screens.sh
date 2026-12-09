#!/usr/bin/env bash
# CripertoOS tui/screens — Pantallas interactivas e intro animada (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

# Opciones configurables del Wizard
TUI_OPT_QS_MODE="bin"
TUI_OPT_INSTALL_PKGS=1
TUI_OPT_PACMAN_SYU=1
TUI_OPT_INSTALL_PARU=1
TUI_OPT_MON_IDX=0
TUI_OPT_GTK4=0
TUI_OPT_REMBG=1
TUI_OPT_NOTES=1
TUI_OPT_NOTES_MODE="bin"
TUI_OPT_INHERIT_WP=1
TUI_OPT_SYSWIDE=1
TUI_OPT_SERVICES=1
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
    TUI_OPT_REMBG=$(( SKIP_REMBG == 1 ? 0 : 1 ))
    TUI_OPT_NOTES=$(( SKIP_NOTES == 1 ? 0 : 1 ))
    TUI_OPT_NOTES_MODE="${NOTES_PKG_MODE:-bin}"
    TUI_OPT_INHERIT_WP=$(( DEFAULT_WALLPAPER_ONLY == 1 ? 0 : 1 ))
    TUI_OPT_SYSWIDE=$(( NO_SYSTEM_WIDE == 1 ? 0 : 1 ))
    TUI_OPT_SERVICES=$(( SKIP_SERVICES == 1 ? 0 : 1 ))
}

_tui_apply_wizard_choices() {
    QS_PKG_MODE="$TUI_OPT_QS_MODE"
    if [[ "$SKIP_PKGS" -eq 0 ]]; then
        TUI_INSTALL_PKGS=1
        TUI_PACMAN_SYU="$TUI_OPT_PACMAN_SYU"
        DO_PACMAN_SYU="$TUI_OPT_PACMAN_SYU"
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
    else
        TUI_INSTALL_PKGS=0
    fi
    if [[ "$TUI_DIAG_MON_COUNT" -gt 1 ]]; then
        TUI_PRIMARY_MON_IDX="$TUI_OPT_MON_IDX"
    fi
    if [[ "$SKIP_REMBG" -eq 0 ]]; then
        TUI_INSTALL_REMBG="$TUI_OPT_REMBG"
    else
        TUI_INSTALL_REMBG=0
    fi
    if [[ "$SKIP_NOTES" -eq 0 ]]; then
        TUI_INSTALL_NOTES=1
        NOTES_PKG_MODE="${TUI_OPT_NOTES_MODE:-bin}"
        TUI_NOTES_MODE="$NOTES_PKG_MODE"
    else
        TUI_INSTALL_NOTES=0
    fi
    DEFAULT_WALLPAPER_ONLY=$(( TUI_OPT_INHERIT_WP == 1 ? 0 : 1 ))
    if [[ "$NO_SYSTEM_WIDE" -eq 0 ]]; then
        TUI_OPT_SYSWIDE=1
        TUI_DEPLOY_EXISTING_USERS=1
    else
        TUI_OPT_SYSWIDE=0
        TUI_DEPLOY_EXISTING_USERS=0
    fi
    TUI_OPT_SERVICES=$(( SKIP_SERVICES == 1 ? 0 : 1 ))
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

        local qs_src_tag="${QUICKSHELL_BRANCH:-$REPO_BRANCH}"
        local hypr_src_tag="${HYPRLAND_BRANCH:-$REPO_BRANCH}"
        if declare -F _quickshell_branch_explicit >/dev/null 2>&1; then
            if ! _quickshell_branch_explicit && _find_local_repo_fallback "quickshell" >/dev/null 2>&1; then
                qs_src_tag="local"
            fi
            if ! _hyprland_branch_explicit && _find_local_repo_fallback "hypr" >/dev/null 2>&1; then
                hypr_src_tag="local"
            fi
        fi
        _tui_draw_plan_row "$r" "$left" "$inner" "$(_t conf_k_paths)" "[ CONFIG ]" "$TC_MUTED" "CripertoShell [$qs_src_tag] • Hyprland [$hypr_src_tag]"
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

        _tui_draw_plan_row "$r" "$left" "$inner" "$(_t conf_k_sys)" "$([[ "$TUI_OPT_SYSWIDE" -eq 1 ]] && printf '%s' "$b_on" || printf '%s' "$b_off")" "$([[ "$TUI_OPT_SYSWIDE" -eq 1 ]] && printf '%s' "$TC_OK" || printf '%s' "$TC_MUTED")" "$(_t conf_v_sys)"
        r=$((r + 1))

        _tui_draw_plan_row "$r" "$left" "$inner" "$(_t conf_k_svc)" "$([[ "$TUI_OPT_SERVICES" -eq 1 ]] && printf '%s' "$b_on" || printf '%s' "$b_off")" "$([[ "$TUI_OPT_SERVICES" -eq 1 ]] && printf '%s' "$TC_OK" || printf '%s' "$TC_MUTED")" "$(_t conf_v_svc)"
        r=$((r + 1))

        if [[ "$SKIP_NOTES" -eq 0 && "$TUI_OPT_NOTES" -eq 1 ]]; then
            local ndesc="$([[ "$TUI_OPT_NOTES_MODE" == "git" ]] && _t conf_v_notes_git || _t conf_v_notes_bin)"
            _tui_draw_plan_row "$r" "$left" "$inner" "$(_t conf_k_notes)" "[ $TUI_OPT_NOTES_MODE ]" "$TC_OK" "$ndesc"
        else
            _tui_draw_plan_row "$r" "$left" "$inner" "$(_t conf_k_notes)" "$b_no" "$TC_MUTED" "$(_t conf_v_notes_off)"
        fi
        r=$((r + 1))

        _tui_goto "$r" "$left"
        printf '%s%s├%s┤%s' "$TC_SURF" "$TC_ACC" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local b0="$(_t conf_btn_go)"
        local b1="$(_t conf_btn_back)"
        local btn_start_row="$r"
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
            UP|CHAR:k|LEFT|WHEEL_UP)   sel=0 ;;
            DOWN|CHAR:j|RIGHT|WHEEL_DOWN) sel=1 ;;
            TAB) sel=$(( 1 - sel )) ;;
            CHAR:l|CHAR:L) _tui_toggle_lang ;;
            ESC|CHAR:b|CHAR:B) return 1 ;;
            CHAR:q|CHAR:Q|QUIT) return 2 ;;
            MOUSE_LEFT)
                if _tui_topbar_lang_hit "$bw" "$left" 2; then
                    _tui_toggle_lang
                elif (( _TUI_MOUSE_X >= left && _TUI_MOUSE_X < left + bw )); then
                    if (( _TUI_MOUSE_Y == btn_start_row )); then
                        return 0
                    elif (( _TUI_MOUSE_Y == btn_start_row + 1 )); then
                        return 1
                    fi
                fi
                ;;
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
        # Build dynamic interactive list (required pkgs, multi-user, systemd services & criperto-notes are always enabled)
        local -a item_ids=()
        if [[ "$SKIP_PKGS" -eq 0 ]]; then
            item_ids+=("qs_mode" "pacman_syu")
            if [[ "$TUI_DIAG_PARU" -eq 0 ]]; then
                item_ids+=("install_paru")
            fi
            if [[ "$SKIP_NOTES" -eq 0 ]]; then
                item_ids+=("notes_mode")
            fi
            item_ids+=("gtk4_live")
        elif [[ "$SKIP_NOTES" -eq 0 ]]; then
            item_ids+=("notes_mode")
        fi
        if [[ "$TUI_DIAG_MON_COUNT" -gt 1 ]]; then
            item_ids+=("primary_mon")
        fi
        if [[ "$SKIP_REMBG" -eq 0 ]]; then
            item_ids+=("rembg")
        fi
        if [[ "$NO_WALLPAPER" -eq 0 ]]; then
            item_ids+=("inherit_wp")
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
        local mon_diag="$TUI_DIAG_MON_SUMMARY"
        if [[ "$TUI_DIAG_MON_COUNT" -gt 1 && -n "${TUI_DIAG_MON_FIRST:-}" ]]; then
            mon_diag="$TUI_DIAG_MON_COUNT $(_m "pantallas" "screens") (1: $TUI_DIAG_MON_FIRST)"
        fi

        local -a dlines=(
            "$(_t diag_distro): $TUI_DIAG_DISTRO   │   $(_t diag_de): $TUI_DIAG_DE"
            "$(_t diag_paru): $paru_str   │   $(_t diag_kbd): $TUI_DIAG_KBD"
            "$(_t diag_mons): $mon_diag   │   $(_t diag_pkgs): $pkg_diag"
            "$(_t diag_wp): $wp_str"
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

        local opt_start_row="$r"
        local gtk4_hint_col=$((left + inner))
        local idx id row_label prefix is_btn
        for ((idx = 0; idx < total_items; idx++)); do
            id="${item_ids[$idx]}"
            is_btn=0
            case "$id" in
                qs_mode)
                    local qdesc="$([[ "$TUI_OPT_QS_MODE" == "git" ]] && _t opt_qs_git || _t opt_qs_bin)"
                    row_label="  $(_t opt_qs): ‹ $qdesc ›"
                    ;;
                pacman_syu)
                    prefix="$([[ "$TUI_OPT_PACMAN_SYU" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    row_label="  $prefix $(_t opt_syu)"
                    ;;
                install_paru)
                    prefix="$([[ "$TUI_OPT_INSTALL_PARU" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    row_label="  $prefix $(_t opt_paru)"
                    ;;
                notes_mode)
                    local ndesc="$([[ "$TUI_OPT_NOTES_MODE" == "git" ]] && _t opt_notes_git || _t opt_notes_bin)"
                    row_label="  $(_t opt_notes_mode): ‹ $ndesc ›"
                    ;;
                primary_mon)
                    local _mn _mw _mh _mhz _msc _mx _my _mpri
                    IFS=$'\t' read -r _mn _mw _mh _mhz _msc _mx _my _mpri <<< "${TUI_DIAG_MON_ROWS[$TUI_OPT_MON_IDX]}"
                    row_label="  $(_t opt_mon): ‹ $((TUI_OPT_MON_IDX + 1))/$TUI_DIAG_MON_COUNT: $_mn (${_mw}x${_mh}@${_mhz}) ›"
                    ;;
                gtk4_live)
                    local ghint="$(_t opt_gtk4_hint)"
                    if [[ "$TUI_DIAG_GTK4" -eq 1 ]]; then
                        row_label="  [✓] $(_t opt_gtk4_done)  $ghint"
                    else
                        prefix="$([[ "$TUI_OPT_GTK4" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                        row_label="  $prefix $(_t opt_gtk4)  $ghint"
                    fi
                    gtk4_hint_col=$((left + 2 + ${#row_label} - ${#ghint} - 1))
                    ;;
                rembg)
                    if [[ "$TUI_DIAG_REMBG" -eq 1 ]]; then
                        row_label="  [✓] $(_t opt_rembg_done)"
                    else
                        prefix="$([[ "$TUI_OPT_REMBG" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                        row_label="  $prefix $(_t opt_rembg)"
                    fi
                    ;;
                inherit_wp)
                    prefix="$([[ "$TUI_OPT_INHERIT_WP" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    row_label="  $prefix $(_t opt_wp)"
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
        if [[ "$key" == "MOUSE_LEFT" ]]; then
            if _tui_topbar_lang_hit "$bw" "$left" 2; then
                _tui_toggle_lang
                continue
            elif (( _TUI_MOUSE_Y >= opt_start_row && _TUI_MOUSE_Y < opt_start_row + total_items && _TUI_MOUSE_X >= left && _TUI_MOUSE_X < left + bw )); then
                cursor=$((_TUI_MOUSE_Y - opt_start_row))
                if [[ "${item_ids[$cursor]}" == "gtk4_live" && "$_TUI_MOUSE_X" -ge "$gtk4_hint_col" ]]; then
                    key="CHAR:?"
                else
                    key="ENTER"
                fi
            fi
        fi
        local cur_id="${item_ids[$cursor]}"
        case "$key" in
            RESIZE) ;;
            UP|CHAR:k|WHEEL_UP)
                cursor=$(( (cursor - 1 + total_items) % total_items ))
                ;;
            DOWN|CHAR:j|TAB|WHEEL_DOWN)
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
                    pacman_syu)   TUI_OPT_PACMAN_SYU=$((1 - TUI_OPT_PACMAN_SYU)) ;;
                    install_paru) TUI_OPT_INSTALL_PARU=$((1 - TUI_OPT_INSTALL_PARU)) ;;
                    notes_mode)
                        if [[ "$TUI_OPT_NOTES_MODE" == "bin" ]]; then
                            TUI_OPT_NOTES_MODE="git"
                        else
                            TUI_OPT_NOTES_MODE="bin"
                        fi
                        NOTES_PKG_MODE="$TUI_OPT_NOTES_MODE"
                        ;;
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
                    inherit_wp)  TUI_OPT_INHERIT_WP=$((1 - TUI_OPT_INHERIT_WP)) ;;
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

_tui_detect_logout_context() {
    local mode="${1:-install}"
    local ask_hypr="${2:-0}"
    if [[ "$mode" == "verify" || "$mode" == "update" ]]; then
        printf 'none'
        return 0
    fi
    if [[ "$mode" == "uninstall" ]]; then
        if [[ "$ask_hypr" -eq 1 && -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
            printf 'hyprland'
        else
            printf 'none'
        fi
        return 0
    fi
    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
        printf 'hyprland'
        return 0
    fi
    if [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && [[ "${XDG_SESSION_TYPE:-}" != "tty" ]]; then
        printf 'desktop'
        return 0
    fi
    printf 'none'
}

_tui_perform_session_logout() {
    if [[ "${TEST_MODE:-0}" -eq 1 ]]; then
        return 0
    fi
    _tui_cleanup
    if command -v uwsm >/dev/null 2>&1 && uwsm check is-active >/dev/null 2>&1; then
        uwsm stop >/dev/null 2>&1 && return 0
    fi
    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
        hyprctl dispatch exit >/dev/null 2>&1 || true
        return 0
    fi
    local de_hint="${XDG_CURRENT_DESKTOP:-}:${DESKTOP_SESSION:-}"
    case "${de_hint,,}" in
        *kde*|*plasma*)
            if command -v qdbus6 >/dev/null 2>&1; then
                qdbus6 org.kde.Shutdown /Shutdown logout >/dev/null 2>&1 && return 0
            elif command -v qdbus >/dev/null 2>&1; then
                qdbus org.kde.Shutdown /Shutdown logout >/dev/null 2>&1 && return 0
            fi
            ;;
        *gnome*)
            if command -v gnome-session-quit >/dev/null 2>&1; then
                gnome-session-quit --logout --no-prompt >/dev/null 2>&1 && return 0
            fi
            ;;
        *xfce*)
            if command -v xfce4-session-logout >/dev/null 2>&1; then
                xfce4-session-logout --logout >/dev/null 2>&1 && return 0
            fi
            ;;
        *sway*)
            if command -v swaymsg >/dev/null 2>&1; then
                swaymsg exit >/dev/null 2>&1 && return 0
            fi
            ;;
    esac
    if command -v loginctl >/dev/null 2>&1; then
        local sid="${XDG_SESSION_ID:-}"
        if [[ -z "$sid" ]]; then
            sid="$(loginctl show-user "$(id -un)" -p Display --value 2>/dev/null || true)"
        fi
        if [[ -n "$sid" ]]; then
            loginctl terminate-session "$sid" >/dev/null 2>&1 || true
        fi
    fi
}

_tui_screen_summary() {
    local mode="${1:-install}"
    local rc="${2:-0}"
    local ask_hypr="${3:-0}"
    local logout_ctx
    logout_ctx="$(_tui_detect_logout_context "$mode" "$ask_hypr")"
    local has_issues=0
    if [[ "$((WARN_COUNT + FAIL_COUNT))" -gt 0 || "${#_LOG_WARNS[@]}" -gt 0 || "${#_LOG_FAILS[@]}" -gt 0 ]]; then
        has_issues=1
    fi
    local focus_zone=0   # 0 = issues row (solo si has_issues=1), 1 = barra de botones
    [[ "$has_issues" -eq 0 ]] && focus_zone=1
    local act_sel=0
    local sim_note=""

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
        elif [[ "$mode" == "update" && "$FAIL_COUNT" -eq 0 && "$WARN_COUNT" -eq 0 && "$rc" -eq 0 ]]; then
            htxt="$(_t sum_upd_ok)"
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

        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$hcol" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 2))

        local issues_row=-1
        local act_row="$r"
        if [[ "$has_issues" -eq 1 ]]; then
            issues_row="$r"
            act_row=$((r + 2))
            local b_iss="$(_tui_trunc "$(_t sum_btn_issues) (WARN: $WARN_COUNT | FAIL: $FAIL_COUNT)" "$inner")"
            _tui_goto "$issues_row" "$left"
            if [[ "$focus_zone" -eq 0 ]]; then
                printf '%s %s%s %s' "$TC_ACC_BG$TC_INK$TC_BOLD" "$b_iss" "$(_tui_repeat ' ' $((inner - ${#b_iss})))" "$TC_RST"
            else
                printf '%s  %s%s%s' "$TC_ELEV$TC_TXT" "$b_iss" "$(_tui_repeat ' ' $((inner - ${#b_iss} - 1)))" "$TC_RST"
            fi
        fi

        # Definir botones de acción finales según entorno:
        # - Dentro de Hyprland: [Enter] Cerrar sesión (primario) + Mantener sesión (secundario)
        # - Otro DE/WM:         [Enter] Continuar (primario) + Cerrar sesión al lado (secundario)
        # - TTY / Verificación: [Enter] Continuar
        local b0_label="" b0_act="" b1_label="" b1_act="" has_second=0
        case "$logout_ctx" in
            hyprland)
                b0_label="  $(_t press_enter_logout)  "
                b0_act="logout"
                b1_label="  $(_t btn_keep_session)  "
                b1_act="keep"
                has_second=1
                ;;
            desktop)
                b0_label="  $(_t press_enter)  "
                b0_act="keep"
                b1_label="  $(_t btn_logout_de)  "
                b1_act="logout"
                has_second=1
                ;;
            *)
                b0_label="  $(_t press_enter)  "
                b0_act="keep"
                has_second=0
                act_sel=0
                ;;
        esac

        if [[ "$has_second" -eq 1 ]]; then
            local max_b0=$((bw - ${#b1_label} - 3))
            [[ "$max_b0" -lt 16 ]] && max_b0=16
            b0_label="$(_tui_trunc "$b0_label" "$max_b0")"
        else
            b0_label="$(_tui_trunc "$b0_label" "$bw")"
        fi

        local b0_x="$left"
        local b0_w="${#b0_label}"
        local b1_x=$((left + b0_w + 2))
        local b1_w="${#b1_label}"

        _tui_goto "$act_row" "$b0_x"
        if [[ "$focus_zone" -eq 1 && "$act_sel" -eq 0 ]]; then
            printf '%s%s%s' "$TC_ACC_BG$TC_INK$TC_BOLD" "$b0_label" "$TC_RST"
        else
            printf '%s%s%s' "$TC_ELEV$TC_TXT" "$b0_label" "$TC_RST"
        fi

        if [[ "$has_second" -eq 1 ]]; then
            _tui_goto "$act_row" "$b1_x"
            if [[ "$focus_zone" -eq 1 && "$act_sel" -eq 1 ]]; then
                printf '%s%s%s' "$TC_ACC_BG$TC_INK$TC_BOLD" "$b1_label" "$TC_RST"
            else
                printf '%s%s%s' "$TC_ELEV$TC_TXT" "$b1_label" "$TC_RST"
            fi
        fi

        if [[ -n "$sim_note" ]]; then
            local sn="$(_tui_trunc "$sim_note" "$inner")"
            _tui_goto "$((act_row + 2))" "$left"
            printf '%s%s%s' "$TC_WARN$TC_BOLD" "$sn" "$TC_RST"
        fi

        _tui_draw_footer_bar "$bw" "$left" "$([[ "$has_issues" -eq 1 ]] && _t nav_sum_issues || _t nav_sum)"

        local chosen_act=""
        local key
        _tui_read_key; key="$_TUI_KEY"
        case "$key" in
            RESIZE) ;;
            CHAR:l|CHAR:L) _tui_toggle_lang ;;
            UP|CHAR:k|WHEEL_UP)
                [[ "$has_issues" -eq 1 ]] && focus_zone=0
                ;;
            DOWN|CHAR:j|WHEEL_DOWN)
                focus_zone=1
                ;;
            LEFT|CHAR:h)
                if [[ "$focus_zone" -eq 1 && "$has_second" -eq 1 ]]; then
                    act_sel=0
                fi
                ;;
            RIGHT)
                if [[ "$focus_zone" -eq 1 && "$has_second" -eq 1 ]]; then
                    act_sel=1
                fi
                ;;
            TAB)
                if [[ "$has_issues" -eq 1 && "$focus_zone" -eq 0 ]]; then
                    focus_zone=1; act_sel=0
                elif [[ "$has_second" -eq 1 && "$act_sel" -eq 0 ]]; then
                    focus_zone=1; act_sel=1
                else
                    if [[ "$has_issues" -eq 1 ]]; then
                        focus_zone=0
                    else
                        act_sel=0
                    fi
                fi
                ;;
            CHAR:v|CHAR:V)
                [[ "$has_issues" -eq 1 ]] && _tui_modal_issues
                ;;
            MOUSE_LEFT)
                if _tui_topbar_lang_hit "$bw" "$left" 2; then
                    _tui_toggle_lang
                elif [[ "$has_issues" -eq 1 && "$_TUI_MOUSE_Y" -eq "$issues_row" ]] && (( _TUI_MOUSE_X >= left && _TUI_MOUSE_X < left + bw )); then
                    focus_zone=0
                    _tui_modal_issues
                elif (( _TUI_MOUSE_Y == act_row )); then
                    if (( _TUI_MOUSE_X >= b0_x && _TUI_MOUSE_X < b0_x + b0_w )); then
                        focus_zone=1; act_sel=0
                        chosen_act="$b0_act"
                    elif [[ "$has_second" -eq 1 ]] && (( _TUI_MOUSE_X >= b1_x && _TUI_MOUSE_X < b1_x + b1_w )); then
                        focus_zone=1; act_sel=1
                        chosen_act="$b1_act"
                    fi
                fi
                ;;
            ENTER|SPACE)
                if [[ "$has_issues" -eq 1 && "$focus_zone" -eq 0 ]]; then
                    _tui_modal_issues
                else
                    chosen_act="$([[ "$act_sel" -eq 1 && "$has_second" -eq 1 ]] && printf '%s' "$b1_act" || printf '%s' "$b0_act")"
                fi
                ;;
            ESC|CHAR:q|CHAR:Q|QUIT)
                chosen_act="keep"
                ;;
        esac

        if [[ "$chosen_act" == "logout" ]]; then
            if [[ "${TEST_MODE:-0}" -eq 1 ]]; then
                sim_note="$(_t sum_logout_sim)"
            else
                _tui_leave_alt_screen
                _tui_perform_session_logout
                return 0
            fi
        elif [[ "$chosen_act" == "keep" ]]; then
            break
        fi
    done
    _tui_leave_alt_screen
}

_tui_screen_update() {
    _upd_load_updates_conf_defaults

    local opt_dots=0
    [[ "$UPDATE_DOTS" == "all" || "$UPDATE_DOTS" == "infra" ]] && opt_dots=1
    local opt_pkgs=$(( SKIP_PKGS == 1 ? 0 : 1 ))
    local opt_sys=$(( NO_SYSTEM_WIDE == 1 ? 0 : 1 ))
    local can_sys=0
    if _user_can_sudo || [[ "$EUID" -eq 0 ]]; then
        can_sys=1
    fi
    local cursor=0

    while true; do
        local -a items=("up_dots" "up_pkgs")
        [[ "$can_sys" -eq 1 ]] && items+=("up_sys")
        items+=("up_go" "up_back")

        local tot="${#items[@]}"
        [[ "$cursor" -ge "$tot" ]] && cursor=$((tot - 1))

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
        local ut="$(_t upd_title)"
        _tui_goto "$r" "$left"
        printf '%s%s┌─ %s%s%s%s┐%s' \
            "$TC_SURF" "$TC_ACC" "$TC_ACC$TC_BOLD" "$ut" "$TC_RST$TC_SURF$TC_ACC" \
            "$(_tui_repeat '─' $((bw - 5 - ${#ut})))" "$TC_RST"
        r=$((r + 1))

        if [[ "${TEST_MODE:-0}" -eq 1 ]]; then
            local dmsg="$(_tui_trunc "ℹ $(_t dry_notice)" "$inner")"
            _tui_goto "$r" "$left"
            printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_ACC" "$TC_WARN$TC_BOLD" "$dmsg" "$(_tui_repeat ' ' $((inner - ${#dmsg})))" "$TC_SURF" "$TC_ACC" "$TC_RST"
            r=$((r + 1))
        fi

        local info
        for info in "$(_t upd_keep)" "$(_t upd_repos)"; do
            local tinf="$(_tui_trunc "$info" "$inner")"
            local col="$TC_TXT"
            [[ "$info" == ✓* ]] && col="$TC_OK"
            _tui_goto "$r" "$left"
            printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_ACC" "$col" "$tinf" "$(_tui_repeat ' ' $((inner - ${#tinf})))" "$TC_SURF" "$TC_ACC" "$TC_RST"
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s├%s┤%s' "$TC_SURF" "$TC_ACC" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        r=$((r + 1))

        local start_row="$r"
        local idx id rlbl pfx
        for ((idx = 0; idx < tot; idx++)); do
            id="${items[$idx]}"
            case "$id" in
                up_dots)
                    pfx="$([[ "$opt_dots" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    rlbl="  $pfx $(_t upd_opt_dots)"
                    ;;
                up_pkgs)
                    pfx="$([[ "$opt_pkgs" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    rlbl="  $pfx $(_t upd_opt_pkgs)"
                    ;;
                up_sys)
                    pfx="$([[ "$opt_sys" -eq 1 ]] && printf '[x]' || printf '[ ]')"
                    rlbl="  $pfx $(_t upd_opt_syswide)"
                    ;;
                up_go)   rlbl="  $(_t upd_btn_go)" ;;
                up_back) rlbl="  $(_t btn_back)" ;;
            esac
            local tr="$(_tui_trunc "$rlbl" "$inner")"
            _tui_goto "$r" "$left"
            if [[ "$idx" -eq "$cursor" ]]; then
                if [[ "$id" == "up_go" ]]; then
                    printf '%s│%s %s%s%s │%s' "$TC_SURF$TC_ACC" "$TC_ACC_BG$TC_INK$TC_BOLD" "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" "$TC_RST$TC_SURF$TC_ACC" "$TC_RST"
                else
                    printf '%s│%s%s▌%s%s%s%s %s│%s' "$TC_ELEV$TC_ACC" "$TC_ELEV$TC_ACC" "$TC_BOLD" "$TC_TXT" "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" "$TC_RST$TC_ELEV" "$TC_ACC" "$TC_RST"
                fi
            else
                printf '%s%s│%s %s%s%s %s│%s' "$TC_SURF" "$TC_ACC" "$TC_TXT" "$tr" "$(_tui_repeat ' ' $((inner - ${#tr})))" "$TC_SURF" "$TC_ACC" "$TC_RST"
            fi
            r=$((r + 1))
        done

        _tui_goto "$r" "$left"
        printf '%s%s└%s┘%s' "$TC_SURF" "$TC_ACC" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
        _tui_draw_footer_bar "$bw" "$left" "$(_t nav_wiz)"

        local key
        _tui_read_key; key="$_TUI_KEY"
        if [[ "$key" == "MOUSE_LEFT" ]]; then
            if _tui_topbar_lang_hit "$bw" "$left" 2; then
                _tui_toggle_lang
                continue
            elif (( _TUI_MOUSE_Y >= start_row && _TUI_MOUSE_Y < start_row + tot && _TUI_MOUSE_X >= left && _TUI_MOUSE_X < left + bw )); then
                cursor=$((_TUI_MOUSE_Y - start_row))
                key="ENTER"
            fi
        fi

        local cur_id="${items[$cursor]}"
        case "$key" in
            RESIZE) ;;
            UP|CHAR:k|WHEEL_UP) cursor=$(( (cursor - 1 + tot) % tot )) ;;
            DOWN|CHAR:j|TAB|WHEEL_DOWN) cursor=$(( (cursor + 1) % tot )) ;;
            CHAR:l|CHAR:L) _tui_toggle_lang ;;
            ESC|CHAR:q|CHAR:Q) return 1 ;;
            ENTER|SPACE)
                case "$cur_id" in
                    up_dots) opt_dots=$((1 - opt_dots)) ;;
                    up_pkgs) opt_pkgs=$((1 - opt_pkgs)) ;;
                    up_sys)  opt_sys=$((1 - opt_sys)) ;;
                    up_back) return 1 ;;
                    up_go)
                        _reset_log_counters
                        UPDATE_MODE=1
                        UPDATE_DOTS=$([[ "$opt_dots" -eq 1 ]] && echo "all" || echo "none")
                        [[ "$CONFLICT_POLICY" == "ask" && "$opt_dots" -eq 0 ]] && CONFLICT_POLICY="new"
                        SKIP_PKGS=$(( opt_pkgs == 1 ? 0 : 1 ))
                        NO_SYSTEM_WIDE=$(( (can_sys == 1 && opt_sys == 1) ? 0 : 1 ))

                        if [[ "${TEST_MODE:-0}" -eq 1 ]]; then
                            _tui_start_exec_surface "[TEST] $(_t exec_update)" 5
                            _tui_sim_update_pipeline
                            _tui_finish_exec_surface
                            _tui_screen_summary "update" 0 0
                            printf '\n  [TEST] %s\n\n' "$(_t dry_done)"
                            return 0
                        fi

                        _start_caffeine_inhibit || true
                        if [[ "$opt_pkgs" -eq 1 || "$NO_SYSTEM_WIDE" -eq 0 ]]; then
                            _tui_prepare_sudo_before_exec
                        fi
                        _tui_start_exec_surface "$(_t exec_update)" 5
                        local urc=0
                        phase_update || urc=$?
                        _tui_finish_exec_surface
                        _tui_screen_summary "update" "$urc" 0
                        return "$urc"
                        ;;
                esac
                ;;
        esac
    done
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

        local u_start_row="$r"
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
        if [[ "$key" == "MOUSE_LEFT" ]]; then
            if _tui_topbar_lang_hit "$bw" "$left" 2; then
                _tui_toggle_lang
                continue
            elif (( _TUI_MOUSE_Y >= u_start_row && _TUI_MOUSE_Y < u_start_row + utot && _TUI_MOUSE_X >= left && _TUI_MOUSE_X < left + bw )); then
                cursor=$((_TUI_MOUSE_Y - u_start_row))
                key="ENTER"
            fi
        fi
        local cur_id="${u_items[$cursor]}"
        case "$key" in
            RESIZE) ;;
            UP|CHAR:k|WHEEL_UP) cursor=$(( (cursor - 1 + utot) % utot )) ;;
            DOWN|CHAR:j|TAB|WHEEL_DOWN) cursor=$(( (cursor + 1) % utot )) ;;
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
        if _tui_is_installed && [[ "${REINSTALL:-0}" -eq 0 ]]; then
            opt_ids=("update" "install" "verify" "uninstall" "quit")
            opt_labels=("1) $(_t menu_update)" "2) $(_t menu_reinstall)" "3) $(_t menu_verify)" "4) $(_t menu_uninstall)" "5) $(_t menu_quit)")
        elif _tui_is_installed; then
            opt_ids=("install" "update" "verify" "uninstall" "quit")
            opt_labels=("1) $(_t menu_reinstall)" "2) $(_t menu_update)" "3) $(_t menu_verify)" "4) $(_t menu_uninstall)" "5) $(_t menu_quit)")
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

        local menu_start_row="$r"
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
            UP|CHAR:k|WHEEL_UP)       sel=$(( (sel + opt_cnt - 1) % opt_cnt )) ;;
            DOWN|CHAR:j|TAB|WHEEL_DOWN) sel=$(( (sel + 1) % opt_cnt )) ;;
            CHAR:l|CHAR:L)   _tui_toggle_lang ;;
            CHAR:1) sel=0; key="ENTER" ;;
            CHAR:2) [[ "$opt_cnt" -ge 2 ]] && { sel=1; key="ENTER"; } ;;
            CHAR:3) [[ "$opt_cnt" -ge 3 ]] && { sel=2; key="ENTER"; } ;;
            CHAR:4) [[ "$opt_cnt" -ge 4 ]] && { sel=3; key="ENTER"; } ;;
            CHAR:5) [[ "$opt_cnt" -ge 5 ]] && { sel=4; key="ENTER"; } ;;
            MOUSE_LEFT)
                if _tui_topbar_lang_hit "$bw" "$left" 2; then
                    _tui_toggle_lang
                elif (( _TUI_MOUSE_Y >= menu_start_row && _TUI_MOUSE_Y < menu_start_row + opt_cnt && _TUI_MOUSE_X >= left && _TUI_MOUSE_X < left + bw )); then
                    sel=$((_TUI_MOUSE_Y - menu_start_row))
                    key="ENTER"
                fi
                ;;
            ESC|CHAR:q|CHAR:Q|QUIT) return 0 ;;
        esac

        if [[ "$key" == "ENTER" || "$key" == "SPACE" ]]; then
            case "${opt_ids[$sel]}" in
                update)
                    if ! _detect_distro_info; then
                        _tui_modal_non_arch
                        continue
                    fi
                    if _tui_screen_update; then
                        return $?
                    fi
                    ;;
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

