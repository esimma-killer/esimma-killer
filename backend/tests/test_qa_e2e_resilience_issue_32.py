"""Suite QA extremo a extremo, concurrencia, resiliencia y consistencia (#32)."""

from __future__ import annotations

import hashlib
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

import pytest
import src.security.rbac as rbac
from fastapi.testclient import TestClient
from src.api.dependencies import (
    get_inscripcion_service,
    get_pago_service,
    reset_services_for_testing,
)
from src.api.routers import auth as auth_router
from src.core.database_mongo import MongoAsyncClientAdapter, get_mongo_db
from src.domain.enums import CampusUAA, EstatusAcademico
from src.domain.exceptions import InscripcionInvalidaError, PagoRechazadoError
from src.domain.mongo_schemas import MongoCollectionValidator
from src.domain.personas import Alumno
from src.main import create_app
from src.security.auth import hash_password
from src.security.models import AuthUser
from src.services.matplotlib_report_service import MatplotlibReportService
from src.services.mongo_aggregation_service import MongoAggregationService
from src.services.synthetic_data_generator import SyntheticDataGenerator


@pytest.fixture(autouse=True)
def _autenticacion_sin_postgres(monkeypatch: pytest.MonkeyPatch) -> None:
    """Permite ejecutar la suite sin PostgreSQL usando los usuarios sinteticos historicos."""
    usuarios = {
        "alumno.central@edu.uaa.mx": AuthUser(
            id_usuario="1001",
            correo_institucional="alumno.central@edu.uaa.mx",
            password_hash=hash_password("AlumnoCentral123!"),
            rol="estudiante",
            id_campus=1,
        ),
        "profesor.central@edu.uaa.mx": AuthUser(
            id_usuario="2001",
            correo_institucional="profesor.central@edu.uaa.mx",
            password_hash=hash_password("ProfesorCentral123!"),
            rol="profesor",
            id_campus=1,
        ),
        "coordinador@edu.uaa.mx": AuthUser(
            id_usuario="3001",
            correo_institucional="coordinador@edu.uaa.mx",
            password_hash=hash_password("Coordinador123!"),
            rol="coordinador",
            id_campus=None,
        ),
    }
    monkeypatch.setattr(
        auth_router,
        "find_auth_user",
        lambda correo: usuarios.get(correo.strip().lower()),
    )
    monkeypatch.setattr(
        rbac,
        "find_auth_user_by_id",
        lambda user_id: usuarios.get(
            next(
                (
                    correo
                    for correo, usuario in usuarios.items()
                    if usuario.id_usuario == str(user_id)
                ),
                "",
            )
        ),
    )


def _login_bearer(client: TestClient, correo: str, password: str) -> dict[str, str]:
    """Autentica un usuario sintetico contra /api/v1/auth/login y devuelve header Bearer."""
    resp = client.post(
        "/api/v1/auth/login",
        json={"correo_institucional": correo, "password": password},
    )
    assert resp.status_code == 200, resp.text
    token = resp.json()["access_token"]
    return {"Authorization": f"Bearer {token}"}


