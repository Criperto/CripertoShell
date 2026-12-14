#!/usr/bin/env bash
# CripertoOS lib/priv — Elevación silenciosa automática de privilegios (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_detect_sudo_askpass() {
    [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] || return 1
    command -v sudo >/dev/null 2>&1 || return 1

    if [[ -n "${SUDO_ASKPASS:-}" && -x "${SUDO_ASKPASS:-}" ]]; then
        return 0
    fi

    local sudo_conf="${SUDO_CONF_FILE:-/etc/sudo.conf}"
    if [[ -r "$sudo_conf" ]]; then
        local conf_ap=""
        conf_ap="$(awk '/^[[:space:]]*Path[[:space:]]+askpass[[:space:]]+/ { print $3; exit }' "$sudo_conf" 2>/dev/null || true)"
        if [[ -n "$conf_ap" && -x "$conf_ap" ]]; then
            export SUDO_ASKPASS="$conf_ap"
            return 0
        fi
    fi

    local cand resolved=""
    for cand in \
        ksshaskpass \
        /usr/lib/ssh/ksshaskpass \
        /usr/bin/ksshaskpass \
        cosmic-askpass \
        gnome-ssh-askpass \
        /usr/lib/seahorse/ssh-askpass \
        /usr/lib/openssh/gnome-ssh-askpass \
        lxqt-openssh-askpass \
        x11-ssh-askpass \
        /usr/lib/ssh/x11-ssh-askpass \
        ssh-askpass \
        /usr/lib/ssh/ssh-askpass
    do
        if [[ "$cand" == /* ]]; then
            [[ -x "$cand" ]] && resolved="$cand"
        else
            resolved="$(command -v "$cand" 2>/dev/null || true)"
        fi
        if [[ -n "$resolved" && -x "$resolved" ]]; then
            export SUDO_ASKPASS="$resolved"
            return 0
        fi
    done

    # Fallback gráfico liviano cuando kdialog / zenity / yad están instalados
    if [[ -n "${SUDO_ASKPASS_TMP:-}" && -x "${SUDO_ASKPASS_TMP:-}" ]]; then
        export SUDO_ASKPASS="$SUDO_ASKPASS_TMP"
        return 0
    fi
    local gui_tool="" gui_bin=""
    for gui_tool in kdialog zenity yad; do
        gui_bin="$(command -v "$gui_tool" 2>/dev/null || true)"
        if [[ -n "$gui_bin" && -x "$gui_bin" ]]; then
            local wrapper=""
            wrapper="$(mktemp /tmp/criperto-askpass.XXXXXX 2>/dev/null || true)"
            if [[ -n "$wrapper" ]]; then
                local ap_prompt
                ap_prompt="$(_m "Contraseña de administrador (sudo):" "Administrator password (sudo):")"
                case "$gui_tool" in
                    kdialog)
                        printf '#!/usr/bin/env bash\nexec %q --password "${1:-%s}" --title "CripertoOS"\n' "$gui_bin" "$ap_prompt" > "$wrapper"
                        ;;
                    zenity)
                        printf '#!/usr/bin/env bash\nexec %q --password --title="CripertoOS"\n' "$gui_bin" > "$wrapper"
                        ;;
                    yad)
                        printf '#!/usr/bin/env bash\nexec %q --entry --hide-text --title="CripertoOS" --text="${1:-%s}"\n' "$gui_bin" "$ap_prompt" > "$wrapper"
                        ;;
                esac
                chmod 700 "$wrapper"
                SUDO_ASKPASS_TMP="$wrapper"
                export SUDO_ASKPASS="$wrapper"
                _register_cleanup_traps
                return 0
            fi
        fi
    done
    return 1
}

_user_can_sudo() {
    command -v sudo >/dev/null 2>&1 || return 1
    if sudo -n true 2>/dev/null; then
        return 0
    fi
    if ! id -Gn 2>/dev/null | tr ' ' '\n' | grep -qxE 'wheel|sudo|admin'; then
        local out
        out="$(LC_ALL=C sudo -n -l 2>&1 || true)"
        if [[ "$out" == *"may not run sudo"* || "$out" == *"not in the sudoers"* ]]; then
            return 1
        fi
    fi
    return 0
}

_stop_sudo_keepalive() {
    if [[ -n "${SUDO_KEEPALIVE_PID:-}" ]]; then
        kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
        SUDO_KEEPALIVE_PID=""
    fi
}

_stop_caffeine_inhibit() {
    if [[ -n "${CAFFEINE_INHIBIT_PID:-}" ]]; then
        pkill -TERM -P "$CAFFEINE_INHIBIT_PID" 2>/dev/null || true
        kill "$CAFFEINE_INHIBIT_PID" 2>/dev/null || true
        CAFFEINE_INHIBIT_PID=""
    fi
    CAFFEINE_ACTIVE=0
}

_start_caffeine_inhibit() {
    if [[ "${NO_CAFFEINE:-0}" -eq 1 || "${TEST_MODE:-0}" -eq 1 || "${CHECK_ONLY:-0}" -eq 1 ]]; then
        return 0
    fi
    if [[ -n "${CAFFEINE_INHIBIT_PID:-}" ]] && kill -0 "$CAFFEINE_INHIBIT_PID" 2>/dev/null; then
        return 0
    fi
    command -v systemd-inhibit >/dev/null 2>&1 || return 0

    local what="" pid=""
    local watch_cmd='
        parent_pid="$1"
        has_ss=0
        if [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]] && command -v gdbus >/dev/null 2>&1; then
            has_ss=1
        fi
        tick=0
        while kill -0 "$parent_pid" 2>/dev/null; do
            if [[ "$has_ss" -eq 1 && $((tick % 20)) -eq 0 ]]; then
                timeout 2 gdbus call --session \
                    --dest org.freedesktop.ScreenSaver \
                    --object-path /org/freedesktop/ScreenSaver \
                    --method org.freedesktop.ScreenSaver.SimulateUserActivity >/dev/null 2>&1 || true
            fi
            tick=$((tick + 1))
            sleep 2
        done
    '

    for what in "idle:sleep:handle-lid-switch" "idle:sleep"; do
        systemd-inhibit \
            --what="$what" \
            --who="CripertoOS" \
            --why="$(_m "Instalación de CripertoOS en curso" "CripertoOS installation in progress")" \
            --mode=block \
            bash -c "$watch_cmd" _ "$$" >/dev/null 2>&1 &
        pid=$!
        sleep 0.15
        if kill -0 "$pid" 2>/dev/null; then
            CAFFEINE_INHIBIT_PID="$pid"
            CAFFEINE_ACTIVE=1
            CAFFEINE_BACKEND="systemd-inhibit ($what)"
            _register_cleanup_traps
            return 0
        fi
    done
    return 0
}

declare -a _TEMP_PATHS=()

_register_temp_path() {
    local p="${1:-}"
    [[ -n "$p" ]] && _TEMP_PATHS+=("$p")
}

_cleanup_on_exit() {
    _stop_sudo_keepalive
    _stop_caffeine_inhibit
    if [[ -n "${SUDO_ASKPASS_TMP:-}" ]]; then
        rm -f "$SUDO_ASKPASS_TMP" 2>/dev/null || true
        SUDO_ASKPASS_TMP=""
    fi
    if [[ "${#_TEMP_PATHS[@]}" -gt 0 ]]; then
        local tp
        for tp in "${_TEMP_PATHS[@]}"; do
            [[ -n "$tp" ]] && rm -rf "$tp" 2>/dev/null || true
        done
        _TEMP_PATHS=()
    fi
    if declare -F _tui_cleanup >/dev/null 2>&1; then
        _tui_cleanup
    fi
}

_register_cleanup_traps() {
    trap _cleanup_on_exit EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
}

_start_sudo_keepalive() {
    if [[ -n "${SUDO_KEEPALIVE_PID:-}" ]] && kill -0 "$SUDO_KEEPALIVE_PID" 2>/dev/null; then
        return 0
    fi
    (
        while kill -0 "$$" 2>/dev/null; do
            sudo -n true 2>/dev/null || break
            sleep 50
        done
    ) >/dev/null 2>&1 &
    SUDO_KEEPALIVE_PID=$!
    _register_cleanup_traps
}

_init_privilege_escalation() {
    if [[ -n "${PRIV_MODE:-}" ]]; then
        return 0
    fi

    if _user_can_sudo; then
        if _detect_sudo_askpass && sudo -A -v 2>/dev/null; then
            PRIV_MODE="sudo-askpass"
            _start_sudo_keepalive
            return 0
        fi
        if sudo -v; then
            PRIV_MODE="sudo"
            _start_sudo_keepalive
            return 0
        fi
    fi

    if command -v pkexec >/dev/null 2>&1; then
        PRIV_MODE="pkexec"
        return 0
    fi

    log_fail "$(_m "No se encontró sudo ni pkexec para elevar privilegios" "Neither sudo nor pkexec found for privilege escalation")"
    return 1
}

_sudo() {
    _init_privilege_escalation || return 1
    case "$PRIV_MODE" in
        pkexec)       pkexec "$@" ;;
        sudo-askpass) sudo -A "$@" ;;
        *)            sudo "$@" ;;
    esac
}

_paru_exec() {
    _init_privilege_escalation || return 1
    if command -v paru >/dev/null 2>&1; then
        case "$PRIV_MODE" in
            pkexec)       paru --sudo pkexec "$@" ;;
            sudo-askpass) paru --sudo sudo --sudoflags -A --sudoloop "$@" ;;
            *)            paru --sudoloop "$@" ;;
        esac
    elif command -v yay >/dev/null 2>&1; then
        local -a yay_args=()
        local a
        for a in "$@"; do
            [[ "$a" == "--skipreview" || "$a" == "--noprovides" ]] && continue
            yay_args+=("$a")
        done
        case "$PRIV_MODE" in
            pkexec)       yay --sudo pkexec --answerdiff None --answerclean None "${yay_args[@]}" ;;
            sudo-askpass) yay --sudo sudo --sudoflags -A --sudoloop --answerdiff None --answerclean None "${yay_args[@]}" ;;
            *)            yay --sudoloop --answerdiff None --answerclean None "${yay_args[@]}" ;;
        esac
    else
        return 1
    fi
}
