#!/bin/bash
set -euo pipefail

DATA_DIR=/var/lib/postgresql/replica
mkdir -p "$DATA_DIR"
chown -R postgres:postgres "$DATA_DIR"
chmod 700 "$DATA_DIR"

until gosu postgres pg_isready -h postgres-central -p 5432 -U esimma_replicator; do
  echo "Esperando al primario..."
  sleep 2
done

printf '*:*:*:esimma_replicator:synthetic_replication_pass\n' > /var/lib/postgresql/pgpass
chown postgres:postgres /var/lib/postgresql/pgpass
chmod 600 /var/lib/postgresql/pgpass
export PGPASSFILE=/var/lib/postgresql/pgpass

if [ -z "$(ls -A "$DATA_DIR")" ]; then
  gosu postgres pg_basebackup \
    -h postgres-central \
    -D "$DATA_DIR" \
    -U esimma_replicator \
    -v -P -R -X stream \
    --slot=esimma_replica_slot
fi

exec gosu postgres postgres -D "$DATA_DIR" -c hot_standby=on
