"""Router de monitoreo y comprobacion de salud (/api/v1/health)."""

import socket
from datetime import UTC, datetime
from urllib.parse import urlparse

import psycopg
from fastapi import APIRouter
from pymongo import MongoClient

from src.api.schemas import HealthResponseModel
from src.core.config import get_settings

router = APIRouter(prefix="/health", tags=["Salud y Monitoreo"])


def _sondear_nodo_tcp(
    dsn_o_uri: str,
    puerto_por_defecto: int,
    etiqueta_online: str,
    indicador_tls: str,
    timeout_seg: float = 0.35,
) -> str:
    """Verifica conectividad TCP real al nodo configurado sin bloquear el healthcheck."""
    parsed = urlparse(dsn_o_uri)
    host = parsed.hostname
    port = parsed.port or puerto_por_defecto
    if not host:
        return "offline (invalid_dsn)"

    usa_tls = indicador_tls.lower() in dsn_o_uri.lower()
    sufijo_tls = ", tls" if usa_tls else ""
    try:
        with socket.create_connection((host, port), timeout=timeout_seg):
            return f"online ({etiqueta_online}{sufijo_tls})"
    except OSError:
        return f"offline (unreachable{sufijo_tls})"


def _sondear_postgres(dsn: str, etiqueta: str) -> str:
    """Valida autenticacion y ejecucion de consulta real contra PostgreSQL."""
    if not dsn:
        return "offline (invalid_dsn)"
    try:
        with psycopg.connect(dsn, connect_timeout=5) as connection:
            connection.execute("SELECT 1").fetchone()
        return f"online ({etiqueta}, authenticated)"
    except Exception:
        return f"offline (authentication_or_connection_failed)"


def _sondear_mongo(uri: str) -> str:
    """Ejecuta ping real contra MongoDB, compatible con mongodb y mongodb+srv."""
    if not uri:
        return "offline (invalid_uri)"
    try:
        client = MongoClient(uri, serverSelectionTimeoutMS=5000)
        if client.admin.command("ping").get("ok") == 1:
            client.close()
            return "online (ping authenticated)"
        client.close()
        return "offline (ping_failed)"
    except Exception:
        return "offline (authentication_or_connection_failed)"


@router.get(
    "",
    response_model=HealthResponseModel,
    summary="Comprobacion de salud de la API y nodos distribuidos",
    description=(
        "Verifica la disponibilidad del contenedor de la API REST y sondea en tiempo real "
        "la conectividad hacia PostgreSQL (Campus Central y Campus Sur) y MongoDB."
    ),
)
def verificar_salud() -> HealthResponseModel:
    """Endpoint de healthcheck utilizado por Docker Compose y balanceadores."""
    settings = get_settings()
    return HealthResponseModel(
        status="ok",
        app_name=settings.app_name,
        version=settings.app_version,
        environment=settings.environment,
        timestamp=datetime.now(UTC).isoformat(),
        shards_status={
            "shard_campus_central_id_1": _sondear_postgres(
                settings.shard_central_dsn,
                "tcp_and_login",
            ),
            "shard_campus_sur_id_2": _sondear_postgres(
                settings.shard_sur_dsn,
                "tcp_and_login",
            ),
            "mongodb_analytics_replica_set": _sondear_mongo(
                settings.mongo_uri,
            ),
        },
    )
