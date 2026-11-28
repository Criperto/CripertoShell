#!/usr/bin/env bash
# CripertoOS tui/diagnostics — Sondas cacheadas de hardware y paquetes (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

# ── Diagnóstico cacheado para TUI ─────────────────────────────────────────────
TUI_DIAG_READY=0
TUI_DIAG_DISTRO="Arch Linux"
TUI_DIAG_ARCH_OK=1
TUI_DIAG_DE="TTY"
TUI_DIAG_PARU=0
TUI_DIAG_MON_COUNT=0
TUI_DIAG_MON_FIRST=""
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
        TUI_DIAG_MON_FIRST="$_n"
        if [[ "$TUI_DIAG_MON_COUNT" -eq 1 ]]; then
            TUI_DIAG_MON_SUMMARY="$_n (${_w}x${_h}@${_hz})"
        else
            TUI_DIAG_MON_SUMMARY="$TUI_DIAG_MON_COUNT $(_m "pantallas" "screens") (1: $_n)"
        fi
    else
        TUI_DIAG_MON_FIRST=""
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

    if [[ "${TUI_ACTIVE:-0}" -eq 1 && -t 1 && "${TUI_SKIP_SPINNER:-0}" -eq 0 ]]; then
        _TUI_LOADER_TMP="$(mktemp)"
        (
            _tui_collect_diagnostics_probes
            declare -p \
                TUI_DIAG_DE TUI_DIAG_PARU TUI_DIAG_MON_ROWS TUI_DIAG_MON_COUNT \
                TUI_DIAG_MON_FIRST TUI_DIAG_MON_SUMMARY TUI_DIAG_KBD TUI_DIAG_WP TUI_DIAG_GTK4 \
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

