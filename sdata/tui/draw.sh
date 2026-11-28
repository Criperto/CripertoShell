#!/usr/bin/env bash
# CripertoOS tui/draw — Motor ANSI, DECSTBM, alt-screen y lectura de teclado (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_TUI_ALT_ACTIVE=0
_TUI_ORIG_STTY=""
_TUI_RESIZED=0
_TUI_KEY=""
_TUI_LAST_SCREEN=""
_TUI_PREV_ROWS=0
_TUI_PREV_COLS=0
_TUI_IN_SYNC=0
_TUI_HEADER_TITLE=""
TUI_COLS=80
TUI_ROWS=24
TUI_COLOR_TIER="256"
TUI_MOUSE="${TUI_MOUSE:-auto}"
TUI_MOUSE_ENABLED=0
_TUI_MOUSE_ACTIVE=0
_TUI_MOUSE_X=0
_TUI_MOUSE_Y=0

TC_BG=""
TC_SURF=""
TC_ELEV=""
TC_BORDER=""
TC_TXT=""
TC_MUTED=""
TC_ACC=""
TC_ACC_BG=""
TC_INK=""
TC_OK=""
TC_WARN=""
TC_FAIL=""
TC_BOLD=""
TC_RST=""

_tui_init_colors() {
    local ct="${COLORTERM:-}"
    local tm="${TERM:-xterm}"
    local cols=8
    if command -v tput >/dev/null 2>&1; then
        cols="$(tput colors 2>/dev/null || printf '8')"
    fi

    if [[ "$ct" == *truecolor* || "$ct" == *24bit* || "$tm" == *direct* || "$tm" == *kitty* || "$tm" == *ghostty* || "$tm" == *foot* || "$tm" == *alacritty* || "$tm" == *wezterm* ]]; then
        TUI_COLOR_TIER="truecolor"
        TC_BG=$'\033[48;2;10;10;11m'
        TC_SURF=$'\033[48;2;18;18;21m'
        TC_ELEV=$'\033[48;2;26;26;31m'
        TC_BORDER=$'\033[38;2;74;74;82m'
        TC_TXT=$'\033[38;2;245;239;232m'
        TC_MUTED=$'\033[38;2;184;179;173m'
        TC_ACC=$'\033[38;2;255;90;36m'
        TC_ACC_BG=$'\033[48;2;255;90;36m'
        TC_INK=$'\033[38;2;9;9;10m'
        TC_OK=$'\033[38;2;34;197;94m'
        TC_WARN=$'\033[38;2;245;158;11m'
        TC_FAIL=$'\033[38;2;239;68;68m'
    elif [[ "$tm" != "linux" && "$tm" != "dumb" && "${cols:-8}" -ge 256 ]]; then
        TUI_COLOR_TIER="256"
        TC_BG=$'\033[48;5;232m'
        TC_SURF=$'\033[48;5;233m'
        TC_ELEV=$'\033[48;5;234m'
        TC_BORDER=$'\033[38;5;240m'
        TC_TXT=$'\033[38;5;255m'
        TC_MUTED=$'\033[38;5;249m'
        TC_ACC=$'\033[38;5;202m'
        TC_ACC_BG=$'\033[48;5;202m'
        TC_INK=$'\033[38;5;16m'
        TC_OK=$'\033[38;5;71m'
        TC_WARN=$'\033[38;5;214m'
        TC_FAIL=$'\033[38;5;203m'
    else
        TUI_COLOR_TIER="16"
        TC_BG=$'\033[40m'
        TC_SURF=$'\033[40m'
        TC_ELEV=$'\033[40m'
        TC_BORDER=$'\033[90m'
        TC_TXT=$'\033[97m'
        TC_MUTED=$'\033[37m'
        TC_ACC=$'\033[1;33m'
        TC_ACC_BG=$'\033[43m'
        TC_INK=$'\033[30m'
        TC_OK=$'\033[1;32m'
        TC_WARN=$'\033[1;33m'
        TC_FAIL=$'\033[1;31m'
    fi
    TC_BOLD=$'\033[1m'
    TC_RST=$'\033[0m'
}

