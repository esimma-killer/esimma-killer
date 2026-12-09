from __future__ import annotations

import argparse
import csv
import hashlib
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import psycopg
from src.security.auth import hash_password
from src.services.synthetic_data_generator import SyntheticDataGenerator


def load_dotenv(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    if not path.exists():
        return values
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip().strip('"')
    return values


def batched(items: list[tuple], size: int = 1000):
    for start in range(0, len(items), size):
        yield items[start : start + size]


def seed_campus(
    dsn: str,
    campus_id: int,
    dataset: dict[str, list[dict[str, object]]],
    password_hash: str,
    coordinadores: int,
) -> dict[str, int]:
    counts: dict[str, int] = {}

    with psycopg.connect(dsn, connect_timeout=20) as conn:
        conn.execute(
            "INSERT INTO campus(id_campus,nombre_campus,codigo_campus,direccion) VALUES (1,'Campus Central','CENTRAL','Av. Universidad 940, Aguascalientes') ON CONFLICT(id_campus) DO NOTHING"
        )
        conn.execute(
            "INSERT INTO campus(id_campus,nombre_campus,codigo_campus,direccion) VALUES (2,'Campus Sur','SUR','Av. Prolongacion Mahatma Gandhi 6601') ON CONFLICT(id_campus) DO NOTHING"
        )

        professors = [p for p in dataset["profesores"] if int(p["id_campus"]) == campus_id]
        professor_id_map: dict[str, int] = {}
        professor_user_rows: list[tuple] = []
        professor_public_rows: list[tuple] = []
        professor_sensitive_rows: list[tuple] = []

        for index, professor in enumerate(professors, start=1):
            user_id = 600001 + ((campus_id - 1) * 100000) + (index - 1)
            professor_id = index
            correo = f"dc{600001 + ((campus_id - 1) * 100000) + (index - 1):06d}@edu.uaa.mx"
            nombre = f"{professor['nombre']} {professor['apellidos']}"[:120]
            professor_id_map[str(professor["numero_empleado"])] = professor_id
            professor_user_rows.append((user_id, correo, password_hash, "profesor", True))
            professor_public_rows.append(
                (
                    professor_id,
                    user_id,
                    campus_id,
                    nombre,
                    str(professor["departamento"])[:80],
                    str(professor["cubiculo"])[:20],
                    correo,
                )
            )
            digest_rfc = hashlib.sha256(f"RFC-{index}-{campus_id}".encode()).digest()
            digest_curp = hashlib.sha256(f"CURP-{index}-{campus_id}".encode()).digest()
            digest_salary = hashlib.sha256(f"SALARIO-{22000 + index}-{campus_id}".encode()).digest()
            digest_account = hashlib.sha256(f"CUENTA-{index:08d}-{campus_id}".encode()).digest()
            digest_address = hashlib.sha256(f"DIRECCION-{index}-{campus_id}".encode()).digest()
            professor_sensitive_rows.append(
                (
                    campus_id,
                    professor_id,
                    digest_rfc,
                    digest_curp,
                    digest_salary,
                    digest_account,
                    digest_address,
                )
            )

        coordinador_rows: list[tuple] = []
        coordinador_public_count = coordinadores
        coordinador_offset = 800001 if campus_id == 1 else 800001 + coordinador_public_count
        for index in range(1, coordinador_public_count + 1):
            user_id = coordinador_offset + index - 1
            numero_global = (campus_id - 1) * coordinador_public_count + index
            correo = (
                "coordinador@edu.uaa.mx"
                if campus_id == 1 and index == 1
                else f"coordinador{numero_global:06d}@edu.uaa.mx"
            )
            coordinador_rows.append((user_id, correo, password_hash, "coordinador", True))

        all_user_rows = coordinador_rows

        with conn.cursor() as cur:
            cur.executemany(
                "INSERT INTO usuarios(id_usuario,correo_institucional,password_hash,rol,activo) VALUES (%s,%s,%s,%s,%s) ON CONFLICT(id_usuario) DO NOTHING",
                professor_user_rows,
            )
            cur.executemany(
                "INSERT INTO usuarios(id_usuario,correo_institucional,password_hash,rol,activo) VALUES (%s,%s,%s,%s,%s) ON CONFLICT(id_usuario) DO NOTHING",
                all_user_rows,
            )
            cur.executemany(
                "INSERT INTO profesores_publico(id_profesor,id_usuario,id_campus,nombre_completo,departamento,cubiculo,email_contacto) VALUES (%s,%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_profesor) DO NOTHING",
                professor_public_rows,
            )
            cur.executemany(
                "INSERT INTO datos_sensibles.profesores_sensible(id_campus,id_profesor,rfc_cifrado,curp_cifrada,salario_base,cuenta_bancaria,direccion_particular) VALUES (%s,%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_profesor) DO NOTHING",
                professor_sensitive_rows,
            )

        counts["profesores"] = len(professor_public_rows)
        counts["profesores_sensibles"] = len(professor_sensitive_rows)
        counts["coordinadores"] = coordinador_public_count

        materias = [m for m in dataset["materias"] if int(m["id_campus"]) == campus_id]
        materia_rows = [
            (str(m["clave"])[:12], str(m["nombre"])[:120], str(m["departamento"])[:80])
            for m in materias
        ]
        course_rows: list[tuple] = []
        course_ids: dict[str, int] = {}
        for index, materia in enumerate(materias, start=1):
            clave = str(materia["clave"])[:12]
            professor_id = professor_id_map.get(str(materia["docente_empleado"]))
            if professor_id:
                course_rows.append(
                    (
                        index,
                        professor_id,
                        campus_id,
                        clave,
                        str(materia["periodo_semestral"])[:10],
                        300,
                    )
                )
                course_ids[clave] = index
        with conn.cursor() as cur:
            cur.executemany(
                "INSERT INTO materias(clave_materia,nombre_materia,departamento) VALUES (%s,%s,%s) ON CONFLICT(clave_materia) DO NOTHING",
                materia_rows,
            )
            cur.executemany(
                "INSERT INTO cursos(id_curso,id_profesor,id_campus,clave_materia,periodo_semestral,cupo_maximo) VALUES (%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_curso) DO NOTHING",
                course_rows,
            )
        counts["materias"] = len(materia_rows)
        counts["cursos"] = len(course_rows)

        students = [a for a in dataset["alumnos"] if int(a["id_campus"]) == campus_id]
        student_rows: list[tuple] = []
        student_ids: dict[str, tuple[int, int]] = {}
        global_offset = (
            0 if campus_id == 1 else sum(1 for a in dataset["alumnos"] if int(a["id_campus"]) == 1)
        )
        for index, student in enumerate(students, start=1):
            global_index = global_offset + index
            campus_global = 1 if global_index % 2 == 1 else 2
            if campus_global != campus_id:
                continue
            user_id = global_index
            matricula = f"al{global_index:06d}"
            nombre = f"{student['nombre']} {student['apellidos']}"[:120]
            student_ids[str(student["matricula"])] = (global_index, user_id)
            student_rows.append(
                (
                    user_id,
                    f"{matricula}@edu.uaa.mx",
                    password_hash,
                    "estudiante",
                    True,
                    global_index,
                    user_id,
                    campus_id,
                    matricula,
                    nombre,
                    str(student["carrera"])[:80],
                    int(student["semestre"]),
                )
            )
        with conn.cursor() as cur:
            cur.executemany(
                "INSERT INTO usuarios(id_usuario,correo_institucional,password_hash,rol,activo) VALUES (%s,%s,%s,%s,%s) ON CONFLICT(id_usuario) DO NOTHING",
                [(r[0], r[1], r[2], r[3], r[4]) for r in student_rows],
            )
            cur.executemany(
                "INSERT INTO alumnos(id_alumno,id_usuario,id_campus,matricula,nombre_completo,carrera,semestre) VALUES (%s,%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_alumno) DO NOTHING",
                [(r[5], r[6], r[7], r[8], r[9], r[10], r[11]) for r in student_rows],
            )
        counts["alumnos"] = len(student_rows)

        inscripciones_existentes = {
            tuple(r)
            for r in conn.execute(
                "SELECT id_alumno,id_curso FROM inscripciones WHERE id_campus=%s", (campus_id,)
            ).fetchall()
        }
        inscription_rows: list[tuple] = []
        inscriptions_unique: set[tuple[int, int]] = set()
        for inscription in [
            i for i in dataset["inscripciones"] if int(i["id_campus"]) == campus_id
        ]:
            student = student_ids.get(str(inscription["alumno_matricula"]))
            course_id = course_ids.get(str(inscription["materia_clave"]))
            if student and course_id:
                key = (student[0], course_id)
                if key in inscriptions_unique or key in inscripciones_existentes:
                    continue
                inscriptions_unique.add(key)
                inscription_rows.append(
                    (
                        len(inscription_rows) + 1,
                        student[0],
                        course_id,
                        campus_id,
                        inscription["fecha_inscripcion"],
                    )
                )
        with conn.cursor() as cur:
            cur.executemany(
                "INSERT INTO inscripciones(id_inscripcion,id_alumno,id_curso,id_campus,fecha_inscripcion) VALUES (%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_inscripcion) DO NOTHING",
                inscription_rows,
            )
        counts["inscripciones"] = len(inscription_rows)

        task_rows: dict[int, tuple] = {}
        delivery_rows: list[tuple] = []
        delivery_unique: set[tuple[int, int]] = set()
        deliveries_existing = {
            tuple(r)
            for r in conn.execute(
                "SELECT id_tarea,id_alumno FROM entregas WHERE id_campus=%s", (campus_id,)
            ).fetchall()
        }
        for delivery in [d for d in dataset["entregas"] if int(d["id_campus"]) == campus_id]:
            student = student_ids.get(str(delivery["alumno_matricula"]))
            course_id = course_ids.get(str(delivery["materia_clave"]))
            if not student or not course_id:
                continue
            task_id = int(str(delivery["id_tarea"]).split("-")[-1])
            key = (task_id, student[0])
            if key in delivery_unique or key in deliveries_existing:
                continue
            delivery_unique.add(key)
            if task_id not in task_rows:
                task_rows[task_id] = (
                    task_id,
                    course_id,
                    campus_id,
                    f"Tarea {task_id}",
                    "Entrega sintetica",
                    delivery["fecha_limite"],
                    float(delivery["ponderacion"]),
                )
            delivery_rows.append(
                (
                    len(delivery_rows) + 1,
                    task_id,
                    student[0],
                    campus_id,
                    delivery["fecha_entrega"],
                    f"https://uaa.mx/entregas/{delivery['id_entrega']}.pdf",
                    delivery["hash_sha256"],
                    delivery["estado_entrega"],
                    float(delivery["calificacion"]),
                    "Calificacion sintetica",
                )
            )
        with conn.cursor() as cur:
            cur.executemany(
                "INSERT INTO tareas(id_tarea,id_curso,id_campus,titulo,descripcion,fecha_limite,ponderacion) VALUES (%s,%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_tarea) DO NOTHING",
                list(task_rows.values()),
            )
            cur.executemany(
                "INSERT INTO entregas(id_entrega,id_tarea,id_alumno,id_campus,fecha_entrega,archivo_url,hash_sha256,estado_entrega,calificacion,retroalimentacion) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_entrega) DO NOTHING",
                delivery_rows,
            )
        counts["tareas"] = len(task_rows)
        counts["entregas"] = len(delivery_rows)

        payment_status = {"APROBADO": "PAGADO", "RECHAZADO": "RECHAZADO", "PENDIENTE": "PENDIENTE"}
        payment_rows = []
        for index, payment in enumerate(
            [p for p in dataset["pagos"] if int(p["id_campus"]) == campus_id], start=1
        ):
            student = student_ids.get(str(payment["alumno_matricula"]))
            if student:
                payment_rows.append(
                    (
                        index,
                        student[1],
                        campus_id,
                        str(payment["concepto"])[:120],
                        float(payment["monto"]),
                        payment_status.get(str(payment["estatus"]), "PENDIENTE"),
                        payment["fecha_creacion"],
                    )
                )
        with conn.cursor() as cur:
            cur.executemany(
                "INSERT INTO pagos(id_pago,id_usuario,id_campus,concepto,monto,estado,fecha_pago) VALUES (%s,%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_pago) DO NOTHING",
                payment_rows,
            )
        counts["pagos"] = len(payment_rows)

    return counts


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--alumnos", type=int, default=15000)
    parser.add_argument("--profesores", type=int, default=500)
    parser.add_argument("--coordinadores", type=int, default=30)
    parser.add_argument("--materias", type=int, default=200)
    parser.add_argument("--inscripciones", type=int, default=45000)
    parser.add_argument("--entregas", type=int, default=20000)
    parser.add_argument("--pagos", type=int, default=20000)
    parser.add_argument(
        "--cuentas-output", type=str, default="/home/deriker/Documents/esimma-cuentas.csv"
    )
    parser.add_argument("--central-dsn", type=str, default=None)
    parser.add_argument("--sur-dsn", type=str, default=None)
    args = parser.parse_args()

    env = load_dotenv(Path(__file__).resolve().parents[1] / ".env")
    password = "Cuenta2026!"
    password_hash = hash_password(password)

    cuentas_output = Path(args.cuentas_output)
    cuentas_output.parent.mkdir(parents=True, exist_ok=True)
    with open(cuentas_output, "w", encoding="utf-8", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["correo_institucional", "password_temporal", "rol", "id_campus"])
        for i in range(1, args.profesores + 1):
            campus = 1 if i % 2 else 2
            user_id = 600001 + (i - 1)
            writer.writerow([f"dc{user_id:06d}@edu.uaa.mx", password, "profesor", campus])
        for i in range(1, args.alumnos + 1):
            campus = 1 if i % 2 else 2
            writer.writerow([f"al{i:06d}@edu.uaa.mx", password, "estudiante", campus])
        writer.writerow(["coordinador@edu.uaa.mx", password, "coordinador", "global"])
        for i in range(1, args.coordinadores):
            user_id = 800001 + i
            writer.writerow(
                [f"coordinador{user_id:06d}@edu.uaa.mx", password, "coordinador", "global"]
            )
    cuentas_output.chmod(0o600)

    generator = SyntheticDataGenerator(seed=42)
    dataset, _ = generator.generar_dataset(
        num_profesores=args.profesores,
        num_materias=args.materias,
        num_alumnos=args.alumnos,
        num_inscripciones=args.inscripciones,
        num_entregas=args.entregas,
        num_pagos=args.pagos,
    )

    print(f"Credenciales temporales exportadas a: {cuentas_output}", flush=True)
    central_dsn = args.central_dsn or env["SHARD_CENTRAL_DSN"]
    sur_dsn = args.sur_dsn or env["SHARD_SUR_DSN"]

    print(
        "Central:",
        seed_campus(central_dsn, 1, dataset, password_hash, args.coordinadores),
        flush=True,
    )
    print(
        "Sur:",
        seed_campus(sur_dsn, 2, dataset, password_hash, args.coordinadores),
        flush=True,
    )


if __name__ == "__main__":
    main()
