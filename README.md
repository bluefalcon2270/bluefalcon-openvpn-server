<div align="center">

# 🦅 BlueFalcon OpenVPN Server

**Dedicated dual-stack OpenVPN server installer, CLI manager, and drop-in Web Panel plugin for Linux VPS. Part of BlueFalcon Server Suite.**

![Platform](https://img.shields.io/badge/Platform-Linux-FCC624?style=flat-square&logo=linux&logoColor=black)
![Version](https://img.shields.io/badge/Version-v1.24-007AFF?style=flat-square)
[![Suite](https://img.shields.io/badge/Part%20of-BlueFalcon%20Server%20Suite-0ea5e9?style=flat-square)](https://github.com/bluefalcon2270/bluefalcon-server-suite)
[![License](https://img.shields.io/badge/License-MIT-yellow.svg?style=flat-square)](LICENSE)

</div>

<br>

## 📖 About
Dedicated dual-stack OpenVPN server deployment and client management tool featuring Easy-RSA v3.2.6 PKI, IPv4 + IPv6 ULA tunneling (`fd42:42:42:42::/112`), WARP-compatible NAT & `multihome`/`mssfix 1240`, isolated SQLite storage (`data/openvpn.db`), live traffic tracking, instant pause/resume, automatic hourly expiry enforcement, and a drop-in Web Panel plugin.

> Part of the **[BlueFalcon Server Suite](https://github.com/bluefalcon2270/bluefalcon-server-suite)** ecosystem. Installs cleanly under `/opt/bluefalcon/openvpn` with global command `bf-ovpn`, and automatically registers its **OpenVPN** tab in **[BlueFalcon Server Suite Web Panel](https://github.com/bluefalcon2270/bluefalcon-server-suite)** when installed.

## 🚀 Quick Install
```bash
bash <(curl -Ls https://raw.githubusercontent.com/bluefalcon2270/bluefalcon-openvpn-server/main/install.sh)
```

### CLI Commands (`bf-ovpn`)
```bash
bf-ovpn          # Open interactive OpenVPN management menu
bf-ovpn status   # Print OpenVPN engine status, protocol & port
bf-ovpn version  # Print installed version
bf-ovpn help     # Show usage help
```

## ✨ Features
- **Dual-Stack & WARP-Compatible Routing:** IPv4 (`10.8.0.0/24`) + IPv6 ULA (`fd42:42:42:42::/112`), `AES-256-GCM`, `tls-crypt`, `multihome`, `mssfix 1240`, `rp_filter=2`, and `accept_ra=2`.
- **Isolated Database (`data/openvpn.db`):** Keeps all client accounts, traffic counters, and server settings completely isolated from other modules and Panel Core.
- **Full Client Lifecycle:** One-click `.ovpn` profile generation (`ServerName - ClientName.ovpn`), instant Pause/Resume with live management-socket kick, hourly expiry revocation + CRL update, and live per-client speeds.
- **Unified Web Panel Plugin (`panel_plugin/`):** Automatically adds the Sanaie-styled **OpenVPN** tab to `BlueFalcon Server Suite Web Panel`, plus **Option 6: Web Panel** in `bf-ovpn`.

## 💻 Supported Systems
| Operating System | Compatibility |
| :--- | :---: |
| **Ubuntu 22.04 / 24.04 LTS** | ✅ |
| **Debian 11 / 12 / 13** | ✅ |

---
<div align="center">
<i>Created by BlueFalcon</i>
</div>
