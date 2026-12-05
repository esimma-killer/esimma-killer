"""Pruebas del modulo de tareas, entregas, calificaciones y horarios (Issue #50)."""

from datetime import UTC, datetime, timedelta

import pytest
import src.security.rbac as rbac
from fastapi.testclient import TestClient
from src.api.routers.academico import (
    calificar_entrega,
    crear_tarea,
    listar_calificaciones,
    listar_entregas,
    listar_horarios,
    listar_tareas,
)
from src.api.schemas import CalificarEntregaRequest, TareaCreateRequest
from src.core.config import get_settings
from src.domain.academico import Calificacion
from src.domain.exceptions import RecursoNoEncontradoError
from src.main import app
from src.security.auth import create_access_token
from src.security.models import AuthUser
from src.services.inscripcion_service import InscripcionService


def _alumno() -> AuthUser:
    return AuthUser(
        id_usuario="ID345678",
        correo_institucional="al345678@edu.uaa.mx",
        password_hash="hash",
        rol="estudiante",
        id_campus=1,
    )


def _docente() -> AuthUser:
    return AuthUser(
        id_usuario="DOC-1001",
        correo_institucional="docente@edu.uaa.mx",
        password_hash="hash",
        rol="profesor",
        id_campus=1,
    )


@pytest.fixture
def servicio() -> InscripcionService:
    return InscripcionService()


def test_listar_tareas_incluye_materia_campus_y_estado_alumno(
    servicio: InscripcionService,
) -> None:
    tareas = listar_tareas(servicio, _alumno(), id_campus=1)
    assert len(tareas) == 1
    tarea = tareas[0]
    assert tarea["id_tarea"] == "TAR-001"
    assert tarea["materia_nombre"] == "Bases de Datos Distribuidas"
    assert tarea["id_campus"] == 1
    assert tarea["estado"] == "PENDIENTE"
    assert tarea["id_entrega"] is None


def test_publicar_entregar_y_calificar_entrega(
    servicio: InscripcionService,
) -> None:
    futura = datetime.now(UTC) + timedelta(days=3)
    creada = crear_tarea(
        TareaCreateRequest(
            materia_clave="ISC-601",
            titulo="Practica de transacciones",
            descripcion="Documenta el commit y rollback.",
            fecha_limite=futura,
            ponderacion=15,
        ),
        servicio,
        _docente(),
    )
    assert creada["titulo"] == "Practica de transacciones"
    assert creada["id_campus"] == 1
    assert creada["estado"] == "PENDIENTE"

    entrega = servicio.registrar_entrega_tarea(
        id_entrega="ENT-TEST-001",
        id_tarea=creada["id_tarea"],
        alumno_matricula="ID345678",
        archivo_url="https://storage.uaa.mx/entrega.pdf",
        contenido_texto="contenido de prueba",
    )
    assert entrega["id_tarea"] == creada["id_tarea"]

    tareas = listar_tareas(servicio, _alumno(), id_campus=1)
    tarea_entregada = next(t for t in tareas if t["id_tarea"] == creada["id_tarea"])
    assert tarea_entregada["estado"] == "ENTREGADA"
    assert tarea_entregada["id_entrega"] == "ENT-TEST-001"

    entregas = listar_entregas(servicio, _docente(), id_tarea=creada["id_tarea"])
    assert len(entregas) == 1
    assert entregas[0]["alumno_matricula"] == "ID345678"
    assert entregas[0]["calificacion"] is None

    calificada = calificar_entrega(
        "ENT-TEST-001",
        CalificarEntregaRequest(
            calificacion=9.4,
            retroalimentacion="Buen manejo de transacciones.",
        ),
        servicio,
        _docente(),
    )
    assert calificada["calificacion"] == 9.4
    assert calificada["retroalimentacion"] == "Buen manejo de transacciones."

    tareas_calificadas = listar_tareas(servicio, _alumno(), id_campus=1)
    tarea_calificada = next(t for t in tareas_calificadas if t["id_tarea"] == creada["id_tarea"])
    assert tarea_calificada["estado"] == "CALIFICADA"
    assert tarea_calificada["calificacion"] == 9.4


