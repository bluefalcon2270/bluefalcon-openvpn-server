# Changelog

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
- Initial repository scaffold for **BlueFalcon Server OpenVPN** (Part of the [BlueFalcon Server Suite](https://github.com/bluefalcon2270/bluefalcon-server-suite)).
