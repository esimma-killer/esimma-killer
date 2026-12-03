#!/usr/bin/env bash
# ==============================================================================
# Verificacion de Canal Cifrado TLS/HTTPS, SSL en PostgreSQL/MongoDB y Failover (RTO)
# Issue #31 / EPIC #5 — E-SIIMA Killer (E-SIIMA 3)
# ==============================================================================
set -euo pipefail

COMPOSE_FILE="docker-compose.distributed.yml"
CA_CERT="devops/tls/certs/ca.crt"
HTTPS_URL="https://127.0.0.1:8443/api/v1/health"

echo "=== [1/5] Esperando estado healthy en los 5 contenedores distribuidos ==="
for i in $(seq 1 30); do
  if curl --cacert "${CA_CERT}" -fsS "${HTTPS_URL}" > /dev/null 2>&1; then
    echo "[OK] Gateway HTTPS TLS operativo en el intento ${i}."
    break
  fi
  if [[ "${i}" -eq 30 ]]; then
    echo "[ERROR] El gateway HTTPS no respondio a tiempo."
    docker compose -f "${COMPOSE_FILE}" logs
    exit 1
  fi
  sleep 2
done

echo "=== [2/5] Inspeccion criptografica de Handshake TLS/HTTPS (openssl s_client) ==="
TLS_OUTPUT="$(echo | openssl s_client -connect 127.0.0.1:8443 -servername localhost -CAfile "${CA_CERT}" 2>/dev/null)"
echo "${TLS_OUTPUT}" | grep -E "Protocol|Cipher|Verify return code" || true
echo "${TLS_OUTPUT}" | grep -qE "TLSv1\.(2|3)"
echo "${TLS_OUTPUT}" | grep -q "Verify return code: 0 (ok)"
echo "[OK] Canal cliente <-> gateway verificado con TLSv1.2/TLSv1.3 y cadena CA valida."

echo "=== [3/5] Verificando redireccion HTTP->HTTPS, cabeceras HSTS y sondeo /api/v1/health ==="
HTTP_CODE="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/api/v1/health)"
if [[ "${HTTP_CODE}" != "301" ]]; then
  echo "[ERROR] Se esperaba redireccion HTTP 301 y se obtuvo ${HTTP_CODE}."
  exit 1
fi
curl --cacert "${CA_CERT}" -fsS -D - -o /dev/null "${HTTPS_URL}" | grep -iq "strict-transport-security"
HEALTH_JSON="$(curl --cacert "${CA_CERT}" -fsS "${HTTPS_URL}")"
echo "[HEALTH] ${HEALTH_JSON}"
echo "${HEALTH_JSON}" | grep -q '"shard_campus_central_id_1":"online'
echo "${HEALTH_JSON}" | grep -q '"shard_campus_sur_id_2":"online'
echo "${HEALTH_JSON}" | grep -q '"mongodb_analytics_replica_set":"online'
echo "[OK] Redireccion HTTP 301, HSTS y sondeo TCP real de los 3 nodos activos."

echo "=== [4/5] Verificando SSL/TLS en PostgreSQL (Central + Sur) y MongoDB (requireTLS) ==="
PG_CENTRAL_SSL="$(docker compose -f "${COMPOSE_FILE}" exec -T postgres-central psql -U esimma_user -d esimma_central -tAc "SHOW ssl;")"
PG_SUR_SSL="$(docker compose -f "${COMPOSE_FILE}" exec -T postgres-sur-remoto psql -U esimma_user -d esimma_sur -tAc "SHOW ssl;")"
echo "[OK] PostgreSQL Campus Central SSL=${PG_CENTRAL_SSL} | Campus Sur Remoto SSL=${PG_SUR_SSL}"
[[ "${PG_CENTRAL_SSL}" == "on" ]]
[[ "${PG_SUR_SSL}" == "on" ]]

MONGO_TLS_PING="$(docker compose -f "${COMPOSE_FILE}" exec -T mongodb mongosh --quiet --tls --tlsCAFile /etc/mongo-tls/ca.crt --host mongodb --eval "db.adminCommand('ping').ok")"
echo "[OK] MongoDB TLS ping ok=${MONGO_TLS_PING}"
[[ "${MONGO_TLS_PING}" == "1" ]]

if docker compose -f "${COMPOSE_FILE}" exec -T mongodb mongosh --quiet --host mongodb --eval "db.adminCommand('ping')" >/dev/null 2>&1; then
  echo "[ERROR] MongoDB acepto una conexion en texto plano pese a --tlsMode requireTLS."
  exit 1
fi
echo "[OK] MongoDB rechazo correctamente conexion sin TLS (requireTLS activo)."

echo "=== [5/5] Simulando caida del proceso API y verificando reinicio real + RTO ==="
RESTARTS_BEFORE="$(docker inspect --format '{{.RestartCount}}' esimma-dist-api)"
START_TS="$(date +%s)"
docker compose -f "${COMPOSE_FILE}" exec -T api python -c "import os, signal; os.kill(1, signal.SIGTERM)" >/dev/null 2>&1 || true
sleep 2
for i in $(seq 1 30); do
  if curl --cacert "${CA_CERT}" -fsS --max-time 3 "${HTTPS_URL}" > /dev/null 2>&1; then
    RESTARTS_AFTER="$(docker inspect --format '{{.RestartCount}}' esimma-dist-api)"
    END_TS="$(date +%s)"
    RTO="$((END_TS - START_TS))"
    echo "[OK] Recuperacion automatica exitosa. RestartCount: ${RESTARTS_BEFORE} -> ${RESTARTS_AFTER} | RTO medido: ${RTO} segundos."
    if [[ "${RESTARTS_AFTER}" -le "${RESTARTS_BEFORE}" ]]; then
      echo "[ERROR] RestartCount no incremento tras la caida simulada."
      exit 1
    fi
    break
  fi
  if [[ "${i}" -eq 30 ]]; then
    echo "[ERROR] El servicio API no se recupero tras la caida simulada."
    docker compose -f "${COMPOSE_FILE}" ps
    docker compose -f "${COMPOSE_FILE}" logs --tail=30 api nginx-tls-gateway
    exit 1
  fi
  sleep 1
done

docker compose -f "${COMPOSE_FILE}" ps
echo "=== TODAS LAS VERIFICACIONES DE ISSUE #31 / EPIC #5 APROBADAS ==="
