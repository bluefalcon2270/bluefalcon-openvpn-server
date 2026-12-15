#!/usr/bin/env bash
# ==============================================================================
# BlueFalcon Server OpenVPN — Standalone CLI (bf-ovpn)
# Version: v1.2
# Install Path: /opt/bluefalcon/openvpn
# Global Shortcut: bf-ovpn
# ==============================================================================

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
readonly SCRIPT_DIR
readonly INSTALL_DIR="/opt/bluefalcon/openvpn"
readonly PANEL_INSTALLER_URL="https://raw.githubusercontent.com/bluefalcon2270/bluefalcon-server-panel/main/install.sh"

if [[ -f "${SCRIPT_DIR}/VERSION" ]]; then
    OVPN_VERSION="$(tr -d '[:space:]' < "${SCRIPT_DIR}/VERSION")"
else
    OVPN_VERSION="v1.2"
fi
readonly OVPN_VERSION

readonly GREEN='\033[0;32m'
readonly RED='\033[0;31m'
readonly YELLOW='\033[1;33m'
readonly BOLD_BLUE='\033[1;34m'
readonly CYAN='\033[0;36m'
readonly DIM='\033[2m'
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
trap 'restore_tty; echo -e "\n${YELLOW}[!] Interrupted.${NC}\n"; exit 130' INT TERM

require_root() {
    if [[ "${EUID}" -ne 0 ]]; then
        echo -e "${RED}[✖] Error: bf-ovpn requires root privileges. Run with sudo or as root.${NC}"
        exit 1
    fi
}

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

pause_prompt() {
    restore_tty
    echo ""
    if has_tty; then
        read -n 1 -s -r -p "Press any key to continue..." </dev/tty || true
    else
        read -n 1 -s -r -p "Press any key to continue..." || true
    fi
    echo ""
}

db_get() {
    local key="$1"
    (cd "${SCRIPT_DIR}" && python3 -m core.db get "${key}" 2>/dev/null) || echo ""
}

is_engine_installed() {
    [[ "$(db_get is_installed)" == "1" ]] && [[ -f /etc/openvpn/server/server.conf ]]
}

is_service_active() {
    command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet openvpn-server@server 2>/dev/null
}

print_status_summary() {
    if is_engine_installed; then
        local proto port limit st_out
        proto="$(db_get protocol)"
        port="$(db_get port)"
        limit="$(db_get conn_limit)"
        if is_service_active; then
            st_out="${GREEN}● Running${NC}"
        else
            st_out="${RED}○ Stopped${NC}"
        fi
        echo -e "  Engine Status : ${st_out}"
        echo -e "  Protocol/Port : ${BOLD}${proto^^} / ${port}${NC}  (Max Users: ${limit})"
    else
        echo -e "  Engine Status : ${YELLOW}○ Not Installed${NC}"
    fi
}

cli_install_engine() {
    echo ""
    echo -e "${BOLD_BLUE}--- Deploy OpenVPN Server ---${NC}"
    local proto="" port="" dns1="" dns2="" limit=""
    read_tty "Protocol [udp/tcp] (default udp): " proto
    proto="${proto:-udp}"
    read_tty "Port [1-65535] (default 1194): " port
    port="${port:-1194}"
    read_tty "Primary DNS (default 1.1.1.1): " dns1
    dns1="${dns1:-1.1.1.1}"
    read_tty "Secondary DNS (default 8.8.8.8): " dns2
    dns2="${dns2:-8.8.8.8}"
    read_tty "Concurrent users per client [unlimited/1] (default unlimited): " limit
    limit="${limit:-unlimited}"

    echo ""
    bash "${SCRIPT_DIR}/core/setup_server.sh" "${proto}" "${port}" "${dns1}" "${dns2}" "${limit}"
    pause_prompt
}

