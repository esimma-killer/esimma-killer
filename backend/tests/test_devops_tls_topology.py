"""Pruebas unitarias para la topologia distribuida TLS/HTTPS y monitoreo (#31 / EPIC #5)."""

import socket
from pathlib import Path

import pytest
from src.api.routers.health import _sondear_nodo_tcp
from src.core.devops_topology import (
    REDES_INTERNAS_AISLADAS,
    SERVICIOS_DISTRIBUIDOS_REQUERIDOS,
    DistributedTopologyValidator,
)
from src.domain.exceptions import RecursoNoEncontradoError, ValidacionDominioError


def test_auditoria_completa_infraestructura_distribuida_tls() -> None:
    """Verifica que todos los controles de Issue #31 y EPIC #5 cumplan la politica CIA."""
    validador = DistributedTopologyValidator()
    reporte = validador.ejecutar_auditoria_completa()
    datos = reporte.to_dict()

    assert reporte.cumple_politica_cia is True
    assert datos["tls_habilitado_nginx"] is True
    assert datos["protocolos_tls_seguros"] is True
    assert datos["hsts_y_rate_limit_activos"] is True
    assert datos["postgres_ssl_habilitado"] is True
    assert datos["mongodb_tls_habilitado"] is True
    assert datos["tunel_wireguard_configurado"] is True
    assert datos["firewall_minimo_privilegio"] is True
    assert set(datos["redes_internas_aisladas"]) == set(REDES_INTERNAS_AISLADAS)
    assert set(datos["servicios_con_healthcheck"]) == set(SERVICIOS_DISTRIBUIDOS_REQUERIDOS)


def test_auditoria_scripts_tls_failover_y_gitignore_de_llaves() -> None:
    """Comprueba existencia de scripts de certificados, failover RTO y proteccion de llaves."""
    repo_root = Path(__file__).resolve().parents[2]

    cert_gitignore = repo_root / "devops" / "tls" / "certs" / ".gitignore"
    assert cert_gitignore.exists()
    contenido_ignore = cert_gitignore.read_text(encoding="utf-8")
    assert "*.key" in contenido_ignore
    assert "*.crt" in contenido_ignore
    assert "*.pem" in contenido_ignore

    script_failover = repo_root / "devops" / "scripts" / "verify_tls_and_failover.sh"
    assert script_failover.exists()
    contenido_failover = script_failover.read_text(encoding="utf-8")
    assert "openssl s_client" in contenido_failover
    assert "SHOW ssl;" in contenido_failover
    assert "RestartCount" in contenido_failover
    assert "RTO" in contenido_failover

    script_ps1 = repo_root / "devops" / "tls" / "generate_certs.ps1"
    assert script_ps1.exists()
    assert "server.pem" in script_ps1.read_text(encoding="utf-8")


def test_errores_cuando_faltan_archivos_o_healthchecks(tmp_path: Path) -> None:
    """Valida deteccion de archivos faltantes y compose sin healthchecks."""
    validador_vacio = DistributedTopologyValidator(repo_root=tmp_path)
    with pytest.raises(RecursoNoEncontradoError):
        validador_vacio.auditar_nginx_tls()

    compose_invalido = tmp_path / "docker-compose.distributed.yml"
    compose_invalido.write_text(
        "services:\n  api:\n    image: test\n",
        encoding="utf-8",
    )
    with pytest.raises(ValidacionDominioError, match="healthcheck"):
        validador_vacio.auditar_docker_compose_distribuido()


def test_validador_detecta_red_sin_aislamiento_y_mongo_sin_tls(tmp_path: Path) -> None:
    """Garantiza que no existan falsos positivos si solo una red declara internal: true."""
    compose_parcial = tmp_path / "docker-compose.distributed.yml"
    compose_parcial.write_text(
        """
services:
  nginx-tls-gateway:
    healthcheck:
      test: ["CMD", "true"]
    restart: unless-stopped
  api:
    environment:
      SHARD_CENTRAL_DSN: "postgresql://u:p@postgres-central:5432/db?sslmode=require"
      SHARD_SUR_DSN: "postgresql://u:p@postgres-sur-remoto:5432/db?sslmode=require"
      MONGO_URI: "mongodb://mongodb:27017/esimma_analytics"
    healthcheck:
      test: ["CMD", "true"]
    restart: unless-stopped
  postgres-central:
    entrypoint: ["sh", "-c", "exec postgres -c ssl=on"]
    healthcheck:
      test: ["CMD", "true"]
    restart: unless-stopped
  postgres-sur-remoto:
    entrypoint: ["sh", "-c", "exec postgres -c ssl=on"]
    healthcheck:
      test: ["CMD", "true"]
    restart: unless-stopped
  mongodb:
    image: mongo:7.0
    healthcheck:
      test: ["CMD", "true"]
    restart: unless-stopped
networks:
  campus-central-net:
    driver: bridge
    internal: true
  campus-sur-remote-net:
    driver: bridge
  analytics-mongo-net:
    driver: bridge
""",
        encoding="utf-8",
    )
    res = DistributedTopologyValidator(repo_root=tmp_path).auditar_docker_compose_distribuido()
    assert res["redes_internas_aisladas"] == ["campus-central-net"]
    assert res["mongodb_tls_habilitado"] is False


def test_sondeo_tcp_real_healthcheck_detecta_online_y_offline() -> None:
    """Comprueba que /api/v1/health distinga nodos TCP alcanzables de nodos caidos."""
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as srv:
        srv.bind(("127.0.0.1", 0))
        srv.listen(1)
        puerto_activo = srv.getsockname()[1]

        estado_ok = _sondear_nodo_tcp(
            f"postgresql://u:p@127.0.0.1:{puerto_activo}/esimma?sslmode=require",
            puerto_por_defecto=5432,
            etiqueta_online="tcp_reachable",
            indicador_tls="sslmode=require",
        )
        assert estado_ok == "online (tcp_reachable, tls)"

    estado_caido = _sondear_nodo_tcp(
        f"mongodb://127.0.0.1:{puerto_activo}/esimma_analytics?tls=true",
        puerto_por_defecto=27017,
        etiqueta_online="tcp_reachable",
        indicador_tls="tls=true",
    )
    assert estado_caido == "offline (unreachable, tls)"

    estado_invalido = _sondear_nodo_tcp(
        "dsn-sin-host",
        puerto_por_defecto=5432,
        etiqueta_online="tcp_reachable",
        indicador_tls="sslmode=require",
    )
    assert estado_invalido == "offline (invalid_dsn)"
