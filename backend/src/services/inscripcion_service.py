"""Servicio de gestion academica e inscripciones con manejo try-except-else-finally."""

from datetime import UTC, datetime, timedelta
from threading import RLock
from typing import Any

import psycopg

from src.core.config import get_settings
from src.domain.academico import Calificacion, Entrega, Inscripcion, Materia, Tarea
from src.domain.enums import CampusUAA, EstadoInscripcion, EstatusAcademico, RolSistema
from src.domain.exceptions import (
    DominioError,
    InscripcionInvalidaError,
    RecursoNoEncontradoError,
    ValidacionDominioError,
)
from src.domain.personas import Administrativo, Alumno, Profesor
from src.repositories.academic_postgres import AcademicPostgresRepository
from src.repositories.postgres import PostgresRepository


class InscripcionService:
    """Coordina reglas de negocio para alumnos, materias, inscripciones, tareas y calificaciones."""

    def __init__(self, cargar_semilla: bool = True) -> None:
        self._lock = RLock()
        self._alumnos: dict[str, Alumno] = {}
        self._materias: dict[str, Materia] = {}
        self._inscripciones: dict[str, Inscripcion] = {}
        self._calificaciones: list[Calificacion] = []
        self._tareas: dict[str, Tarea] = {}
        self._entregas: dict[str, Entrega] = {}
        self._calificaciones_entrega: dict[str, dict[str, Any]] = {}
        self._profesores: dict[str, Profesor] = {}
        self._administrativos: dict[str, Administrativo] = {}
        self._logs_actividad: list[dict[str, Any]] = []
        self._operaciones_en_curso: set[str] = set()
        self._postgres_academico = AcademicPostgresRepository(PostgresRepository(get_settings()))

        if cargar_semilla:
            self._inicializar_datos_sinteticos()
        else:
            try:
                self._cargar_datos_reales_desde_postgres()
            except psycopg.Error:
                # Produccion mantiene la operacion sin semilla si el shard no esta disponible.
                pass

    def _cargar_datos_reales_desde_postgres(self) -> None:
        """Carga exclusivamente alumnos y materias existentes en PostgreSQL."""
        for alumno_row in self._postgres_academico.listar_alumnos_reales():
            nombre_completo = str(alumno_row["nombre_completo"])
            partes = nombre_completo.split(maxsplit=1)
            nombre = partes[0] if partes else "Alumno"
            apellidos = partes[1] if len(partes) > 1 else "Institucional"
            matricula_real = str(alumno_row["matricula"])
            curp_sintetica = ("SX" + matricula_real.upper().replace("AL", "AL")).replace("-", "")
            curp_sintetica = (curp_sintetica + "00000000000000")[:18]
            alumno = Alumno(
                nombre=nombre,
                apellidos=apellidos,
                curp=curp_sintetica,
                email=f"{str(alumno_row['matricula']).lower()}@edu.uaa.mx",
                matricula=matricula_real,
                id_campus=CampusUAA(int(alumno_row["id_campus"])),
                carrera=str(alumno_row["carrera"]),
                semestre=int(alumno_row["semestre"]),
            )
            clave_compuesta = f"{int(alumno_row['id_campus'])}:{alumno.matricula.upper()}"
            self._alumnos[clave_compuesta] = alumno

        for materia_row in self._postgres_academico.listar_materias_cursos():
            nombre = str(materia_row["nombre_materia"]).strip()
            if not nombre or any(ch.isdigit() for ch in nombre):
                continue
            materia = Materia(
                clave=str(materia_row["clave_materia"]),
                nombre=nombre,
                creditos=8,
                cupo_maximo=int(materia_row["cupo_maximo"]),
                id_campus=CampusUAA(int(materia_row["id_campus"])),
                periodo_semestral=str(materia_row["periodo_semestral"]),
            )
            self._materias[materia.clave.upper()] = materia

        for tarea_row in self._postgres_academico.listar_tareas_reales():
            fecha_limite = tarea_row["fecha_limite"]
            if not isinstance(fecha_limite, datetime):
                fecha_limite = datetime.now(UTC)
            tarea = Tarea(
                id_tarea=str(tarea_row["id_tarea"]),
                materia_clave=str(tarea_row["clave_materia"]),
                titulo=str(tarea_row["titulo"]),
                descripcion=str(tarea_row["descripcion"]),
                fecha_limite=fecha_limite,
                ponderacion=float(tarea_row["ponderacion"]),
            )
            self._tareas[tarea.id_tarea] = tarea

        for inscripcion_row in self._postgres_academico.listar_inscripciones_reales():
            matricula = str(inscripcion_row["matricula"])
            clave_alumno = f"{int(inscripcion_row['id_campus'])}:{matricula.upper()}"
            alumno = self._alumnos.get(clave_alumno)
            materia = self._materias.get(str(inscripcion_row["clave_materia"]).upper())
            if alumno is None or materia is None:
                continue
            inscripcion = Inscripcion(
                folio=f"INS-{inscripcion_row['id_inscripcion']}",
                alumno=alumno,
                materia=materia,
                periodo="2026-2",
                fecha_inscripcion=inscripcion_row["fecha_inscripcion"],
                estado=EstadoInscripcion.CONFIRMADA,
            )
            self._inscripciones[inscripcion.folio] = inscripcion

        for entrega_row in self._postgres_academico.listar_entregas_reales():
            clave_alumno = (
                f"{int(entrega_row['id_campus'])}:{str(entrega_row['matricula']).upper()}"
            )
            alumno = self._alumnos.get(clave_alumno)
            tarea = self._tareas.get(str(entrega_row["id_tarea"]))
            if alumno is None or tarea is None:
                continue
            entrega = Entrega(
                id_entrega=str(entrega_row["id_entrega"]),
                tarea=tarea,
                alumno_matricula=alumno.matricula,
                archivo_url=str(entrega_row["archivo_url"]),
                contenido_bytes=str(entrega_row["hash_sha256"]).encode("utf-8"),
                fecha_entrega=entrega_row["fecha_entrega"],
            )
            self._entregas[entrega.id_entrega] = entrega

    def _inicializar_datos_sinteticos(self) -> None:
        """Carga datos sinteticos iniciales para Campus Central (1) y Campus Sur (2)."""
        alumno_central = Alumno(
            nombre="Gael Emiliano",
            apellidos="Nefarole Lopez",
            curp="NEFG040101HDFRNN01",
            email="al345678@edu.uaa.mx",
            matricula="ID345678",
            id_campus=CampusUAA.CENTRAL,
            carrera="Ingenieria en Sistemas Computacionales",
            semestre=6,
            estatus_academico=EstatusAcademico.ACTIVO,
        )
        alumno_sur = Alumno(
            nombre="Angel Azael",
            apellidos="Fajardo Espino",
            curp="FAEA040202HDFRNN02",
            email="al345679@edu.uaa.mx",
            matricula="ID345679",
            id_campus=CampusUAA.SUR,
            carrera="Ingenieria en Sistemas Computacionales",
            semestre=6,
            estatus_academico=EstatusAcademico.ACTIVO,
        )
        alumno_demo = Alumno(
            nombre="Alumno",
            apellidos="Central Demo",
            curp="AUCG040101HDFRNN05",
            email="alumno.central@edu.uaa.mx",
            matricula="1001",
            id_campus=CampusUAA.CENTRAL,
            carrera="Ingenieria en Sistemas Computacionales",
            semestre=6,
            estatus_academico=EstatusAcademico.ACTIVO,
        )
        alumno_cuenta_csv = Alumno(
            nombre="Alumno",
            apellidos="Cuenta CSV",
            curp="AUCG040101HDFRNN06",
            email="al000001@edu.uaa.mx",
            matricula="al000001",
            id_campus=CampusUAA.CENTRAL,
            carrera="Ingenieria en Sistemas Computacionales",
            semestre=6,
            estatus_academico=EstatusAcademico.ACTIVO,
        )
        self._alumnos[alumno_central.matricula] = alumno_central
        self._alumnos[alumno_sur.matricula] = alumno_sur
        self._alumnos[alumno_demo.matricula] = alumno_demo
        self._alumnos[alumno_cuenta_csv.matricula] = alumno_cuenta_csv

        prof_central = Profesor(
            nombre="David",
            apellidos="Montoya",
            curp="MOND800101HDFRNN03",
            email="dr.davidmontoya.dcat@gmail.com",
            numero_empleado="DOC-1001",
            departamento="Sistemas de Informacion",
            cubiculo="Edificio 48 - Cubiculo 12",
            id_campus=CampusUAA.CENTRAL,
        )
        self._profesores[prof_central.numero_empleado] = prof_central

        admin_lider = Administrativo(
            nombre="Francisco Javier",
            apellidos="Sanchez Vallin",
            curp="SAVF040303HDFRNN04",
            email="francisco.sanchez@edu.uaa.mx",
            numero_empleado="ADM-2001",
            departamento="Coordinacion de Sistemas Computacionales",
            rol=RolSistema.COORDINADOR,
            id_campus=CampusUAA.CENTRAL,
        )
        self._administrativos[admin_lider.numero_empleado] = admin_lider

        materia_dist = Materia(
            clave="ISC-601",
            nombre="Bases de Datos Distribuidas",
            creditos=8,
            cupo_maximo=30,
            id_campus=CampusUAA.CENTRAL,
            periodo_semestral="2026-2",
        )
        materia_seg = Materia(
            clave="ISC-602",
            nombre="Seguridad en Sistemas de Computo",
            creditos=8,
            cupo_maximo=25,
            id_campus=CampusUAA.CENTRAL,
            periodo_semestral="2026-2",
            prerrequisitos=["ISC-501"],
        )
        materia_flutter = Materia(
            clave="ISC-603",
            nombre="Programacion Web y Multiplataforma",
            creditos=8,
            cupo_maximo=30,
            id_campus=CampusUAA.SUR,
            periodo_semestral="2026-2",
        )
        materias_central = [
            Materia(
                clave="ISC-604",
                nombre="Arquitectura de Software",
                creditos=8,
                cupo_maximo=28,
                id_campus=CampusUAA.CENTRAL,
                periodo_semestral="2026-2",
            ),
            Materia(
                clave="ISC-605",
                nombre="Inteligencia Artificial",
                creditos=8,
                cupo_maximo=24,
                id_campus=CampusUAA.CENTRAL,
                periodo_semestral="2026-2",
            ),
            Materia(
                clave="ISC-606",
                nombre="Redes de Computadoras",
                creditos=8,
                cupo_maximo=30,
                id_campus=CampusUAA.CENTRAL,
                periodo_semestral="2026-2",
            ),
            Materia(
                clave="ISC-607",
                nombre="Gestion de Proyectos de Software",
                creditos=6,
                cupo_maximo=26,
                id_campus=CampusUAA.CENTRAL,
                periodo_semestral="2026-2",
            ),
        ]
        materias_sur = [
            Materia(
                clave="ISC-608",
                nombre="Desarrollo de Aplicaciones Moviles",
                creditos=8,
                cupo_maximo=28,
                id_campus=CampusUAA.SUR,
                periodo_semestral="2026-2",
            ),
            Materia(
                clave="ISC-611",
                nombre="Computo en la Nube",
                creditos=8,
                cupo_maximo=25,
                id_campus=CampusUAA.SUR,
                periodo_semestral="2026-2",
            ),
            Materia(
                clave="ISC-610",
                nombre="Analitica de Datos",
                creditos=8,
                cupo_maximo=25,
                id_campus=CampusUAA.SUR,
                periodo_semestral="2026-2",
            ),
        ]
        self._materias[materia_dist.clave] = materia_dist
        self._materias[materia_seg.clave] = materia_seg
        self._materias[materia_flutter.clave] = materia_flutter
        for materia in [*materias_central, *materias_sur]:
            self._materias[materia.clave] = materia

        tarea_shard = Tarea(
            id_tarea="TAR-001",
            materia_clave="ISC-601",
            titulo="Practica 01: Organizacion de datos por campus",
            descripcion=(
                "Documenta la organizacion distribuida de la informacion "
                "academica por campus y su disponibilidad."
            ),
            fecha_limite=datetime.now(UTC) + timedelta(days=7),
            ponderacion=20.0,
        )
        self._tareas[tarea_shard.id_tarea] = tarea_shard

    @property
    def logs_actividad(self) -> list[dict[str, Any]]:
        """Devuelve la bitacora de eventos con formato de la coleccion logs_actividad (MongoDB)."""
        with self._lock:
            return list(self._logs_actividad)

    def registrar_alumno(self, alumno: Alumno) -> Alumno:
        """Registra un nuevo alumno validando unicidad de matricula."""
        with self._lock:
            if alumno.matricula in self._alumnos:
                raise ValidacionDominioError(
                    mensaje=(
                        f"El alumno con matricula '{alumno.matricula}' ya se encuentra registrado."
                    ),
                    campo="matricula",
                )
            self._alumnos[alumno.matricula] = alumno
            return alumno

    def obtener_alumno(self, matricula: str, id_campus: int | None = None) -> Alumno:
        """Busca un alumno por matricula y, si se conoce, por su campus real."""
        clave = matricula.strip().upper()
        with self._lock:
            if id_campus is not None:
                alumno = self._alumnos.get(f"{int(id_campus)}:{clave}")
            else:
                coincidencias = [
                    value
                    for key, value in self._alumnos.items()
                    if key.upper().endswith(":" + clave)
                ]
                alumno = coincidencias[0] if len(coincidencias) == 1 else None
        if not alumno:
            raise RecursoNoEncontradoError(recurso="Alumno", identificador=clave)
        return alumno

    def listar_alumnos(self, id_campus: int | None = None) -> list[Alumno]:
        """Lista los alumnos registrados, opcionalmente filtrados por Shard Key id_campus."""
        with self._lock:
            alumnos = list(self._alumnos.values())
        if id_campus is not None:
            return [a for a in alumnos if int(a.id_campus) == int(id_campus)]
        return alumnos

    def registrar_materia(self, materia: Materia) -> Materia:
        """Registra una nueva materia validando unicidad de clave."""
        with self._lock:
            if materia.clave in self._materias:
                raise ValidacionDominioError(
                    mensaje=f"La materia con clave '{materia.clave}' ya existe.",
                    campo="clave",
                )
            self._postgres_academico.registrar_materia(
                clave_materia=materia.clave,
                nombre_materia=materia.nombre,
                departamento="Sistemas de Informacion",
                id_campus=int(materia.id_campus),
                cupo_maximo=materia.cupo_maximo,
                periodo_semestral=materia.periodo_semestral,
            )
            self._materias[materia.clave] = materia
            return materia

    def obtener_materia(self, clave: str) -> Materia:
        """Obtiene una materia por su clave o lanza RecursoNoEncontradoError."""
        codigo = clave.strip().upper()
        with self._lock:
            materia = self._materias.get(codigo)
        if not materia:
            raise RecursoNoEncontradoError(recurso="Materia", identificador=codigo)
        return materia

    def listar_materias(self, id_campus: int | None = None) -> list[Materia]:
        """Lista las materias ofertadas, opcionalmente filtradas por id_campus."""
        with self._lock:
            materias = list(self._materias.values())
        if id_campus is not None:
            return [m for m in materias if int(m.id_campus) == int(id_campus)]
        return materias

    def registrar_calificacion(self, calificacion: Calificacion) -> Calificacion:
        """Registra una calificacion previa o final de un alumno."""
        with self._lock:
            self.obtener_alumno(calificacion.alumno_matricula)
            self._calificaciones.append(calificacion)
            return calificacion

    def obtener_materias_aprobadas(self, alumno_matricula: str) -> set[str]:
        """Devuelve el conjunto de claves de materias aprobadas por un alumno."""
        mat = alumno_matricula.strip().upper()
        with self._lock:
            return {
                c.materia_clave
                for c in self._calificaciones
                if c.alumno_matricula == mat and c.esta_aprobada
            }

    def inscribir_alumno(
        self,
        folio: str,
        alumno_matricula: str,
        materia_clave: str,
        periodo: str = "2026-2",
        ip_origen: str = "127.0.0.1",
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Procesa una inscripcion atomica con lock y estructura try-except-else-finally."""
        with self._lock:
            return self._inscribir_alumno_atomico(
                folio=folio,
                alumno_matricula=alumno_matricula,
                materia_clave=materia_clave,
                periodo=periodo,
                ip_origen=ip_origen,
                id_campus=id_campus,
            )

    def _inscribir_alumno_atomico(
        self,
        folio: str,
        alumno_matricula: str,
        materia_clave: str,
        periodo: str = "2026-2",
        ip_origen: str = "127.0.0.1",
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Ejecuta validaciones y actualizacion de cupo de forma serializada bajo lock."""
        llave_operacion = f"{alumno_matricula.strip().upper()}:{materia_clave.strip().upper()}"
        self._operaciones_en_curso.add(llave_operacion)
        resultado_auditoria = "ERROR"
        detalle_auditoria = "Operacion iniciada"
        campus_detectado = int(CampusUAA.CENTRAL)

        try:
            folio_limpio = folio.strip().upper()
            if not folio_limpio:
                raise ValidacionDominioError(
                    mensaje="El folio de inscripcion es obligatorio.",
                    campo="folio",
                )
            if folio_limpio in self._inscripciones:
                raise InscripcionInvalidaError(
                    mensaje=f"El folio de inscripcion '{folio_limpio}' ya fue utilizado.",
                    alumno_matricula=alumno_matricula,
                    materia_clave=materia_clave,
                    motivo="FOLIO_DUPLICADO",
                )

            alumno = self.obtener_alumno(alumno_matricula, id_campus=id_campus)
            campus_detectado = int(alumno.id_campus)
            materia = self.obtener_materia(materia_clave)

            if not alumno.puede_inscribirse():
                raise InscripcionInvalidaError(
                    mensaje=(
                        f"El alumno '{alumno.matricula}' no puede inscribirse debido a su "
                        f"estatus '{alumno.estatus_academico.value}'."
                    ),
                    alumno_matricula=alumno.matricula,
                    materia_clave=materia.clave,
                    motivo="ALUMNO_NO_ELEGIBLE",
                )

            if alumno.id_campus != materia.id_campus:
                raise InscripcionInvalidaError(
                    mensaje=(
                        f"Conflicto de Shard Key (id_campus): el alumno pertenece a "
                        f"{alumno.id_campus.name} ({int(alumno.id_campus)}) y la materia "
                        f"se imparte en {materia.id_campus.name} ({int(materia.id_campus)})."
                    ),
                    alumno_matricula=alumno.matricula,
                    materia_clave=materia.clave,
                    motivo="SHARD_CAMPUS_MISMATCH",
                )

            if not materia.tiene_cupo_disponible:
                raise InscripcionInvalidaError(
                    mensaje=f"La materia '{materia.clave}' no cuenta con cupo disponible.",
                    alumno_matricula=alumno.matricula,
                    materia_clave=materia.clave,
                    motivo="SIN_CUPO",
                )

            for ins_existente in self._inscripciones.values():
                if (
                    ins_existente.alumno.matricula == alumno.matricula
                    and ins_existente.materia.clave == materia.clave
                    and ins_existente.periodo == periodo
                ):
                    raise InscripcionInvalidaError(
                        mensaje=(
                            f"El alumno '{alumno.matricula}' ya esta inscrito en "
                            f"'{materia.clave}' para el periodo '{periodo}'."
                        ),
                        alumno_matricula=alumno.matricula,
                        materia_clave=materia.clave,
                        motivo="INSCRIPCION_DUPLICADA",
                    )

            if materia.prerrequisitos:
                aprobadas = self.obtener_materias_aprobadas(alumno.matricula)
                faltantes = [req for req in materia.prerrequisitos if req not in aprobadas]
                if faltantes:
                    raise InscripcionInvalidaError(
                        mensaje=(
                            f"El alumno '{alumno.matricula}' no ha acreditado los "
                            f"prerrequisitos de '{materia.clave}': {', '.join(faltantes)}."
                        ),
                        alumno_matricula=alumno.matricula,
                        materia_clave=materia.clave,
                        motivo="PRERREQUISITOS_NO_ACREDITADOS",
                        detalles={"prerrequisitos_faltantes": faltantes},
                    )

            nueva_inscripcion = Inscripcion(
                folio=folio_limpio,
                alumno=alumno,
                materia=materia,
                periodo=periodo,
            )

        except DominioError as exc:
            detalle_auditoria = f"{exc.codigo_error}: {exc.mensaje}"
            raise
        except (ValueError, TypeError) as exc:
            detalle_auditoria = f"Error de validacion en datos de inscripcion: {exc}"
            raise InscripcionInvalidaError(
                mensaje=str(exc),
                alumno_matricula=alumno_matricula,
                materia_clave=materia_clave,
                motivo="DATOS_INVALIDOS",
            ) from exc
        else:
            id_curso = self._postgres_academico.obtener_id_curso(
                id_campus=int(nueva_inscripcion.alumno.id_campus),
                clave_materia=nueva_inscripcion.materia.clave,
            )
            id_alumno = self._postgres_academico.obtener_id_alumno(
                id_campus=int(nueva_inscripcion.alumno.id_campus),
                matricula=nueva_inscripcion.alumno.matricula,
            )
            try:
                self._postgres_academico.inscribir(
                    id_campus=int(nueva_inscripcion.alumno.id_campus),
                    id_alumno=id_alumno,
                    id_curso=id_curso,
                    id_inscripcion=abs(hash(nueva_inscripcion.folio)) % 2_000_000_000,
                )
            except psycopg.Error as exc:
                mensaje = str(exc).strip()
                if "duplicate key" in mensaje.lower() or "ya esta inscrito" in mensaje.lower():
                    raise InscripcionInvalidaError(
                        mensaje=(
                            "El alumno ya esta inscrito en esta materia para el "
                            "periodo seleccionado."
                        ),
                        alumno_matricula=nueva_inscripcion.alumno.matricula,
                        materia_clave=materia.clave,
                        motivo="INSCRIPCION_DUPLICADA",
                    ) from exc
                if "cupo completo" in mensaje.lower():
                    raise InscripcionInvalidaError(
                        mensaje=f"La materia '{materia.clave}' no cuenta con cupo disponible.",
                        alumno_matricula=nueva_inscripcion.alumno.matricula,
                        materia_clave=materia.clave,
                        motivo="SIN_CUPO",
                    ) from exc
                raise InscripcionInvalidaError(
                    mensaje="No fue posible persistir la inscripcion en PostgreSQL.",
                    alumno_matricula=nueva_inscripcion.alumno.matricula,
                    materia_clave=materia.clave,
                    motivo="PERSISTENCIA_POSTGRESQL",
                ) from exc
            materia.incrementar_cupo()
            nueva_inscripcion.confirmar()
            self._inscripciones[nueva_inscripcion.folio] = nueva_inscripcion
            resultado_auditoria = "EXITO"
            detalle_auditoria = (
                f"Inscripcion confirmada con folio {nueva_inscripcion.folio} en {materia.clave}."
            )
            resumen = nueva_inscripcion.to_dict()
            resumen["cupo_restante"] = materia.lugares_disponibles
            return resumen
        finally:
            self._operaciones_en_curso.discard(llave_operacion)
            self._logs_actividad.append(
                {
                    "id_usuario": alumno_matricula.strip().upper(),
                    "rol": RolSistema.ESTUDIANTE.value,
                    "campus": campus_detectado,
                    "accion": "inscripcion_materia",
                    "ip_origen": ip_origen,
                    "timestamp": datetime.now(UTC).isoformat(),
                    "resultado": resultado_auditoria,
                    "detalle": detalle_auditoria,
                }
            )

    def registrar_entrega_tarea(
        self,
        id_entrega: str,
        id_tarea: str,
        alumno_matricula: str,
        archivo_url: str,
        contenido_texto: str = "entrega_sintetica_uaa",
    ) -> dict[str, Any]:
        """Registra la entrega de una tarea calculando su hash SHA-256 y puntualidad."""
        with self._lock:
            alumno = self.obtener_alumno(alumno_matricula)
            codigo_tarea = id_tarea.strip().upper()
            tarea = self._tareas.get(codigo_tarea)
            if not tarea:
                raise RecursoNoEncontradoError(recurso="Tarea", identificador=codigo_tarea)

            entrega = Entrega(
                id_entrega=id_entrega,
                tarea=tarea,
                alumno_matricula=alumno.matricula,
                archivo_url=archivo_url,
                contenido_bytes=contenido_texto.encode("utf-8"),
            )
            try:
                id_entrega_num = int(entrega.id_entrega)
            except ValueError:
                id_entrega_num = abs(hash(entrega.id_entrega)) % 2_000_000_000
            try:
                id_tarea_num = int(entrega.tarea.id_tarea)
            except ValueError:
                id_tarea_num = self._postgres_academico.obtener_id_tarea(
                    id_campus=int(alumno.id_campus),
                    id_tarea=entrega.tarea.id_tarea,
                )
            id_alumno_num = self._postgres_academico.obtener_id_alumno(
                id_campus=int(alumno.id_campus),
                matricula=entrega.alumno_matricula,
            )
            self._postgres_academico.registrar_entrega(
                id_campus=int(alumno.id_campus),
                id_entrega=id_entrega_num,
                id_tarea=id_tarea_num,
                id_alumno=id_alumno_num,
                archivo_url=entrega.archivo_url,
                hash_sha256=entrega.hash_sha256,
                estado_entrega=entrega.estado_entrega.value,
            )
            self._entregas[entrega.id_entrega] = entrega
            self._logs_actividad.append(
                {
                    "id_usuario": alumno.matricula,
                    "rol": RolSistema.ESTUDIANTE.value,
                    "campus": int(alumno.id_campus),
                    "accion": "subir_entrega_tarea",
                    "ip_origen": "127.0.0.1",
                    "timestamp": datetime.now(UTC).isoformat(),
                    "resultado": "EXITO",
                    "detalle": f"Entrega {entrega.id_entrega} ({entrega.estado_entrega.value})",
                }
            )
            return entrega.to_dict()

    def listar_inscripciones(self) -> list[dict[str, Any]]:
        """Devuelve todas las inscripciones confirmadas o registradas."""
        with self._lock:
            return [ins.to_dict() for ins in self._inscripciones.values()]

    # ------------------------------------------------------------------
    # Tareas, entregas, calificaciones y horarios (Issue #50)
    # ------------------------------------------------------------------

    def _tarea_enriquecida(
        self,
        tarea: Tarea,
        alumno_matricula: str | None = None,
    ) -> dict[str, Any]:
        """Agrega materia, campus, estado y entrega del alumno a una tarea."""
        materia = self._materias.get(tarea.materia_clave)
        campus = int(materia.id_campus) if materia else 1
        datos = tarea.to_dict()
        datos["materia_nombre"] = materia.nombre if materia else tarea.materia_clave
        datos["id_campus"] = campus
        datos["estado"] = "VENCIDA" if tarea.esta_vencida() else "PENDIENTE"
        datos["calificacion"] = None
        datos["retroalimentacion"] = None
        datos["id_entrega"] = None

        if alumno_matricula:
            matricula = alumno_matricula.strip().upper()
            entrega = next(
                (
                    e
                    for e in self._entregas.values()
                    if e.tarea.id_tarea == tarea.id_tarea and e.alumno_matricula == matricula
                ),
                None,
            )
            if entrega:
                datos["id_entrega"] = entrega.id_entrega
                datos["estado"] = "ENTREGADA"
                nota = self._calificaciones_entrega.get(entrega.id_entrega)
                if nota:
                    datos["estado"] = "CALIFICADA"
                    datos["calificacion"] = nota["calificacion"]
                    datos["retroalimentacion"] = nota["retroalimentacion"]
        return datos

    def _entrega_enriquecida(self, entrega: Entrega) -> dict[str, Any]:
        """Agrega materia, campus, titulo y calificacion a una entrega."""
        tarea = entrega.tarea
        materia = self._materias.get(tarea.materia_clave)
        datos = entrega.to_dict()
        datos["materia_clave"] = tarea.materia_clave
        datos["materia_nombre"] = materia.nombre if materia else tarea.materia_clave
        datos["id_campus"] = int(materia.id_campus) if materia else 1
        datos["titulo_tarea"] = tarea.titulo
        datos["ponderacion"] = tarea.ponderacion
        nota = self._calificaciones_entrega.get(entrega.id_entrega)
        datos["calificacion"] = nota["calificacion"] if nota else None
        datos["retroalimentacion"] = nota["retroalimentacion"] if nota else None
        datos["fecha_calificacion"] = nota["fecha_calificacion"] if nota else None
        return datos

    def listar_tareas(
        self,
        id_campus: int | None = None,
        alumno_matricula: str | None = None,
    ) -> list[dict[str, Any]]:
        """Lista tareas enriquecidas y opcionalmente el estado de un alumno."""
        with self._lock:
            tareas = [
                self._tarea_enriquecida(tarea, alumno_matricula) for tarea in self._tareas.values()
            ]
        if id_campus is not None:
            tareas = [t for t in tareas if int(t["id_campus"]) == int(id_campus)]
        return tareas

    def crear_tarea(
        self,
        materia_clave: str,
        titulo: str,
        fecha_limite: datetime,
        ponderacion: float,
        descripcion: str = "",
        id_tarea: str | None = None,
    ) -> dict[str, Any]:
        """Publica una tarea nueva validando materia, fecha y ponderacion."""
        with self._lock:
            materia = self.obtener_materia(materia_clave)
            if fecha_limite <= datetime.now(UTC):
                raise ValidacionDominioError(
                    mensaje="La fecha limite debe estar en el futuro.",
                    campo="fecha_limite",
                )
            identificador = (
                id_tarea.strip().upper()
                if id_tarea and id_tarea.strip()
                else f"TAR-{int(datetime.now(UTC).timestamp() * 1000)}"
            )
            if identificador in self._tareas:
                raise ValidacionDominioError(
                    mensaje=f"La tarea '{identificador}' ya existe.",
                    campo="id_tarea",
                )
            tarea = Tarea(
                id_tarea=identificador,
                materia_clave=materia.clave,
                titulo=titulo,
                fecha_limite=fecha_limite,
                ponderacion=ponderacion,
                descripcion=descripcion,
            )
            sufijo_tarea = identificador.split("-")[-1]
            id_tarea_num = (
                int(sufijo_tarea)
                if sufijo_tarea.isdigit()
                else abs(hash(identificador)) % 2_000_000_000
            )
            id_curso_num = self._postgres_academico.obtener_id_curso(
                id_campus=int(materia.id_campus),
                clave_materia=materia.clave,
            )
            self._postgres_academico.registrar_tarea(
                id_campus=int(materia.id_campus),
                id_tarea=id_tarea_num,
                id_curso=id_curso_num,
                titulo=tarea.titulo,
                descripcion=tarea.descripcion,
                fecha_limite=tarea.fecha_limite,
                ponderacion=tarea.ponderacion,
            )
            self._tareas = {tarea.id_tarea: tarea, **self._tareas}
            self._logs_actividad.append(
                {
                    "id_usuario": "DOCENTE",
                    "rol": RolSistema.PROFESOR.value,
                    "campus": int(materia.id_campus),
                    "accion": "publicar_tarea",
                    "ip_origen": "127.0.0.1",
                    "timestamp": datetime.now(UTC).isoformat(),
                    "resultado": "EXITO",
                    "detalle": f"Tarea {tarea.id_tarea} publicada en {materia.clave}.",
                }
            )
            return self._tarea_enriquecida(tarea)

    def listar_entregas(
        self,
        id_tarea: str | None = None,
        id_campus: int | None = None,
        alumno_matricula: str | None = None,
    ) -> list[dict[str, Any]]:
        """Lista entregas enriquecidas y filtrables por tarea, campus o alumno."""
        with self._lock:
            entregas = [self._entrega_enriquecida(e) for e in self._entregas.values()]
        if id_tarea:
            clave = id_tarea.strip().upper()
            entregas = [e for e in entregas if e["id_tarea"] == clave]
        if id_campus is not None:
            entregas = [e for e in entregas if int(e["id_campus"]) == int(id_campus)]
        if alumno_matricula:
            matricula = alumno_matricula.strip().upper()
            entregas = [e for e in entregas if e["alumno_matricula"] == matricula]
        return entregas

    def calificar_entrega(
        self,
        id_entrega: str,
        calificacion: float,
        retroalimentacion: str = "",
    ) -> dict[str, Any]:
        """Registra la calificacion y retroalimentacion de una entrega concreta."""
        with self._lock:
            clave = id_entrega.strip().upper()
            entrega = self._entregas.get(clave)
            if not entrega:
                raise RecursoNoEncontradoError(
                    recurso="Entrega",
                    identificador=clave,
                )
            if calificacion < 0.0 or calificacion > 10.0:
                raise ValidacionDominioError(
                    mensaje="La calificacion debe estar entre 0.0 y 10.0.",
                    campo="calificacion",
                )
            sufijo_entrega = clave.split("-")[-1]
            id_entrega_num = (
                int(sufijo_entrega)
                if sufijo_entrega.isdigit()
                else abs(hash(clave)) % 2_000_000_000
            )
            id_campus_entrega = int(
                self._materias[entrega.tarea.materia_clave].id_campus
                if entrega.tarea.materia_clave in self._materias
                else 1
            )
            self._postgres_academico.registrar_calificacion_entrega(
                id_campus=id_campus_entrega,
                id_entrega=id_entrega_num,
                calificacion=float(calificacion),
                retroalimentacion=retroalimentacion.strip(),
            )
            self._calificaciones_entrega[clave] = {
                "calificacion": round(float(calificacion), 2),
                "retroalimentacion": retroalimentacion.strip(),
                "fecha_calificacion": datetime.now(UTC).isoformat(),
            }
            self._logs_actividad.append(
                {
                    "id_usuario": "DOCENTE",
                    "rol": RolSistema.PROFESOR.value,
                    "campus": int(self._materias[entrega.tarea.materia_clave].id_campus)
                    if entrega.tarea.materia_clave in self._materias
                    else 1,
                    "accion": "calificar_entrega",
                    "ip_origen": "127.0.0.1",
                    "timestamp": datetime.now(UTC).isoformat(),
                    "resultado": "EXITO",
                    "detalle": f"Entrega {clave} calificada con {calificacion:.2f}.",
                }
            )
            return self._entrega_enriquecida(entrega)

    def listar_calificaciones(
        self,
        alumno_matricula: str | None = None,
        periodo: str | None = None,
    ) -> list[dict[str, Any]]:
        """Lista calificaciones finales enriquecidas con el nombre de la materia."""
        with self._lock:
            calificaciones = list(self._calificaciones)
        if alumno_matricula:
            matricula = alumno_matricula.strip().upper()
            calificaciones = [c for c in calificaciones if c.alumno_matricula == matricula]
        if periodo:
            periodo_limpio = periodo.strip()
            calificaciones = [c for c in calificaciones if c.periodo == periodo_limpio]
        resultado: list[dict[str, Any]] = []
        for calificacion in calificaciones:
            materia = self._materias.get(calificacion.materia_clave)
            datos = calificacion.to_dict()
            datos["materia_nombre"] = materia.nombre if materia else calificacion.materia_clave
            resultado.append(datos)
        return resultado

    def listar_horarios(self, id_campus: int | None = None) -> list[dict[str, Any]]:
        """Genera un horario semanal consistente a partir de las materias del campus."""
        dias = ["LUNES", "MARTES", "MIERCOLES", "JUEVES", "VIERNES"]
        horas_inicio = ["07:00", "09:00", "11:00", "13:00", "15:00", "17:00"]
        horas_fin = ["08:40", "10:40", "12:40", "14:40", "16:40", "18:40"]
        materias = self.listar_materias(id_campus=id_campus)
        horario: list[dict[str, Any]] = []
        for indice, materia in enumerate(materias):
            dia = dias[indice % len(dias)]
            slot = (indice // len(dias)) % len(horas_inicio)
            horario.append(
                {
                    "materia_clave": materia.clave,
                    "materia_nombre": materia.nombre,
                    "dia": dia,
                    "hora_inicio": horas_inicio[slot],
                    "hora_fin": horas_fin[slot],
                    "aula": f"Aula {100 + (indice % 40)}",
                    "docente": "Docente del grupo",
                    "id_campus": int(materia.id_campus),
                    "periodo": materia.periodo_semestral,
                }
            )
        return horario
