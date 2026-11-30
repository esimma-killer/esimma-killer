"""Subpaquete de Routers modulares de FastAPI."""

from src.api.routers.academico import router as academico_router
from src.api.routers.analitica import router as analitica_router
from src.api.routers.health import router as health_router
from src.api.routers.informacion import router as informacion_router
from src.api.routers.pagos import router as pagos_router

__all__ = [
    "academico_router",
    "analitica_router",
    "health_router",
    "informacion_router",
    "pagos_router",
]
