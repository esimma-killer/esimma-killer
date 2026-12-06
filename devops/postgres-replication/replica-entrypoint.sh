#!/usr/bin/env bash
set -euo pipefail

until pg_isready -h postgres-central -p 5432 -U esimma_replicator; do
  echo "Esperando al primario..."
  sleep 2
done

rm -rf /tmp/postgres-replica/*
printf '*:*:*:esimma_replicator:synthetic_replication_pass\n' > /tmp/pgpass
chmod 600 /tmp/pgpass
export PGPASSFILE=/tmp/pgpass
pg_basebackup -h postgres-central -D /tmp/postgres-replica -U esimma_replicator -v -P -R -X stream --slot=esimma_replica_slot
chmod 700 /tmp/postgres-replica
find /tmp/postgres-replica -type d -exec chmod 700 {} +
find /tmp/postgres-replica -type f -exec chmod 600 {} +
exec postgres -D /tmp/postgres-replica -c hot_standby=on
