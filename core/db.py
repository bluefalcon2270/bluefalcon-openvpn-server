"""Isolated SQLite database layer for BlueFalcon Server OpenVPN (/opt/bluefalcon/openvpn/data/openvpn.db)."""

from __future__ import annotations

import os
import re
import sqlite3
import sys
import time
from pathlib import Path
from typing import Any

MODULE_DIR = Path(__file__).resolve().parent.parent
DEFAULT_DB_PATH = Path(
    os.environ.get("BF_OVPN_DB_PATH", str(MODULE_DIR / "data" / "openvpn.db"))
)
DEFAULT_USERS_DB = Path(
    os.environ.get("BF_OVPN_USERS_DB", "/etc/openvpn/server/auth/users.db")
)

VALID_NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_-]{0,31}$")


def next_default_username(db_path: Path = DEFAULT_DB_PATH) -> str:
    """Return the first unused default username: User1, User2, User3, ..."""
    init_db(db_path)
    existing = {c["system_name"].lower() for c in list_clients(db_path)}
    idx = 1
    while f"user{idx}" in existing:
        idx += 1
    return f"User{idx}"


def sanitize_system_name(raw: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9_.-]", "_", raw.strip())
    cleaned = cleaned.lstrip("._-")[:32]
    if not cleaned or not VALID_NAME_RE.match(cleaned):
        raise ValueError("Client name must start with a letter or digit (1-32 safe characters).")
    return cleaned


def get_connection(db_path: Path = DEFAULT_DB_PATH) -> sqlite3.Connection:
    db_path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(db_path), timeout=5.0)
    conn.row_factory = sqlite3.Row
    return conn


def init_db(db_path: Path = DEFAULT_DB_PATH) -> None:
    conn = get_connection(db_path)
    try:
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS settings (
                id INTEGER PRIMARY KEY CHECK (id = 1),
                protocol TEXT NOT NULL DEFAULT 'udp',
                port INTEGER NOT NULL DEFAULT 1194,
                dns TEXT NOT NULL DEFAULT '1.1.1.1',
                dns2 TEXT NOT NULL DEFAULT '8.8.8.8',
                conn_limit TEXT NOT NULL DEFAULT 'unlimited',
                public_ip TEXT NOT NULL DEFAULT '',
                is_installed INTEGER NOT NULL DEFAULT 0
            )
            """
        )
        conn.execute("INSERT OR IGNORE INTO settings (id) VALUES (1)")
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS clients (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                system_name TEXT UNIQUE NOT NULL,
                display_name TEXT NOT NULL,
                password TEXT NOT NULL,
                status TEXT NOT NULL DEFAULT 'active',
                exp_ts INTEGER NOT NULL DEFAULT 0,
                rx INTEGER NOT NULL DEFAULT 0,
                tx INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL DEFAULT 0
            )
            """
        )
        conn.commit()
    finally:
        conn.close()


def get_settings(db_path: Path = DEFAULT_DB_PATH) -> dict[str, Any]:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        row = conn.execute("SELECT * FROM settings WHERE id = 1").fetchone()
        return dict(row) if row else {}
    finally:
        conn.close()


def update_settings(db_path: Path = DEFAULT_DB_PATH, **kwargs: Any) -> dict[str, Any]:
    init_db(db_path)
    allowed = {"protocol", "port", "dns", "dns2", "conn_limit", "public_ip", "is_installed"}
    updates = {k: v for k, v in kwargs.items() if k in allowed}
    if not updates:
        return get_settings(db_path)

    cols = ", ".join(f"{k} = ?" for k in updates)
    vals = list(updates.values())
    conn = get_connection(db_path)
    try:
        conn.execute(f"UPDATE settings SET {cols} WHERE id = 1", vals)
        conn.commit()
    finally:
        conn.close()
    return get_settings(db_path)


def list_clients(db_path: Path = DEFAULT_DB_PATH) -> list[dict[str, Any]]:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        rows = conn.execute("SELECT * FROM clients ORDER BY id ASC").fetchall()
        return [dict(r) for r in rows]
    finally:
        conn.close()


def get_client(system_name: str, db_path: Path = DEFAULT_DB_PATH) -> dict[str, Any] | None:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        row = conn.execute(
            "SELECT * FROM clients WHERE system_name = ?", (system_name,)
        ).fetchone()
        return dict(row) if row else None
    finally:
        conn.close()


