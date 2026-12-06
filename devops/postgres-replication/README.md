# Laboratorio local de replicación PostgreSQL

Este laboratorio demuestra replicación física primario-secundario con PostgreSQL 17 mediante streaming WAL. Está separado de Neon: Neon conserva los datos remotos del proyecto y este laboratorio usa datos locales sintéticos.

## Archivos

- `01-primary-conf.sql`: configuración WAL del primario.
- `02-create-repl-user.sql`: rol y slot de replicación.
- `primary-pg-hba.conf`: reglas de acceso entre contenedores.
- `replica-entrypoint.sh`: inicializa el secundario con `pg_basebackup`.
- `start_replication_lab.sh`: levanta primario, secundario y Sur local.
- `verify_replication.sh`: verifica estados y sincronización.
- `test_failover.sh`: simula partición de red y reconexión.

## Inicio

```bash
bash devops/postgres-replication/start_replication_lab.sh
```

## Verificación

```bash
bash devops/postgres-replication/verify_replication.sh
bash devops/postgres-replication/test_failover.sh
```

Los contenedores expuestos son:

- Primario Central: `127.0.0.1:5432`
- Shard Sur local: `127.0.0.1:5433`
- Replicación: sin puerto público; comunica internamente con el primario.

## Evidencia mínima

- Primario no está en recovery.
- Secundario está en recovery.
- Existe al menos un sender en `pg_stat_replication`.
- Los LSN recibido y reproducido coinciden.
- Una escritura del primario aparece en la replica.
- La partición y reconexión pueden medirse con `test_failover.sh`.
