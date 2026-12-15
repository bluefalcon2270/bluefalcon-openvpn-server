#!/usr/bin/env bash
# ==============================================================================
# BlueFalcon Server OpenVPN — Standalone CLI (bf-ovpn)
# Version: v1.6
# Install Path: /opt/bluefalcon/openvpn
# Global Shortcut: bf-ovpn
# ==============================================================================

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
readonly SCRIPT_DIR
readonly INSTALL_DIR="/opt/bluefalcon/openvpn"
readonly OVPN_VERSION_URL="https://raw.githubusercontent.com/bluefalcon2270/bluefalcon-server-openvpn/main/VERSION"

if [[ -f "${SCRIPT_DIR}/VERSION" ]]; then
    OVPN_VERSION="$(tr -d '[:space:]' < "${SCRIPT_DIR}/VERSION")"
else
    OVPN_VERSION="v1.6"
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

# --- TTY Safety & Context-Aware Ctrl+C Handling (Rule 11) ---
IN_ACTION=0
ACTION_CANCELLED=0

has_tty() {
    ( exec 3<>/dev/tty ) 2>/dev/null
}

restore_tty() {
    tput cnorm 2>/dev/null || true
    { stty sane </dev/tty; } 2>/dev/null || true
}

handle_sigint() {
    restore_tty
    if [[ "${IN_ACTION}" -eq 1 ]]; then
        ACTION_CANCELLED=1
        echo ""
    else
        echo -e "\n${YELLOW}[!] Cancelled.${NC}\n"
        exit 130
    fi
}

trap restore_tty EXIT
trap handle_sigint INT
trap 'restore_tty; exit 143' TERM

require_root() {
    if [[ "${EUID}" -ne 0 ]]; then
        echo -e "${RED}[✖] Error: bf-ovpn requires root privileges. Run with sudo or as root.${NC}"
        exit 1
    fi
}

