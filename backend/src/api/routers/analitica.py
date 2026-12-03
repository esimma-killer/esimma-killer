"""Router modular para analitica en MongoDB, pipelines de agregacion y graficas (#25 y #27)."""

from typing import Annotated, Any

from fastapi import APIRouter, BackgroundTasks, Depends, Query, status
from fastapi.responses import JSONResponse, Response
from pydantic import BaseModel, Field

from src.api.dependencies import (
    get_matplotlib_report_service,
    get_mongo_aggregation_service,
)
from src.core.database_mongo import get_mongo_db
from src.security.rbac import require_roles
from src.services.matplotlib_report_service import MatplotlibReportService
from src.services.mongo_aggregation_service import MongoAggregationService


class EventoAnaliticoCreateRequest(BaseModel):
    """Solicitud para emitir un evento documental asincrono hacia MongoDB."""

    coleccion: str = Field(
        default="logs_auditoria",
        pattern=r"^(logs_auditoria|telemetria_accesos|eventos_entregas)$",
        description="Coleccion destino en MongoDB.",
    )
    documento: dict[str, Any] = Field(
        ...,
        description="Documento JSON conforme al esquema de la coleccion.",
    )


class EventoAnaliticoResponse(BaseModel):
    """Acuse de recibo no bloqueante (HTTP 202) del evento analitico."""

    estado_emision: str
    coleccion: str
    timestamp_recepcion: str


router = APIRouter(
    prefix="/analitica",
    tags=["Analitica MongoDB y Graficas"],
    dependencies=[Depends(require_roles("profesor", "coordinador"))],
)

AggregationServiceDep = Annotated[
    MongoAggregationService,
    Depends(get_mongo_aggregation_service),
]
ReportServiceDep = Annotated[
    MatplotlibReportService,
    Depends(get_matplotlib_report_service),
]


@router.get(
    "/metricas",
    summary="Consultar metricas consolidadas mediante pipelines de agregacion en MongoDB",
    description=(
        "Ejecuta los pipelines de agregacion sobre las colecciones documentales "
        "logs_auditoria, telemetria_accesos y eventos_entregas."
    ),
)
def obtener_metricas_consolidadas(
    service: AggregationServiceDep,
    id_campus: Annotated[
        int | None,
        Query(ge=1, le=2, description="Filtrar por Shard Key id_campus (1=Central, 2=Sur)"),
    ] = None,
) -> dict[str, Any]:
    """Devuelve las estadisticas operativas consolidadas por campus."""
    return service.consolidar_metricas_operativas(id_campus=id_campus)


@router.post(
    "/eventos",
    response_model=EventoAnaliticoResponse,
    status_code=status.HTTP_202_ACCEPTED,
    summary="Emitir evento de auditoria o telemetria de forma asincrona (no bloqueante)",
)
def registrar_evento_analitico(
    payload: EventoAnaliticoCreateRequest,
    background_tasks: BackgroundTasks,
) -> dict[str, Any]:
    """Encola un evento documental en segundo plano sin penalizar el tiempo de respuesta."""
    mongo_db = get_mongo_db()
    return mongo_db.despachar_evento_background(
        background_tasks=background_tasks,
        coleccion=payload.coleccion,
        documento=payload.documento,
    )


@router.get(
    "/graficas/{tipo}",
    summary="Generar las 3 graficas analiticas (puntualidad, carga-academica, trafico-horario)",
    description=(
        "Genera la grafica solicitada a partir de la base analitica MongoDB. "
        "Soporta formatos: 'svg' (imagen vectorial), 'png' (imagen rasterizada) y 'json' (datos)."
    ),
)
def obtener_grafica_analitica(
    tipo: str,
    report_service: ReportServiceDep,
    formato: Annotated[
        str,
        Query(description="Formato de salida: svg, png o json"),
    ] = "svg",
    id_campus: Annotated[
        int | None,
        Query(ge=1, le=2, description="Filtrar grafica por id_campus (1=Central, 2=Sur)"),
    ] = None,
    descargar: Annotated[
        bool,
        Query(description="Si es true, agrega Content-Disposition para descarga directa"),
    ] = False,
) -> Response:
    """Devuelve la imagen generada (SVG/PNG) o el contrato JSON con las series de la grafica."""
    resultado = report_service.generar_grafica(
        tipo=tipo,
        formato=formato,
        id_campus=id_campus,
    )
    media_type = str(resultado["media_type"])
    contenido = resultado["content"]
    tipo_normalizado = str(resultado["metadata"]["tipo"])
    ext_map = {
        "image/svg+xml": "svg",
        "image/png": "png",
        "application/json": "json",
    }
    ext = ext_map.get(media_type, "bin")
    headers = (
        {"Content-Disposition": f'attachment; filename="grafica_{tipo_normalizado}.{ext}"'}
        if descargar
        else None
    )

    if media_type == "application/json":
        return JSONResponse(content=contenido, headers=headers)
    if isinstance(contenido, bytes):
        return Response(content=contenido, media_type=media_type, headers=headers)
    return Response(content=str(contenido), media_type=media_type, headers=headers)
