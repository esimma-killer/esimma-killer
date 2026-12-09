# Reporte Técnico — Entrega Final (`EF`): Infraestructura Distribuida, Canal Cifrado TLS/HTTPS y Monitoreo (Issue #31 / EPIC #5)

**Universidad Autónoma de Aguascalientes (UAA)**  
**Centro de Ciencias Básicas — Proyecto Integrador de Sistemas Computacionales**

- **Integrante Responsable de Infraestructura y DevOps (Épica #5):**
  - Gael Emiliano Nafarrate López (`@Gael1435`)
- **Repositorio Oficial:** https://github.com/esimma-killer/esimma-killer

---

## 1. Arquitectura de Red Segmentada y Cifrada en Tránsito

Para cumplir con la **Tríada CIA** (Confidencialidad, Integridad y Disponibilidad) y la topología planteada en la **Propuesta Técnica (Secciones 4.3, 5.1 y 5.3)**, se diseñó la orquestación distribuida en [`docker-compose.distributed.yml`](../../docker-compose.distributed.yml):

```mermaid
flowchart TB
    CLI["Clientes LumenUAA\n(Web / Android / Desktop)"] -->|HTTPS TLS 1.2/1.3 :8443 -> :443| GW["Nginx TLS Gateway\n(dmz-edge-net)\nRate Limit + HSTS"]
    GW -->|Proxy + X-Campus-ID + JWT| API["FastAPI Gateway\n(esimma-dist-api)"]
    API -->|PostgreSQL SSL/TLS\ncampus-central-net internal| PGC["PostgreSQL Campus Central\n(id_campus=1, ssl=on)"]
    API -->|WireGuard + SSL/TLS\ncampus-sur-remote-net internal| PGS["PostgreSQL Campus Sur Remoto\n(id_campus=2, ssl=on)"]
    API -->|PyMongo TLS requireTLS\nanalytics-mongo-net internal| MDB["MongoDB 7.0\n(esimma_analytics, TLS)"]
```

### Controles de Seguridad Implementados
1. **Aislamiento de Red en Docker (`internal: true`) y Persistencia:**
   - Solo el contenedor **`nginx-tls-gateway`** expone puertos hacia el exterior (`8443:443` HTTPS y `8080:80` redirección 301; en un servidor VPS productivo se mapean directamente `443:443` y `80:80`).
   - Las redes **`campus-central-net`**, **`campus-sur-remote-net`** y **`analytics-mongo-net`** están marcadas como `internal: true`, impidiendo que los nodos de PostgreSQL (`5432`) y MongoDB (`27017`) sean accesibles desde Internet o directamente desde el host.
   - Los 3 motores de persistencia (`postgres-central`, `postgres-sur-remoto` y `mongodb`) montan volúmenes nombrados y los shards PostgreSQL inicializan automáticamente `01_schema.sql`, `02_vistas.sql` y `04_fragmentacion_sensible.sql` (`Issue #23`).
2. **Cifrado en Tránsito Integral (Nginx TLS 1.2/1.3, PostgreSQL `ssl=on` y MongoDB `requireTLS`):**
   - Los scripts [`devops/tls/generate_certs.sh`](../../devops/tls/generate_certs.sh) y [`devops/tls/generate_certs.ps1`](../../devops/tls/generate_certs.ps1) generan una Autoridad Certificadora (CA) institucional sintética, certificados X.509 con SAN para todos los nodos y el bundle `server.pem` para MongoDB, protegiendo las llaves con `chmod 600` y excluyéndolas de Git mediante [`devops/tls/certs/.gitignore`](../../devops/tls/certs/.gitignore).
   - [`devops/nginx/nginx.conf`](../../devops/nginx/nginx.conf) habilita únicamente `TLSv1.2` y `TLSv1.3`, cabeceras `Strict-Transport-Security` (HSTS), `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY` y *rate limiting* (`30r/s`, `burst=60`) contra picos de entregas a las 23:59.
   - Ambos nodos PostgreSQL inician con **`ssl=on`** (`sslmode=require` en la API) y **MongoDB 7.0** exige **`--tlsMode requireTLS`** (rechazando conexiones sin cifrar y validando con `ca.crt`).
3. **Nodo Remoto Distribuido (VPS / Túnel WireGuard) y Firewall:**
   - [`devops/wireguard/wg0-campus-sur.conf.example`](../../devops/wireguard/wg0-campus-sur.conf.example): Plantilla de túnel cifrado punto a punto **WireGuard (UDP 51820)** entre `10.200.0.1` (Campus Central) y `10.200.0.2` (Nodo Remoto Campus Sur), con reglas `iptables` restringiendo el puerto `5432` exclusivamente al túnel `wg0`.
   - [`devops/firewall/docker_network_policies.sh`](../../devops/firewall/docker_network_policies.sh): Políticas `ufw` bajo mínimo privilegio (permitiendo `22/tcp` SSH administrativo antes de `default deny incoming`, apertura exclusiva de `443/tcp`, `80/tcp` y `51820/udp`, bloqueo directo de `8000`, `5432`, `5433` y `27017`, sin uso inseguro de `eval`).
4. **Monitoreo Real de Salud (`healthcheck`) y Recuperación ante Caídas (RTO):**
   - Los 5 contenedores cuentan con `healthcheck` y política `restart: unless-stopped`.
   - El endpoint `/api/v1/health` ([`backend/src/api/routers/health.py`](../../backend/src/api/routers/health.py)) realiza un sondeo TCP real hacia PostgreSQL Central, PostgreSQL Sur y MongoDB reportando `online` u `offline (unreachable)` sin valores simulados.
   - El script [`devops/scripts/verify_tls_and_failover.sh`](../../devops/scripts/verify_tls_and_failover.sh) y el workflow [`.github/workflows/devops-tls-issue-31.yml`](../../.github/workflows/devops-tls-issue-31.yml) verifican en vivo el *handshake* con `openssl s_client`, `SHOW ssl; = on` en PostgreSQL, ping TLS + rechazo de texto plano en MongoDB, estado `online` en `/api/v1/health`, e incremento real de `RestartCount` + **RTO** tras terminar PID 1 de `api` (`SIGTERM`).

---

## 2. Guía Rápida de Despliegue y Verificación Local

```bash
# 1. Generar certificados TLS X.509 y server.pem (Linux/macOS/Git Bash)
bash devops/tls/generate_certs.sh

# 2. Levantar los 5 contenedores en topologia distribuida cifrada
docker compose -f docker-compose.distributed.yml up --build -d

# 3. Ejecutar inspeccion de trafico TLS 1.3, PostgreSQL ssl=on, MongoDB requireTLS y prueba de caida (RTO)
bash devops/scripts/verify_tls_and_failover.sh

# 4. Detener y limpiar contenedores y volumenes
docker compose -f docker-compose.distributed.yml down -v
```

---

## 3. Declaración y Bitácora de Uso Responsable de Inteligencia Artificial — Entrega Final (Anexo A)

| Issue | Archivos Involucrados | Qué se realizó con apoyo de IA (Antigravity / Gemini) | Revisión y Validación de `@Gael1435` |
| :--- | :--- | :--- | :--- |
| **Issue #31 / EPIC #5** (`[EF-DEVOPS]`) | `docker-compose.yml`, `docker-compose.distributed.yml`, `backend/Dockerfile`, `backend/src/api/routers/health.py`, `backend/src/core/devops_topology.py`, `backend/tests/test_devops_tls_topology.py`, `devops/nginx/nginx.conf`, `devops/tls/generate_certs.*`, `devops/wireguard/wg0-campus-sur.conf.example`, `devops/firewall/docker_network_policies.sh`, `devops/scripts/verify_tls_and_failover.sh`, `.github/workflows/devops-tls-issue-31.yml` | Estructuración asistida y blindaje de la topología multi-red aislada (`internal: true`), configuración TLS 1.2/1.3 en Nginx + PostgreSQL `ssl=on` + MongoDB `requireTLS`, scripts OpenSSL con SAN y `server.pem`, firewall UFW con protección SSH y sin `eval`, sondeo TCP real en `/api/v1/health`, validador por bloque YAML en Python y verificación en vivo de failover (`RestartCount` + RTO). | Verificación de 0 conflictos contra todas las ramas del equipo, ejecución de pruebas `pytest`/`ruff`/`bandit`/`pip-audit` y verificación en vivo en Docker del *handshake* TLS, PostgreSQL `ssl=on`, MongoDB `requireTLS` y RTO ante caída. |