# Returns 130 if Ctrl+C was pressed during prompt (so sub-actions return cleanly to menu)
read_tty() {
    local prompt="$1"
    local __var="$2"
    local input=""
    local rc=0
    ACTION_CANCELLED=0
    if has_tty; then
        read -rp "${prompt}" input </dev/tty || rc=$?
    else
        read -rp "${prompt}" input || rc=$?
    fi
    if [[ "${ACTION_CANCELLED}" -eq 1 || "${rc}" -ge 128 ]]; then
        ACTION_CANCELLED=1
        return 130
    fi
    printf -v "${__var}" '%s' "${input}"
    return 0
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

print_status_block() {
    local count
    count="$(cd "${SCRIPT_DIR}" && python3 -m core.db count 2>/dev/null || echo '0')"

    if is_engine_installed; then
        local proto port limit st_badge limit_label
        proto="$(db_get protocol)"
        port="$(db_get port)"
        limit="$(db_get conn_limit)"
        [[ "${limit}" == "1" ]] && limit_label="Limited (1)" || limit_label="Unlimited"
        if is_service_active; then
            st_badge="${GREEN}[Running]${NC}"
        else
            st_badge="${RED}[Stopped]${NC}"
        fi
        echo -e "  Status    : ${st_badge}"
        echo -e "  Protocol  : ${BOLD}${proto^^}${NC}"
        echo -e "  Port      : ${BOLD}${port}${NC}"
        echo -e "  Max Users : ${BOLD}${limit_label}${NC}"
        echo -e "  Users     : ${BOLD}${count}${NC}"
    else
        echo -e "  Status    : ${RED}[Not Configured]${NC}"
    fi
}

# --- Sub-Action: Configure / Reconfigure OpenVPN Settings ---
menu_openvpn_settings() {
    IN_ACTION=1
    local proto="" port="" dns1="" dns2="" limit=""

    # Step 1: Protocol
    clear
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo -e "${BOLD_BLUE}                 OpenVPN Settings                 ${NC}"
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo ""
    echo -e "  ${DIM}(Press Ctrl+C anytime to cancel)${NC}"
    echo ""
    echo -e "  ${CYAN}1.${NC} UDP  (Faster & lower latency — Recommended)"
    echo -e "  ${CYAN}2.${NC} TCP  (Better reliability behind strict firewalls)"
    echo ""
    local p_choice=""
    while true; do
        read_tty "Select OpenVPN Protocol [default: 1]: " p_choice || { IN_ACTION=0; return 0; }
        case "${p_choice:-1}" in
            1|udp|UDP) proto="udp"; break ;;
            2|tcp|TCP) proto="tcp"; break ;;
            *) echo -e "${RED}[✖] Invalid option. Choose 1 (UDP) or 2 (TCP).${NC}" ;;
        esac
    done

    # Step 2: Port (1-65535)
    clear
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo -e "${BOLD_BLUE}                 OpenVPN Settings                 ${NC}"
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo ""
    local cur_port cur_proto ign_proto="" ign_port=""
    cur_port="$(db_get port)"
    cur_port="${cur_port:-1194}"
    cur_proto="$(db_get protocol)"
    if is_engine_installed; then
        ign_proto="${cur_proto}"
        ign_port="${cur_port}"
    fi
    local port_in="" port_err=""
    while true; do
        read_tty "Enter OpenVPN Port (1-65535) [default: ${cur_port}]: " port_in || { IN_ACTION=0; return 0; }
        port_in="${port_in:-${cur_port}}"
        if [[ "${port_in}" =~ ^[0-9]+$ ]] && (( port_in >= 1 && port_in <= 65535 )); then
            if ! port_err="$(cd "${SCRIPT_DIR}" && python3 -m core.ports "${proto}" "${port_in}" "${ign_proto}" "${ign_port}" 2>&1)"; then
                echo -e "${RED}[✖] ${port_err} Choose another port.${NC}"
                continue
            fi
            port="${port_in}"
            break
        fi
        echo -e "${RED}[✖] Invalid port. Must be between 1 and 65535.${NC}"
    done

    # Step 3: DNS
    clear
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo -e "${BOLD_BLUE}                 OpenVPN Settings                 ${NC}"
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
        read_tty "Select DNS [default: 1]: " d_choice || { IN_ACTION=0; return 0; }
        case "${d_choice:-1}" in
            1) dns1="1.1.1.1"; dns2="1.0.0.1"; break ;;
            2) dns1="8.8.8.8"; dns2="8.8.4.4"; break ;;
            3) dns1="9.9.9.9"; dns2="149.112.112.112"; break ;;
            4) dns1="208.67.222.222"; dns2="208.67.220.220"; break ;;
            5) dns1="94.140.14.14"; dns2="94.140.15.15"; break ;;
            6)
                echo ""
                local c1="" c2=""
                while true; do
                    read_tty "Enter Primary DNS IP: " c1 || { IN_ACTION=0; return 0; }
                    if is_valid_ipv4 "${c1}"; then
                        dns1="${c1}"
                        break
                    fi
                    echo -e "${RED}[✖] Invalid IPv4 address.${NC}"
                done
                while true; do
                    read_tty "Enter Secondary DNS IP [Enter to skip]: " c2 || { IN_ACTION=0; return 0; }
                    if [[ -z "${c2}" ]]; then
                        dns2="None"
                        break
                    elif is_valid_ipv4 "${c2}"; then
                        dns2="${c2}"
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
    echo -e "${BOLD_BLUE}                 OpenVPN Settings                 ${NC}"
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo ""
    echo -e "  ${CYAN}1.${NC} Unlimited  (Each user can connect on unlimited devices)"
    echo -e "  ${CYAN}2.${NC} Limited    (Each user can connect on 1 device at a time)"
    echo ""
    local l_choice=""
    while true; do
        read_tty "Select Connection Limit [default: 1]: " l_choice || { IN_ACTION=0; return 0; }
        case "${l_choice:-1}" in
            1) limit="unlimited"; break ;;
            2) limit="1"; break ;;
            *) echo -e "${RED}[✖] Invalid option. Choose 1 or 2.${NC}" ;;
        esac
    done

    IN_ACTION=0
    echo ""
    bash "${SCRIPT_DIR}/core/setup_server.sh" "${proto}" "${port}" "${dns1}" "${dns2}" "${limit}"
    pause_prompt
}