cli_add_client() {
    if ! is_engine_installed; then
        echo -e "\n${RED}[✖] OpenVPN server is not installed yet. Run Option 1 first.${NC}"
        pause_prompt
        return
    fi
    echo ""
    local name="" pass="" exp=""
    read_tty "Client Username: " name
    read_tty "Client Password: " pass
    read_tty "Expiry Days (0 = Unlimited): " exp
    exp="${exp:-0}"

    if [[ -z "${name}" || -z "${pass}" ]]; then
        echo -e "${RED}[✖] Username and password are required.${NC}"
        pause_prompt
        return
    fi

    local sys_name
    sys_name="$(cd "${SCRIPT_DIR}" && python3 -c "
import sys
from core.db import add_client
c = add_client(sys.argv[1], sys.argv[2], int(sys.argv[3]))
print(c['system_name'])
" "${name}" "${pass}" "${exp}")" || {
        echo -e "${RED}[✖] Failed to create client record.${NC}"
        pause_prompt
        return
    }

    bash "${SCRIPT_DIR}/core/client_ops.sh" build_client "${sys_name}" "${pass}"
    echo -e "${GREEN}[✔]${NC} Client '${name}' created."
    echo -e "    Profile path: ${CYAN}${SCRIPT_DIR}/configs/${sys_name}.ovpn${NC}"
    pause_prompt
}

cli_manage_clients() {
    if ! is_engine_installed; then
        echo -e "\n${RED}[✖] OpenVPN server is not installed yet.${NC}"
        pause_prompt
        return
    fi

    while true; do
        clear
        echo -e "${BOLD_BLUE}==============================================================${NC}"
        echo -e "${BOLD_BLUE}                    OpenVPN Clients                           ${NC}"
        echo -e "${BOLD_BLUE}==============================================================${NC}"
        echo ""
        (cd "${SCRIPT_DIR}" && python3 -c "
from core.db import list_clients
clients = list_clients()
if not clients:
    print('  No clients created yet.')
else:
    print(f'  {\"#\":<3} {\"Client\":<18} {\"Status\":<10} {\"Config\"}')
    print('  ' + '-' * 56)
    for i, c in enumerate(clients, 1):
        print(f'  {i:<3} {c[\"system_name\"]:<18} {c[\"status\"]:<10} /opt/bluefalcon/openvpn/configs/{c[\"system_name\"]}.ovpn')
")
        echo ""
        echo -e "  ${CYAN}1.${NC} Pause / Resume a Client"
        echo -e "  ${CYAN}2.${NC} Revoke & Delete a Client"
        echo -e "  ${CYAN}0.${NC} Back"
        echo ""
        local sub=""
        read_tty "Select option: " sub
        case "${sub}" in
            1)
                local target=""
                read_tty "Enter client system name to toggle: " target
                if [[ -n "${target}" ]]; then
                    (cd "${SCRIPT_DIR}" && python3 -c "
import sys
from core.db import toggle_client_status
from core.service import kill_live_client
st = toggle_client_status(sys.argv[1])
if st == 'paused':
    kill_live_client(sys.argv[1])
print('Status updated to:', st)
" "${target}") || echo -e "${RED}[✖] Client not found.${NC}"
                fi
                pause_prompt
                ;;
            2)
                local target=""
                read_tty "Enter client system name to revoke: " target
                if [[ -n "${target}" ]]; then
                    (cd "${SCRIPT_DIR}" && python3 -c "
import sys
from core.service import kill_live_client
kill_live_client(sys.argv[1])
" "${target}") || true
                    bash "${SCRIPT_DIR}/core/client_ops.sh" revoke_cert "${target}"
                    (cd "${SCRIPT_DIR}" && python3 -c "
import sys
from core.db import delete_client
delete_client(sys.argv[1])
" "${target}") || true
                fi
                pause_prompt
                ;;
            0|"") return ;;
            *) echo -e "\n${RED}[✖] Invalid option.${NC}"; sleep 1 ;;
        esac
    done
}

# Rule 9: Lightweight Web Panel delegation
menu_web_panel() {
    if command -v bf-panel >/dev/null 2>&1; then
        if has_tty; then
            bf-panel </dev/tty
        else
            bf-panel
        fi
        restore_tty
        return
    fi

    echo ""
    echo -e "${YELLOW}[i] The unified BlueFalcon Web Panel (bf-panel) is not installed yet.${NC}"
    local ans=""
    read_tty "Install BlueFalcon Server Panel now? [Y/n]: " ans
    case "${ans:-Y}" in
        [Nn]*) return ;;
        *)
            local tmp
            tmp="$(mktemp /tmp/bf-panel-XXXXXX.sh)"
            if curl -fsSL --max-time 20 "${PANEL_INSTALLER_URL}" -o "${tmp}"; then
                chmod +x "${tmp}"
                if has_tty; then
                    bash "${tmp}" </dev/tty
                else
                    bash "${tmp}"
                fi
                rm -f "${tmp}"
                restore_tty
            else
                rm -f "${tmp}"
                echo -e "${RED}[✖] Failed to download Web Panel installer.${NC}"
                pause_prompt
            fi
            ;;
    esac
}

