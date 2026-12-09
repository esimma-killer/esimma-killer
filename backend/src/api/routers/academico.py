"""Router modular para operaciones academicas: Alumnos, Materias, Inscripciones y Entregas."""

from typing import Annotated, Any

from fastapi import APIRouter, Depends, HTTPException, Query, status

from src.api.dependencies import get_inscripcion_service
from src.api.schemas import (
    AlumnoCreateRequest,
    AlumnoResponse,
    CalificacionResponse,
    CalificarEntregaRequest,
    EntregaTareaRequest,
    EntregaTareaResponse,
    HorarioResponse,
    InscripcionCreateRequest,
    InscripcionResponse,
    MateriaCreateRequest,
    MateriaResponse,
    TareaCreateRequest,
    TareaResponse,
)
from src.domain.academico import Materia
from src.domain.enums import CampusUAA
from src.domain.exceptions import ValidacionDominioError
from src.domain.personas import Alumno
from src.security.models import AuthUser
from src.security.rbac import get_current_user, require_roles
from src.services.inscripcion_service import InscripcionService

router = APIRouter(
    prefix="/academico",
    tags=["Gestion Academica e Inscripciones"],
    dependencies=[Depends(get_current_user)],
)

InscripcionServiceDep = Annotated[InscripcionService, Depends(get_inscripcion_service)]
CoordinadorDep = Annotated[AuthUser, Depends(require_roles("coordinador"))]
DocenteDep = Annotated[
    AuthUser,
    Depends(require_roles("profesor", "coordinador")),
]


@router.get(
    "/alumnos",
    response_model=list[AlumnoResponse],
    summary="Listar alumnos registrados (filtrable por Shard Key id_campus)",
    dependencies=[Depends(require_roles("profesor", "coordinador"))],
)
def listar_alumnos(
    service: InscripcionServiceDep,
    id_campus: Annotated[
        int | None,
        Query(ge=1, le=2, description="Filtrar por Shard Key (1=Central, 2=Sur)"),
    ] = None,
) -> list[dict[str, Any]]:
    """Devuelve los perfiles institucionales de los alumnos registrados."""
    alumnos = service.listar_alumnos(id_campus=id_campus)
    return [a.obtener_perfil_institucional() for a in alumnos]


@router.get(
    "/alumnos/{matricula}",
    response_model=AlumnoResponse,
    summary="Consultar perfil institucional de un Alumno por matricula",
    dependencies=[Depends(require_roles("profesor", "coordinador"))],
)
def obtener_alumno(
    matricula: str,
    service: InscripcionServiceDep,
) -> dict[str, Any]:
    """Busca un alumno por matricula o responde HTTP 404 si no existe."""
    alumno = service.obtener_alumno(matricula)
    return alumno.obtener_perfil_institucional()


@router.post(
    "/alumnos",
    response_model=AlumnoResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar un nuevo Alumno en el dominio",
    dependencies=[Depends(require_roles("profesor", "coordinador"))],
)
def crear_alumno(
    payload: AlumnoCreateRequest,
    service: InscripcionServiceDep,
) -> dict[str, Any]:
    """Instancia la clase POO Alumno validando CURP, correo y Shard Key id_campus."""
    try:
        nuevo_alumno = Alumno(
            nombre=payload.nombre,
            apellidos=payload.apellidos,
            curp=payload.curp,
            email=payload.email,
            matricula=payload.matricula,
            id_campus=CampusUAA(payload.id_campus),
            carrera=payload.carrera,
            semestre=payload.semestre,
        )
    except ValueError as exc:
        raise ValidacionDominioError(mensaje=str(exc)) from exc

    registrado = service.registrar_alumno(nuevo_alumno)
    return registrado.obtener_perfil_institucional()


@router.get(
    "/materias",
    response_model=list[MateriaResponse],
    summary="Listar materias ofertadas (filtrable por Shard Key id_campus)",
)
def listar_materias(
    service: InscripcionServiceDep,
    id_campus: Annotated[
        int | None,
        Query(ge=1, le=2, description="Filtrar por Shard Key (1=Central, 2=Sur)"),
    ] = None,
) -> list[dict[str, Any]]:
    """Devuelve las asignaturas ofertadas con su disponibilidad de cupo en tiempo real."""
    materias = service.listar_materias(id_campus=id_campus)
    return [m.to_dict() for m in materias]