# --- Sub-Action: Add OpenVPN User ---
action_add_user() {
    IN_ACTION=1
    clear
    local def_user
    def_user="$(cd "${SCRIPT_DIR}" && python3 -m core.db next-user 2>/dev/null || echo 'User1')"

    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo -e "${BOLD_BLUE}                 Add OpenVPN User                 ${NC}"
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo ""
    echo -e "  ${DIM}(Press Ctrl+C anytime to cancel)${NC}"
    echo ""

    local name="" pass="" exp=""
    while true; do
        read_tty "Enter Username [default: ${def_user}]: " name || { IN_ACTION=0; return 0; }
        name="${name:-${def_user}}"
        if [[ ! "${name}" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{0,31}$ ]]; then
            echo -e "${RED}[✖] Invalid username. Use only letters, numbers, '-' or '_' (no spaces).${NC}"
            continue
        fi
        local exists
        exists="$(cd "${SCRIPT_DIR}" && python3 -c "import sys; from core.db import get_client; print('1' if get_client(sys.argv[1]) else '0')" "${name}")"
        if [[ "${exists}" == "1" ]]; then
            echo -e "${RED}[✖] User '${name}' already exists. Choose another username.${NC}"
            continue
        fi
        break
    done

    while true; do
        read_tty "Enter Password [default: 1234]: " pass || { IN_ACTION=0; return 0; }
        pass="${pass:-1234}"
        if [[ "${pass}" == *":"* || "${pass}" =~ [[:space:]] ]]; then
            echo -e "${RED}[✖] Invalid password. Spaces and ':' are not allowed.${NC}"
            continue
        fi
        break
    done

    while true; do
        read_tty "Enter Expiry Days [default: 0 (Unlimited)]: " exp || { IN_ACTION=0; return 0; }
        exp="${exp:-0}"
        if [[ "${exp}" =~ ^[0-9]+$ ]]; then
            break
        fi
        echo -e "${RED}[✖] Expiry days must be a whole number (0 or higher).${NC}"
    done

    IN_ACTION=0
    local sys_name
    sys_name="$(cd "${SCRIPT_DIR}" && python3 -c "
import sys
from core.db import add_client
c = add_client(sys.argv[1], sys.argv[2], int(sys.argv[3]))
print(c['system_name'])
" "${name}" "${pass}" "${exp}")" || {
        echo -e "\n${RED}[✖] Failed to save user.${NC}"
        pause_prompt
        return 0
    }

    echo ""
    bash "${SCRIPT_DIR}/core/client_ops.sh" build_client "${sys_name}" "${pass}"
    echo -e "${GREEN}[✔]${NC} User '${sys_name}' created."
    echo -e "    Profile : ${CYAN}${SCRIPT_DIR}/configs/${sys_name}.ovpn${NC}"
    pause_prompt
}

resolve_user_input() {
    local raw="$1"
    (cd "${SCRIPT_DIR}" && python3 -c "
import sys
from core.db import get_client, list_clients
val = sys.argv[1].strip()
if val.isdigit():
    idx = int(val) - 1
    users = list_clients()
    if 0 <= idx < len(users):
        print(users[idx]['system_name'])
        sys.exit(0)
c = get_client(val)
if c:
    print(c['system_name'])
    sys.exit(0)
sys.exit(1)
" "${raw}")
}

# --- Sub-Screen: Download Configs (Temporary Tokenized HTTP + QR) ---
menu_download_configs() {
    if ! is_engine_installed; then
        echo -e "\n${YELLOW}[!] OpenVPN server is not configured yet. Open Option 4 (OpenVPN Settings) first.${NC}"
        pause_prompt
        return 0
    fi
    local manifest_file srv_pid="" share_port=""
    manifest_file="$(mktemp /tmp/bf-ovpn-share-XXXXXX.json)"

    local host_ip
    host_ip="$(db_get public_ip)"
    if [[ -z "${host_ip}" || "${host_ip}" == "127.0.0.1" ]]; then
        local eth
        eth="$(ip -4 route show table main 2>/dev/null | awk '/^default/ {for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')"
        host_ip="$(curl --interface "${eth}" -4 -fsSL --max-time 4 https://api.ipify.org 2>/dev/null || hostname -I 2>/dev/null | awk '{print $1}' || echo '127.0.0.1')"
    fi

    (cd "${SCRIPT_DIR}" && python3 -m core.share_server \
        --configs-dir "${SCRIPT_DIR}/configs" \
        --manifest-out "${manifest_file}" \
        --host-ip "${host_ip}" \
        --timeout 300) >/dev/null 2>&1 &
    srv_pid=$!

    local waited=0
    while [[ ! -s "${manifest_file}" && "${waited}" -lt 30 ]]; do
        sleep 0.1
        ((waited++))
    done

    cleanup_share() {
        if [[ -n "${srv_pid}" ]]; then
            kill "${srv_pid}" 2>/dev/null || true
            wait "${srv_pid}" 2>/dev/null || true
        fi
        if [[ -n "${share_port}" ]] && command -v ufw >/dev/null 2>&1; then
            ufw delete allow "${share_port}/tcp" >/dev/null 2>&1 || true
        fi
        rm -f "${manifest_file}"
    }

    if [[ ! -s "${manifest_file}" ]]; then
        cleanup_share
        echo -e "\n${RED}[✖] Failed to start temporary download server.${NC}"
        pause_prompt
        return 0
    fi

    share_port="$(python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print(d.get('port',''))" "${manifest_file}" 2>/dev/null || true)"
    local item_count
    item_count="$(python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print(len(d.get('items',[])))" "${manifest_file}" 2>/dev/null || echo '0')"

    if [[ "${item_count}" == "0" ]]; then
        cleanup_share
        clear
        echo -e "${BOLD_BLUE}==================================================${NC}"
        echo -e "${BOLD_BLUE}             Download OpenVPN Configs             ${NC}"
        echo -e "${BOLD_BLUE}==================================================${NC}"
        echo ""
        echo -e "  No .ovpn configs available yet. Add a user first."
        pause_prompt
        return 0
    fi

    if [[ -n "${share_port}" ]] && command -v ufw >/dev/null 2>&1; then
        ufw allow "${share_port}/tcp" >/dev/null 2>&1 || true
    fi

    IN_ACTION=1
    while true; do
        clear
        echo -e "${BOLD_BLUE}==================================================${NC}"
        echo -e "${BOLD_BLUE}             Download OpenVPN Configs             ${NC}"
        echo -e "${BOLD_BLUE}==================================================${NC}"
        echo ""
        echo -e "  ${GREEN}Server active${NC} ${DIM}(auto-closes on Back or Ctrl+C)${NC}"
        echo ""
        python3 -c "
