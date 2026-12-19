# Changelog

## [v1.24] - 2026-12-19
### Changed
- **Unified Server Suite Compatibility:** Updated Web Panel DB lookups (`install.sh`, `core/service.py`), test imports, and README links to use the unified **BlueFalcon Server Suite v10.0** (`/opt/bluefalcon/suite`, with `/opt/bluefalcon/panel` fallback).

## [v1.23] - 2026-12-19
### Changed
- **Shared VPN UI Macros (`panel_plugin/templates/openvpn.html`):** Migrated the bulk actions dropdown, user search/filter bar, 9-column table header, and bulk value prompt modal to Panel Core's shared `partials/vpn_macros.html` and semantic `.bf-btn-*` classes.

## [v1.22] - 2026-12-19
### Added
- **User Search & Quick Filters (`panel_plugin/templates/openvpn.html`):** Added a compact search box and `All` / `Online` / `Paused` filter pills above the OpenVPN users table (works on both desktop tables and mobile cards and stays synced with live status updates).
- **Read-Only User Status Page (`panel_plugin/routes.py`, `openvpn.html`):** Added a public read-only `/openvpn/status/<token>` page showing remaining data, traffic bar, days left, and 1-click `.ovpn` download (24h token TTL) with a **Status Link** copy button inside the Config Manager popup.

