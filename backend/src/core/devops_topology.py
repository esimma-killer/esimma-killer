"""Validador programatico de la topologia distribuida, TLS/HTTPS y aislamiento de red (#31)."""

from dataclasses import dataclass
from pathlib import Path
from typing import Any

from src.domain.exceptions import RecursoNoEncontradoError, ValidacionDominioError

SERVICIOS_DISTRIBUIDOS_REQUERIDOS: tuple[str, ...] = (
    "nginx-tls-gateway",
    "api",
    "postgres-central",
    "postgres-sur-remoto",
    "mongodb",
)

REDES_INTERNAS_AISLADAS: tuple[str, ...] = (
    "campus-central-net",
    "campus-sur-remote-net",
    "analytics-mongo-net",
)


@dataclass(frozen=True)
class ReporteSeguridadDevOps:
    """Resumen estructurado de auditoria sobre la infraestructura distribuida TLS."""

    tls_habilitado_nginx: bool
    protocolos_tls_seguros: bool
    hsts_y_rate_limit_activos: bool
    postgres_ssl_habilitado: bool
    redes_internas_aisladas: list[str]
    servicios_con_healthcheck: list[str]
    tunel_wireguard_configurado: bool
    firewall_minimo_privilegio: bool

    @property
    def cumple_politica_cia(self) -> bool:
        """Indica si toda la infraestructura satisface los controles de la Triada CIA."""
        return (
            self.tls_habilitado_nginx
            and self.protocolos_tls_seguros
            and self.hsts_y_rate_limit_activos
            and self.postgres_ssl_habilitado
            and len(self.redes_internas_aisladas) == len(REDES_INTERNAS_AISLADAS)
            and len(self.servicios_con_healthcheck) == len(SERVICIOS_DISTRIBUIDOS_REQUERIDOS)
            and self.tunel_wireguard_configurado
            and self.firewall_minimo_privilegio
        )

    def to_dict(self) -> dict[str, Any]:
        """Serializa el reporte de auditoria de infraestructura."""
        return {
            "cumple_politica_cia": self.cumple_politica_cia,
            "tls_habilitado_nginx": self.tls_habilitado_nginx,
            "protocolos_tls_seguros": self.protocolos_tls_seguros,
            "hsts_y_rate_limit_activos": self.hsts_y_rate_limit_activos,
            "postgres_ssl_habilitado": self.postgres_ssl_habilitado,
            "redes_internas_aisladas": self.redes_internas_aisladas,
            "servicios_con_healthcheck": self.servicios_con_healthcheck,
            "tunel_wireguard_configurado": self.tunel_wireguard_configurado,
            "firewall_minimo_privilegio": self.firewall_minimo_privilegio,
        }


