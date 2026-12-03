"""Pruebas unitarias para la integracion asincrona y pipelines de agregacion en MongoDB (#25)."""

import pytest
from fastapi import BackgroundTasks
from src.core.database_mongo import (
    MongoAsyncClientAdapter,
    get_mongo_db,
    reset_mongo_db_for_testing,
)
from src.domain.exceptions import ValidacionDominioError
from src.services.mongo_aggregation_service import MongoAggregationService


def test_emision_asincrona_no_bloqueante_y_background_tasks() -> None:
    """Verifica que los eventos se registren en MongoDB con cola asincrona y BackgroundTasks."""
    db = reset_mongo_db_for_testing()
    conteo_inicial = len(db.obtener_documentos("logs_auditoria"))

    evento_nuevo = {
        "id_usuario": "ID345678",
        "rol": "estudiante",
        "id_campus": 1,
        "accion": "consulta_dashboard_cursos",
        "entidad_afectada": "Materia",
        "resultado": "EXITO",
        "ip_origen": "127.0.0.1",
        "timestamp": "2026-11-30T15:30:00Z",
        "detalle": "Lectura en replica Campus Central",
    }

    tareas_bg = BackgroundTasks()
    acuse = db.despachar_evento_background(tareas_bg, "logs_auditoria", evento_nuevo)
    assert acuse["estado_emision"] == "ENCOLADO_ASINCRONO"
    assert len(tareas_bg.tasks) == 1

    # Ejecutar la tarea en segundo plano tal como lo hace FastAPI tras enviar la respuesta HTTP
    tarea = tareas_bg.tasks[0]
    tarea.func(*tarea.args, **tarea.kwargs)

    assert len(db.obtener_documentos("logs_auditoria")) == conteo_inicial + 1
    assert db.estado_conexion()["status"] == "connected"

    # Documento invalido es rechazado antes de contaminar la cola asincrona
    with pytest.raises(ValidacionDominioError):
        db.encolar_evento_asincrono("logs_auditoria", {"id_usuario": "ID345678", "id_campus": 99})


def test_pipelines_declarativos_mongodb_estructura_stages() -> None:
    """Comprueba que los pipelines incluyan etapas $match, $group, $project y $sort."""
    servicio = MongoAggregationService(reset_mongo_db_for_testing())

    p_puntualidad = servicio.obtener_pipeline_puntualidad_por_campus(id_campus=1)
    assert p_puntualidad[0] == {"$match": {"id_campus": 1}}
    assert any("$group" in etapa for etapa in p_puntualidad)
    assert any("$project" in etapa for etapa in p_puntualidad)

    p_carga = servicio.obtener_pipeline_carga_academica(id_campus=2)
    assert p_carga[0] == {"$match": {"id_campus": 2}}
    assert any("$sort" in etapa for etapa in p_carga)

    p_trafico = servicio.obtener_pipeline_trafico_por_hora()
    assert any("$group" in etapa for etapa in p_trafico)

    p_incidencias = servicio.obtener_pipeline_incidencias_auditoria(id_campus=1)
    assert p_incidencias[0] == {"$match": {"id_campus": 1}}


def test_ejecucion_agregaciones_puntualidad_carga_trafico_e_incidencias() -> None:
    """Valida los calculos consolidados de los 4 pipelines de agregacion por campus."""
    db = reset_mongo_db_for_testing()
    servicio = MongoAggregationService(db)

    # 1. Tasa de puntualidad por campus (Campus Central y Campus Sur)
    puntualidad = servicio.calcular_tasa_puntualidad_por_campus()
    assert len(puntualidad) == 2
    assert puntualidad[0]["id_campus"] == 1
    assert puntualidad[1]["id_campus"] == 2
    assert puntualidad[0]["entregas_a_tiempo"] + puntualidad[0]["entregas_tardias"] == 60
    assert 70.0 <= puntualidad[0]["tasa_puntualidad_pct"] <= 95.0

    # Filtrado por un solo campus
    puntualidad_sur = servicio.calcular_tasa_puntualidad_por_campus(id_campus=2)
    assert len(puntualidad_sur) == 1
    assert puntualidad_sur[0]["nombre_campus"] == "Campus Sur"

    # 2. Carga academica por materia y departamento
    carga = servicio.calcular_carga_academica_por_materia()
    assert len(carga) == 6
    assert carga[0]["total_entregas"] >= carga[-1]["total_entregas"]
    assert carga[0]["ponderacion_acumulada"] > 0

    # 3. Picos de trafico por franja horaria (0..23)
    trafico = servicio.calcular_trafico_y_concurrencia_por_hora()
    assert len(trafico["serie_horaria"]) == 24
    assert trafico["hora_pico_saturacion"] == "23:00"
    assert trafico["max_peticiones_en_hora_pico"] == 42

    # 4. Conteo de incidencias de auditoria
    incidencias = servicio.calcular_incidencias_auditoria()
    assert incidencias["total_eventos_auditados"] == 60
    assert incidencias["total_incidencias_error"] == 10
    assert incidencias["por_campus"]["campus_central_id_1"]["total"] == 30

    # 5. Consolidado general y validacion estricta de id_campus
    consolidado = servicio.consolidar_metricas_operativas(id_campus=1)
    assert consolidado["filtro_id_campus"] == 1
    assert get_mongo_db().mongo_uri != ""

    with pytest.raises(ValidacionDominioError, match="id_campus"):
        servicio.consolidar_metricas_operativas(id_campus="central")  # type: ignore[arg-type]

    with pytest.raises(ValidacionDominioError, match="id_campus"):
        servicio.consolidar_metricas_operativas(id_campus=3)


def test_blindaje_mongo_fechas_unicidad_y_fallback_honesto() -> None:
    """Verifica coherencia de fechas tardias, indice unico, docente y estado degraded."""
    db_degraded = MongoAsyncClientAdapter(
        mongo_uri="mongodb://127.0.0.1:1/esimma_inexistente",
        cargar_semilla=True,
        usar_mongodb_real=True,
    )
    try:
        estado = db_degraded.estado_conexion()
        assert estado["status"] == "degraded_fallback"
        assert estado["mongodb_real_conectado"] is False

        # Toda entrega marcada TARDIA debe tener fecha_entrega estrictamente mayor a fecha_limite
        tardias = [
            d
            for d in db_degraded.obtener_documentos("eventos_entregas")
            if d["estado_entrega"] == "TARDIA"
        ]
        assert len(tardias) > 0
        assert all(d["fecha_entrega"] > d["fecha_limite"] for d in tardias)

        # Indice unico (alumno_matricula, id_tarea) rechazado en insercion duplicada
        duplicado = dict(tardias[0], id_entrega="ENT-DUPLICADO-TEST")
        with pytest.raises(ValidacionDominioError, match="duplicada"):
            db_degraded.insertar_documento("eventos_entregas", duplicado)

        # Carga academica incluye docente_empleado y tareas_asignadas
        carga = MongoAggregationService(db_degraded).calcular_carga_academica_por_materia()
        assert carga[0]["docente_empleado"].startswith("DOC-")
        assert carga[0]["tareas_asignadas"] >= 1
    finally:
        db_degraded.cerrar()