_tui_sync_term_size() {
    _TUI_RESIZED=0
    local sz=""
    sz="$(stty size 2>/dev/null || true)"
    if [[ "$sz" =~ ^([0-9]+)[[:space:]]+([0-9]+)$ ]]; then
        TUI_ROWS="${BASH_REMATCH[1]}"
        TUI_COLS="${BASH_REMATCH[2]}"
    else
        TUI_ROWS="$(tput lines 2>/dev/null || printf '24')"
        TUI_COLS="$(tput cols 2>/dev/null || printf '80')"
    fi
    [[ "$TUI_ROWS" =~ ^[0-9]+$ ]] || TUI_ROWS=24
    [[ "$TUI_COLS" =~ ^[0-9]+$ ]] || TUI_COLS=80
}

_tui_supports_decstbm() {
    if [[ -n "${TUI_FORCE_DECSTBM:-}" ]]; then
        [[ "${TUI_FORCE_DECSTBM}" == "1" ]]
        return $?
    fi
    [[ -t 0 || -t 1 ]] || return 1
    local tm="${TERM:-}"
    case "$tm" in
        ""|dumb|linux) return 1 ;;
    esac
    _tui_sync_term_size
    [[ "$TUI_ROWS" -ge 20 && "$TUI_COLS" -ge 76 ]]
}

_tui_detect_mouse_support() {
    TUI_MOUSE_ENABLED=0
    case "${TUI_MOUSE:-auto}" in
        0|false|no|off) return 0 ;;
        1|true|yes|on)
            [[ -t 0 && -t 1 ]] && TUI_MOUSE_ENABLED=1
            return 0
            ;;
    esac

    [[ -t 0 && -t 1 ]] || return 0
    # Solo habilitar mouse en sesión gráfica (Wayland/X11), nunca en TTY puro ni dumb
    [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] || return 0
    [[ "${XDG_SESSION_TYPE:-}" == "tty" ]] && return 0

    local tm="${TERM:-}"
    case "$tm" in
        ""|dumb|linux|vt*|cons*|ansi) return 0 ;;
        rxvt*) return 0 ;;
    esac

    # GNU screen no garantiza SGR 1006 confiable
    [[ -n "${STY:-}" ]] && return 0

    # Dentro de tmux, habilitar solo si tmux ya tiene mouse activado
    if [[ -n "${TMUX:-}" ]]; then
        if command -v tmux >/dev/null 2>&1 && [[ "$(tmux show-options -gv mouse 2>/dev/null || true)" == "on" ]]; then
            TUI_MOUSE_ENABLED=1
        fi
        return 0
    fi

    # Terminales gráficas con soporte SGR 1006 (?1000h + ?1006h) verificado
    if [[ -n "${KITTY_WINDOW_ID:-}${GHOSTTY_RESOURCES_DIR:-}${ALACRITTY_WINDOW_ID:-}${ALACRITTY_SOCKET:-}${WEZTERM_EXECUTABLE:-}${WEZTERM_PANE:-}${KONSOLE_VERSION:-}${KONSOLE_DBUS_WINDOW:-}${GNOME_TERMINAL_SCREEN:-}${WT_SESSION:-}${XTERM_VERSION:-}" ]]; then
        TUI_MOUSE_ENABLED=1
        return 0
    fi
    if [[ "${VTE_VERSION:-0}" =~ ^[0-9]+$ ]] && [[ "${VTE_VERSION:-0}" -ge 3600 ]]; then
        TUI_MOUSE_ENABLED=1
        return 0
    fi
    case "${TERM_PROGRAM:-}" in
        konsole|WezTerm|vscode|foot|ghostty|Alacritty|kitty|ptyxis|gnome-terminal|xfce4-terminal|rio|Tabby|WarpTerminal)
            TUI_MOUSE_ENABLED=1
            return 0
            ;;
    esac
    case "$tm" in
        xterm-kitty|xterm-ghostty|foot|foot-*|alacritty|alacritty-*|wezterm|wezterm-*|konsole*)
            TUI_MOUSE_ENABLED=1
            return 0
            ;;
        xterm-256color|xterm-direct)
            # En DEs gráficos (KDE, GNOME, Hyprland, XFCE, Sway, etc.) la mayoría de emuladores modernos exportan xterm-256color y soportan SGR 1006
            local de="${XDG_CURRENT_DESKTOP:-${DESKTOP_SESSION:-}}"
            case "${de,,}" in
                *kde*|*plasma*|*gnome*|*hyprland*|*sway*|*xfce*|*cinnamon*|*mate*|*lxqt*|*cosmic*|*niri*|*river*|*budgie*)
                    TUI_MOUSE_ENABLED=1
                    return 0
                    ;;
            esac
            ;;
    esac
}