import json, sys
d = json.load(open(sys.argv[1]))
for it in d['items']:
    print(f\"  {it['index']}. {it['display_name']}\")
    print(f\"     {it['url']}\")
    print()
" "${manifest_file}"
        echo -e "${DIM}--------------------------------------------------${NC}"
        echo ""
        local sel=""
        if ! read_tty "Enter user # for QR (A = all QRs, 0 = Back): " sel; then
            break
        fi
        sel="$(printf '%s' "${sel}" | tr -d '[:space:]')"
        [[ -z "${sel}" || "${sel}" == "0" ]] && break

        if [[ "${sel,,}" == "a" || "${sel,,}" == "all" ]]; then
            clear
            echo -e "${BOLD_BLUE}==================================================${NC}"
            echo -e "${BOLD_BLUE}             All OpenVPN Download QRs             ${NC}"
            echo -e "${BOLD_BLUE}==================================================${NC}"
            echo ""
            while IFS=$'\t' read -r uname uurl; do
                echo -e "  ${BOLD}${uname}${NC}"
                echo -e "  ${CYAN}${uurl}${NC}"
                echo ""
                if command -v qrencode >/dev/null 2>&1; then
                    printf '%s' "${uurl}" | qrencode -t ansiutf8
                else
                    echo -e "  ${YELLOW}[!] qrencode not installed — use link above.${NC}"
                fi
                echo ""
            done < <(python3 -c "import json,sys; [print(f\"{i['display_name']}\t{i['url']}\") for i in json.load(open(sys.argv[1]))['items']]" "${manifest_file}")
            pause_prompt
        elif [[ "${sel}" =~ ^[0-9]+$ ]]; then
            local info
            info="$(python3 -c "
import json, sys
idx = int(sys.argv[2])
for it in json.load(open(sys.argv[1]))['items']:
    if it['index'] == idx:
        print(f\"{it['display_name']}\t{it['url']}\")
        sys.exit(0)
sys.exit(1)
" "${manifest_file}" "${sel}" 2>/dev/null || true)"
            if [[ -z "${info}" ]]; then
                echo -e "${RED}[✖] Invalid user number.${NC}"
                sleep 1
                continue
            fi
            local uname uurl
            IFS=$'\t' read -r uname uurl <<< "${info}"
            clear
            echo -e "${BOLD_BLUE}==================================================${NC}"
            echo -e "${BOLD_BLUE}              Download QR — ${uname}${NC}"
            echo -e "${BOLD_BLUE}==================================================${NC}"
            echo ""
            echo -e "  ${CYAN}${uurl}${NC}"
            echo ""
            if command -v qrencode >/dev/null 2>&1; then
                printf '%s' "${uurl}" | qrencode -t ansiutf8
            else
                echo -e "  ${YELLOW}[!] qrencode not installed — open the link above directly.${NC}"
            fi
            pause_prompt
        else
            echo -e "${RED}[✖] Invalid option.${NC}"
            sleep 1
        fi
    done

    IN_ACTION=0
    cleanup_share
}

# --- Sub-Menu: User Manager ---
menu_user_manager() {
    if ! is_engine_installed; then
        echo -e "\n${YELLOW}[!] OpenVPN server is not configured yet. Opening OpenVPN Settings...${NC}"
        sleep 1
        menu_openvpn_settings
        return 0
    fi

    while true; do
        clear
        echo -e "${BOLD_BLUE}==================================================${NC}"
        echo -e "${BOLD_BLUE}               OpenVPN User Manager               ${NC}"
        echo -e "${BOLD_BLUE}==================================================${NC}"
        echo ""
        (cd "${SCRIPT_DIR}" && python3 -c "
import time
from core.db import list_clients
users = list_clients()
now = int(time.time())
if not users:
    print('  No users yet. Select 1 to add your first user.')
else:
    print(f'  {\"#\":<3} {\"Username\":<14} {\"Password\":<14} {\"Status\":<10} {\"Expires\"}')
    for i, u in enumerate(users, 1):
        st = '[Active]' if u['status'] != 'paused' else '[Paused]'
        exp = u['exp_ts']
        if exp == 0:
            exp_s = 'Unlimited'
        elif exp < now:
            exp_s = 'Expired'
        else:
            days = max(1, round((exp - now) / 86400))
            exp_s = f'{days}d'
        print(f'  {str(i)+\".\":<3} {u[\"system_name\"]:<14} {u[\"password\"]:<14} {st:<10} {exp_s}')
")
        echo ""
        echo -e "${DIM}--------------------------------------------------${NC}"
        echo ""
        echo -e "  ${CYAN}1.${NC} Add User"
        echo -e "  ${CYAN}2.${NC} Enable / Disable User"
        echo -e "  ${CYAN}3.${NC} Delete User"
        echo -e "  ${CYAN}0.${NC} Back"
        echo ""

        local sub=""
        read_tty "Select option [0-3]: " sub || return 0
        case "${sub}" in
            1) action_add_user ;;
            2)
                IN_ACTION=1
                echo ""
                local raw="" target=""
                read_tty "Enter Username or # (Ctrl+C to cancel): " raw || { IN_ACTION=0; continue; }
                IN_ACTION=0
                [[ -z "${raw}" ]] && continue
                target="$(resolve_user_input "${raw}" 2>/dev/null || true)"
                if [[ -z "${target}" ]]; then
                    echo -e "${RED}[✖] User '${raw}' not found.${NC}"
                    pause_prompt
                    continue
                fi
                (cd "${SCRIPT_DIR}" && python3 -c "
import sys
from core.db import toggle_client_status
from core.service import kill_live_client
st = toggle_client_status(sys.argv[1])
if st == 'paused':
    kill_live_client(sys.argv[1])
print(f'[✔] User {sys.argv[1]} is now {st}.')
" "${target}")
                pause_prompt
                ;;
            3)
                IN_ACTION=1
                echo ""
                local raw="" target="" conf=""
                read_tty "Enter Username or # to delete (Ctrl+C to cancel): " raw || { IN_ACTION=0; continue; }
                [[ -z "${raw}" ]] && { IN_ACTION=0; continue; }
                target="$(resolve_user_input "${raw}" 2>/dev/null || true)"
                if [[ -z "${target}" ]]; then
                    IN_ACTION=0
                    echo -e "${RED}[✖] User '${raw}' not found.${NC}"
                    pause_prompt
                    continue
                fi
                read_tty "Delete user '${target}'? [y/N]: " conf || { IN_ACTION=0; continue; }
                IN_ACTION=0
                case "${conf}" in
                    [Yy]|[Yy][Ee][Ss])
                        (cd "${SCRIPT_DIR}" && python3 -c "import sys; from core.service import kill_live_client; kill_live_client(sys.argv[1])" "${target}") || true
                        bash "${SCRIPT_DIR}/core/client_ops.sh" revoke_cert "${target}"
                        (cd "${SCRIPT_DIR}" && python3 -c "import sys; from core.db import delete_client; delete_client(sys.argv[1])" "${target}") || true
                        pause_prompt
                        ;;
                esac
                ;;
            0|"") return 0 ;;
            *) echo -e "\n${RED}[✖] Invalid option.${NC}"; sleep 1 ;;
        esac
    done
}

