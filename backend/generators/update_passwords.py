from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import psycopg

from src.security.auth import hash_password


def load_dotenv(path: Path) -> dict[str, str]:
    values = {}
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip().strip('"')
    return values


def main() -> None:
    env = load_dotenv(Path(__file__).resolve().parents[1] / '.env')
    password_hash = hash_password("Cuenta2026!")
    demo_hash = hash_password("Coordinador123!")

    for key in ("SHARD_CENTRAL_DSN", "SHARD_SUR_DSN"):
        with psycopg.connect(env[key], connect_timeout=15) as conn:
            conn.execute(
                "UPDATE usuarios SET password_hash=%s WHERE correo_institucional LIKE 'al%%' OR correo_institucional LIKE 'dc%%' OR correo_institucional LIKE 'ad%%'",
                (password_hash,),
            )
            conn.execute(
                "UPDATE usuarios SET password_hash=%s WHERE correo_institucional='coordinador@edu.uaa.mx'",
                (demo_hash,),
            )
            print(key, 'password_hashes_updated')


if __name__ == '__main__':
    main()