show_help() {
    echo "BlueFalcon Server OpenVPN CLI (${OVPN_VERSION})"
    echo ""
    echo "Usage: bf-ovpn [command]"
    echo ""
    echo "Commands:"
    echo "  (no args)   Open interactive OpenVPN management menu"
    echo "  status      Show OpenVPN engine status & config summary"
    echo "  version     Show installed version"
    echo "  help        Show this help message"
}

show_main_menu() {
    clear
    echo -e "${BOLD_BLUE}==============================================================${NC}"
    echo -e "${BOLD_BLUE}         🦅 BlueFalcon Server OpenVPN (${OVPN_VERSION})          ${NC}"
    echo -e "${BOLD_BLUE}==============================================================${NC}"
    echo ""
    print_status_summary
    echo ""
    echo -e "  ${DIM}--------------------------------------------------------------${NC}"
    echo -e "  ${CYAN}1.${NC} Install / Reconfigure OpenVPN Server"
    echo -e "  ${CYAN}2.${NC} Add Client"
    echo -e "  ${CYAN}3.${NC} Manage Clients (List / Pause / Revoke)"
    echo -e "  ${CYAN}4.${NC} Restart OpenVPN Service"
    echo -e "  ${CYAN}5.${NC} Remove OpenVPN Server Engine"
    echo -e "  ${DIM}--------------------------------------------------------------${NC}"
    echo -e "  ${CYAN}6.${NC} Web Panel (${CYAN}bf-panel${NC})"
    echo -e "  ${CYAN}7.${NC} Update Server OpenVPN"
    echo -e "  ${CYAN}8.${NC} Uninstall Server OpenVPN"
    echo -e "  ${CYAN}0.${NC} Exit"
    echo ""
}

main() {
    case "${1:-}" in
        version|-v|--version)
            echo "BlueFalcon Server OpenVPN ${OVPN_VERSION}"
            exit 0
            ;;
        help|-h|--help)
            show_help
            exit 0
            ;;
        status)
            echo ""
            echo -e "${BOLD_BLUE}BlueFalcon Server OpenVPN (${OVPN_VERSION}) — Status${NC}"
            echo ""
            print_status_summary
            echo ""
            exit 0
            ;;
        "") ;;
        *)
            echo -e "${RED}[✖] Unknown command: $1${NC}"
            show_help
            exit 1
            ;;
    esac

    require_root

    while true; do
        show_main_menu
        local choice=""
        read_tty "Select option [0-8]: " choice
        case "${choice}" in
            1) cli_install_engine ;;
            2) cli_add_client ;;
            3) cli_manage_clients ;;
            4)
                systemctl restart openvpn-server@server 2>/dev/null || true
                echo -e "\n${GREEN}[✔]${NC} OpenVPN service restarted."
                pause_prompt
                ;;
            5)
                local c=""
                read_tty "Remove OpenVPN server, PKI, and all client configs? [y/N]: " c
                case "${c}" in
                    [Yy]|[Yy][Ee][Ss]) bash "${SCRIPT_DIR}/core/client_ops.sh" purge_engine ;;
                    *) echo -e "${CYAN}[i]${NC} Cancelled." ;;
                esac
                pause_prompt
                ;;
            6) menu_web_panel ;;
            7)
                echo ""
                BF_NO_LAUNCH=1 BF_NON_INTERACTIVE=1 bash "${INSTALL_DIR}/install.sh"
                pause_prompt
                ;;
            8)
                if [[ -x "${INSTALL_DIR}/uninstall.sh" ]]; then
                    if has_tty; then
                        bash "${INSTALL_DIR}/uninstall.sh" </dev/tty
                    else
                        bash "${INSTALL_DIR}/uninstall.sh"
                    fi
                    [[ ! -d "${INSTALL_DIR}" ]] && exit 0
                else
                    echo -e "${RED}[✖] Uninstaller not found.${NC}"
                    pause_prompt
                fi
                ;;
            0)
                echo -e "\n${GREEN}[✔]${NC} Exiting bf-ovpn.\n"
                exit 0
                ;;
            *)
                echo -e "\n${RED}[✖] Invalid option.${NC}"
                sleep 1
                ;;
        esac
    done
}

main "$@"