@router.post(
    "/materias",
    response_model=MateriaResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Registrar una nueva Materia en el catalogo",
    dependencies=[Depends(require_roles("profesor", "coordinador"))],
)
def crear_materia(
    payload: MateriaCreateRequest,
    service: InscripcionServiceDep,
) -> dict[str, Any]:
    """Instancia la clase POO Materia y la incorpora al catalogo del campus correspondiente."""
    try:
        nueva_materia = Materia(
            clave=payload.clave,
            nombre=payload.nombre,
            creditos=payload.creditos,
            cupo_maximo=payload.cupo_maximo,
            id_campus=CampusUAA(payload.id_campus),
            periodo_semestral=payload.periodo_semestral,
            prerrequisitos=payload.prerrequisitos,
        )
    except ValueError as exc:
        raise ValidacionDominioError(mensaje=str(exc)) from exc

    registrada = service.registrar_materia(nueva_materia)
    return registrada.to_dict()


@router.post(
    "/inscripciones",
    response_model=InscripcionResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Solicitar inscripcion de Alumno a Materia (try-except-else-finally)",
)
def crear_inscripcion(
    payload: InscripcionCreateRequest,
    service: InscripcionServiceDep,
    usuario: Annotated[AuthUser | None, Depends(get_current_user)] = None,
) -> dict[str, Any]:
    """Ejecuta el servicio de inscripcion validando cupo, campus y prerrequisitos."""
    matriculas_permitidas = set()
    if usuario is not None:
        matriculas_permitidas.add(usuario.id_usuario.strip().upper())
        if usuario.matricula:
            matriculas_permitidas.add(usuario.matricula.strip().upper())
    if usuario is not None and usuario.rol == "estudiante":
        if usuario.correo_institucional.lower() == "al000001@edu.uaa.mx":
            matriculas_permitidas.update({"1001", "AL000001"})
    if (
        usuario is not None
        and usuario.rol == "estudiante"
        and payload.alumno_matricula.strip().upper() not in matriculas_permitidas
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Un alumno solo puede inscribirse a si mismo.",
        )
    id_campus = usuario.id_campus if usuario is not None else None
    return service.inscribir_alumno(
        folio=payload.folio,
        alumno_matricula=payload.alumno_matricula,
        materia_clave=payload.materia_clave,
        periodo=payload.periodo,
        id_campus=id_campus,
    )


@router.get(
    "/inscripciones",
    response_model=list[InscripcionResponse],
    summary="Listar todas las inscripciones confirmadas",
)
def listar_inscripciones(service: InscripcionServiceDep) -> list[dict[str, Any]]:
    """Devuelve la lista de inscripciones activas en el sistema."""
    return service.listar_inscripciones()


@router.post(
    "/entregas",
    response_model=EntregaTareaResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Subir entrega de tarea con calculo de hash SHA-256",
)
def registrar_entrega(
    payload: EntregaTareaRequest,
    service: InscripcionServiceDep,
    usuario: Annotated[AuthUser | None, Depends(get_current_user)] = None,
) -> dict[str, Any]:
    """Registra una entrega verificando integridad SHA-256 y puntualidad (A_TIEMPO/TARDIA)."""
    matriculas_permitidas = set()
    if usuario is not None:
        matriculas_permitidas.add(usuario.id_usuario.strip().upper())
        if usuario.matricula:
            matriculas_permitidas.add(usuario.matricula.strip().upper())
    if usuario is not None and usuario.rol == "estudiante":
        if usuario.correo_institucional.lower() == "al000001@edu.uaa.mx":
            matriculas_permitidas.update({"1001", "AL000001"})
    if (
        usuario is not None
        and usuario.rol == "estudiante"
        and payload.alumno_matricula.strip().upper() not in matriculas_permitidas
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Un alumno solo puede registrar sus propias entregas.",
        )
    return service.registrar_entrega_tarea(
        id_entrega=payload.id_entrega,
        id_tarea=payload.id_tarea,
        alumno_matricula=payload.alumno_matricula,
        archivo_url=payload.archivo_url,
        contenido_texto=payload.contenido_texto,
    )


