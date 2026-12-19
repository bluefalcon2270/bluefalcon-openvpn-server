#!/usr/bin/env bash
# ==============================================================================
# BlueFalcon OpenVPN Server — Unified Installer
# Version: v1.24
# Install Path: /opt/bluefalcon/openvpn
# Global Shortcut: bf-ovpn
# ==============================================================================

set -uo pipefail

readonly OVPN_REPO="https://github.com/bluefalcon2270/bluefalcon-openvpn-server.git"
readonly OVPN_VERSION_URL="https://raw.githubusercontent.com/bluefalcon2270/bluefalcon-openvpn-server/main/VERSION"
readonly INSTALL_DIR="/opt/bluefalcon/openvpn"
readonly BIN_CMD="/usr/local/bin/bf-ovpn"
readonly PANEL_SERVICE="bluefalcon-panel"
readonly FALLBACK_VERSION="v1.24"

readonly GREEN='\033[0;32m'
readonly RED='\033[0;31m'
readonly YELLOW='\033[1;33m'
readonly BOLD_BLUE='\033[1;34m'
readonly CYAN='\033[0;36m'
readonly BOLD='\033[1m'
readonly NC='\033[0m'

has_tty() {
    ( exec 3<>/dev/tty ) 2>/dev/null
}

restore_tty() {
    tput cnorm 2>/dev/null || true
    { stty sane </dev/tty; } 2>/dev/null || true
}
trap restore_tty EXIT
trap 'restore_tty; echo -e "\n${YELLOW}[!] Cancelled.${NC}"; exit 130' INT TERM

if [[ "${EUID}" -ne 0 ]]; then
    echo -e "${RED}[✖] This installer must be run as root (use sudo or log in as root).${NC}"
    exit 1
fi

read_tty() {
    local prompt="$1"
    local __var="$2"
    local input=""
    if has_tty; then
        read -rp "${prompt}" input </dev/tty || true
    else
        read -rp "${prompt}" input || true
    fi
    printf -v "${__var}" '%s' "${input}"
}

fetch_latest_version() {
    local remote=""
    if command -v curl >/dev/null 2>&1; then
        remote="$(curl -fsSL --max-time 6 "${OVPN_VERSION_URL}" 2>/dev/null | tr -d '[:space:]' || true)"
    fi
    echo "${remote:-${FALLBACK_VERSION}}"
}

get_local_version() {
    if [[ -f "${INSTALL_DIR}/VERSION" ]]; then
        tr -d '[:space:]' < "${INSTALL_DIR}/VERSION"
    else
        echo ""
    fi
}

