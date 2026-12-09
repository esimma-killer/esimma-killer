#!/usr/bin/env bash
set -euo pipefail

PRIMARY="esimma-dist-postgres-central"
REPLICA="esimma-dist-postgres-central-replica"

printf '=== Estado primario ===\n'
docker exec "$PRIMARY" psql -U esimma_user -d esimma_central -c "SELECT pg_is_in_recovery(), current_setting('wal_level'), (SELECT count(*) FROM pg_stat_replication);"

printf '=== Estado secundario ===\n'
docker exec "$REPLICA" psql -U esimma_user -d esimma_central -c "SELECT pg_is_in_recovery(), pg_last_wal_receive_lsn(), pg_last_wal_replay_lsn();"

printf '=== Prueba de sincronización ===\n'
docker exec "$PRIMARY" psql -U esimma_user -d esimma_central -c "CREATE TABLE IF NOT EXISTS prueba_replicacion (id serial primary key, creado_en timestamptz default now(), nota text); INSERT INTO prueba_replicacion(nota) VALUES ('replicacion-real-docker') ON CONFLICT DO NOTHING;"
sleep 2
docker exec "$REPLICA" psql -U esimma_user -d esimma_central -c "TABLE prueba_replicacion;"