_tui_enable_mouse() {
    if [[ "${TUI_MOUSE_ENABLED:-0}" -eq 1 && "${_TUI_MOUSE_ACTIVE:-0}" -eq 0 && -t 1 ]]; then
        printf '\033[?1000h\033[?1006h'
        _TUI_MOUSE_ACTIVE=1
    fi
}

_tui_disable_mouse() {
    if [[ "${_TUI_MOUSE_ACTIVE:-0}" -eq 1 && -t 1 ]]; then
        printf '\033[?1006l\033[?1000l'
        _TUI_MOUSE_ACTIVE=0
    fi
}

_tui_enter_alt_screen() {
    if [[ -z "$_TUI_ORIG_STTY" ]]; then
        _TUI_ORIG_STTY="$(stty -g 2>/dev/null || true)"
    fi
    stty -echo 2>/dev/null || true
    _TUI_LAST_SCREEN=""
    _TUI_PREV_ROWS=0
    _TUI_PREV_COLS=0
    if [[ "$_TUI_ALT_ACTIVE" -eq 0 ]]; then
        printf '\033[?1049h\033[?25l'
        _TUI_ALT_ACTIVE=1
    fi
    _tui_enable_mouse
}

_tui_leave_alt_screen() {
    _tui_disable_mouse
    if [[ "${_TUI_IN_SYNC:-0}" -eq 1 ]]; then
        printf '\033[?2026l'
        _TUI_IN_SYNC=0
    fi
    if [[ "$TUI_DECSTBM_ACTIVE" -eq 1 ]]; then
        printf '\033[r'
        TUI_DECSTBM_ACTIVE=0
    fi
    if [[ "$_TUI_ALT_ACTIVE" -eq 1 ]]; then
        printf '\033[0m\033[?25h\033[?1049l'
        _TUI_ALT_ACTIVE=0
    fi
    _TUI_LAST_SCREEN=""
    if [[ -n "$_TUI_ORIG_STTY" ]]; then
        stty "$_TUI_ORIG_STTY" 2>/dev/null || true
        _TUI_ORIG_STTY=""
    else
        stty echo 2>/dev/null || true
    fi
}

_TUI_LOADER_PID=""
_TUI_LOADER_TMP=""

_tui_cleanup() {
    local was_tui="${TUI_ACTIVE:-0}"
    if [[ -n "${_TUI_LOADER_PID:-}" ]]; then
        kill "$_TUI_LOADER_PID" 2>/dev/null || true
        _TUI_LOADER_PID=""
    fi
    if [[ -n "${_TUI_LOADER_TMP:-}" ]]; then
        rm -f "$_TUI_LOADER_TMP" 2>/dev/null || true
        _TUI_LOADER_TMP=""
    fi
    if [[ "$_TUI_ALT_ACTIVE" -eq 1 ]]; then
        printf '\033[0m\033[H\033[2J'
    fi
    _tui_leave_alt_screen
    if [[ "$was_tui" -eq 1 && -t 1 ]]; then
        # Limpiar viewport y scrollback de la terminal al cerrar la TUI (no solo restaurar TTY)
        printf '\033[0m\033[H\033[2J\033[3J\033[?25h'
        TUI_ACTIVE=0
    fi
}

_tui_on_winch() {
    _TUI_RESIZED=1
}