is_valid_ipv4() {
    local ip="$1"
    [[ "${ip}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
    local IFS='.'
    local -a octs=()
    read -ra octs <<< "${ip}"
    local o
    for o in "${octs[@]}"; do
        (( o >= 0 && o <= 255 )) || return 1
    done
    return 0
}

check_ovpn_port_conflict() {
    local proto="$1"
    local port="$2"
    if [[ "${proto}" == "tcp" ]]; then
        if command -v sshd >/dev/null 2>&1; then
            local ssh_p
            ssh_p="$(sshd -T 2>/dev/null | awk '$1=="port"{print $2; exit}' || true)"
            if [[ -n "${ssh_p}" && "${ssh_p}" == "${port}" ]]; then
                echo "Port ${port}/tcp is already in use by SSH."
                return 1
            fi
        fi
        local panel_db=""
        [[ -f /opt/bluefalcon/suite/data/panel.db ]] && panel_db="/opt/bluefalcon/suite/data/panel.db"
        [[ -z "${panel_db}" && -f /opt/bluefalcon/panel/data/panel.db ]] && panel_db="/opt/bluefalcon/panel/data/panel.db"
        if [[ -n "${panel_db}" ]] && command -v python3 >/dev/null 2>&1; then
            local panel_p
            panel_p="$(python3 -c "import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); r=c.execute(\"SELECT value FROM settings WHERE key='panel_port'\").fetchone(); print(r[0] if r else '')" "${panel_db}" 2>/dev/null || true)"
            if [[ -n "${panel_p}" && "${panel_p}" == "${port}" ]]; then
                echo "Port ${port}/tcp is already in use by BlueFalcon Web Panel."
                return 1
            fi
        fi
        if [[ -f /etc/x-ui/x-ui.db ]] && command -v python3 >/dev/null 2>&1; then
            local xui_t
            xui_t="$(python3 -c "import sqlite3,sys; c=sqlite3.connect('/etc/x-ui/x-ui.db'); p=c.execute(\"SELECT value FROM settings WHERE key='webPort'\").fetchone(); i=c.execute('SELECT remark FROM inbounds WHERE enable=1 AND port=?',(int(sys.argv[1]),)).fetchone(); print('1' if ((p and str(p[0])==sys.argv[1]) or i) else '0')" "${port}" 2>/dev/null || echo '0')"
            if [[ "${xui_t}" == "1" ]]; then
                echo "Port ${port}/tcp is already in use by 3X-UI (Xray Server)."
                return 1
            fi
        fi
        if command -v ss >/dev/null 2>&1 && ss -tlnH 2>/dev/null | awk '{print $4}' | grep -qE ":${port}$"; then
            echo "Port ${port}/tcp is already in use by another running service."
            return 1
        fi
    else
        if [[ -f /opt/bluefalcon/wireguard/data/wireguard.db ]] && command -v python3 >/dev/null 2>&1; then
            local wg_p
            wg_p="$(python3 -c "import sqlite3; c=sqlite3.connect('/opt/bluefalcon/wireguard/data/wireguard.db'); r=c.execute('SELECT port, is_installed FROM settings WHERE id=1').fetchone(); print(r[0] if (r and r[1]==1) else '')" 2>/dev/null || true)"
            if [[ -n "${wg_p}" && "${wg_p}" == "${port}" ]]; then
                echo "Port ${port}/udp is already in use by BlueFalcon WireGuard Server."
                return 1
            fi
        fi
        if [[ -f /etc/x-ui/x-ui.db ]] && command -v python3 >/dev/null 2>&1; then
            local xui_u
            xui_u="$(python3 -c "import sqlite3,sys; c=sqlite3.connect('/etc/x-ui/x-ui.db'); i=c.execute('SELECT remark FROM inbounds WHERE enable=1 AND port=?',(int(sys.argv[1]),)).fetchone(); print('1' if i else '0')" "${port}" 2>/dev/null || echo '0')"
            if [[ "${xui_u}" == "1" ]]; then
                echo "Port ${port}/udp is already in use by 3X-UI (Xray Server)."
                return 1
            fi
        fi
        if command -v ss >/dev/null 2>&1 && ss -ulnH 2>/dev/null | awk '{print $4}' | grep -qE ":${port}$"; then
            echo "Port ${port}/udp is already in use by another running service."
            return 1
        fi
    fi
    return 0
}

check_os() {
    if [[ ! -f /etc/os-release ]]; then
        echo -e "${RED}[✖] Cannot detect OS (/etc/os-release missing).${NC}"
        exit 1
    fi
    # shellcheck disable=SC1091
    . /etc/os-release
    if [[ "${ID:-}" == "ubuntu" && ("${VERSION_ID:-}" == "22.04" || "${VERSION_ID:-}" == "24.04") ]] || \
       [[ "${ID:-}" == "debian" && ("${VERSION_ID:-}" == "11" || "${VERSION_ID:-}" == "12" || "${VERSION_ID:-}" == "13") ]]; then
        echo -e "${GREEN}[✔]${NC} ${PRETTY_NAME:-${ID} ${VERSION_ID}}"
    else
        echo -e "${YELLOW}[!] Officially supported: Ubuntu 22.04/24.04 & Debian 11/12/13. Continuing...${NC}"
    fi
}

install_deps() {
    local missing=()
    command -v git >/dev/null 2>&1 || missing+=("git")
    command -v curl >/dev/null 2>&1 || missing+=("curl")
    command -v python3 >/dev/null 2>&1 || missing+=("python3")
    if (( ${#missing[@]} > 0 )); then
        echo -e "${CYAN}[*]${NC} Installing dependencies (${missing[*]})..."
        export DEBIAN_FRONTEND=noninteractive
        apt-get update -y
        apt-get install -y "${missing[@]}"
    else
        echo -e "${GREEN}[✔]${NC} Core dependencies ready (git, curl, python3)."
    fi
}

sync_repo() {
    mkdir -p /opt/bluefalcon
    if [[ -d "${INSTALL_DIR}/.git" ]]; then
        echo -e "${CYAN}[*]${NC} Updating ${INSTALL_DIR}..."
        git -C "${INSTALL_DIR}" remote set-url origin "${OVPN_REPO}" 2>/dev/null || true
        git -C "${INSTALL_DIR}" fetch --all --prune
        git -C "${INSTALL_DIR}" reset --hard origin/main
    else
        [[ -d "${INSTALL_DIR}" ]] && rm -rf "${INSTALL_DIR}"
        echo -e "${CYAN}[*]${NC} Installing to ${INSTALL_DIR}..."
        git clone "${OVPN_REPO}" "${INSTALL_DIR}"
    fi
    mkdir -p "${INSTALL_DIR}/data" "${INSTALL_DIR}/configs"
}

configure_shortcuts_and_panel() {
    chmod +x "${INSTALL_DIR}/install.sh" "${INSTALL_DIR}/cli.sh" "${INSTALL_DIR}/uninstall.sh" \
        "${INSTALL_DIR}/core/setup_server.sh" "${INSTALL_DIR}/core/client_ops.sh"
    ln -sf "${INSTALL_DIR}/cli.sh" "${BIN_CMD}"

    (cd "${INSTALL_DIR}" && python3 -m core.db get is_installed >/dev/null 2>&1) || true

    # Rule 9: Reload unified Web Panel when installed from CLI (Panel Core handles its own reload when BF_FROM_PANEL=1)
    if [[ "${BF_FROM_PANEL:-0}" != "1" ]] && command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet "${PANEL_SERVICE}" 2>/dev/null; then
        echo -e "${CYAN}[*]${NC} Active BlueFalcon Web Panel detected — reloading to mount OpenVPN tab..."
        systemctl restart "${PANEL_SERVICE}" 2>/dev/null || true
    fi
}

launch_cli() {
    if [[ "${BF_NO_LAUNCH:-0}" == "1" || "${BF_NON_INTERACTIVE:-0}" == "1" ]]; then
        return 0
    fi
    if has_tty; then
        exec "${BIN_CMD}" </dev/tty
    fi
}

collect_ovpn_config() {
    local ver="$1"

    # Step 1: Protocol
    clear
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo -e "${BOLD_BLUE}        🦅 BlueFalcon OpenVPN Server (${ver})        ${NC}"
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo ""
    echo -e "  ${CYAN}1.${NC} UDP  (Faster & lower latency — Recommended)"
    echo -e "  ${CYAN}2.${NC} TCP  (Better reliability behind strict firewalls)"
    echo ""
    local p_choice=""
    while true; do
        read_tty "Select OpenVPN Protocol [default: 1]: " p_choice
        case "${p_choice:-1}" in
            1|udp|UDP) CFG_PROTO="udp"; break ;;
            2|tcp|TCP) CFG_PROTO="tcp"; break ;;
            *) echo -e "${RED}[✖] Invalid option. Choose 1 (UDP) or 2 (TCP).${NC}" ;;
        esac
    done

    # Step 2: Port (1-65535)
    clear
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo -e "${BOLD_BLUE}        🦅 BlueFalcon OpenVPN Server (${ver})        ${NC}"
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo ""
    local def_port=""
    def_port="$(python3 -c "import secrets; p=10000+secrets.randbelow(50001); print(p+100 if 51820<=p<=51830 else p)" 2>/dev/null || echo 47891)"
    local port_in="" port_err=""
    while true; do
        read_tty "Enter OpenVPN Port (1-65535) [default: ${def_port}]: " port_in
        port_in="${port_in:-${def_port}}"
        if [[ "${port_in}" =~ ^[0-9]+$ ]] && (( port_in >= 1 && port_in <= 65535 )); then
            if ! port_err="$(check_ovpn_port_conflict "${CFG_PROTO}" "${port_in}")"; then
                echo -e "${RED}[✖] ${port_err} Choose another port.${NC}"
                continue
            fi
            CFG_PORT="${port_in}"
            break
        fi
        echo -e "${RED}[✖] Invalid port. Must be between 1 and 65535.${NC}"
    done

    # Step 3: DNS
    clear
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo -e "${BOLD_BLUE}        🦅 BlueFalcon OpenVPN Server (${ver})        ${NC}"
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo ""
    echo -e "  ${CYAN}1.${NC} Cloudflare  (1.1.1.1 / 1.0.0.1)"
    echo -e "  ${CYAN}2.${NC} Google      (8.8.8.8 / 8.8.4.4)"
    echo -e "  ${CYAN}3.${NC} Quad9       (9.9.9.9 / 149.112.112.112)"
    echo -e "  ${CYAN}4.${NC} OpenDNS     (208.67.222.222 / 208.67.220.220)"
    echo -e "  ${CYAN}5.${NC} AdGuard     (94.140.14.14 / 94.140.15.15)"
    echo -e "  ${CYAN}6.${NC} Custom DNS"
    echo ""
    local d_choice=""
    while true; do
        read_tty "Select DNS [default: 1]: " d_choice
        case "${d_choice:-1}" in
            1) CFG_DNS1="1.1.1.1"; CFG_DNS2="1.0.0.1"; break ;;
            2) CFG_DNS1="8.8.8.8"; CFG_DNS2="8.8.4.4"; break ;;
            3) CFG_DNS1="9.9.9.9"; CFG_DNS2="149.112.112.112"; break ;;
            4) CFG_DNS1="208.67.222.222"; CFG_DNS2="208.67.220.220"; break ;;
            5) CFG_DNS1="94.140.14.14"; CFG_DNS2="94.140.15.15"; break ;;
            6)
                echo ""
                local c1="" c2=""
                while true; do
                    read_tty "Enter Primary DNS IP: " c1
                    if is_valid_ipv4 "${c1}"; then
                        CFG_DNS1="${c1}"
                        break
                    fi
                    echo -e "${RED}[✖] Invalid IPv4 address.${NC}"
                done
                while true; do
                    read_tty "Enter Secondary DNS IP [Enter to skip]: " c2
                    if [[ -z "${c2}" ]]; then
                        CFG_DNS2="None"
                        break
                    elif is_valid_ipv4 "${c2}"; then
                        CFG_DNS2="${c2}"
                        break
                    fi
                    echo -e "${RED}[✖] Invalid IPv4 address (or press Enter to skip).${NC}"
                done
                break
                ;;
            *) echo -e "${RED}[✖] Invalid option. Choose 1–6.${NC}" ;;
        esac
    done

    # Step 4: Connection Limit
    clear
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo -e "${BOLD_BLUE}        🦅 BlueFalcon OpenVPN Server (${ver})        ${NC}"
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo ""
    echo -e "  ${CYAN}1.${NC} Unlimited  (Each user can connect on unlimited devices)"
    echo -e "  ${CYAN}2.${NC} Limited    (Each user can connect on 1 device at a time)"
    echo ""
    local l_choice=""
    while true; do
        read_tty "Select Connection Limit [default: 1]: " l_choice
        case "${l_choice:-1}" in
            1) CFG_LIMIT="unlimited"; break ;;
            2) CFG_LIMIT="1"; break ;;
            *) echo -e "${RED}[✖] Invalid option. Choose 1 or 2.${NC}" ;;
        esac
    done
}

