#!/usr/bin/env bash
# ==============================================================================
# Politicas de Firewall y Aislamiento de Red — E-SIIMA Killer (E-SIIMA 3)
# Issue #31 / EPIC #5: Principio de minimo privilegio para despliegue VPS/Docker.
#
# Uso en modo simulacion (por defecto): bash devops/firewall/docker_network_policies.sh --dry-run
# Uso en servidor VPS (como root):      sudo bash devops/firewall/docker_network_policies.sh --apply
# ==============================================================================
set -euo pipefail

MODE="${1:---dry-run}"

run_cmd() {
  if [[ "${MODE}" == "--apply" ]]; then
    printf '[APPLY]'
    printf ' %q' "$@"
    printf '\n'
    "$@"
  else
    printf '[DRY-RUN]'
    printf ' %q' "$@"
    printf '\n'
  fi
}

echo "=== Politicas de Firewall Perimetral (E-SIIMA Killer / Triada CIA) ==="

# 1. Permitir SSH antes de denegar trafico entrante para evitar bloqueo administrativo en VPS
run_cmd ufw allow 22/tcp comment "Acceso SSH administrativo (evita bloqueo en VPS)"

# 2. Politica por defecto: denegar todo trafico entrante no autorizado
run_cmd ufw default deny incoming
run_cmd ufw default allow outgoing

# 3. Permitir unicamente HTTPS (443/tcp), redireccion HTTP (80/tcp) y tunel WireGuard (51820/udp)
run_cmd ufw allow 443/tcp comment "HTTPS TLS 1.3 Nginx Gateway"
run_cmd ufw allow 80/tcp comment "Redireccion HTTP 301 hacia HTTPS"
run_cmd ufw allow 51820/udp comment "Tunel cifrado WireGuard Campus Central <-> Campus Sur"

# 4. Bloquear explicitamente acceso externo directo a API interna, PostgreSQL y MongoDB
run_cmd ufw deny 8000/tcp comment "Bloquear acceso directo a FastAPI sin Nginx TLS"
run_cmd ufw deny 5432/tcp comment "Bloquear exposicion publica de PostgreSQL Campus Central"
run_cmd ufw deny 5433/tcp comment "Bloquear exposicion publica de PostgreSQL Campus Sur"
run_cmd ufw deny 27017/tcp comment "Bloquear exposicion publica de MongoDB Analitica"

# 5. Habilitar trafico PostgreSQL exclusivamente a traves de la interfaz cifrada wg0
run_cmd ufw allow in on wg0 from 10.200.0.1 to any port 5432 proto tcp comment "PostgreSQL TLS via WireGuard"

# 6. Activar firewall de forma no interactiva
run_cmd ufw --force enable

echo "=== Verificacion completada (modo: ${MODE}) ==="