## [v1.21] - 2026-12-17
### Changed
- **Local Workspace Layout:** Updated `.agents/AGENTS.md` and `tests/test_openvpn_plugin.py` sibling `Panel` path to match `d:\Dev\Github\BlueFalcon\10- Server Suite\`.

## [v1.20] - 2026-12-17
### Added
- **Multi-Select & Bulk Actions (`panel_plugin/routes.py`, `openvpn.html`):** Added row checkboxes, select-all toggle, `Actions` glass dropdown menu, and `POST /openvpn/api/clients/batch` supporting Enable, Disable, Add Traffic (+GB), Set Traffic Limit, Set Expiry (Days), Reset Traffic, and Delete Selected.
- **Unified Config Manager & Edit User Modals:** Consolidated QR/download actions into a single Config Manager popup (Download QR, Copy Link, Download `.ovpn`) and password/limits/reset/delete into a single Edit User popup.
- **Total/Remaining Duration (`core/db.py`):** Added `total_days` column and automatic migration so the `Time` column displays `remaining/total` (e.g. `29/30d`).
### Changed
- **9-Column Users Table & Right-Aligned Info Icon:** Adopted balanced 9-column layout (`Check`, `Config`, `Edit`, `User`, `Enabled`, `Status`, `Traffic`, `Time`, `Speed`) with zero clipping and moved the desktop hero info icon to the right of metadata chips.
- **Ecosystem Rename:** Renamed repository, folder, and display name to **BlueFalcon OpenVPN Server** (`bluefalcon-openvpn-server`).
## [v1.19] - 2026-12-17
### Changed
- **Zero-Shift Fixed Users Table & Sanaei-Style Traffic Capsule (`panel_plugin/templates/openvpn.html`):** Switched the Users table to `.bf-users-table` (`table-layout: fixed` with locked `<colgroup>` widths), uniform-width `.bf-online-pill` and `.bf-speed-pill` badges (eliminating column jitter during live 2s polling), and the sleek single-row `.bf-traffic-pill` (`used` | smooth 8 px green/amber/red progress bar | `limit`).

## [v1.18] - 2026-12-17
### Added
- **Per-User Data Limits & 1-Minute Enforcer (`core/db.py`, `core/expiry.py`, `core/service.py`, `core/setup_server.sh`, `install.sh`, `panel_plugin/routes.py`):** Added `data_limit_bytes`, live byte checkpoints (`live_rx`/`live_tx`), and `pause_reason` columns with automatic SQLite migration, `BF_BULK_DATA_GB` initial bulk support, `POST /openvpn/api/clients/<name>/limits` & `/reset-traffic` endpoints, and a 1-minute cron enforcer that pauses & disconnects users on expiry or quota exhaustion (3X-UI style) with `Quota Reached` / `Expired` badges.

### Changed
- **Single-Line `Users` Header, `Bulk Create` Toggle & Consistent Terminology (`panel_plugin/templates/openvpn.html`):** Fixed mobile header wrapping via `.bf-card-row-head` (`Users (N)` + `+ Add User` always on one line), replaced the 2-tab Single/Bulk switch with a clean **Bulk Create** toggle inside the Add User popup (plus `Data Limit (GB)` field), added traffic quota progress bars + **Edit Limits** / **Reset Traffic** row actions, and standardized all `Client` labels to `User` / `Users`.

## [v1.17] - 2026-12-17
### Added
- **Service Start/Stop & Bulk User Creation API (`core/service.py`, `panel_plugin/routes.py`):** Added live `openvpn-server@server` status detection, `POST /openvpn/api/service`, and `POST /openvpn/api/clients/bulk` to batch-create 1–100 users anytime after installation.

### Changed
- **Unified Living Status Pill, Settings Popup & `+ Add Users` Popup (`panel_plugin/templates/openvpn.html`):** Combined service status and Start/Stop into one pulsing pill beside a `⚙` Settings modal (including Danger Zone `Remove OpenVPN`), and replaced the permanent inline Add User box with a `+ Add Users` popup supporting both Single and Bulk creation.

## [v1.16] - 2026-12-17
### Changed
- **Mobile-Polished Top Card & Action Buttons (`panel_plugin/templates/openvpn.html`):** Anchored `ⓘ` cleanly in the mobile card header above the 2-column `.bf-meta-strip` stat grid, wired `OpenVPN Settings` and `Remove OpenVPN` into the global `.bf-action-bar` previewer, and made `Add User` full-width centered on mobile.

## [v1.15] - 2026-12-17
### Added
- **Hide/Show Password Eye Icon (`panel_plugin/templates/openvpn.html`):** Enabled the panel-wide inside-box hide/show password eye toggle on the Add User password input.

## [v1.14] - 2026-12-17
### Changed
- **Grouped Top Summary Chips & Full-Width Layout (`panel_plugin/templates/openvpn.html`):** Separated `Protocol`, `Port`, `DNS`, and `Max Users` into distinct `.bf-meta-chip` pills inside a full-width glass header card and moved the settings helper note into a clean `ⓘ` info popover.

## [v1.13] - 2026-12-17
### Changed
- **Integrated Inside-Box Port Randomizer (`panel_plugin/templates/openvpn.html`):** Moved the random-port refresh SVG icon inside the right edge of both deploy and settings port inputs (`.bf-port-wrap` / `.bf-port-roll`) with smooth spin feedback.

## [v1.12] - 2026-12-17
### Changed
- **3X-UI–Style Client Management Table (`panel_plugin/templates/openvpn.html`):** Upgraded the Users table to match 3X-UI (`Actions` icon buttons on left, `Enabled` toggle, `Online` pill, `Client`, `Traffic`, `Speed` badge, and `Duration` pill `∞`/`30d`), added `ⓘ` info popover, and routed alerts through global floating toasts.

## [v1.11] - 2026-12-16
### Changed
- **Random Free Port Default (`core/ports.py`, `install.sh`, `panel_plugin/routes.py`, `panel_plugin/templates/openvpn.html`):** Pre-fills a real conflict-free random port (`10000–60000`) with a `↻` re-roll button instead of fixed `1194` (still editable to `1194`, `443`, `53`, or any custom port).

## [v1.10] - 2026-12-16
### Added
- **AmneziaWG UDP Port-Conflict Guard (`core/ports.py`):** Checks `/opt/bluefalcon/amneziawg/data/amneziawg.db` so OpenVPN UDP port selection never collides with BlueFalcon AmneziaWG Server.

## [v1.9] - 2026-12-15
### Added
- **3X-UI / Server Xray Port-Conflict Guard (`core/ports.py` & `install.sh`):** Checks `/etc/x-ui/x-ui.db` (`webPort` + active inbounds) so OpenVPN TCP/UDP port selection never collides with 3X-UI or active Xray inbounds.

## [v1.8] - 2026-12-15
### Changed
- Upgraded **Download Configs** (`cli.sh`) to support single (`1`), multi-select (`1,2`), or all (`A`) selections and display each user's download link + QR code inside its own clearly bordered `[pos/total] Username` card so users are visually separated and never confused.

## [v1.7] - 2026-12-15
### Added
- Added optional bulk initial-user creation in `install.sh` (`BF_BULK_USERS=1`, `BF_BULK_PREFIX`, `BF_BULK_PASS`, `BF_BULK_DAYS`, `BF_BULK_COUNT`) so enabling **Create Initial Users** in the Web Panel `+ Add Module` tab automatically provisions numbered users (`<Prefix>1..<Prefix>N`) and generates their `.ovpn` configs immediately after deployment.

## [v1.6] - 2026-12-15
### Added
- **Web Panel OpenVPN Download QR Code:** Added a **`QR`** button beside every user generating a large, crisp SVG QR code (`up to 400×400px`) backed by a 10-minute cryptographic download token (`/openvpn/qr-dl/<token>`) + one-click Copy Link.
- **One-Step Web Panel Install:** `install.sh` honors `BF_AUTO_SETUP=1` (`BF_OVPN_PROTO`, `BF_OVPN_PORT`, `BF_OVPN_DNS1`, `BF_OVPN_DNS2`, `BF_OVPN_LIMIT`) so installing from the Panel `+ Add Module` modal deploys OpenVPN immediately in one step.

### Changed
- Moved **2. Download Configs** to the `bf-ovpn` Main Menu (`cli.sh`) and simplified `OpenVPN User Manager` to `1. Add User`, `2. Enable / Disable User`, `3. Delete User`.

## [v1.5] - 2026-12-15
### Added
- **Cross-Tool Port-Conflict Guard (`core/ports.py`):** Blocks picking a TCP or UDP port already used by SSH, BlueFalcon Web Panel, WireGuard, or any live listening socket across `install.sh`, `cli.sh`, `core/setup_server.sh`, and Web Panel `/openvpn/api/install` (returns HTTP `409`).
- **Web Panel Parity:** Standardized all UI text to `User`, prefilled default usernames (`User1`, `User2`, ...) and default password (`1234`) with matching strict input validation, added all 6 DNS presets + Custom DNS (optional secondary), and added an inline **OpenVPN Settings** editor on the installed view.

### Fixed
- Fixed `core/setup_server.sh` DNS2 sanitization so `"None"` (when secondary DNS is skipped) is preserved cleanly instead of being stripped to `"e"`.

## [v1.4] - 2026-12-15
### Added
- Added **2. Download Configs** to `OpenVPN User Manager` (`cli.sh` + `core/share_server.py`) launching a temporary tokenized Python HTTP server with automatic UFW port cleanup, listing unique download links for every user, and supporting single-user (`#`) or all-user (`A`) terminal QR codes.
- Added `qrencode` to `core/setup_server.sh` dependencies and added automated HTTP download tests in `tests/test_openvpn_plugin.py`.

