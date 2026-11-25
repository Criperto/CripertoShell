#!/usr/bin/env bash
# CripertoOS lib/distro — Validación non-root y detección Arch Linux (sourced by setup.sh)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Este módulo debe cargarse desde setup.sh." >&2
    exit 1
fi

_assert_non_root() {
    if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
        printf "\n  ${C_RED}[ERROR]${C_RST} No ejecutes %s con sudo ni como root.\n" "$(basename "$0")" >&2
        printf "  Ejecutalo como tu usuario normal: ./%s\n" "$(basename "$0")" >&2
        printf "  (El instalador pedirá sudo o pkexec solo cuando sea necesario.)\n\n" >&2
        exit 1
    fi
}

# ── Validación de distribución basada en Arch (/etc/os-release) ───────────────
_detect_distro_info() {
    local os_rel="${OS_RELEASE_FILE:-/etc/os-release}"
    DISTRO_PRETTY="Desconocida"
    DISTRO_ID=""
    DISTRO_ID_LIKE=""
    DISTRO_IS_ARCH=0

    [[ -r "$os_rel" ]] || return 1

    local pname="" name="" id_val="" id_like_val=""
    local line k v
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" || "$line" == \#* || "$line" != *=* ]] && continue
        k="${line%%=*}"
        v="${line#*=}"
        v="${v%$'\r'}"
        if [[ "$v" == \"*\" && "$v" == *\" ]]; then
            v="${v:1:${#v}-2}"
        elif [[ "$v" == \'*\' && "$v" == *\' ]]; then
            v="${v:1:${#v}-2}"
        fi
        case "$k" in
            PRETTY_NAME) pname="$v" ;;
            NAME)        name="$v" ;;
            ID)          id_val="${v,,}" ;;
            ID_LIKE)     id_like_val="${v,,}" ;;
        esac
    done < "$os_rel"

    DISTRO_ID="$id_val"
    DISTRO_ID_LIKE="$id_like_val"
    DISTRO_PRETTY="${pname:-${name:-${id_val:-Desconocida}}}"

    case " $id_val $id_like_val " in
        *" arch "*|*" archlinux "*|*" archarm "*|*" arch32 "*)
            DISTRO_IS_ARCH=1
            return 0
            ;;
    esac
    case "$id_val" in
        arch|archlinux|archarm|arch32|cachyos|endeavouros|manjaro|manjaro-arm|garuda|artix|arcolinux|archcraft|rebornos|parabola|hyperbola|archbang|blackarch|xerolinux|blendos)
            DISTRO_IS_ARCH=1
            return 0
            ;;
    esac
    return 1
}

_assert_arch_distro() {
    if _detect_distro_info; then
        return 0
    fi
    printf "\n  ${C_RED}[ERROR]${C_RST} Distribución no compatible: %s\n" "$DISTRO_PRETTY" >&2
    printf "  Verificado en %s → ID=%s%s\n" \
        "${OS_RELEASE_FILE:-/etc/os-release}" \
        "${DISTRO_ID:-desconocido}" \
        "${DISTRO_ID_LIKE:+, ID_LIKE=$DISTRO_ID_LIKE}" >&2
    printf "  CripertoOS requiere Arch Linux o una distribución basada en Arch (pacman).\n" >&2
    printf "  Instalación cancelada.\n\n" >&2
    return 1
}