def test_qa_concurrencia_inscripciones_sin_sobrecupo_ni_huerfanos() -> None:
    """Ejecuta estres concurrente de 30 hilos sobre una materia con cupo exacto de 10."""
    reset_services_for_testing()
    app = create_app()
    client = TestClient(app)
    headers_coord = _login_bearer(client, "coordinador@edu.uaa.mx", "Coordinador123!")

    # Crear materia de prueba con cupo estricto de 10 en Campus Central
    resp_mat = client.post(
        "/api/v1/academico/materias",
        headers=headers_coord,
        json={
            "clave": "ISC-QA10",
            "nombre": "Pruebas de Concurrencia y Resiliencia",
            "creditos": 8,
            "cupo_maximo": 10,
            "id_campus": 1,
            "periodo_semestral": "2026-2",
            "prerrequisitos": [],
        },
    )
    assert resp_mat.status_code == 201

    svc = get_inscripcion_service()
    matriculas: list[str] = []
    # El dominio solo acepta letras en el nombre
    letras = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    for i in range(1, 31):
        mat = f"ID70{i:04d}"
        svc.registrar_alumno(
            Alumno(
                nombre=f"Alumno {letras[(i - 1) % 26]}{letras[i // 26]}",
                apellidos="Prueba Estres",
                curp=f"PRUE0401{i:02d}HDFRNN{i % 100:02d}",
                email=f"qa{i:04d}@edu.uaa.mx",
                matricula=mat,
                id_campus=CampusUAA.CENTRAL,
                carrera="Ingenieria en Sistemas Computacionales",
                semestre=6,
                estatus_academico=EstatusAcademico.ACTIVO,
            )
        )
        matriculas.append(mat)

    # Disparo concurrente de 30 hilos compitiendo por 10 lugares disponibles
    def _intentar_inscribir(idx_mat: tuple[int, str]) -> tuple[str, str]:
        idx, matricula = idx_mat
        try:
            res = svc.inscribir_alumno(
                folio=f"INS-STRESS-{idx:03d}",
                alumno_matricula=matricula,
                materia_clave="ISC-QA10",
            )
            return ("OK", str(res["folio"]))
        except InscripcionInvalidaError as exc:
            return ("RECHAZADA", str(exc.detalles.get("motivo", "ERROR")))

    with ThreadPoolExecutor(max_workers=15) as pool:
        resultados = list(pool.map(_intentar_inscribir, enumerate(matriculas, start=1)))

    exitos = [r for r in resultados if r[0] == "OK"]
    rechazos = [r for r in resultados if r[0] == "RECHAZADA"]
    materia_final = svc.obtener_materia("ISC-QA10")
    inscripciones_qa = [
        ins for ins in svc.listar_inscripciones() if ins["materia_clave"] == "ISC-QA10"
    ]

    assert len(exitos) == 10
    assert len(rechazos) == 20
    assert all(motivo == "SIN_CUPO" for _, motivo in rechazos)
    assert materia_final.cupo_actual == 10
    assert materia_final.lugares_disponibles == 0
    assert len(inscripciones_qa) == 10
    assert len({ins["folio"] for ins in inscripciones_qa}) == 10
    assert len({ins["alumno_matricula"] for ins in inscripciones_qa}) == 10
    assert len(svc.logs_actividad) >= 30


def test_qa_concurrencia_duplicados_y_pagos_multicampus() -> None:
    """Valida idempotencia de inscripcion duplicada y estres de 40 pagos en 2 campus."""
    reset_services_for_testing()
    svc_ins = get_inscripcion_service()
    svc_pagos = get_pago_service()

    # 1. Diez hilos intentando inscribir al mismo alumno en la misma materia simultaneamente
    def _inscribir_mismo(idx: int) -> str:
        try:
            svc_ins.inscribir_alumno(
                folio=f"INS-DUP-{idx:02d}",
                alumno_matricula="ID345678",
                materia_clave="ISC-601",
            )
            return "OK"
        except InscripcionInvalidaError as exc:
            return str(exc.detalles.get("motivo", "ERROR"))

    with ThreadPoolExecutor(max_workers=10) as pool:
        resultados_dup = list(pool.map(_inscribir_mismo, range(1, 11)))

    assert resultados_dup.count("OK") == 1
    assert resultados_dup.count("INSCRIPCION_DUPLICADA") == 9
    assert svc_ins.obtener_materia("ISC-601").cupo_actual == 1

    # 2. Estres concurrente de 40 pagos entre Campus Central (1) y Campus Sur (2)
    def _procesar_pago_concurrente(i: int) -> tuple[str, int]:
        id_campus = 1 if i % 2 == 1 else 2
        matricula = "ID345678" if id_campus == 1 else "ID345679"
        monto = 65000.0 if i % 5 == 0 else float(1500 + (i * 50))
        try:
            pago = svc_pagos.procesar_pago(
                folio=f"PAG-QA-{i:04d}",
                alumno_matricula=matricula,
                monto=monto,
                concepto=f"Colegiatura QA lote {i}",
                id_campus=id_campus,
            )
            return (str(pago["estatus"]), id_campus)
        except PagoRechazadoError:
            return ("RECHAZADO", id_campus)

    with ThreadPoolExecutor(max_workers=12) as pool:
        resultados_pagos = list(pool.map(_procesar_pago_concurrente, range(1, 41)))

    aprobados = [r for r in resultados_pagos if r[0] == "APROBADO"]
    rechazados = [r for r in resultados_pagos if r[0] == "RECHAZADO"]
    todos_pagos = svc_pagos.listar_pagos()

    assert len(aprobados) == 32
    assert len(rechazados) == 8
    assert len(todos_pagos) == 40
    assert len({p["folio"] for p in todos_pagos}) == 40
    assert len(svc_pagos.logs_actividad) == 40
    # Cero transacciones corruptas: cada pago registrado conserva estatus consistente
    assert all(p["estatus"] in {"APROBADO", "RECHAZADO"} for p in todos_pagos)


