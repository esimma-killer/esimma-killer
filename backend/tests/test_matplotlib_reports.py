"""Pruebas unitarias para las 3 graficas analiticas y endpoints de reporteria (#27)."""

from pathlib import Path

import pytest
from fastapi import BackgroundTasks
from src.api.dependencies import (
    get_matplotlib_report_service,
    get_mongo_aggregation_service,
    reset_services_for_testing,
)
from src.api.routers.analitica import (
    EventoAnaliticoCreateRequest,
    obtener_grafica_analitica,
    obtener_metricas_consolidadas,
    registrar_evento_analitico,
)
from src.core.database_mongo import MongoAsyncClientAdapter
from src.domain.exceptions import RecursoNoEncontradoError, ValidacionDominioError
from src.services.matplotlib_report_service import MatplotlibReportService
from src.services.mongo_aggregation_service import MongoAggregationService


def test_generacion_de_las_tres_graficas_en_svg_png_y_json() -> None:
    """Valida que las 3 graficas obligatorias generen SVG, PNG valido y JSON estructurado."""
    reset_services_for_testing()
    servicio = get_matplotlib_report_service()

    for tipo in ("puntualidad", "carga-academica", "trafico-horario"):
        # 1. Formato SVG vectorial
        res_svg = servicio.generar_grafica(tipo=tipo, formato="svg")
        assert res_svg["media_type"] == "image/svg+xml"
        assert "<svg" in res_svg["content"]
        assert "Grafica" in res_svg["content"]

        # 2. Formato PNG binario (cabecera \x89PNG\r\n\x1a\n)
        res_png = servicio.generar_grafica(tipo=tipo, formato="png")
        assert res_png["media_type"] == "image/png"
        assert isinstance(res_png["content"], bytes)
        assert res_png["content"].startswith(b"\x89PNG\r\n\x1a\n")

        # 3. Formato JSON con metadatos, leyendas y series
        res_json = servicio.generar_grafica(tipo=tipo, formato="json", id_campus=1)
        assert res_json["media_type"] == "application/json"
        assert len(res_json["content"]["leyendas"]) >= 1
        assert "series" in res_json["content"]


def test_errores_de_validacion_en_generador_de_graficas() -> None:
    """Verifica RecursoNoEncontradoError y ValidacionDominioError ante parametros invalidos."""
    reset_services_for_testing()
    servicio = get_matplotlib_report_service()

    with pytest.raises(RecursoNoEncontradoError):
        servicio.generar_grafica(tipo="grafica-inexistente", formato="svg")

    with pytest.raises(ValidacionDominioError, match="tipo"):
        servicio.generar_grafica(tipo="   ", formato="svg")

    with pytest.raises(ValidacionDominioError, match="Formato"):
        servicio.generar_grafica(tipo="puntualidad", formato="bmp")


def test_router_analitica_endpoints_metricas_eventos_y_graficas() -> None:
    """Prueba los endpoints del router /api/v1/analitica (/metricas, /eventos, /graficas/{tipo})."""
    reset_services_for_testing()
    agg_svc = get_mongo_aggregation_service()
    rep_svc = get_matplotlib_report_service()

    metricas = obtener_metricas_consolidadas(service=agg_svc, id_campus=1)
    assert metricas["filtro_id_campus"] == 1
    assert len(metricas["puntualidad_entregas"]) == 1

    bg = BackgroundTasks()
    acuse = registrar_evento_analitico(
        payload=EventoAnaliticoCreateRequest(
            coleccion="logs_auditoria",
            documento={
                "id_usuario": "ID345678",
                "rol": "estudiante",
                "id_campus": 1,
                "accion": "descarga_grafica_puntualidad",
                "entidad_afectada": "ReporteAnalitico",
                "resultado": "EXITO",
                "ip_origen": "127.0.0.1",
                "timestamp": "2026-11-30T16:00:00Z",
            },
        ),
        background_tasks=bg,
    )
    assert acuse["estado_emision"] == "ENCOLADO_ASINCRONO"

    resp_svg = obtener_grafica_analitica(
        tipo="grafica-1",
        report_service=rep_svc,
        formato="svg",
    )
    assert resp_svg.media_type == "image/svg+xml"

    resp_png = obtener_grafica_analitica(
        tipo="grafica-2",
        report_service=rep_svc,
        formato="png",
    )
    assert resp_png.media_type == "image/png"
    assert resp_png.body.startswith(b"\x89PNG\r\n\x1a\n")

    resp_json = obtener_grafica_analitica(
        tipo="grafica-3",
        report_service=rep_svc,
        formato="json",
    )
    assert resp_json.status_code == 200

    resp_descarga = obtener_grafica_analitica(
        tipo="puntualidad",
        report_service=rep_svc,
        formato="png",
        descargar=True,
    )
    assert "attachment" in resp_descarga.headers.get("content-disposition", "")


def test_matplotlib_real_estado_vacio_seguridad_svg_y_exportacion(tmp_path: Path) -> None:
    """Valida renderizado Matplotlib con DB vacia, escape XML/SVG y exportacion a disco."""
    db_vacio = MongoAsyncClientAdapter(cargar_semilla=False, usar_mongodb_real=False)
    try:
        rep_vacio = MatplotlibReportService(MongoAggregationService(db_vacio))
        for tipo in ("puntualidad", "carga-academica", "trafico-horario"):
            svg_res = rep_vacio.generar_grafica(tipo, formato="svg")
            png_res = rep_vacio.generar_grafica(tipo, formato="png")
            assert "<svg" in svg_res["content"]
            assert png_res["content"].startswith(b"\x89PNG\r\n\x1a\n")
            assert svg_res["metadata"]["motor_renderizado"] == "matplotlib"

        # Insertar texto con etiquetas XML y validar que Matplotlib lo escape sin XSS
        db_vacio.insertar_documento(
            "eventos_entregas",
            {
                "id_entrega": "ENT-XSS-1",
                "id_tarea": "TAR-XSS-1",
                "materia_clave": "<script>alert(1)</script>",
                "departamento": "Sistemas & Redes",
                "docente_empleado": "DOC-999",
                "alumno_matricula": "ID399999",
                "id_campus": 1,
                "fecha_limite": "2026-11-30T23:59:00Z",
                "fecha_entrega": "2026-11-30T21:00:00Z",
                "estado_entrega": "A_TIEMPO",
                "ponderacion": 25.0,
                "calificacion": 9.0,
                "hash_sha256": "b" * 64,
            },
        )
        svg_seguro = rep_vacio.generar_grafica("carga-academica", formato="svg")["content"]
        assert "<script>alert(1)</script>" not in svg_seguro

        # Grafica 3 debe usar peticiones/hora y nunca peticiones/min
        db_con_semilla = MongoAsyncClientAdapter(cargar_semilla=True, usar_mongodb_real=False)
        try:
            rep_real = MatplotlibReportService(MongoAggregationService(db_con_semilla))
            svg_g3 = rep_real.generar_grafica("trafico-horario", formato="svg")["content"]
            assert "peticiones/min" not in svg_g3
            assert "peticiones/hora" in svg_g3

            archivos = rep_real.exportar_reportes_a_disco(tmp_path / "charts", formato="png")
            assert set(archivos.keys()) == {"puntualidad", "carga-academica", "trafico-horario"}
            for ruta in archivos.values():
                assert ruta.exists()
                assert ruta.read_bytes().startswith(b"\x89PNG\r\n\x1a\n")
        finally:
            db_con_semilla.cerrar()
    finally:
        db_vacio.cerrar()