def add_client(
    display_name: str,
    password: str,
    exp_days: int = 0,
    db_path: Path = DEFAULT_DB_PATH,
    users_db_path: Path = DEFAULT_USERS_DB,
) -> dict[str, Any]:
    init_db(db_path)
    clean_display = display_name.strip()
    if not clean_display:
        raise ValueError("Client username is required.")
    clean_pw = password.strip().replace(":", "").replace("\n", "").replace("\r", "")
    if not clean_pw:
        raise ValueError("Client password is required (colons are not permitted).")

    sys_name = sanitize_system_name(clean_display)
    now = int(time.time())
    exp_ts = now + (int(exp_days) * 86400) if int(exp_days) > 0 else 0

    conn = get_connection(db_path)
    try:
        conn.execute(
            """
            INSERT INTO clients (system_name, display_name, password, status, exp_ts, rx, tx, created_at)
            VALUES (?, ?, ?, 'active', ?, 0, 0, ?)
            """,
            (sys_name, clean_display, clean_pw, exp_ts, now),
        )
        conn.commit()
    except sqlite3.IntegrityError as exc:
        raise ValueError(f"Client '{sys_name}' already exists.") from exc
    finally:
        conn.close()

    sync_auth_users_file(db_path, users_db_path)
    client = get_client(sys_name, db_path)
    assert client is not None
    return client


def toggle_client_status(
    system_name: str,
    db_path: Path = DEFAULT_DB_PATH,
    users_db_path: Path = DEFAULT_USERS_DB,
) -> str:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        row = conn.execute(
            "SELECT status FROM clients WHERE system_name = ?", (system_name,)
        ).fetchone()
        if not row:
            raise KeyError(f"Client '{system_name}' not found.")
        new_status = "paused" if row["status"] != "paused" else "active"
        conn.execute(
            "UPDATE clients SET status = ? WHERE system_name = ?",
            (new_status, system_name),
        )
        conn.commit()
    finally:
        conn.close()

    sync_auth_users_file(db_path, users_db_path)
    return new_status


def delete_client(
    system_name: str,
    db_path: Path = DEFAULT_DB_PATH,
    users_db_path: Path = DEFAULT_USERS_DB,
) -> bool:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        cur = conn.execute(
            "DELETE FROM clients WHERE system_name = ?", (system_name,)
        )
        conn.commit()
        deleted = cur.rowcount > 0
    finally:
        conn.close()

    if deleted:
        sync_auth_users_file(db_path, users_db_path)
    return deleted


def add_client_traffic(
    system_name: str, rx_bytes: int, tx_bytes: int, db_path: Path = DEFAULT_DB_PATH
) -> None:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        conn.execute(
            "UPDATE clients SET rx = rx + ?, tx = tx + ? WHERE system_name = ?",
            (max(0, int(rx_bytes)), max(0, int(tx_bytes)), system_name),
        )
        conn.commit()
    finally:
        conn.close()


def reset_all_clients(
    db_path: Path = DEFAULT_DB_PATH,
    users_db_path: Path = DEFAULT_USERS_DB,
) -> None:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        conn.execute("DELETE FROM clients")
        conn.execute("UPDATE settings SET is_installed = 0 WHERE id = 1")
        conn.commit()
    finally:
        conn.close()
    sync_auth_users_file(db_path, users_db_path)


def sync_auth_users_file(
    db_path: Path = DEFAULT_DB_PATH,
    users_db_path: Path = DEFAULT_USERS_DB,
) -> None:
    """Write `/etc/openvpn/server/auth/users.db` cleanly from SQLite state."""
    try:
        users_db_path.parent.mkdir(parents=True, exist_ok=True)
        clients = list_clients(db_path)
        lines = [
            f"{c['system_name']}:{c['password']}:{c['exp_ts']}:{c['status']}\n"
            for c in clients
        ]
        users_db_path.write_text("".join(lines), encoding="utf-8")
        try:
            os.chmod(users_db_path, 0o644)
        except OSError:
            pass
    except OSError:
        # Non-root or test environments without /etc/openvpn
        pass


def _cli_main(argv: list[str]) -> int:
    init_db()
    if len(argv) < 2:
        print("Usage: python3 -m core.db <get|set-install|add-traffic|sync-auth|reset>")
        return 1
    cmd = argv[1]
    if cmd == "get":
        st = get_settings()
        key = argv[2] if len(argv) > 2 else ""
        if key:
            print(st.get(key, ""))
        else:
            for k, v in st.items():
                print(f"{k}={v}")
        return 0
    if cmd == "set-install":
        # set-install <protocol> <port> <dns> <dns2> <conn_limit> <public_ip> <is_installed>
        update_settings(
            protocol=argv[2],
            port=int(argv[3]),
            dns=argv[4],
            dns2=argv[5],
            conn_limit=argv[6],
            public_ip=argv[7],
            is_installed=int(argv[8]),
        )
        return 0
    if cmd == "add-traffic":
        if len(argv) >= 5:
            add_client_traffic(argv[2], int(argv[3]), int(argv[4]))
        return 0
    if cmd == "sync-auth":
        sync_auth_users_file()
        return 0
    if cmd == "next-user":
        print(next_default_username())
        return 0
    if cmd == "count":
        print(len(list_clients()))
        return 0
    if cmd == "list-rebuild":
        for c in list_clients():
            print(f"{c['system_name']}\t{c['password']}")
        return 0
    if cmd == "reset":
        reset_all_clients()
        return 0
    return 1


if __name__ == "__main__":
    raise SystemExit(_cli_main(sys.argv))