toggle_openvpn_service() {
    if ! is_engine_installed; then
        menu_openvpn_settings
        return 0
    fi
    if is_service_active; then
        systemctl stop openvpn-server@server 2>/dev/null || true
        echo -e "\n${YELLOW}[!] OpenVPN stopped.${NC}"
    else
        systemctl start openvpn-server@server 2>/dev/null || true
        sleep 1
        if is_service_active; then
            echo -e "\n${GREEN}[✔] OpenVPN started.${NC}"
        else
            echo -e "\n${RED}[✖] OpenVPN failed to start.${NC}"
            journalctl -u openvpn-server@server -n 15 --no-pager 2>/dev/null || true
        fi
    fi
    pause_prompt
}

menu_update_openvpn() {
    clear
    local latest_ver=""
    latest_ver="$(curl -fsSL --max-time 6 "${OVPN_VERSION_URL}" 2>/dev/null | tr -d '[:space:]' || true)"
    latest_ver="${latest_ver:-${OVPN_VERSION}}"

    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo -e "${BOLD_BLUE}        🦅 BlueFalcon Server OpenVPN (${OVPN_VERSION})        ${NC}"
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo ""

    if [[ "${OVPN_VERSION}" == "${latest_ver}" ]]; then
        echo -e "  Status          : ${GREEN}Up to date${NC}"
        echo -e "  Current Version : ${BOLD}${OVPN_VERSION}${NC}"
        echo -e "  Latest Version  : ${BOLD}${latest_ver}${NC}"
        pause_prompt
        return 0
    fi

    echo -e "  Status          : ${GREEN}Already installed${NC}"
    echo -e "  Current Version : ${BOLD}${OVPN_VERSION}${NC}"
    echo -e "  Latest Version  : ${CYAN}${BOLD}${latest_ver}${NC}"
    echo ""

    local upd=""
    read_tty "Update BlueFalcon Server OpenVPN to ${latest_ver}? [Y/n]: " upd || return 0
    case "${upd:-Y}" in
        [Nn]*) return 0 ;;
        *)
            echo ""
            BF_NO_LAUNCH=1 BF_NON_INTERACTIVE=1 bash "${INSTALL_DIR}/install.sh"
            pause_prompt
            if has_tty; then
                exec "${INSTALL_DIR}/cli.sh" </dev/tty
            else
                exec "${INSTALL_DIR}/cli.sh"
            fi
            ;;
    esac
}

