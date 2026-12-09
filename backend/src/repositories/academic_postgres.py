"""Operaciones transaccionales academicas sobre PostgreSQL."""

from datetime import UTC, datetime
from typing import Any

from src.repositories.postgres import PostgresRepository


class AcademicPostgresRepository:
    """Persiste inscripciones y entregas en el nodo del campus correspondiente."""

    def __init__(self, postgres: PostgresRepository) -> None:
        self._postgres = postgres

    def listar_materias_cursos(self) -> list[dict[str, Any]]:
        """Carga materias y cursos reales desde ambos shards PostgreSQL."""
        resultado: list[dict[str, Any]] = []
        for id_campus in (1, 2):
            with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT m.clave_materia, m.nombre_materia, m.departamento,
                           c.id_curso, c.periodo_semestral, c.cupo_maximo
                    FROM materias m
                    JOIN cursos c ON c.clave_materia=m.clave_materia
                    WHERE c.id_campus=%s
                    ORDER BY m.clave_materia
                    """,
                    (id_campus,),
                )
                for row in cursor.fetchall():
                    resultado.append(
                        {
                            "clave_materia": str(row[0]),
                            "nombre_materia": str(row[1]),
                            "departamento": str(row[2]),
                            "id_curso": int(row[3]),
                            "periodo_semestral": str(row[4]),
                            "cupo_maximo": int(row[5]),
                            "id_campus": id_campus,
                        }
                    )
        return resultado

    def listar_alumnos_reales(self) -> list[dict[str, Any]]:
        """Carga alumnos reales desde ambos shards PostgreSQL."""
        resultado: list[dict[str, Any]] = []
        for id_campus in (1, 2):
            with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT matricula, nombre_completo, carrera, semestre
                    FROM alumnos
                    WHERE id_campus=%s
                    ORDER BY matricula
                    """,
                    (id_campus,),
                )
                for row in cursor.fetchall():
                    resultado.append(
                        {
                            "matricula": str(row[0]),
                            "nombre_completo": str(row[1]),
                            "carrera": str(row[2]),
                            "semestre": int(row[3]),
                            "id_campus": id_campus,
                        }
                    )
        return resultado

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
        """Obtiene únicamente un curso existente, sin crear datos académicos."""
        with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
            cursor.execute(
                "SELECT id_curso FROM cursos WHERE id_campus=%s AND clave_materia=%s LIMIT 1",
                (id_campus, clave_materia),
            )
            row = cursor.fetchone()
        if row is None:
            raise ValueError("El curso solicitado no existe en PostgreSQL.")
        return int(row[0])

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