def test_qa_simulacion_caida_nodo_campus_y_resiliencia_api() -> None:
    """Simula caida de nodo analitico y aislamiento de campus sin tumbar la API."""
    reset_services_for_testing()
    app = create_app()
    client = TestClient(app)
    headers_coord = _login_bearer(client, "coordinador@edu.uaa.mx", "Coordinador123!")

    # 1. Intento de cruce entre Campus Central (1) y materia de Campus Sur (2) debe fallar limpio
    resp_cruce = client.post(
        "/api/v1/academico/inscripciones",
        headers=headers_coord,
        json={
            "folio": "INS-CRUCE-01",
            "alumno_matricula": "ID345678",  # Campus Central (1)
            "materia_clave": "ISC-603",  # Campus Sur (2)
            "periodo": "2026-2",
        },
    )
    assert resp_cruce.status_code == 400
    assert resp_cruce.json()["codigo_error"] == "INSCRIPCION_INVALIDA"
    assert get_inscripcion_service().obtener_materia("ISC-603").cupo_actual == 0

    # 2. Caida simulada de nodo MongoDB: transiciona a degraded_fallback sin romper metricas ni PNG
    db_caido = MongoAsyncClientAdapter(
        mongo_uri="mongodb://127.0.0.1:1/nodo_campus_caido",
        cargar_semilla=True,
        usar_mongodb_real=True,
    )
    try:
        estado = db_caido.estado_conexion()
        assert estado["status"] == "degraded_fallback"
        assert estado["mongodb_real_conectado"] is False

        agg = MongoAggregationService(db_caido)
        # Campus Central (1) permanece operable aun con el nodo externo caido
        metricas_central = agg.consolidar_metricas_operativas(id_campus=1)
        assert metricas_central["filtro_id_campus"] == 1
        assert len(metricas_central["puntualidad_entregas"]) == 1

        reporte_png = MatplotlibReportService(agg).generar_grafica(
            tipo="puntualidad",
            formato="png",
            id_campus=1,
        )
        assert reporte_png["content"].startswith(b"\x89PNG\r\n\x1a\n")
    finally:
        db_caido.cerrar()

    # 3. API HTTP principal sigue respondiendo 200 en portal publico y salud
    assert client.get("/api/v1/health").status_code == 200
    assert client.get("/api/v1/informacion").status_code == 200


def test_qa_consistencia_datos_postgresql_y_auditoria_mongodb(tmp_path: Path) -> None:
    """Valida 0 huerfanos y coherencia exacta entre modelo relacional PG y auditoria MongoDB."""
    reset_services_for_testing()
    generador = SyntheticDataGenerator(seed=32)
    dataset, _ = generador.generar_dataset(
        num_profesores=10,
        num_materias=10,
        num_alumnos=40,
        num_inscripciones=60,
        num_entregas=40,
        num_pagos=40,
    )

    # 1. Exportar SQL compatible con 01_schema.sql y verificar presencia de entidades clave
    ruta_sql = generador.exportar_sql(dataset, tmp_path / "qa_seed.sql", limite_por_tabla=10)
    sql_texto = ruta_sql.read_text(encoding="utf-8")
    for tabla in ("campus", "usuarios", "materias", "profesores_publico", "alumnos", "cursos"):
        assert f"INSERT INTO {tabla}" in sql_texto

    # 2. Verificar integridad referencial relacional y consistencia con $jsonSchema de MongoDB
    campus_por_alumno = {a["matricula"]: int(a["id_campus"]) for a in dataset["alumnos"]}
    campus_por_materia = {m["clave"]: int(m["id_campus"]) for m in dataset["materias"]}

    mongo_db = MongoAsyncClientAdapter(cargar_semilla=False, usar_mongodb_real=False)
    validador = MongoCollectionValidator()
    try:
        for ent in dataset["entregas"]:
            mat_al = str(ent["alumno_matricula"])
            clv_mat = str(ent["materia_clave"])
            cid = int(ent["id_campus"])
            assert campus_por_alumno[mat_al] == cid
            assert campus_por_materia[clv_mat] == cid

            # Cada entrega relacional debe validar e insertarse sin corrupcion en MongoDB
            doc_validado = validador.validar_documento("eventos_entregas", ent)
            mongo_db.insertar_documento("eventos_entregas", doc_validado)

            # Registrar su evento espejo de auditoria en logs_auditoria
            mongo_db.insertar_documento(
                "logs_auditoria",
                {
                    "id_usuario": mat_al,
                    "rol": "estudiante",
                    "id_campus": cid,
                    "accion": "subir_entrega_tarea",
                    "entidad_afectada": "Entrega",
                    "resultado": "EXITO",
                    "ip_origen": "127.0.0.1",
                    "timestamp": datetime.now(UTC).isoformat(),
                    "detalle": f"Entrega {ent['id_entrega']} sincronizada con PostgreSQL",
                },
            )

        # Contraste final: conteos por campus identicos entre PG sintetico y MongoDB analitico
        entregas_pg_c1 = sum(1 for e in dataset["entregas"] if int(e["id_campus"]) == 1)
        entregas_pg_c2 = sum(1 for e in dataset["entregas"] if int(e["id_campus"]) == 2)
        entregas_mongo_c1 = len(mongo_db.obtener_documentos("eventos_entregas", id_campus=1))
        entregas_mongo_c2 = len(mongo_db.obtener_documentos("eventos_entregas", id_campus=2))
        auditoria_total = len(mongo_db.obtener_documentos("logs_auditoria"))

        assert entregas_pg_c1 == entregas_mongo_c1
        assert entregas_pg_c2 == entregas_mongo_c2
        assert auditoria_total == len(dataset["entregas"])
    finally:
        mongo_db.cerrar()


