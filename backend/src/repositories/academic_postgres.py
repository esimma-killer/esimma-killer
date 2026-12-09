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

    def listar_tareas_reales(self) -> list[dict[str, Any]]:
        """Carga tareas reales desde ambos shards."""
        resultado: list[dict[str, Any]] = []
        for id_campus in (1, 2):
            with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT t.id_tarea, c.clave_materia, t.titulo, t.descripcion,
                           t.fecha_limite, t.ponderacion
                    FROM tareas t
                    JOIN cursos c ON c.id_campus=t.id_campus AND c.id_curso=t.id_curso
                    WHERE t.id_campus=%s
                    ORDER BY t.id_tarea
                    """,
                    (id_campus,),
                )
                for row in cursor.fetchall():
                    resultado.append(
                        {
                            "id_tarea": str(row[0]),
                            "clave_materia": str(row[1]),
                            "titulo": str(row[2]),
                            "descripcion": str(row[3] or ""),
                            "fecha_limite": row[4],
                            "ponderacion": float(row[5]),
                            "id_campus": id_campus,
                        }
                    )
        return resultado

    def listar_entregas_reales(self) -> list[dict[str, Any]]:
        """Carga entregas reales desde ambos shards."""
        resultado: list[dict[str, Any]] = []
        for id_campus in (1, 2):
            with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT e.id_entrega, e.id_tarea, a.matricula, e.archivo_url,
                           e.hash_sha256, e.estado_entrega, e.calificacion,
                           e.retroalimentacion, e.fecha_entrega
                    FROM entregas e
                    JOIN alumnos a ON a.id_campus=e.id_campus AND a.id_alumno=e.id_alumno
                    WHERE e.id_campus=%s
                    ORDER BY e.id_entrega
                    """,
                    (id_campus,),
                )
                for row in cursor.fetchall():
                    resultado.append(
                        {
                            "id_entrega": str(row[0]),
                            "id_tarea": str(row[1]),
                            "matricula": str(row[2]),
                            "archivo_url": str(row[3] or ""),
                            "hash_sha256": str(row[4]),
                            "estado_entrega": str(row[5]),
                            "calificacion": row[6],
                            "retroalimentacion": str(row[7] or ""),
                            "fecha_entrega": row[8],
                            "id_campus": id_campus,
                        }
                    )
        return resultado

    def listar_inscripciones_reales(self) -> list[dict[str, Any]]:
        """Carga inscripciones reales desde ambos shards."""
        resultado: list[dict[str, Any]] = []
        for id_campus in (1, 2):
            with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT i.id_inscripcion, a.matricula, c.clave_materia,
                           i.fecha_inscripcion
                    FROM inscripciones i
                    JOIN alumnos a ON a.id_campus=i.id_campus AND a.id_alumno=i.id_alumno
                    JOIN cursos c ON c.id_campus=i.id_campus AND c.id_curso=i.id_curso
                    WHERE i.id_campus=%s
                    ORDER BY i.id_inscripcion
                    """,
                    (id_campus,),
                )
                for row in cursor.fetchall():
                    resultado.append(
                        {
                            "id_inscripcion": str(row[0]),
                            "matricula": str(row[1]),
                            "clave_materia": str(row[2]),
                            "fecha_inscripcion": row[3],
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

    def obtener_id_usuario_por_matricula(self, *, id_campus: int, matricula: str) -> int:
        """Obtiene el id_usuario real asociado a una matricula."""
        valor = matricula.strip().upper()
        with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
            cursor.execute(
                """
                SELECT u.id_usuario
                FROM usuarios u
                JOIN alumnos a ON a.id_usuario=u.id_usuario AND a.id_campus=%s
                WHERE UPPER(a.matricula)=%s OR u.id_usuario::text=%s
                LIMIT 1
                """,
                (id_campus, valor, matricula.strip()),
            )
            row = cursor.fetchone()
        if row is None:
            raise ValueError(f"Alumno con identificador '{matricula}' no fue encontrado.")
        return int(row[0])

    def obtener_id_alumno(self, *, id_campus: int, matricula: str) -> int:
        """Obtiene el id_alumno real por matricula o id de usuario."""
        valor = matricula.strip().upper()
        with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
            cursor.execute(
                """
                SELECT id_alumno FROM alumnos
                WHERE id_campus=%s
                  AND (UPPER(matricula)=%s OR id_usuario::text=%s)
                LIMIT 1
                """,
                (id_campus, valor, matricula.strip()),
            )
            row = cursor.fetchone()
        if row is None:
            raise ValueError(f"Alumno con identificador '{matricula}' no fue encontrado.")
        return int(row[0])

    def obtener_id_tarea(self, *, id_campus: int, id_tarea: str) -> int:
        """Obtiene el id_tarea numérico persistido."""
        texto = id_tarea.strip()
        try:
            id_numeric = int(texto)
        except ValueError:
            with self._postgres.transaction(id_campus) as connection, connection.cursor() as cursor:
                cursor.execute(
                    "SELECT id_tarea FROM tareas WHERE id_campus=%s AND id_tarea::text=%s LIMIT 1",
                    (id_campus, texto),
                )
                row = cursor.fetchone()
            if row is not None:
                return int(row[0])
            return abs(hash(texto)) % 2_000_000_000
        return id_numeric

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