main() {
    local latest_ver local_ver is_installed=0
    CFG_PROTO="" CFG_PORT="" CFG_DNS1="" CFG_DNS2="" CFG_LIMIT=""
    latest_ver="$(fetch_latest_version)"
    local_ver="$(get_local_version)"
    if [[ -d "${INSTALL_DIR}/.git" && -x "${INSTALL_DIR}/cli.sh" ]]; then
        is_installed=1
    fi

    # Non-interactive path (Web Panel + Store / Update Components)
    if [[ "${BF_NON_INTERACTIVE:-0}" == "1" ]] || ! has_tty; then
        check_os
        install_deps
        sync_repo
        configure_shortcuts_and_panel
        if [[ "${is_installed}" -eq 1 ]] && command -v crontab >/dev/null 2>&1; then
            (crontab -l 2>/dev/null | grep -v "bluefalcon/openvpn" || true; \
             echo "* * * * * cd ${INSTALL_DIR} && python3 -m core.expiry >/dev/null 2>&1") | crontab - || true
        fi
        if [[ "${BF_AUTO_SETUP:-0}" == "1" ]]; then
            echo ""
            bash "${INSTALL_DIR}/core/setup_server.sh" \
                "${BF_OVPN_PROTO:-udp}" \
                "${BF_OVPN_PORT:-1194}" \
                "${BF_OVPN_DNS1:-1.1.1.1}" \
                "${BF_OVPN_DNS2:-1.0.0.1}" \
                "${BF_OVPN_LIMIT:-unlimited}" || return $?

            if [[ "${BF_BULK_USERS:-0}" == "1" ]]; then
                local b_prefix="${BF_BULK_PREFIX:-User}"
                local b_pass="${BF_BULK_PASS:-123456}"
                local b_days="${BF_BULK_DAYS:-30}"
                local b_count="${BF_BULK_COUNT:-5}"
                local b_gb="${BF_BULK_DATA_GB:-0}"
                echo ""
                echo -e "${CYAN}[*]${NC} Creating ${b_count} initial OpenVPN user(s) (${b_prefix}1..${b_prefix}${b_count}, ${b_days}d, ${b_gb} GB)..."
                local i uname created
                for (( i = 1; i <= b_count; i++ )); do
                    uname="${b_prefix}${i}"
                    created="$(cd "${INSTALL_DIR}" && python3 -c "
import sys
from core.db import add_client, get_client
u, p, d, g = sys.argv[1], sys.argv[2], int(sys.argv[3]), float(sys.argv[4])
if get_client(u):
    print('exists')
else:
    c = add_client(u, p, exp_days=d, data_limit_gb=g)
    print(c['system_name'])
" "${uname}" "${b_pass}" "${b_days}" "${b_gb}")" || continue
                    if [[ "${created}" == "exists" ]]; then
                        echo -e "  ${YELLOW}[!]${NC} Skipped '${uname}' (already exists)."
                    else
                        bash "${INSTALL_DIR}/core/client_ops.sh" build_client "${created}" "${b_pass}" || true
                    fi
                done
            fi
        fi
        echo -e "${GREEN}[✔]${NC} BlueFalcon OpenVPN Server ($(get_local_version)) ready. Command: ${CYAN}bf-ovpn${NC}"
        return 0
    fi

    if [[ "${is_installed}" -eq 1 ]]; then
        # Case 1C: Already on latest version -> open Main Menu directly
        if [[ -n "${local_ver}" && "${local_ver}" == "${latest_ver}" ]]; then
            configure_shortcuts_and_panel
            launch_cli
            return 0
        fi

        # Case 1B: Newer version available
        clear
        echo -e "${BOLD_BLUE}==================================================${NC}"
        echo -e "${BOLD_BLUE}        🦅 BlueFalcon OpenVPN Server (${local_ver:-unknown})        ${NC}"
        echo -e "${BOLD_BLUE}==================================================${NC}"
        echo ""
        echo -e "  Status          : ${GREEN}Already installed${NC}"
        echo -e "  Current Version : ${BOLD}${local_ver:-unknown}${NC}"
        echo -e "  Latest Version  : ${CYAN}${BOLD}${latest_ver}${NC}"
        echo ""

        local upd=""
        read_tty "Update BlueFalcon OpenVPN Server to ${latest_ver}? [Y/n]: " upd
        case "${upd:-Y}" in
            [Nn]*)
                launch_cli
                return 0
                ;;
        esac
    else
        # Case 1A: Fresh unified install (CLI + OpenVPN server)
        clear
        echo -e "${BOLD_BLUE}==================================================${NC}"
        echo -e "${BOLD_BLUE}        🦅 BlueFalcon OpenVPN Server (${latest_ver})        ${NC}"
        echo -e "${BOLD_BLUE}==================================================${NC}"
        echo ""
        echo -e "  Dual-Stack OpenVPN Server & User Manager"
        echo -e "  Command : ${CYAN}bf-ovpn${NC}"
        echo -e "  Path    : ${INSTALL_DIR}"
        echo ""

        local ans=""
        read_tty "Install BlueFalcon OpenVPN Server (${latest_ver})? [Y/n]: " ans
        case "${ans:-Y}" in
            [Nn]*)
                echo -e "\nCancelled."
                exit 0
                ;;
        esac

        collect_ovpn_config "${latest_ver}"
    fi

    echo ""
    check_os
    install_deps
    sync_repo
    configure_shortcuts_and_panel

    # Fresh interactive install deploys OpenVPN server immediately
    if [[ "${is_installed}" -eq 0 && -n "${CFG_PROTO}" ]]; then
        echo ""
        bash "${INSTALL_DIR}/core/setup_server.sh" "${CFG_PROTO}" "${CFG_PORT}" "${CFG_DNS1}" "${CFG_DNS2}" "${CFG_LIMIT}" || true
    fi

    echo -e "\n${GREEN}[✔]${NC} BlueFalcon OpenVPN Server ($(get_local_version)) ready! Use '${CYAN}bf-ovpn${NC}' anytime."
    sleep 1
    launch_cli
}

main "$@"