show_help() {
    echo "BlueFalcon Server OpenVPN (${OVPN_VERSION})"
    echo ""
    echo "Usage: bf-ovpn [command]"
    echo ""
    echo "Commands:"
    echo "  (no args)   Open interactive OpenVPN menu"
    echo "  status      Show OpenVPN status & user count"
    echo "  version     Show installed version"
    echo "  help        Show this help message"
}

show_main_menu() {
    clear
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo -e "${BOLD_BLUE}        🦅 BlueFalcon Server OpenVPN (${OVPN_VERSION})        ${NC}"
    echo -e "${BOLD_BLUE}==================================================${NC}"
    echo ""
    print_status_block
    echo ""
    echo -e "${DIM}--------------------------------------------------${NC}"
    echo ""
    echo -e "  ${CYAN}1.${NC} User Manager"
    echo -e "  ${CYAN}2.${NC} Download Configs"
    echo -e "  ${CYAN}3.${NC} Start / Stop OpenVPN"
    echo -e "  ${CYAN}4.${NC} OpenVPN Settings"
    echo -e "  ${CYAN}5.${NC} Update OpenVPN"
    echo -e "  ${CYAN}6.${NC} Uninstall OpenVPN"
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
            echo -e "${BOLD_BLUE}==================================================${NC}"
            echo -e "${BOLD_BLUE}        🦅 BlueFalcon Server OpenVPN (${OVPN_VERSION})        ${NC}"
            echo -e "${BOLD_BLUE}==================================================${NC}"
            echo ""
            print_status_block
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
        IN_ACTION=0
        show_main_menu
        local choice=""
        read_tty "Select option [0-6]: " choice || exit 130
        case "${choice}" in
            1) menu_user_manager ;;
            2) menu_download_configs ;;
            3) toggle_openvpn_service ;;
            4) menu_openvpn_settings ;;
            5) menu_update_openvpn ;;
            6)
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
                echo -e "\nBye! Run '${CYAN}bf-ovpn${NC}' anytime.\n"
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
