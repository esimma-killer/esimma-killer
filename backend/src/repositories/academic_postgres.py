"""Operaciones transaccionales academicas sobre PostgreSQL."""

from datetime import UTC, datetime
from typing import Any

from src.repositories.postgres import PostgresRepository


class AcademicPostgresRepository:
    """Persiste inscripciones y entregas en el nodo del campus correspondiente."""

    def __init__(self, postgres: PostgresRepository) -> None:
        self._postgres = postgres

    def registrar_materia(
        self,
        *,
        clave_materia: str,
        nombre_materia: str,
        departamento: str,
        id_campus: int,
        cupo_maximo: int,
        periodo_semestral: str,
    ) -> dict[str, Any]:
        """Inserta una materia dentro de una transaccion por campus."""
        sql = """
            INSERT INTO materias (clave_materia, nombre_materia, departamento)
            VALUES (%s, %s, %s)
            ON CONFLICT (clave_materia) DO UPDATE
            SET nombre_materia = EXCLUDED.nombre_materia,
                departamento = EXCLUDED.departamento
        """
        with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
            cursor.execute(sql, (clave_materia, nombre_materia, departamento))
        return {
            "clave_materia": clave_materia,
            "nombre_materia": nombre_materia,
            "departamento": departamento,
            "id_campus": id_campus,
            "cupo_maximo": cupo_maximo,
            "periodo_semestral": periodo_semestral,
        }

    def registrar_tarea(
        self,
        *,
        id_campus: int,
        id_tarea: int,
        id_curso: int,
        titulo: str,
        descripcion: str,
        fecha_limite: datetime,
        ponderacion: float,
    ) -> dict[str, Any]:
        """Inserta una tarea dentro de una transaccion por campus."""
        sql = """
            INSERT INTO tareas
                (id_campus, id_tarea, id_curso, titulo, descripcion, fecha_limite, ponderacion)
            VALUES
                (%s, %s, %s, %s, %s, %s, %s)
            ON CONFLICT (id_campus, id_tarea) DO UPDATE
            SET titulo = EXCLUDED.titulo,
                descripcion = EXCLUDED.descripcion,
                fecha_limite = EXCLUDED.fecha_limite,
                ponderacion = EXCLUDED.ponderacion
        """
        with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
            cursor.execute(
                sql,
                (id_campus, id_tarea, id_curso, titulo, descripcion, fecha_limite, ponderacion),
            )
        return {
            "id_campus": id_campus,
            "id_tarea": id_tarea,
            "id_curso": id_curso,
            "titulo": titulo,
        }

    def obtener_id_curso(self, *, id_campus: int, clave_materia: str) -> int:
        """Obtiene el curso persistido o lo crea cuando aún no existe."""
        with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
            cursor.execute(
                "SELECT id_curso FROM cursos WHERE id_campus=%s AND clave_materia=%s LIMIT 1",
                (id_campus, clave_materia),
            )
            row = cursor.fetchone()
            if row is not None:
                return int(row[0])

            cursor.execute(
                "SELECT COALESCE(MAX(id_curso), 0) + 1 FROM cursos WHERE id_campus=%s",
                (id_campus,),
            )
            id_curso_row = cursor.fetchone()
            if id_curso_row is None:
                raise ValueError("No se pudo generar el identificador del curso.")
            id_curso = int(id_curso_row[0])
            cursor.execute(
                """
                SELECT id_profesor
                FROM profesores_publico
                WHERE id_campus=%s
                ORDER BY id_profesor
                LIMIT 1
                """,
                (id_campus,),
            )
            profesor = cursor.fetchone()
            if profesor is None:
                raise ValueError("No existe un profesor para crear el curso persistido.")
            id_profesor = int(profesor[0])
            cursor.execute(
                "SELECT clave_materia FROM materias WHERE clave_materia=%s LIMIT 1",
                (clave_materia,),
            )
            materia = cursor.fetchone()
            if materia is None:
                cursor.execute(
                    """
                    INSERT INTO materias
                        (clave_materia, nombre_materia, departamento)
                    VALUES
                        (%s, %s, 'Sistemas de Informacion')
                    ON CONFLICT (clave_materia) DO NOTHING
                    """,
                    (clave_materia, clave_materia),
                )
            cursor.execute(
                """
                INSERT INTO cursos
                    (id_campus, id_curso, clave_materia, id_profesor,
                     periodo_semestral, cupo_maximo)
                VALUES
                    (%s, %s, %s, %s, '2026-2', 30)
                ON CONFLICT (id_campus, id_curso) DO NOTHING
                """,
                (id_campus, id_curso, clave_materia, id_profesor),
            )
            cursor.execute(
                "SELECT id_curso FROM cursos WHERE id_campus=%s AND clave_materia=%s LIMIT 1",
                (id_campus, clave_materia),
            )
            creado = cursor.fetchone()
            if creado is None:
                raise ValueError(
                    "No se pudo persistir el curso para la materia y campus indicados."
                )
            return int(creado[0])

    def registrar_calificacion_entrega(
        self,
        *,
        id_campus: int,
        id_entrega: int,
        calificacion: float,
        retroalimentacion: str,
    ) -> None:
        """Actualiza una calificacion y retroalimentacion persistidas en PostgreSQL."""
        sql = """
            UPDATE entregas
            SET calificacion=%s,
                retroalimentacion=%s
            WHERE id_campus=%s AND id_entrega=%s
        """
        with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
            cursor.execute(sql, (calificacion, retroalimentacion, id_campus, id_entrega))

    def inscribir(
        self,
        *,
        id_campus: int,
        id_alumno: int,
        id_curso: int,
        id_inscripcion: int,
    ) -> dict[str, Any]:
        """Registra una inscripcion con validacion de cupo en una transaccion."""
        sql = """
            CALL registrar_inscripcion(
                %s::SMALLINT, %s::BIGINT, %s::BIGINT, %s::BIGINT
            )
        """
        fecha = datetime.now(UTC)
        with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
            cursor.execute(sql, (id_campus, id_inscripcion, id_alumno, id_curso))
        return {
            "id_campus": id_campus,
            "id_inscripcion": id_inscripcion,
            "id_alumno": id_alumno,
            "id_curso": id_curso,
            "fecha_inscripcion": fecha.isoformat(),
        }

    def registrar_entrega(
        self,
        *,
        id_campus: int,
        id_entrega: int,
        id_tarea: int,
        id_alumno: int,
        archivo_url: str,
        hash_sha256: str,
        estado_entrega: str,
        calificacion: float | None = None,
        retroalimentacion: str | None = None,
    ) -> dict[str, Any]:
        """Inserta una entrega dentro de una transaccion ACID por campus."""
        sql = """
            INSERT INTO entregas
                (id_campus, id_entrega, id_tarea, id_alumno, fecha_entrega,
                 archivo_url, hash_sha256, estado_entrega, calificacion, retroalimentacion)
            VALUES
                (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
        """
        fecha = datetime.now(UTC)
        with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
            cursor.execute(
                sql,
                (
                    id_campus,
                    id_entrega,
                    id_tarea,
                    id_alumno,
                    fecha,
                    archivo_url,
                    hash_sha256,
                    estado_entrega,
                    calificacion,
                    retroalimentacion,
                ),
            )
        return {
            "id_campus": id_campus,
            "id_entrega": id_entrega,
            "id_tarea": id_tarea,
            "id_alumno": id_alumno,
            "fecha_entrega": fecha.isoformat(),
            "archivo_url": archivo_url,
            "hash_sha256": hash_sha256,
            "estado_entrega": estado_entrega,
        }

    def procesar_pago(
        self,
        *,
        id_campus: int,
        id_pago: int,
        id_usuario: int,
        concepto: str,
        monto: float,
        aprobado: bool,
    ) -> dict[str, Any]:
        """Registra un pago aprobado; si se cancela, la transaccion se revierte."""
        sql = """
            CALL registrar_pago(
                %s::BIGINT, %s::BIGINT, %s::SMALLINT,
                %s::VARCHAR, %s::NUMERIC, %s::BOOLEAN
            )
        """
        fecha = datetime.now(UTC)
        with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
            cursor.execute(
                sql,
                (id_pago, id_usuario, id_campus, concepto, monto, aprobado),
            )
        return {
            "id_pago": id_pago,
            "id_usuario": id_usuario,
            "id_campus": id_campus,
            "concepto": concepto,
            "monto": monto,
            "estado": "PAGADO",
            "fecha_pago": fecha.isoformat(),
        }