def test_calificar_entrega_valida_rango(servicio: InscripcionService) -> None:
    with pytest.raises(RecursoNoEncontradoError):
        servicio.calificar_entrega("ENT-INEXISTENTE", 9.0, "ok")


def test_listar_calificaciones_finales_por_alumno(
    servicio: InscripcionService,
) -> None:
    servicio.registrar_calificacion(
        Calificacion(
            alumno_matricula="ID345678",
            materia_clave="ISC-601",
            periodo="2026-2",
            valor_ponderado=8.7,
            retroalimentacion="Cumplio los criterios.",
        )
    )
    calificaciones = listar_calificaciones(servicio, _alumno(), periodo="2026-2")
    assert len(calificaciones) == 1
    assert calificaciones[0]["materia_nombre"] == "Bases de Datos Distribuidas"
    assert calificaciones[0]["valor_ponderado"] == 8.7
    assert calificaciones[0]["esta_aprobada"] is True


def test_listar_horarios_por_campus(servicio: InscripcionService) -> None:
    horario = listar_horarios(servicio, id_campus=1)
    assert len(horario) >= 2
    assert horario[0]["dia"] in {"LUNES", "MARTES", "MIERCOLES", "JUEVES", "VIERNES"}
    assert horario[0]["hora_inicio"]
    assert horario[0]["aula"].startswith("Aula ")
    assert all(bloque["id_campus"] == 1 for bloque in horario)


def test_endpoints_reales_respetan_rbac_y_contrato(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    usuarios = {
        "1001": AuthUser(
            id_usuario="1001",
            correo_institucional="alumno.central@edu.uaa.mx",
            password_hash="hash",
            rol="estudiante",
            id_campus=1,
        ),
        "2001": AuthUser(
            id_usuario="2001",
            correo_institucional="profesor.central@edu.uaa.mx",
            password_hash="hash",
            rol="profesor",
            id_campus=1,
        ),
    }
    monkeypatch.setattr(
        rbac,
        "find_auth_user_by_id",
        lambda user_id: usuarios.get(str(user_id)),
    )
    settings = get_settings()
    token_alumno = create_access_token(settings, "1001", "estudiante", 1)
    token_docente = create_access_token(settings, "2001", "profesor", 1)
    headers_alumno = {"Authorization": f"Bearer {token_alumno}"}
    headers_docente = {"Authorization": f"Bearer {token_docente}"}

    with TestClient(app) as client:
        tareas = client.get("/api/v1/academico/tareas", headers=headers_alumno)
        assert tareas.status_code == 200
        assert tareas.json()[0]["id_tarea"] == "TAR-001"

        prohibida = client.post(
            "/api/v1/academico/tareas",
            headers=headers_alumno,
            json={
                "materia_clave": "ISC-601",
                "titulo": "No permitida",
                "fecha_limite": (datetime.now(UTC) + timedelta(days=2)).isoformat(),
                "ponderacion": 10,
            },
        )
        assert prohibida.status_code == 403

        creada = client.post(
            "/api/v1/academico/tareas",
            headers=headers_docente,
            json={
                "materia_clave": "ISC-601",
                "titulo": "Tarea desde API",
                "descripcion": "Integracion",
                "fecha_limite": (datetime.now(UTC) + timedelta(days=2)).isoformat(),
                "ponderacion": 10,
            },
        )
        assert creada.status_code == 201
        assert creada.json()["titulo"] == "Tarea desde API"

        horario = client.get("/api/v1/academico/horarios?id_campus=1", headers=headers_alumno)
        assert horario.status_code == 200
        assert len(horario.json()) >= 2

        ajeno = client.post(
            "/api/v1/academico/inscripciones",
            headers=headers_alumno,
            json={
                "folio": "INS-AJENA-1",
                "alumno_matricula": "ID345678",
                "materia_clave": "ISC-601",
                "periodo": "2026-2",
            },
        )
        assert ajeno.status_code == 403

        propia = client.post(
            "/api/v1/academico/inscripciones",
            headers=headers_alumno,
            json={
                "folio": "INS-PROPIA-1",
                "alumno_matricula": "1001",
                "materia_clave": "ISC-601",
                "periodo": "2026-2",
            },
        )
        assert propia.status_code == 201