_tui_read_key() {
    local k="" k2="" k3="" k4="" rrc=0
    _TUI_KEY=""
    while true; do
        if [[ "$_TUI_RESIZED" -eq 1 ]]; then
            _TUI_KEY="RESIZE"
            return 0
        fi
        rrc=0
        IFS= read -rsn1 -t 0.25 k || rrc=$?
        if [[ "$_TUI_RESIZED" -eq 1 ]]; then
            _TUI_KEY="RESIZE"
            return 0
        fi
        if [[ "$rrc" -eq 0 ]]; then
            break
        elif [[ "$rrc" -le 128 ]]; then
            _TUI_KEY="QUIT"
            return 0
        fi
    done
    if [[ "$k" == $'\033' ]]; then
        IFS= read -rsn1 -t 0.04 k2 || true
        if [[ -z "$k2" ]]; then
            _TUI_KEY="ESC"
            return 0
        fi
        if [[ "$k2" == "[" || "$k2" == "O" ]]; then
            IFS= read -rsn1 -t 0.04 k3 || true
            if [[ "$k2" == "[" && "$k3" == "<" ]]; then
                local seq="" mc="" mlen=0
                while (( mlen < 24 )); do
                    IFS= read -rsn1 -t 0.04 mc || break
                    mlen=$((mlen + 1))
                    if [[ "$mc" == "M" || "$mc" == "m" ]]; then
                        break
                    fi
                    seq+="$mc"
                done
                if [[ "$mc" == "M" && "$seq" =~ ^([0-9]+)\;([0-9]+)\;([0-9]+)$ ]]; then
                    local mb="${BASH_REMATCH[1]}"
                    _TUI_MOUSE_X="${BASH_REMATCH[2]}"
                    _TUI_MOUSE_Y="${BASH_REMATCH[3]}"
                    if [[ "$mb" -eq 0 ]]; then
                        _TUI_KEY="MOUSE_LEFT"
                    elif [[ "$mb" -eq 64 ]]; then
                        _TUI_KEY="WHEEL_UP"
                    elif [[ "$mb" -eq 65 ]]; then
                        _TUI_KEY="WHEEL_DOWN"
                    else
                        _TUI_KEY="NONE"
                    fi
                else
                    _TUI_KEY="NONE"
                fi
                return 0
            fi
            local csi="$k3" ch="" clen=0
            while [[ -n "$csi" && "$csi" != *[A-Za-z~] && "$clen" -lt 12 ]]; do
                IFS= read -rsn1 -t 0.04 ch || break
                clen=$((clen + 1))
                csi+="$ch"
            done
            case "$csi" in
                A|*"A") _TUI_KEY="UP" ;;
                B|*"B") _TUI_KEY="DOWN" ;;
                C|*"C") _TUI_KEY="RIGHT" ;;
                D|*"D") _TUI_KEY="LEFT" ;;
                H|*"H"|1~|7~) _TUI_KEY="HOME" ;;
                F|*"F"|4~|8~) _TUI_KEY="END" ;;
                5~) _TUI_KEY="PGUP" ;;
                6~) _TUI_KEY="PGDN" ;;
                *)  _TUI_KEY="ESC" ;;
            esac
        else
            _TUI_KEY="ESC"
        fi
        return 0
    fi
    case "$k" in
        ""|$'\n'|$'\r') _TUI_KEY="ENTER" ;;
        " ")            _TUI_KEY="SPACE" ;;
        $'\t')          _TUI_KEY="TAB" ;;
        $'\x7f'|$'\b')  _TUI_KEY="BACKSPACE" ;;
        w|W)            _TUI_KEY="UP" ;;
        s|S)            _TUI_KEY="DOWN" ;;
        a|A)            _TUI_KEY="LEFT" ;;
        d|D)            _TUI_KEY="RIGHT" ;;
        *)              _TUI_KEY="CHAR:$k" ;;
    esac
}

_tui_repeat() {
    local ch="$1" n="$2"
    if [[ "$n" -le 0 ]]; then
        return 0
    fi
    local s=""
    printf -v s '%*s' "$n" ''
    printf '%s' "${s// /$ch}"
}

_tui_trunc() {
    local s="$1" max="$2"
    if [[ "$max" -le 0 ]]; then
        return 0
    fi
    if [[ "${#s}" -gt "$max" ]]; then
        if [[ "$max" -gt 1 ]]; then
            printf '%s…' "${s:0:$((max - 1))}"
        else
            printf '%s' "${s:0:1}"
        fi
    else
        printf '%s' "$s"
    fi
}

_tui_goto() {
    printf '\033[%d;%dH' "$1" "$2"
}

_tui_paint_bg() {
    local screen_id="${1:-${FUNCNAME[1]:-tui}}"
    [[ "$TUI_ROWS" -le 0 || "$TUI_COLS" -le 0 ]] && _tui_sync_term_size
    if [[ "$TUI_COLOR_TIER" != "16" ]]; then
        printf '\033[?2026h'
        _TUI_IN_SYNC=1
    fi
    if [[ "$screen_id" != "$_TUI_LAST_SCREEN" || "$TUI_ROWS" -ne "$_TUI_PREV_ROWS" || "$TUI_COLS" -ne "$_TUI_PREV_COLS" ]]; then
        printf '%s%s\033[H\033[2J' "$TC_BG" "$TC_TXT"
        _TUI_LAST_SCREEN="$screen_id"
        _TUI_PREV_ROWS="$TUI_ROWS"
        _TUI_PREV_COLS="$TUI_COLS"
    else
        printf '%s%s\033[H' "$TC_BG" "$TC_TXT"
    fi
}