def test_qa_flujo_e2e_completo_autenticado_rbac_y_telemetria_vivo() -> None:
    """Recorre el flujo completo: login, portal, materias, inscripcion, entrega, pago y graficas."""
    reset_services_for_testing()
    app = create_app()
    client = TestClient(app)

    # 1. Login de los 3 roles y verificacion /auth/me
    h_alumno = _login_bearer(client, "alumno.central@edu.uaa.mx", "AlumnoCentral123!")
    h_prof = _login_bearer(client, "profesor.central@edu.uaa.mx", "ProfesorCentral123!")
    h_coord = _login_bearer(client, "coordinador@edu.uaa.mx", "Coordinador123!")

    me_alumno = client.get("/api/v1/auth/me", headers=h_alumno)
    assert me_alumno.status_code == 200
    assert me_alumno.json()["rol"] == "estudiante"

    # 2. Portal publico + catalogo de materias filtrado por campus
    assert client.get("/api/v1/informacion").status_code == 200
    materias_resp = client.get(
        "/api/v1/academico/materias?id_campus=1",
        headers={**h_alumno, "X-Campus-ID": "1"},
    )
    assert materias_resp.status_code == 200
    assert len(materias_resp.json()) >= 2

    # 3. Alumno no puede acceder a analitica administrativa (RBAC 403)
    assert client.get("/api/v1/analitica/metricas", headers=h_alumno).status_code == 403

    # 4. Inscripcion + entrega con hash SHA-256 + pago simulado
    ins_resp = client.post(
        "/api/v1/academico/inscripciones",
        headers=h_coord,
        json={
            "folio": "INS-E2E-001",
            "alumno_matricula": "ID345678",
            "materia_clave": "ISC-601",
            "periodo": "2026-2",
        },
    )
    assert ins_resp.status_code == 201
    assert ins_resp.json()["estado"] == "CONFIRMADA"

    ent_resp = client.post(
        "/api/v1/academico/entregas",
        headers=h_alumno,
        json={
            "id_entrega": "ENT-E2E-001",
            "id_tarea": "TAR-001",
            "alumno_matricula": "1001",
            "archivo_url": "https://uaa.mx/entregas/e2e.pdf",
            "contenido_texto": "evidencia_entrega_e2e_issue_32",
        },
    )
    assert ent_resp.status_code == 201
    expected_hash = hashlib.sha256(b"evidencia_entrega_e2e_issue_32").hexdigest()
    assert ent_resp.json()["hash_sha256"] == expected_hash

    pago_resp = client.post(
        "/api/v1/pagos",
        headers=h_alumno,
        json={
            "folio": "PAG-E2E-001",
            "alumno_matricula": "ID345678",
            "monto": 1850.0,
            "concepto": "Inscripcion Semestral E2E",
        },
    )
    assert pago_resp.status_code == 201
    assert pago_resp.json()["estatus"] == "APROBADO"

    # 5. Profesor consulta metricas consolidadas y descarga las 3 graficas Matplotlib
    met_resp = client.get("/api/v1/analitica/metricas", headers=h_prof)
    assert met_resp.status_code == 200
    datos_met: dict[str, Any] = met_resp.json()
    assert len(datos_met["puntualidad_entregas"]) == 2

    for tipo in ("puntualidad", "carga-academica", "trafico-horario"):
        g_png = client.get(f"/api/v1/analitica/graficas/{tipo}?formato=png", headers=h_prof)
        assert g_png.status_code == 200
        assert g_png.content.startswith(b"\x89PNG\r\n\x1a\n")

    # 6. Verificar que el middleware de telemetria registro peticiones HTTP en tiempo real
    time.sleep(0.25)
    docs_tel = get_mongo_db().obtener_documentos("telemetria_accesos")
    endpoints_registrados = {d["endpoint"] for d in docs_tel}
    assert "/api/v1/informacion" in endpoints_registrados
    assert "/api/v1/academico/materias" in endpoints_registrados
