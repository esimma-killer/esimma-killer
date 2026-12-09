#!/usr/bin/env bash
set -euo pipefail

PRIMARY="esimma-dist-postgres-central"
REPLICA="esimma-dist-postgres-central-replica"
NETWORK="greeting-in-spanish_campus-central-net"
DB="esimma_central"
USER="esimma_user"

log() { printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*"; }

log "Estado inicial"
docker exec "$PRIMARY" psql -U "$USER" -d "$DB" -c "SELECT pg_is_in_recovery() AS primary_recovery, (SELECT count(*) FROM pg_stat_replication) AS senders;"
docker exec "$REPLICA" psql -U "$USER" -d "$DB" -c "SELECT pg_is_in_recovery() AS replica_recovery, pg_last_wal_receive_lsn(), pg_last_wal_replay_lsn();"

log "Escritura antes de partición"
docker exec "$PRIMARY" psql -U "$USER" -d "$DB" -c "CREATE TABLE IF NOT EXISTS prueba_failover (id serial primary key, etapa text, creado_en timestamptz default now()); INSERT INTO prueba_failover(etapa) VALUES ('antes_particion');"
sleep 2
docker exec "$REPLICA" psql -U "$USER" -d "$DB" -c "SELECT etapa, creado_en FROM prueba_failover ORDER BY id DESC LIMIT 1;"

log "Simulación de partición: desconectar replica de la red local"
docker network disconnect "$NETWORK" "$REPLICA" || true
sleep 3

docker exec "$PRIMARY" psql -U "$USER" -d "$DB" -c "INSERT INTO prueba_failover(etapa) VALUES ('durante_particion'); SELECT pg_is_in_recovery(), (SELECT count(*) FROM pg_stat_replication) AS senders;"

log "Reconectar replica y medir resync"
START=$(date +%s)
docker network connect "$NETWORK" "$REPLICA"
for i in $(seq 1 30); do
  RECEIVED=$(docker exec "$REPLICA" psql -U "$USER" -d "$DB" -tAc "SELECT pg_last_wal_receive_lsn() IS NOT NULL;")
  if [[ "$RECEIVED" == "t" ]]; then
    END=$(date +%s)
    log "RTO/Resync aproximado: $((END-START)) segundos"
    break
  fi
  sleep 1
done
sleep 3

docker exec "$REPLICA" psql -U "$USER" -d "$DB" -c "SELECT etapa, creado_en FROM prueba_failover ORDER BY id DESC LIMIT 3;"

docker exec "$PRIMARY" psql -U "$USER" -d "$DB" -c "SELECT pg_is_in_recovery(), (SELECT count(*) FROM pg_stat_replication) AS senders;"
docker exec "$REPLICA" psql -U "$USER" -d "$DB" -c "SELECT pg_is_in_recovery(), pg_last_wal_receive_lsn(), pg_last_wal_replay_lsn();"
