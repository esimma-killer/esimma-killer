"""Proveedores de dependencias compartidas para los Routers de FastAPI."""

from src.core.database_mongo import get_mongo_db, reset_mongo_db_for_testing
from src.services.inscripcion_service import InscripcionService
from src.services.matplotlib_report_service import MatplotlibReportService
from src.services.mongo_aggregation_service import MongoAggregationService
from src.services.pago_service import PagoService

_inscripcion_service = InscripcionService(cargar_semilla=False)
_pago_service = PagoService()
_mongo_aggregation_service = MongoAggregationService(get_mongo_db())
_matplotlib_report_service = MatplotlibReportService(_mongo_aggregation_service)


def get_inscripcion_service() -> InscripcionService:
    """Devuelve la instancia activa del servicio de gestion academica e inscripciones."""
    return _inscripcion_service


def get_pago_service() -> PagoService:
    """Devuelve la instancia activa del servicio de pagos simulados."""
    return _pago_service


def get_mongo_aggregation_service() -> MongoAggregationService:
    """Devuelve la instancia activa del servicio de pipelines de agregacion en MongoDB."""
    return _mongo_aggregation_service


def get_matplotlib_report_service() -> MatplotlibReportService:
    """Devuelve la instancia activa del servicio generador de graficas analiticas."""
    return _matplotlib_report_service


def reset_services_for_testing() -> None:
    """Reinicia el estado en memoria de los servicios para ejecucion aislada de pruebas."""
    global _inscripcion_service, _pago_service
    global _mongo_aggregation_service, _matplotlib_report_service
    _inscripcion_service = InscripcionService(cargar_semilla=False)
    _pago_service = PagoService()
    db_mongo = reset_mongo_db_for_testing()
    _mongo_aggregation_service = MongoAggregationService(db_mongo)
    _matplotlib_report_service = MatplotlibReportService(_mongo_aggregation_service)
