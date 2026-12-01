"""Pruebas unitarias para la topologia distribuida TLS/HTTPS y monitoreo (#31)."""

from pathlib import Path

import pytest
from src.core.devops_topology import (
    REDES_INTERNAS_AISLADAS,
    SERVICIOS_DISTRIBUIDOS_REQUERIDOS,
    DistributedTopologyValidator,
)
from src.domain.exceptions import RecursoNoEncontradoError, ValidacionDominioError


def test_auditoria_completa_infraestructura_distribuida_tls() -> None:
    """Verifica que todos los controles de Issue #31 cumplan la politica CIA."""
    validador = DistributedTopologyValidator()
    reporte = validador.ejecutar_auditoria_completa()
    datos = reporte.to_dict()

    assert reporte.cumple_politica_cia is True
    assert datos["tls_habilitado_nginx"] is True
    assert datos["protocolos_tls_seguros"] is True
    assert datos["hsts_y_rate_limit_activos"] is True
    assert datos["postgres_ssl_habilitado"] is True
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

    script_failover = repo_root / "devops" / "scripts" / "verify_tls_and_failover.sh"
    assert script_failover.exists()
    contenido_failover = script_failover.read_text(encoding="utf-8")
    assert "openssl s_client" in contenido_failover
    assert "SHOW ssl;" in contenido_failover
    assert "RTO" in contenido_failover

    script_ps1 = repo_root / "devops" / "tls" / "generate_certs.ps1"
    assert script_ps1.exists()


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