class DistributedTopologyValidator:
    """Audita los manifiestos DevOps del Issue #31 (TLS/HTTPS, Docker, WireGuard y Firewall)."""

    def __init__(self, repo_root: Path | None = None) -> None:
        self._root = repo_root or Path(__file__).resolve().parents[3]

    def _leer_archivo_requerido(self, ruta_relativa: str) -> str:
        """Lee un archivo de infraestructura o lanza RecursoNoEncontradoError."""
        ruta = self._root / ruta_relativa
        if not ruta.exists():
            raise RecursoNoEncontradoError(recurso="ArchivoDevOps", identificador=ruta_relativa)
        return ruta.read_text(encoding="utf-8")

    def auditar_nginx_tls(self) -> dict[str, bool]:
        """Verifica TLS 1.2/1.3, redireccion HTTPS 301, HSTS, rate limiting y headers."""
        contenido = self._leer_archivo_requerido("devops/nginx/nginx.conf")
        return {
            "listen_443_ssl": "listen 443 ssl;" in contenido,
            "redireccion_http_301": "return 301 https://" in contenido,
            "protocolos_tls_seguros": (
                "TLSv1.2" in contenido
                and "TLSv1.3" in contenido
                and "TLSv1.0" not in contenido
                and "TLSv1.1" not in contenido
            ),
            "hsts_activo": "Strict-Transport-Security" in contenido,
            "rate_limit_activo": "limit_req_zone" in contenido and "limit_req " in contenido,
            "preserva_shard_y_jwt": ("X-Campus-ID" in contenido and "Authorization" in contenido),
        }

    def auditar_docker_compose_distribuido(self) -> dict[str, Any]:
        """Verifica aislamiento de redes, ssl=on en PostgreSQL y healthcheck en los 5 servicios."""
        contenido = self._leer_archivo_requerido("docker-compose.distributed.yml")

        servicios_detectados = [
            srv for srv in SERVICIOS_DISTRIBUIDOS_REQUERIDOS if f"  {srv}:" in contenido
        ]
        redes_aisladas = [
            red
            for red in REDES_INTERNAS_AISLADAS
            if f"  {red}:" in contenido and "internal: true" in contenido
        ]

        # Contar bloques de healthcheck y directivas ssl=on en nodos PostgreSQL
        total_healthchecks = contenido.count("healthcheck:")
        ssl_postgres_count = contenido.count("ssl=on")
        sslmode_require = contenido.count("sslmode=require")

        if total_healthchecks < len(SERVICIOS_DISTRIBUIDOS_REQUERIDOS):
            raise ValidacionDominioError(
                mensaje="Todos los contenedores distribuidos deben declarar un healthcheck.",
                campo="healthcheck",
            )

        return {
            "servicios_con_healthcheck": servicios_detectados,
            "total_healthchecks": total_healthchecks,
            "redes_internas_aisladas": redes_aisladas,
            "postgres_ssl_habilitado": ssl_postgres_count >= 2 and sslmode_require >= 2,
            "politica_reinicio_automatico": contenido.count("restart: unless-stopped") >= 5,
        }

    def auditar_wireguard_y_firewall(self) -> dict[str, bool]:
        """Verifica plantilla WireGuard (sin llaves reales) y politicas de firewall."""
        wg = self._leer_archivo_requerido("devops/wireguard/wg0-campus-sur.conf.example")
        fw = self._leer_archivo_requerido("devops/firewall/docker_network_policies.sh")
        tls_script = self._leer_archivo_requerido("devops/tls/generate_certs.sh")

        return {
            "wireguard_puerto_51820": "ListenPort = 51820" in wg,
            "wireguard_sin_llaves_reales": "<REEMPLAZAR_LLAVE_PRIVADA_NODO_CAMPUS_SUR>" in wg,
            "firewall_default_deny": "ufw default deny incoming" in fw,
            "firewall_permite_https_y_wg": "443/tcp" in fw and "51820/udp" in fw,
            "firewall_bloquea_bd_publicas": "deny 5432/tcp" in fw and "deny 27017/tcp" in fw,
            "certificados_con_san_y_chmod_600": "subjectAltName" in tls_script
            and "chmod 600" in tls_script,
        }

    def ejecutar_auditoria_completa(self) -> ReporteSeguridadDevOps:
        """Consolida la auditoria de TLS, aislamiento Docker, healthchecks, WireGuard y firewall."""
        nginx = self.auditar_nginx_tls()
        compose = self.auditar_docker_compose_distribuido()
        red = self.auditar_wireguard_y_firewall()

        return ReporteSeguridadDevOps(
            tls_habilitado_nginx=nginx["listen_443_ssl"] and nginx["redireccion_http_301"],
            protocolos_tls_seguros=nginx["protocolos_tls_seguros"],
            hsts_y_rate_limit_activos=nginx["hsts_activo"]
            and nginx["rate_limit_activo"]
            and nginx["preserva_shard_y_jwt"],
            postgres_ssl_habilitado=bool(compose["postgres_ssl_habilitado"]),
            redes_internas_aisladas=list(compose["redes_internas_aisladas"]),
            servicios_con_healthcheck=list(compose["servicios_con_healthcheck"]),
            tunel_wireguard_configurado=red["wireguard_puerto_51820"]
            and red["wireguard_sin_llaves_reales"],
            firewall_minimo_privilegio=red["firewall_default_deny"]
            and red["firewall_permite_https_y_wg"]
            and red["firewall_bloquea_bd_publicas"]
            and red["certificados_con_san_y_chmod_600"],
        )
