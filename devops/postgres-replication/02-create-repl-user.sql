DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'esimma_replicator') THEN
    CREATE ROLE esimma_replicator WITH REPLICATION LOGIN PASSWORD 'synthetic_replication_pass';
  ELSE
    ALTER ROLE esimma_replicator WITH REPLICATION LOGIN PASSWORD 'synthetic_replication_pass';
  END IF;
END
$$;

SELECT pg_create_physical_replication_slot('esimma_replica_slot')
WHERE NOT EXISTS (
  SELECT 1 FROM pg_replication_slots WHERE slot_name = 'esimma_replica_slot'
);
