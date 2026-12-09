"""Punto de entrada principal de la API REST E-SIIMA Killer (FastAPI)."""

import time
import uuid
from collections.abc import Awaitable, Callable
from datetime import UTC, datetime

from fastapi import FastAPI, Request, Response, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from src.api.routers import (
    academico_router,
    auth_router,
    health_router,
    informacion_router,
    pagos_router,
)
from src.api.routers.analitica import router as analitica_router
from src.core.config import get_settings
from src.core.database_mongo import get_mongo_db
from src.core.sharding import CampusShardMiddleware, ShardedPostgresPools, ShardingRouter
from src.domain.exceptions import DominioError, RecursoNoEncontradoError
from src.security.rate_limit import LoginRateLimiter

TELEMETRIA_RUTAS_EXCLUIDAS: tuple[str, ...] = (
    "/api/v1/health",
    "/docs",
    "/redoc",
    "/openapi.json",
    "/favicon.ico",
)

OPENAPI_TAGS = [
    {
        "name": "Salud y Monitoreo",
        "description": "Verificacion de disponibilidad del servicio y estado de los Shards.",
    },
    {
        "name": "Portal Institucional UAA",
        "description": "Cartelera informativa, avisos por campus y calendario (Landing Page).",
    },
    {
        "name": "Gestion Academica e Inscripciones",
        "description": "Operaciones sobre Alumnos, Materias, Inscripciones, Tareas y Entregas.",
    },
    {
        "name": "Pagos Institucionales (Simulados)",
        "description": "Simulacion transaccional de pagos con control de excepciones.",
    },
    {
        "name": "Autenticacion JWT",
        "description": "Inicio de sesion, renovacion de tokens y perfil autenticado.",
    },
    {
        "name": "Analitica MongoDB y Graficas",
        "description": (
            "Pipelines de agregacion en MongoDB, eventos asincronos y graficas Matplotlib."
        ),
    },
]


def create_app() -> FastAPI:
    """Construye y configura la instancia de FastAPI con middlewares, routers y manejadores."""
    settings = get_settings()

    application = FastAPI(
        title=settings.app_name,
        version=settings.app_version,
        description=(
            "API REST central para **E-SIIMA Killer (E-SIIMA 3)** — Proyecto Final Integrador "
            "de la Universidad Autonoma de Aguascalientes (UAA).\n\n"
            "Expone el modelo de dominio POO con soporte para fragmentacion horizontal por "
            "campus (`id_campus`), integridad de entregas con SHA-256 y telemetria para MongoDB."
        ),
        openapi_tags=OPENAPI_TAGS,
        docs_url="/docs",
        redoc_url="/redoc",
    )
    application.state.login_rate_limiter = LoginRateLimiter()
    application.state.sharding_router = ShardingRouter(settings)
    application.state.shard_pools = ShardedPostgresPools(settings)

    @application.on_event("shutdown")
    def close_shard_pools() -> None:
        """Libera las conexiones PostgreSQL al apagar el proceso de la API."""
        application.state.shard_pools.close()

    application.add_middleware(CampusShardMiddleware)

    application.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origins,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    @application.middleware("http")
    async def telemetria_mongo_middleware(
        request: Request,
        call_next: Callable[[Request], Awaitable[Response]],
    ) -> Response:
        """Registra telemetria HTTP en tiempo real hacia MongoDB sin bloquear la respuesta."""
        inicio = time.perf_counter()
        response = await call_next(request)
        ruta = request.url.path
        metodo = request.method.upper()
        if (
            metodo in {"GET", "POST", "PUT", "PATCH", "DELETE"}
            and not any(ruta.startswith(excluida) for excluida in TELEMETRIA_RUTAS_EXCLUIDAS)
            and ruta != "/"
        ):
            latencia_ms = round((time.perf_counter() - inicio) * 1000.0, 2)
            campus_header = request.headers.get("x-campus-id", "").strip()
            id_campus = int(campus_header) if campus_header in {"1", "2"} else 1
            ua = request.headers.get("user-agent", "").lower()
            if "android" in ua or "iphone" in ua or "mobile" in ua:
                plataforma = "mobile"
            elif "dart/" in ua and "flutter" in ua:
                plataforma = "desktop"
            else:
                plataforma = "web"
            ahora = datetime.now(UTC)
            get_mongo_db().emitir_telemetria_no_bloqueante(
                {
                    "id_sesion": f"REQ-{uuid.uuid4().hex[:12].upper()}",
                    "id_usuario": "AUTENTICADO"
                    if request.headers.get("authorization")
                    else "ANONIMO",
                    "rol": "estudiante" if request.headers.get("authorization") else "visitante",
                    "id_campus": id_campus,
                    "endpoint": ruta,
                    "metodo_http": metodo,
                    "status_code": int(response.status_code),
                    "latencia_ms": latencia_ms,
                    "plataforma_cliente": plataforma,
                    "franja_horaria": ahora.hour,
                    "timestamp": ahora.isoformat(),
                }
            )
        return response

    @application.exception_handler(RecursoNoEncontradoError)
    async def recurso_no_encontrado_handler(
        _request: Request,
        exc: RecursoNoEncontradoError,
    ) -> JSONResponse:
        """Traduce RecursoNoEncontradoError a una respuesta HTTP 404 estructurada."""
        return JSONResponse(
            status_code=status.HTTP_404_NOT_FOUND,
            content=exc.to_dict(),
        )

    @application.exception_handler(DominioError)
    async def dominio_error_handler(
        _request: Request,
        exc: DominioError,
    ) -> JSONResponse:
        """Traduce excepciones de negocio (InscripcionInvalidaError, PagoRechazadoError) a 400."""
        return JSONResponse(
            status_code=status.HTTP_400_BAD_REQUEST,
            content=exc.to_dict(),
        )

    @application.get("/", include_in_schema=False)
    def root_endpoint() -> dict[str, str]:
        """Punto de entrada informativo que dirige hacia /docs y /api/v1/health."""
        return {
            "sistema": settings.app_name,
            "version": settings.app_version,
            "documentacion_swagger": "/docs",
            "documentacion_redoc": "/redoc",
            "healthcheck": f"{settings.api_v1_prefix}/health",
        }

    application.include_router(health_router, prefix=settings.api_v1_prefix)
    application.include_router(auth_router, prefix=settings.api_v1_prefix)
    application.include_router(informacion_router, prefix=settings.api_v1_prefix)
    application.include_router(academico_router, prefix=settings.api_v1_prefix)
    application.include_router(pagos_router, prefix=settings.api_v1_prefix)
    application.include_router(analitica_router, prefix=settings.api_v1_prefix)

    return application


app = create_app()
