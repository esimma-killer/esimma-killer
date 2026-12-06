#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

POSTGRES_PASSWORD="${POSTGRES_PASSWORD:-synthetic_pass_only}"
export POSTGRES_PASSWORD

printf '=== Levantando laboratorio local PostgreSQL primario y replica ===\n'
docker compose -f docker-compose.distributed.yml up -d postgres-central postgres-sur-remoto postgres-central-replica

printf '=== Esperando primario ===\n'
for i in $(seq 1 30); do
  if docker exec esimma-dist-postgres-central pg_isready -U esimma_user -d esimma_central >/dev/null 2>&1; then
    break
  fi
  if [[ "$i" -eq 30 ]]; then
    echo '[ERROR] Primario no respondió'
    exit 1
  fi
  sleep 1
done

printf '=== Creando rol y slot si no existen ===\n'
docker exec esimma-dist-postgres-central psql -U esimma_user -d esimma_central -v ON_ERROR_STOP=1 <<'SQL'
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='esimma_replicator') THEN
    CREATE ROLE esimma_replicator WITH REPLICATION LOGIN PASSWORD 'synthetic_replication_pass';
  ELSE
    ALTER ROLE esimma_replicator WITH REPLICATION LOGIN PASSWORD 'synthetic_replication_pass';
  END IF;
END
$$;
SELECT pg_create_physical_replication_slot('esimma_replica_slot')
WHERE NOT EXISTS (
  SELECT 1 FROM pg_replication_slots WHERE slot_name='esimma_replica_slot'
);
SQL

printf '=== Esperando replica ===\n'
for i in $(seq 1 30); do
  if docker exec esimma-dist-postgres-central-replica pg_isready -U esimma_user -d esimma_central >/dev/null 2>&1; then
    echo '[OK] Replicación local activa'
    exit 0
  fi
  if [[ "$i" -eq 30 ]]; then
    echo '[ERROR] Replicación no respondió'
    docker logs --tail 40 esimma-dist-postgres-central-replica
    exit 1
  fi
  sleep 1
done
