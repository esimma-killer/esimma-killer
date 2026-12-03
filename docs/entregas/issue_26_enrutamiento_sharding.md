# Issue #26: enrutamiento de PostgreSQL por campus

La API enruta cada operación al nodo PostgreSQL del campus autorizado. El campus se obtiene del JWT (`campus_id`) y la cabecera opcional `X-Campus-ID` solo puede seleccionar un nodo cuando coincide con ese campus. La dependencia `get_shard_connection` obtiene la conexión del pool correspondiente y `ShardedPostgresPools` mantiene pools separados por nodo.

## Preparación incluida

- Pools independientes con apertura perezosa y cierre al apagar FastAPI.
- Validación de firma, expiración y tipo del access token antes de enrutar.
- Un estudiante o docente solo puede operar en el campus de su token.
- Un coordinador puede consultar el otro campus de forma explícita mediante `X-Campus-ID`.
- Rechazo de campus inválidos, tokens ausentes o vencidos y solicitudes sin campus autorizado.
- Pruebas unitarias de enrutamiento, middleware, dependencia y solicitudes concurrentes simuladas.
- Prueba de integración contra dos PostgreSQL reales, activada al definir `TEST_SHARD_CENTRAL_DSN` y `TEST_SHARD_SUR_DSN`.

## Pruebas

El workflow `sharding-router-issue-26.yml` levanta dos servicios PostgreSQL (`esimma_central` y `esimma_sur`) y ejecuta tanto las pruebas unitarias como la prueba de integración. Esa prueba consulta `current_database()` en cada nodo y envía solicitudes concurrentes para comprobar que las conexiones no se cruzan.

Para reproducirla localmente, los DSN de prueba deben apuntar a las bases `esimma_central` y `esimma_sur` levantadas por el Compose del Issue #18. No se deben usar las credenciales de producción.
