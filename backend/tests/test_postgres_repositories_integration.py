"""Pruebas de integracion reales de transacciones PostgreSQL (Issue #24).

Se activan cuando TEST_PG_DSN apunta a una base con el esquema de
backend/database/postgresql/01_schema.sql y los procedimientos de
backend/database/postgresql/04_procedimientos_transaccionales.sql.
"""

from __future__ import annotations

import os
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta

import psycopg
import pytest
from src.core.config import Settings
from src.repositories.academic_postgres import AcademicPostgresRepository
from src.repositories.postgres import PostgresRepository

TEST_PG_DSN = os.getenv("TEST_PG_DSN")
pytestmark = pytest.mark.skipif(
    not TEST_PG_DSN,
    reason="Define TEST_PG_DSN para ejecutar las pruebas contra PostgreSQL real.",
)


def _base_ids() -> int:
    """Genera una base numerica unica para evitar colisiones entre corridas."""
    return 1_000_000_000 + (int(time.time() * 1000) % 900_000_000)


def _academic_repository() -> tuple[AcademicPostgresRepository, int]:
    assert TEST_PG_DSN is not None
    settings = Settings(
        shard_central_dsn=TEST_PG_DSN,
        shard_sur_dsn=TEST_PG_DSN,
    )
    return AcademicPostgresRepository(PostgresRepository(settings)), _base_ids()


def _sembrar_datos(base: int, cupo_maximo: int = 1) -> dict[str, int]:
    """Inserta el minimo relacional necesario para ejecutar los procedimientos."""
    clave_materia = f"QA{str(base)[-6:]}"
    datos = {
        "id_profesor": base + 1,
        "id_usuario_docente": base + 2,
        "id_alumno_1": base + 10,
        "id_usuario_1": base + 11,
        "id_alumno_2": base + 20,
        "id_usuario_2": base + 21,
        "id_curso": base + 30,
        "id_tarea": base + 40,
    }
    fecha_limite = datetime.now(UTC) + timedelta(days=7)
    assert TEST_PG_DSN is not None
    with psycopg.connect(TEST_PG_DSN, autocommit=True) as connection:
        connection.execute(
            """
            INSERT INTO campus (id_campus, nombre_campus, codigo_campus, direccion)
            VALUES (1, 'Campus Central', 'CENTRAL', 'Prueba QA')
            ON CONFLICT (id_campus) DO NOTHING
            """
        )
        connection.execute(
            """
            INSERT INTO usuarios (id_usuario, correo_institucional, password_hash, rol, activo)
            VALUES
                (%s, %s, 'qa_hash', 'profesor', TRUE),
                (%s, %s, 'qa_hash', 'estudiante', TRUE),
                (%s, %s, 'qa_hash', 'estudiante', TRUE)
            """,
            (
                datos["id_usuario_docente"],
                f"qa-docente-{base}@edu.uaa.mx",
                datos["id_usuario_1"],
                f"qa-alumno-{base}@edu.uaa.mx",
                datos["id_usuario_2"],
                f"qa-alumno2-{base}@edu.uaa.mx",
            ),
        )
        connection.execute(
            """
            INSERT INTO profesores_publico
                (id_profesor, id_usuario, id_campus, nombre_completo,
                 departamento, cubiculo, email_contacto)
            VALUES (%s, %s, 1, 'Docente QA', 'Sistemas', 'QA-1', %s)
            """,
            (
                datos["id_profesor"],
                datos["id_usuario_docente"],
                f"qa-docente-{base}@edu.uaa.mx",
            ),
        )
        connection.execute(
            """
            INSERT INTO materias (clave_materia, nombre_materia, departamento)
            VALUES (%s, 'Materia QA de transacciones', 'Sistemas')
            """,
            (clave_materia,),
        )
        connection.execute(
            """
            INSERT INTO alumnos
                (id_alumno, id_usuario, id_campus, matricula, nombre_completo, carrera, semestre)
            VALUES
                (%s, %s, 1, %s, 'Alumno QA Uno', 'Ingenieria en Sistemas', 6),
                (%s, %s, 1, %s, 'Alumno QA Dos', 'Ingenieria en Sistemas', 6)
            """,
            (
                datos["id_alumno_1"],
                datos["id_usuario_1"],
                f"QA{str(base)[-8:]}1",
                datos["id_alumno_2"],
                datos["id_usuario_2"],
                f"QA{str(base)[-8:]}2",
            ),
        )
        connection.execute(
            """
            INSERT INTO cursos
                (id_curso, id_profesor, id_campus, clave_materia, periodo_semestral, cupo_maximo)
            VALUES (%s, %s, 1, %s, '2026-2', %s)
            """,
            (
                datos["id_curso"],
                datos["id_profesor"],
                clave_materia,
                cupo_maximo,
            ),
        )
        connection.execute(
            """
            INSERT INTO tareas
                (id_tarea, id_curso, id_campus, titulo, descripcion, fecha_limite, ponderacion)
            VALUES (%s, %s, 1, 'Tarea QA', 'Tarea de integracion', %s, 20)
            """,
            (datos["id_tarea"], datos["id_curso"], fecha_limite),
        )
    return datos


