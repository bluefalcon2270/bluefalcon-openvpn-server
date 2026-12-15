"""Hourly expiry enforcement for BlueFalcon Server OpenVPN clients."""

from __future__ import annotations

import subprocess
import time
from pathlib import Path

from .db import DEFAULT_DB_PATH, DEFAULT_USERS_DB, delete_client, list_clients
from .service import kill_live_client

MODULE_DIR = Path(__file__).resolve().parent.parent
CLIENT_OPS = MODULE_DIR / "core" / "client_ops.sh"


def enforce_expiries(
    db_path: Path = DEFAULT_DB_PATH,
    users_db_path: Path = DEFAULT_USERS_DB,
    revoke_certs: bool = True,
) -> list[str]:
    """Revoke and remove all clients whose exp_ts has passed. Returns removed system names."""
    now = int(time.time())
    removed: list[str] = []

    for c in list_clients(db_path):
        exp_ts = int(c.get("exp_ts") or 0)
        if exp_ts > 0 and exp_ts < now:
            sys_name = c["system_name"]
            kill_live_client(sys_name)
            if revoke_certs and CLIENT_OPS.is_file():
                subprocess.run(
                    ["bash", str(CLIENT_OPS), "revoke_cert", sys_name],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    check=False,
                )
            delete_client(sys_name, db_path=db_path, users_db_path=users_db_path)
            removed.append(sys_name)

    return removed


if __name__ == "__main__":
    enforce_expiries()