## [v1.3] - 2026-12-15
### Changed
- Unified OpenVPN install and uninstall: `install.sh` guides through Protocol (UDP/TCP), Port (`1–65535`), 6 DNS presets (including Custom DNS with required primary and optional secondary), and Connection Limit, deploys OpenVPN immediately, and auto-opens `bf-ovpn`; `uninstall.sh` cleanly removes both server and CLI together.
- Redesigned `bf-ovpn` (`cli.sh`) to the unified 50-char layout with `User Manager` (auto-defaulting `User1`, `User2`, ..., password default `1234`, input validation, row-number or username selection, and `Ctrl+C` canceling only the active sub-action).
- Updated `core/setup_server.sh` to automatically regenerate all existing user `.ovpn` files when OpenVPN Settings (Protocol/Port) are changed.

## [v1.2] - 2026-12-15
### Fixed
- Guarded `systemctl restart bluefalcon-panel` in `install.sh` and `uninstall.sh` with `BF_FROM_PANEL != 1` so installing or uninstalling from the Web Panel `+ Add Module` store completes cleanly with exit code `0` instead of receiving `SIGTERM` mid-script.

## [v1.1] - 2026-12-15
### Added
- Built isolated SQLite database layer (`core/db.py`), live `status.log` traffic & speed parser with TCP management-socket session kill (`core/service.py`), and safe hourly expiry enforcer (`core/expiry.py`).
- Built dual-stack OpenVPN server installer (`core/setup_server.sh`) with Easy-RSA v3.2.6 PKI, IPv6 ULA routing, WARP-compatible NAT, `multihome`, `mssfix 1240`, UFW rules, and client cert operations (`core/client_ops.sh`).
- Built standalone `install.sh`, interactive `cli.sh` (`bf-ovpn` with Option 6 Web Panel delegation to `bf-panel`), and `uninstall.sh` with automatic `bluefalcon-panel` reload hooks.
- Added drop-in `panel_plugin/` (`manifest.json`, `routes.py`, `templates/openvpn.html`) with Sanaie client table, iOS pause/resume switches, live per-client speeds, `ServerName - ClientName.ovpn` downloads, and deployment terminal streaming.
- Added unit and end-to-end Panel integration tests (`tests/test_openvpn_plugin.py`).

## [v1.0] - 2026-12-15
### Added
- Initial repository scaffold for **BlueFalcon OpenVPN Server** (Part of the [BlueFalcon Server Suite](https://github.com/bluefalcon2270/bluefalcon-server-suite)).
