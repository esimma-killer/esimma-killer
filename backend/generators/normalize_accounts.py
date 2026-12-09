from __future__ import annotations

import csv
import sys
import unicodedata
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import psycopg


def load_dotenv(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip().strip('"')
    return values


def slug(value: str) -> str:
    normalized = unicodedata.normalize("NFKD", value)
    ascii_value = normalized.encode("ascii", "ignore").decode("ascii")
    words = "".join(ch.lower() if ch.isalnum() else " " for ch in ascii_value).split()
    return ".".join(words[:2]) if len(words) >= 2 else (words[0] if words else "usuario")


def unique_mail(base: str, used: set[str]) -> str:
    candidate = base
    suffix = 2
    while candidate in used:
        candidate = f"{base.rsplit('.', 1)[0]}.{suffix}" if "." in base else f"{base}.{suffix}"
        suffix += 1
    used.add(candidate)
    return candidate


def normalize_shard(
    dsn: str, campus_id: int, password_students: str = "Cuenta2026!"
) -> list[list[str]]:
    rows: list[list[str]] = []
    with psycopg.connect(dsn, connect_timeout=15) as conn:
        used: set[str] = set()
        usuarios = conn.execute(
            "SELECT id_usuario,correo_institucional,rol FROM usuarios ORDER BY id_usuario"
        ).fetchall()
        for id_usuario, old_mail, rol in usuarios:
            if rol == "profesor":
                nombre = conn.execute(
                    "SELECT nombre_completo FROM profesores_publico WHERE id_usuario=%s LIMIT 1",
                    (int(id_usuario),),
                ).fetchone()
                base = slug(nombre[0] if nombre else f"docente {int(id_usuario)}")
            elif rol == "coordinador" and str(old_mail) != "coordinador@edu.uaa.mx":
                base = f"administrativo.{int(id_usuario) % 1000:03d}"
            else:
                continue

            correo = unique_mail(f"{base}@edu.uaa.mx", used)
            conn.execute(
                "UPDATE usuarios SET correo_institucional=%s WHERE id_usuario=%s",
                (correo, int(id_usuario)),
            )
            rows.append([correo, password_students, rol, str(campus_id)])

        alumnos = conn.execute(
            "SELECT correo_institucional FROM usuarios WHERE rol='estudiante' ORDER BY correo_institucional"
        ).fetchall()
        rows.extend([[str(r[0]), password_students, "estudiante", str(campus_id)] for r in alumnos])

        demo = conn.execute(
            "SELECT correo_institucional FROM usuarios WHERE correo_institucional='coordinador@edu.uaa.mx'"
        ).fetchall()
        rows.extend([[str(r[0]), "Coordinador123!", "coordinador", "global"] for r in demo])
    return rows


def main() -> None:
    env = load_dotenv(Path(__file__).resolve().parents[1] / ".env")
    all_rows: list[list[str]] = [["correo_institucional", "password_temporal", "rol", "id_campus"]]
    all_rows.extend(normalize_shard(env["SHARD_CENTRAL_DSN"], 1))
    all_rows.extend(normalize_shard(env["SHARD_SUR_DSN"], 2))

    output = Path("/home/deriker/Documents/esimma-cuentas.csv")
    output.parent.mkdir(parents=True, exist_ok=True)
    with open(output, "w", encoding="utf-8", newline="") as f:
        csv.writer(f).writerows(all_rows)
    output.chmod(0o600)
    print(f"Correos normalizados y exportados a: {output}", flush=True)


if __name__ == "__main__":
    main()