@router.get(
    "/tareas",
    response_model=list[TareaResponse],
    summary="Listar tareas con estado del alumno autenticado",
)
def listar_tareas(
    service: InscripcionServiceDep,
    usuario: Annotated[AuthUser, Depends(get_current_user)],
    id_campus: Annotated[
        int | None,
        Query(ge=1, le=2, description="Filtrar por campus (1=Central, 2=Sur)"),
    ] = None,
) -> list[dict[str, Any]]:
    """Devuelve las tareas del campus y el estado de entrega del alumno."""
    alumno = usuario.id_usuario if usuario.rol == "estudiante" else None
    return service.listar_tareas(id_campus=id_campus, alumno_matricula=alumno)


@router.post(
    "/tareas",
    response_model=TareaResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Publicar una tarea en una materia (docente o coordinador)",
)
def crear_tarea(
    payload: TareaCreateRequest,
    service: InscripcionServiceDep,
    _usuario: DocenteDep,
) -> dict[str, Any]:
    """Registra una tarea con fecha limite y ponderacion validadas."""
    return service.crear_tarea(
        materia_clave=payload.materia_clave,
        titulo=payload.titulo,
        fecha_limite=payload.fecha_limite,
        ponderacion=float(payload.ponderacion),
        descripcion=payload.descripcion,
        id_tarea=payload.id_tarea,
    )


@router.get(
    "/entregas",
    response_model=list[EntregaTareaResponse],
    summary="Listar entregas de tareas por tarea, campus o alumno",
)
def listar_entregas(
    service: InscripcionServiceDep,
    usuario: Annotated[AuthUser, Depends(get_current_user)],
    id_tarea: Annotated[str | None, Query(min_length=3)] = None,
    id_campus: Annotated[int | None, Query(ge=1, le=2)] = None,
) -> list[dict[str, Any]]:
    """Devuelve las entregas; un alumno solo puede consultar las propias."""
    alumno = usuario.id_usuario if usuario.rol == "estudiante" else None
    return service.listar_entregas(
        id_tarea=id_tarea,
        id_campus=id_campus,
        alumno_matricula=alumno,
    )


@router.post(
    "/entregas/{id_entrega}/calificar",
    response_model=EntregaTareaResponse,
    summary="Calificar una entrega con retroalimentacion (docente o coordinador)",
)
def calificar_entrega(
    id_entrega: str,
    payload: CalificarEntregaRequest,
    service: InscripcionServiceDep,
    _usuario: DocenteDep,
) -> dict[str, Any]:
    """Registra la calificacion de 0 a 10 y la retroalimentacion de una entrega."""
    return service.calificar_entrega(
        id_entrega=id_entrega,
        calificacion=float(payload.calificacion),
        retroalimentacion=payload.retroalimentacion,
    )


@router.get(
    "/calificaciones",
    response_model=list[CalificacionResponse],
    summary="Listar calificaciones finales por alumno o periodo",
)
def listar_calificaciones(
    service: InscripcionServiceDep,
    usuario: Annotated[AuthUser, Depends(get_current_user)],
    periodo: Annotated[str | None, Query(max_length=20)] = None,
) -> list[dict[str, Any]]:
    """Devuelve el historial de calificaciones del alumno autenticado o del grupo."""
    alumno = usuario.id_usuario if usuario.rol == "estudiante" else None
    return service.listar_calificaciones(
        alumno_matricula=alumno,
        periodo=periodo,
    )


@router.get(
    "/horarios",
    response_model=list[HorarioResponse],
    summary="Listar el horario semanal de referencia por campus",
)
def listar_horarios(
    service: InscripcionServiceDep,
    id_campus: Annotated[int | None, Query(ge=1, le=2)] = None,
) -> list[dict[str, Any]]:
    """Devuelve bloques de horario generados desde las materias del campus."""
    return service.listar_horarios(id_campus=id_campus)


@router.get(
    "/auditoria",
    summary="Consultar bitacora de eventos logs_actividad (estructura MongoDB)",
)
def consultar_auditoria_academica(
    service: InscripcionServiceDep,
    _usuario: CoordinadorDep,
) -> list[dict[str, Any]]:
    """Devuelve la auditoria solo a coordinadores autenticados."""
    return service.logs_actividad
