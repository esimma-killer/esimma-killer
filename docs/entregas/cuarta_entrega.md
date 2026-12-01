# Reporte Técnico — Cuarta Entrega (`E4`): Analítica Asíncrona en MongoDB, Pipelines de Agregación y Reportería Visual

**Universidad Autónoma de Aguascalientes (UAA)**  
**Centro de Ciencias Básicas — Proyecto Integrador de Sistemas Computacionales**

- **Integrante Responsable de Analítica MongoDB, Pipelines y Reportería Visual:**
  - Gael Emiliano Nefarole López (`@Gael1435`)
- **Integrantes del Equipo:**
  - Francisco Javier Sánchez Vallin (`@FranciscoJavierSV`) — Líder del Proyecto / Fragmentación Vertical, DB-API 2.0 y Enrutador de Sharding
  - Ángel Azael Fajardo Espino (`@AzaelFajardo`) — Frontend Multiplataforma Flutter (Dashboard, Módulo de Tareas y Cliente HTTP)
- **Repositorio Oficial:** https://github.com/esimma-killer/esimma-killer

---

## 1. Integración Asíncrona con MongoDB y Pipelines de Agregación (Issue #25)

Para registrar eventos de actividad, auditoría y entregas sin penalizar los tiempos de respuesta de las transacciones relacionales en PostgreSQL, se implementaron:

1. **Adaptador Asíncrono No Bloqueante (`backend/src/core/database_mongo.py`):**
   - Gestiona las 3 colecciones documentales diseñadas en la Entrega 3 (`logs_auditoria`, `telemetria_accesos` y `eventos_entregas`).
   - Integra `despachar_evento_background(background_tasks, coleccion, documento)` con `fastapi.BackgroundTasks` y una cola en memoria thread-safe (`deque`), validando previamente cada documento contra su respectivo `$jsonSchema` mediante `MongoCollectionValidator`.
2. **Motor de Pipelines de Agregación (`backend/src/services/mongo_aggregation_service.py`):**
   - **Pipeline 1 (`calcular_tasa_puntualidad_por_campus`):** Agrupa (`$group`) por `id_campus` y `estado_entrega` (`A_TIEMPO` vs `TARDIA`), proyectando tasas porcentuales de puntualidad y promedio de calificación por campus.
   - **Pipeline 2 (`calcular_carga_academica_por_materia`):** Agrupa por `materia_clave`, `departamento` e `id_campus`, calculando total de entregas, tareas distintas, ponderación acumulada y promedio.
   - **Pipeline 3 (`calcular_trafico_y_concurrencia_por_hora`):** Consolida peticiones HTTP, latencia promedio en milisegundos y errores por cada una de las 24 franjas horarias (`00:00` a `23:00`), identificando automáticamente la hora pico de saturación (`23:00`).
   - **Pipeline 4 (`calcular_incidencias_auditoria`):** Contabiliza operaciones exitosas (`EXITO`) vs fallidas (`ERROR`) por campus y por tipo de acción.

---

## 2. Generación Automatizada de 3 Gráficas y Endpoints de Reportería (Issue #27)

Se desarrolló el motor de reportería visual `MatplotlibReportService` en `backend/src/services/matplotlib_report_service.py` y se expuso mediante el router modular `backend/src/api/routers/analitica.py` bajo `/api/v1/analitica`:

1. **Gráfica 1 (`/api/v1/analitica/graficas/puntualidad` o `grafica-1`):**
   - *Tasa de Puntualidad de Entregas (`A_TIEMPO` vs `TARDIA`) Comparativa por Campus (`Campus Central` vs `Campus Sur`)*.
   - Muestra barras comparativas con conteos y porcentajes de puntualidad extraídos de la colección `eventos_entregas`.
2. **Gráfica 2 (`/api/v1/analitica/graficas/carga-academica` o `grafica-2`):**
   - *Distribución de Carga Académica por Materia y Departamento*.
   - Muestra barras horizontales ordenadas por total de entregas y ponderación acumulada, diferenciadas cromáticamente por *Shard Key* (`id_campus`).
3. **Gráfica 3 (`/api/v1/analitica/graficas/trafico-horario` o `grafica-3`):**
   - *Picos de Tráfico y Concurrencia de Entregas por Franja Horaria (`00:00` a `23:00`)*.
   - Muestra curva con área sombreada a lo largo de las 24 horas del día a partir de `telemetria_accesos`, resaltando la hora pico de saturación (`23:00`).
4. **Formatos soportados en los endpoints:**
   - `?formato=svg` (`image/svg+xml`), `?formato=png` (`image/png`) y `?formato=json` (`application/json`), además de filtrado opcional `?id_campus=1|2`.

---

## 3. Declaración y Bitácora de Uso Responsable de Inteligencia Artificial — Entrega 4 (Anexo A)

En cumplimiento con el punto 4 de la **Carta Compromiso sobre el Uso de Inteligencia Artificial** firmada el 10 de noviembre de 2026:

| Paso / Issue | Archivos Involucrados | Qué se realizó con apoyo de IA (Antigravity / Gemini) | Revisión y Validación de `@Gael1435` |
| :--- | :--- | :--- | :--- |
| **Paso 1 — Issue #25** (`[E4-ANALYTICS]`) | `backend/src/core/database_mongo.py`, `backend/src/services/mongo_aggregation_service.py`, `backend/tests/test_mongo_aggregations.py` | Implementación asistida del adaptador asíncrono `MongoAsyncClientAdapter` con `BackgroundTasks` y construcción de los 4 pipelines de agregación (`$match`, `$group`, `$project`, `$sort`) filtrables por *Shard Key* `id_campus`. | Verificación de emisión sin bloqueo, validación estricta `$jsonSchema` antes de encolar y ejecución de pruebas unitarias en `pytest`. |
| **Paso 2 — Issue #27** (`[E4-ANALYTICS]`) | `backend/src/services/matplotlib_report_service.py`, `backend/src/api/routers/analitica.py`, `backend/tests/test_matplotlib_reports.py` | Diseño asistido del generador de las 3 gráficas analíticas obligatorias (Puntualidad, Carga Académica y Picos de Tráfico Horario) con exportación dual en imagen (`SVG`/`PNG`) y `JSON`, y exposición en `/api/v1/analitica/graficas/{tipo}`. | Comprobación de encabezados, leyendas, etiquetas de ejes, respuestas HTTP (`200`, `202`, `400`, `404`) y suite `pytest`. |
