from __future__ import annotations

import argparse
import csv
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import psycopg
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


def progress(campus: str, entity: str, done: int, total: int) -> None:
    percent = 100 if total == 0 else int(done * 100 / total)
    print(f"[{campus}] {entity}: {done}/{total} ({percent}%)", flush=True)


def batched(items: list[tuple], size: int = 500):
    for start in range(0, len(items), size):
        yield items[start : start + size]


def seed_campus(
    dsn: str, campus_id: int, dataset: dict[str, list[dict[str, object]]]
) -> dict[str, int]:
    counts: dict[str, int] = {}
    name = "Central" if campus_id == 1 else "Sur"

    with psycopg.connect(dsn, connect_timeout=15) as conn:
        conn.execute(
            "INSERT INTO campus(id_campus,nombre_campus,codigo_campus,direccion) VALUES (1,'Campus Central','CENTRAL','Av. Universidad 940') ON CONFLICT(id_campus) DO NOTHING"
        )
        conn.execute(
            "INSERT INTO campus(id_campus,nombre_campus,codigo_campus,direccion) VALUES (2,'Campus Sur','SUR','Campus Sur') ON CONFLICT(id_campus) DO NOTHING"
        )

        professor_rows: list[tuple] = []
        professor_ids: dict[str, int] = {}
        local_professors = [p for p in dataset["profesores"] if int(p["id_campus"]) == campus_id]
        for index, professor in enumerate(local_professors, start=1):
            user_id = 200000 + index
            correo = f"dc{index:06d}@edu.uaa.mx"
            nombre = f"{professor['nombre']} {professor['apellidos']}"[:120]
            professor_ids[str(professor["numero_empleado"])] = index
            professor_rows.append(
                (
                    user_id,
                    correo,
                    "synthetic_bcrypt_hash_only",
                    "profesor",
                    True,
                    index,
                    user_id,
                    campus_id,
                    nombre,
                    str(professor["departamento"]),
                    str(professor["cubiculo"]),
                    correo,
                )
            )

        for batch in batched(professor_rows):
            with conn.cursor() as cur:
                cur.executemany(
                    "INSERT INTO usuarios(id_usuario,correo_institucional,password_hash,rol,activo) VALUES (%s,%s,%s,%s,%s) ON CONFLICT(id_usuario) DO NOTHING",
                    [(r[0], r[1], r[2], r[3], r[4]) for r in batch],
                )
                cur.executemany(
                    "INSERT INTO profesores_publico(id_profesor,id_usuario,id_campus,nombre_completo,departamento,cubiculo,email_contacto) VALUES (%s,%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_profesor) DO NOTHING",
                    [(r[5], r[6], r[7], r[8], r[9], r[10], r[11]) for r in batch],
                )
        counts["profesores"] = len(professor_rows)
        counts["usuarios_profesores"] = len(professor_rows)
        progress(name, "profesores", len(professor_rows), len(professor_rows))

        materia_rows: list[tuple] = []
        course_rows: list[tuple] = []
        course_ids: dict[str, int] = {}
        local_materials = [m for m in dataset["materias"] if int(m["id_campus"]) == campus_id]
        for index, materia in enumerate(local_materials, start=1):
            clave = str(materia["clave"])[:12]
            materia_rows.append(
                (clave, str(materia["nombre"])[:120], str(materia["departamento"])[:80])
            )
            professor_id = professor_ids.get(str(materia["docente_empleado"]))
            if professor_id:
                course_rows.append(
                    (
                        index,
                        professor_id,
                        campus_id,
                        clave,
                        str(materia["periodo_semestral"]),
                        int(materia["cupo_maximo"]),
                    )
                )
                course_ids[clave] = index

        for batch in batched(materia_rows):
            with conn.cursor() as cur:
                cur.executemany(
                    "INSERT INTO materias(clave_materia,nombre_materia,departamento) VALUES (%s,%s,%s) ON CONFLICT(clave_materia) DO NOTHING",
                    batch,
                )
        for batch in batched(course_rows):
            with conn.cursor() as cur:
                cur.executemany(
                    "INSERT INTO cursos(id_curso,id_profesor,id_campus,clave_materia,periodo_semestral,cupo_maximo) VALUES (%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_curso) DO NOTHING",
                    batch,
                )
        counts["materias"] = len(materia_rows)
        counts["cursos"] = len(course_rows)
        progress(name, "materias/cursos", len(materia_rows), len(materia_rows))

        student_rows: list[tuple] = []
        student_ids: dict[str, tuple[int, int]] = {}
        local_students = [a for a in dataset["alumnos"] if int(a["id_campus"]) == campus_id]
        for index, student in enumerate(local_students, start=1):
            user_id = 100000 + index
            matricula = f"al{index:06d}"
            correo = f"{matricula}@edu.uaa.mx"
            nombre = f"{student['nombre']} {student['apellidos']}"[:120]
            student_ids[str(student["matricula"])] = (index, user_id)
            student_rows.append(
                (
                    user_id,
                    correo,
                    "synthetic_bcrypt_hash_only",
                    "estudiante",
                    True,
                    index,
                    user_id,
                    campus_id,
                    matricula,
                    nombre,
                    str(student["carrera"]),
                    int(student["semestre"]),
                )
            )

        for batch in batched(student_rows):
            with conn.cursor() as cur:
                cur.executemany(
                    "INSERT INTO usuarios(id_usuario,correo_institucional,password_hash,rol,activo) VALUES (%s,%s,%s,%s,%s) ON CONFLICT(id_usuario) DO NOTHING",
                    [(r[0], r[1], r[2], r[3], r[4]) for r in batch],
                )
                cur.executemany(
                    "INSERT INTO alumnos(id_alumno,id_usuario,id_campus,matricula,nombre_completo,carrera,semestre) VALUES (%s,%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_alumno) DO NOTHING",
                    [(r[5], r[6], r[7], r[8], r[9], r[10], r[11]) for r in batch],
                )
        counts["alumnos"] = len(student_rows)
        counts["usuarios_alumnos"] = len(student_rows)
        progress(name, "alumnos", len(student_rows), len(student_rows))

        inscription_rows: list[tuple] = []
        inscripciones_unicas: set[tuple[int, int]] = set()
        existentes = {
            tuple(row)
            for row in conn.execute(
                "SELECT id_alumno,id_curso FROM inscripciones WHERE id_campus=%s", (campus_id,)
            ).fetchall()
        }
        for inscription in [
            i for i in dataset["inscripciones"] if int(i["id_campus"]) == campus_id
        ]:
            student = student_ids.get(str(inscription["alumno_matricula"]))
            course_id = course_ids.get(str(inscription["materia_clave"]))
            if student and course_id:
                clave_unica = (student[0], course_id)
                if clave_unica in inscripciones_unicas or clave_unica in existentes:
                    continue
                inscripciones_unicas.add(clave_unica)
                inscription_index = len(inscription_rows) + 1
                inscription_rows.append(
                    (
                        inscription_index,
                        student[0],
                        course_id,
                        campus_id,
                        inscription["fecha_inscripcion"],
                    )
                )
        for batch in batched(inscription_rows):
            with conn.cursor() as cur:
                cur.executemany(
                    "INSERT INTO inscripciones(id_inscripcion,id_alumno,id_curso,id_campus,fecha_inscripcion) VALUES (%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_inscripcion) DO NOTHING",
                    batch,
                )
        counts["inscripciones"] = len(inscription_rows)
        progress(name, "inscripciones", len(inscription_rows), len(inscription_rows))

        task_rows: dict[int, tuple] = {}
        entrega_rows: list[tuple] = []
        entregas_unicas: set[tuple[int, int]] = set()
        entregas_existentes = {
            tuple(row)
            for row in conn.execute(
                "SELECT id_tarea,id_alumno FROM entregas WHERE id_campus=%s", (campus_id,)
            ).fetchall()
        }
        local_deliveries = [d for d in dataset["entregas"] if int(d["id_campus"]) == campus_id]
        for delivery in local_deliveries:
            student = student_ids.get(str(delivery["alumno_matricula"]))
            course_id = course_ids.get(str(delivery["materia_clave"]))
            if not student or not course_id:
                continue
            task_id = int(str(delivery["id_tarea"]).split("-")[-1])
            clave_unica = (task_id, student[0])
            if clave_unica in entregas_unicas or clave_unica in entregas_existentes:
                continue
            entregas_unicas.add(clave_unica)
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
            entrega_index = len(entrega_rows) + 1
            entrega_rows.append(
                (
                    entrega_index,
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

        if task_rows:
            with conn.cursor() as cur:
                cur.executemany(
                    "INSERT INTO tareas(id_tarea,id_curso,id_campus,titulo,descripcion,fecha_limite,ponderacion) VALUES (%s,%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_tarea) DO NOTHING",
                    list(task_rows.values()),
                )
        for batch in batched(entrega_rows):
            with conn.cursor() as cur:
                cur.executemany(
                    "INSERT INTO entregas(id_entrega,id_tarea,id_alumno,id_campus,fecha_entrega,archivo_url,hash_sha256,estado_entrega,calificacion,retroalimentacion) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_entrega) DO NOTHING",
                    batch,
                )
        counts["tareas"] = len(task_rows)
        counts["entregas"] = len(entrega_rows)
        progress(name, "tareas", len(task_rows), len(task_rows))
        progress(name, "entregas", len(entrega_rows), len(entrega_rows))

        status_map = {"APROBADO": "PAGADO", "RECHAZADO": "RECHAZADO", "PENDIENTE": "PENDIENTE"}
        payment_rows: list[tuple] = []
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
                        str(payment["concepto"]),
                        float(payment["monto"]),
                        status_map.get(str(payment["estatus"]), "PENDIENTE"),
                        payment["fecha_creacion"],
                    )
                )
        for batch in batched(payment_rows):
            with conn.cursor() as cur:
                cur.executemany(
                    "INSERT INTO pagos(id_pago,id_usuario,id_campus,concepto,monto,estado,fecha_pago) VALUES (%s,%s,%s,%s,%s,%s,%s) ON CONFLICT(id_campus,id_pago) DO NOTHING",
                    batch,
                )
        counts["pagos"] = len(payment_rows)
        progress(name, "pagos", len(payment_rows), len(payment_rows))

    return counts


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--alumnos", type=int, default=15000)
    parser.add_argument("--profesores", type=int, default=500)
    parser.add_argument("--materias", type=int, default=200)
    parser.add_argument("--inscripciones", type=int, default=45000)
    parser.add_argument("--entregas", type=int, default=20000)
    parser.add_argument("--pagos", type=int, default=20000)
    parser.add_argument("--coordinadores", type=int, default=30)
    parser.add_argument(
        "--cuentas-output", type=str, default="/home/deriker/Documents/esimma-cuentas.csv"
    )
    args = parser.parse_args()

    env = load_dotenv(Path(__file__).resolve().parents[1] / ".env")
    central_dsn = env.get("SHARD_CENTRAL_DSN", "")
    sur_dsn = env.get("SHARD_SUR_DSN", "")

    generator = SyntheticDataGenerator(seed=42)
    dataset, _ = generator.generar_dataset(
        num_profesores=args.profesores,
        num_materias=args.materias,
        num_alumnos=args.alumnos,
        num_inscripciones=args.inscripciones,
        num_entregas=args.entregas,
        num_pagos=args.pagos,
    )

    cuentas_output = Path(args.cuentas_output)
    cuentas_output.parent.mkdir(parents=True, exist_ok=True)
    with open(cuentas_output, mode="w", encoding="utf-8", newline="") as archivo:
        writer = csv.writer(archivo)
        writer.writeheader() if False else None
        writer.writerow(["correo_institucional", "password_temporal", "rol", "id_campus"])
        for index in range(1, args.profesores + 1):
            campus = 1 if index % 2 == 1 else 2
            writer.writerow([f"dc{index:06d}@edu.uaa.mx", "Cuenta2026!", "profesor", campus])
        for index in range(1, args.alumnos + 1):
            campus = 1 if index % 2 == 1 else 2
            writer.writerow([f"al{index:06d}@edu.uaa.mx", "Cuenta2026!", "estudiante", campus])
        writer.writerow(["administrativo@edu.uaa.mx", "Administrativo123!", "administrativo", "global"])
        for index in range(1, args.coordinadores + 1):
            writer.writerow([f"ad{index:06d}@edu.uaa.mx", "Cuenta2026!", "administrativo", "global"])
    try:
        cuentas_output.chmod(0o600)
    except OSError:
        pass
    print(f"Credenciales temporales exportadas a: {cuentas_output}", flush=True)

    print("Generacion completa. Iniciando carga a PostgreSQL...", flush=True)
    print("Central:", seed_campus(central_dsn, 1, dataset), flush=True)
    print("Sur:", seed_campus(sur_dsn, 2, dataset), flush=True)


if __name__ == "__main__":
    main()
