# Reporte Técnico — Entrega Final (`EF`): Infraestructura Distribuida, Canal Cifrado TLS/HTTPS y Monitoreo (Issue #31)

**Universidad Autónoma de Aguascalientes (UAA)**  
**Centro de Ciencias Básicas — Proyecto Integrador de Sistemas Computacionales**

- **Integrante Responsable de Infraestructura y DevOps (Épica #5):**
  - Gael Emiliano Nefarole López (`@Gael1435`)
- **Repositorio Oficial:** https://github.com/esimma-killer/esimma-killer

---

## 1. Arquitectura de Red Segmentada y Cifrada en Tránsito

Para cumplir con la **Tríada CIA** (Confidencialidad, Integridad y Disponibilidad) y la topología planteada en la **Propuesta Técnica (Secciones 4.3, 5.1 y 5.3)**, se diseñó la orquestación distribuida en [`docker-compose.distributed.yml`](../../docker-compose.distributed.yml):

```mermaid
flowchart TB
    CLI["Clientes LumenUAA\n(Web / Android / Desktop)"] -->|HTTPS TLS 1.2/1.3 :8443| GW["Nginx TLS Gateway\n(dmz-edge-net)\nRate Limit + HSTS"]
    GW -->|Proxy + X-Campus-ID + JWT| API["FastAPI Gateway\n(esimma-dist-api)"]
    API -->|PostgreSQL SSL/TLS\ncampus-central-net internal| PGC["PostgreSQL Campus Central\n(id_campus=1, ssl=on)"]
    API -->|WireGuard + SSL/TLS\ncampus-sur-remote-net internal| PGS["PostgreSQL Campus Sur Remoto\n(id_campus=2, ssl=on)"]
    API -->|Cola Asincrona\nanalytics-mongo-net internal| MDB["MongoDB 7.0\n(esimma_analytics)"]
```

### Controles de Seguridad Implementados
1. **Aislamiento de Red en Docker (`internal: true`):**
   - Solo el contenedor **`nginx-tls-gateway`** expone puertos hacia el exterior (`8443:443` HTTPS y `8080:80` redirección 301).
   - Las redes **`campus-central-net`**, **`campus-sur-remote-net`** y **`analytics-mongo-net`** están marcadas como `internal: true`, impidiendo que los nodos de PostgreSQL (`5432`) y MongoDB (`27017`) sean accesibles desde Internet o directamente desde el host.
2. **Cifrado en Tránsito (TLS 1.2 / TLS 1.3 y PostgreSQL `ssl=on`):**
   - Los scripts [`devops/tls/generate_certs.sh`](../../devops/tls/generate_certs.sh) y [`devops/tls/generate_certs.ps1`](../../devops/tls/generate_certs.ps1) generan una Autoridad Certificadora (CA) institucional sintética y certificados X.509 con SAN para todos los nodos, protegiendo las llaves con `chmod 600` y excluyéndolas de Git mediante [`devops/tls/certs/.gitignore`](../../devops/tls/certs/.gitignore).
   - [`devops/nginx/nginx.conf`](../../devops/nginx/nginx.conf) habilita únicamente `TLSv1.2` y `TLSv1.3`, cabeceras `Strict-Transport-Security` (HSTS), `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY` y *rate limiting* (`30r/s`, `burst=60`) contra picos de entregas a las 23:59.
   - Ambos nodos PostgreSQL (`postgres-central` y `postgres-sur-remoto`) inician con **`ssl=on`** y la API configura **`sslmode=require`**.
3. **Nodo Remoto Distribuido (VPS / Túnel WireGuard) y Firewall:**
   - [`devops/wireguard/wg0-campus-sur.conf.example`](../../devops/wireguard/wg0-campus-sur.conf.example): Plantilla de túnel cifrado punto a punto **WireGuard (UDP 51820)** entre `10.200.0.1` (Campus Central) y `10.200.0.2` (Nodo Remoto Campus Sur), con reglas `iptables` restringiendo el puerto `5432` exclusivamente al túnel `wg0`.
   - [`devops/firewall/docker_network_policies.sh`](../../devops/firewall/docker_network_policies.sh): Políticas `ufw` bajo mínimo privilegio (`default deny incoming`, apertura exclusiva de `443/tcp`, `80/tcp` y `51820/udp`).
4. **Monitoreo de Salud (`healthcheck`) y Recuperación ante Caídas (RTO):**
   - Los 5 contenedores cuentan con `healthcheck` y política `restart: unless-stopped`.
   - El script [`devops/scripts/verify_tls_and_failover.sh`](../../devops/scripts/verify_tls_and_failover.sh) y el workflow [`.github/workflows/devops-tls-issue-31.yml`](../../.github/workflows/devops-tls-issue-31.yml) verifican en vivo el *handshake* con `openssl s_client`, `SHOW ssl;` = `on` en PostgreSQL y miden el **tiempo real de recuperación (RTO)** tras matar abruptamente el contenedor `api` (`docker kill --signal=SIGKILL`).

---

## 2. Guía Rápida de Despliegue y Verificación Local

```bash
# 1. Generar certificados TLS X.509 (Linux/macOS/Git Bash)
bash devops/tls/generate_certs.sh

# 2. Levantar los 5 contenedores en topologia distribuida cifrada
docker compose -f docker-compose.distributed.yml up --build -d

# 3. Ejecutar inspeccion de trafico TLS 1.3, PostgreSQL ssl=on y prueba de caida (RTO)
bash devops/scripts/verify_tls_and_failover.sh

# 4. Detener y limpiar contenedores
docker compose -f docker-compose.distributed.yml down -v
```

---

## 3. Declaración y Bitácora de Uso Responsable de Inteligencia Artificial — Entrega Final (Anexo A)

| Issue | Archivos Involucrados | Qué se realizó con apoyo de IA (Antigravity / Gemini) | Revisión y Validación de `@Gael1435` |
| :--- | :--- | :--- | :--- |
| **Issue #31** (`[EF-DEVOPS]`) | `docker-compose.distributed.yml`, `devops/nginx/nginx.conf`, `devops/tls/generate_certs.*`, `devops/wireguard/wg0-campus-sur.conf.example`, `devops/firewall/docker_network_policies.sh`, `devops/scripts/verify_tls_and_failover.sh`, `backend/src/core/devops_topology.py`, `backend/tests/test_devops_tls_topology.py`, `.github/workflows/devops-tls-issue-31.yml` | Estructuración asistida de la topología multi-red aislada (`internal: true`), configuración TLS 1.2/1.3 + *rate limiting* en Nginx, scripts OpenSSL con SAN, plantilla WireGuard/UFW, validador en Python y workflow de prueba de failover en GitHub Actions. | Verificación de 0 conflictos contra todas las ramas del equipo, ejecución de pruebas `pytest`/`ruff`/`bandit` y verificación en vivo en GitHub Actions del *handshake* TLS, `SHOW ssl; = on` y RTO ante caída. |