def _contar_inscripciones(id_curso: int) -> int:
    assert TEST_PG_DSN is not None
    with psycopg.connect(TEST_PG_DSN) as connection:
        row = connection.execute(
            "SELECT COUNT(*) FROM inscripciones WHERE id_campus = 1 AND id_curso = %s",
            (id_curso,),
        ).fetchone()
    return int(row[0]) if row is not None else 0


def test_inscripcion_real_respeta_cupo_bajo_concurrencia() -> None:
    """Dos inscripciones simultaneas compiten por un unico lugar real."""
    academic, base = _academic_repository()
    datos = _sembrar_datos(base, cupo_maximo=1)

    def inscribir(id_alumno: int, indice: int) -> str:
        try:
            academic.inscribir(
                id_campus=1,
                id_alumno=id_alumno,
                id_curso=datos["id_curso"],
                id_inscripcion=base + indice,
            )
            return "OK"
        except psycopg.Error:
            return "RECHAZADA"

    with ThreadPoolExecutor(max_workers=2) as pool:
        resultados = list(
            pool.map(
                lambda args: inscribir(*args),
                [(datos["id_alumno_1"], 50), (datos["id_alumno_2"], 51)],
            )
        )

    assert resultados.count("OK") == 1
    assert resultados.count("RECHAZADA") == 1
    assert _contar_inscripciones(datos["id_curso"]) == 1


def test_entrega_y_pago_real_hacen_commit_y_rollback() -> None:
    """Los procedimientos reales confirman y revierten sus transacciones."""
    academic, base = _academic_repository()
    datos = _sembrar_datos(base, cupo_maximo=2)

    academic.inscribir(
        id_campus=1,
        id_alumno=datos["id_alumno_1"],
        id_curso=datos["id_curso"],
        id_inscripcion=base + 60,
    )
    entrega = academic.registrar_entrega(
        id_campus=1,
        id_entrega=base + 70,
        id_tarea=datos["id_tarea"],
        id_alumno=datos["id_alumno_1"],
        archivo_url="https://uaa.mx/entregas/qa.pdf",
        hash_sha256="a" * 64,
        estado_entrega="A_TIEMPO",
    )
    assert entrega["id_campus"] == 1

    pago = academic.procesar_pago(
        id_campus=1,
        id_pago=base + 80,
        id_usuario=datos["id_usuario_1"],
        concepto="Colegiatura QA",
        monto=1500.0,
        aprobado=True,
    )
    assert pago["estado"] == "PAGADO"

    with pytest.raises(psycopg.Error):
        academic.procesar_pago(
            id_campus=1,
            id_pago=base + 81,
            id_usuario=datos["id_usuario_1"],
            concepto="Pago cancelado QA",
            monto=1500.0,
            aprobado=False,
        )

    assert TEST_PG_DSN is not None
    with psycopg.connect(TEST_PG_DSN) as connection:
        pago_rechazado = connection.execute(
            "SELECT COUNT(*) FROM pagos WHERE id_campus = 1 AND id_pago = %s",
            (base + 81,),
        ).fetchone()
        entrega_guardada = connection.execute(
            "SELECT COUNT(*) FROM entregas WHERE id_campus = 1 AND id_entrega = %s",
            (base + 70,),
        ).fetchone()

    assert pago_rechazado is not None and pago_rechazado[0] == 0
    assert entrega_guardada is not None and entrega_guardada[0] == 1
