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
    mongodb_tls_habilitado: bool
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
            and self.mongodb_tls_habilitado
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
            "mongodb_tls_habilitado": self.mongodb_tls_habilitado,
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

    @staticmethod
    def _extraer_bloques_yaml(contenido: str, seccion: str) -> dict[str, str]:
        """Extrae cada bloque de nivel 2 (indentacion 2 espacios) bajo una seccion raiz YAML."""
        bloques: dict[str, list[str]] = {}
        en_seccion = False
        clave_actual: str | None = None

        for linea in contenido.splitlines():
            sin_comentarios = linea.rstrip()
            if not sin_comentarios or sin_comentarios.lstrip().startswith("#"):
                continue

            indent = len(linea) - len(linea.lstrip(" "))
            if indent == 0:
                if sin_comentarios.strip() == f"{seccion}:":
                    en_seccion = True
                    clave_actual = None
                else:
                    en_seccion = False
                    clave_actual = None
                continue

            if not en_seccion:
                continue

            if indent == 2 and sin_comentarios.strip().endswith(":"):
                clave_actual = sin_comentarios.strip()[:-1]
                bloques[clave_actual] = []
            elif clave_actual is not None and indent > 2:
                bloques[clave_actual].append(sin_comentarios)

        return {k: "\n".join(v) for k, v in bloques.items()}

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
        """Verifica por bloque aislamiento de redes, SSL/TLS en PG+Mongo y healthchecks."""
        contenido = self._leer_archivo_requerido("docker-compose.distributed.yml")
        servicios = self._extraer_bloques_yaml(contenido, "services")
        redes = self._extraer_bloques_yaml(contenido, "networks")

        servicios_con_healthcheck = [
            srv
            for srv in SERVICIOS_DISTRIBUIDOS_REQUERIDOS
            if srv in servicios and "healthcheck:" in servicios[srv]
        ]
        servicios_con_restart = [
            srv
            for srv in SERVICIOS_DISTRIBUIDOS_REQUERIDOS
            if srv in servicios and "restart: unless-stopped" in servicios[srv]
        ]
        redes_aisladas = [
            red
            for red in REDES_INTERNAS_AISLADAS
            if red in redes and "internal: true" in redes[red]
        ]

        if len(servicios_con_healthcheck) < len(SERVICIOS_DISTRIBUIDOS_REQUERIDOS):
            raise ValidacionDominioError(
                mensaje="Todos los contenedores distribuidos deben declarar un healthcheck.",
                campo="healthcheck",
            )

        pg_central = servicios.get("postgres-central", "")
        pg_sur = servicios.get("postgres-sur-remoto", "")
        api_srv = servicios.get("api", "")
        mongo_srv = servicios.get("mongodb", "")

        postgres_ssl_habilitado = (
            "ssl=on" in pg_central and "ssl=on" in pg_sur and api_srv.count("sslmode=require") >= 2
        )
        mongo_uri_declared = (
            "MONGO_URI:" in api_srv
            or "MONGO_URI=" in api_srv
        )
        mongo_uri_secure = (
            "mongodb+srv://" in api_srv
            or "tls=true" in api_srv.lower()
            or "ssl=true" in api_srv.lower()
            or "${MONGO_URI:?" in api_srv
        )
        mongodb_tls_habilitado = (
            mongo_uri_declared and mongo_uri_secure
        ) or (
            "mongodb" in mongo_srv
            and "--tlsMode" in mongo_srv
            and "requireTLS" in mongo_srv
        )

        return {
            "servicios_con_healthcheck": servicios_con_healthcheck,
            "total_healthchecks": len(servicios_con_healthcheck),
            "redes_internas_aisladas": redes_aisladas,
            "postgres_ssl_habilitado": postgres_ssl_habilitado,
            "mongodb_tls_habilitado": mongodb_tls_habilitado,
            "politica_reinicio_automatico": (
                len(servicios_con_restart) == len(SERVICIOS_DISTRIBUIDOS_REQUERIDOS)
            ),
        }

    def auditar_wireguard_y_firewall(self) -> dict[str, bool]:
        """Verifica plantilla WireGuard (sin llaves reales), firewall seguro y scripts TLS."""
        wg = self._leer_archivo_requerido("devops/wireguard/wg0-campus-sur.conf.example")
        fw = self._leer_archivo_requerido("devops/firewall/docker_network_policies.sh")
        tls_script = self._leer_archivo_requerido("devops/tls/generate_certs.sh")

        return {
            "wireguard_puerto_51820": "ListenPort = 51820" in wg,
            "wireguard_sin_llaves_reales": "<REEMPLAZAR_LLAVE_PRIVADA_NODO_CAMPUS_SUR>" in wg,
            "firewall_default_deny": "ufw default deny incoming" in fw,
            "firewall_permite_ssh": "22/tcp" in fw,
            "firewall_sin_eval_inseguro": "eval " not in fw,
            "firewall_permite_https_y_wg": "443/tcp" in fw and "51820/udp" in fw,
            "firewall_bloquea_bd_publicas": "deny 5432/tcp" in fw and "deny 27017/tcp" in fw,
            "certificados_con_san_y_chmod_600": (
                "subjectAltName" in tls_script
                and "chmod 600" in tls_script
                and "server.pem" in tls_script
            ),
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
            mongodb_tls_habilitado=bool(compose["mongodb_tls_habilitado"]),
            redes_internas_aisladas=list(compose["redes_internas_aisladas"]),
            servicios_con_healthcheck=list(compose["servicios_con_healthcheck"]),
            tunel_wireguard_configurado=red["wireguard_puerto_51820"]
            and red["wireguard_sin_llaves_reales"],
            firewall_minimo_privilegio=red["firewall_default_deny"]
            and red["firewall_permite_ssh"]
            and red["firewall_sin_eval_inseguro"]
            and red["firewall_permite_https_y_wg"]
            and red["firewall_bloquea_bd_publicas"]
            and red["certificados_con_san_y_chmod_600"],
        )