_tui_end_frame() {
    if [[ "${_TUI_IN_SYNC:-0}" -eq 1 ]]; then
        printf '\033[?2026l'
        _TUI_IN_SYNC=0
    fi
}

_tui_draw_topbar() {
    local bw="$1" left="$2" top="${3:-2}"
    local badge=""
    if [[ "$TUI_LANG" == "es" ]]; then
        badge="${TC_ACC_BG}${TC_INK}${TC_BOLD} ES ${TC_RST}${TC_SURF}${TC_MUTED}│en ${TC_SURF}"
    else
        badge="${TC_SURF}${TC_MUTED} es│${TC_RST}${TC_ACC_BG}${TC_INK}${TC_BOLD} EN ${TC_SURF}"
    fi
    local brand="CRIPERTOSHELL"
    local beta=" $(_t beta) "
    if [[ "${TEST_MODE:-0}" -eq 1 ]]; then
        beta=" $(_t beta)│TEST "
    fi
    local lhint="$(_t lang_hint): "
    local fill=$(( bw - 15 - ${#brand} - ${#beta} - ${#lhint} ))
    [[ "$fill" -lt 1 ]] && fill=1

    _tui_goto "$top" "$left"
    printf '%s%s┌%s┐%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
    _tui_goto "$((top + 1))" "$left"
    printf '%s%s│%s %s▌%s %s%s%s %s%s%s%s%s%s%s %s│%s' \
        "$TC_SURF" "$TC_BORDER" "$TC_TXT" \
        "$TC_ACC" "$TC_TXT" \
        "$TC_BOLD" "$brand" "$TC_RST$TC_SURF" \
        "$TC_ACC_BG$TC_INK$TC_BOLD" "$beta" "$TC_RST$TC_SURF" \
        "$(_tui_repeat ' ' "$fill")" \
        "$TC_MUTED" "$lhint" \
        "$badge" \
        "$TC_SURF$TC_BORDER" "$TC_RST"
    _tui_goto "$((top + 2))" "$left"
    printf '%s%s└%s┘%s' "$TC_SURF" "$TC_BORDER" "$(_tui_repeat '─' $((bw - 2)))" "$TC_RST"
}

_tui_topbar_lang_hit() {
    local bw="$1" left="$2" top="${3:-2}"
    (( _TUI_MOUSE_Y == top + 1 && _TUI_MOUSE_X >= left + bw - 14 && _TUI_MOUSE_X <= left + bw - 1 ))
}

_tui_draw_footer_bar() {
    local bw="$1" left="$2" text="$3"
    local row=$((TUI_ROWS - 1))
    local inner=$((bw - 2))
    if [[ "${TUI_MOUSE_ENABLED:-0}" -eq 1 ]]; then
        local mtag="  [Click]"
        if (( ${#text} + ${#mtag} <= inner )); then
            text+="$mtag"
        fi
    fi
    local txt="$(_tui_trunc "$text" "$inner")"
    local pad=$((inner - ${#txt}))
    [[ "$pad" -lt 0 ]] && pad=0
    _tui_goto "$row" "$left"
    printf '%s%s %s%s %s' "$TC_ELEV" "$TC_MUTED" "$txt" "$(_tui_repeat ' ' "$pad")" "$TC_RST"
    _tui_end_frame
}

_tui_check_min_size() {
    _tui_sync_term_size
    if [[ "$TUI_COLS" -ge 76 && "$TUI_ROWS" -ge 22 ]]; then
        return 0
    fi
    _tui_paint_bg "small"
    _tui_goto 2 3
    printf '%s%s%s' "$TC_ACC$TC_BOLD" "$(_tui_trunc "$(printf "$(_t small_term)" "$TUI_COLS" "$TUI_ROWS")" $((TUI_COLS - 4)))" "$TC_RST"
    _tui_end_frame
    return 1
}

