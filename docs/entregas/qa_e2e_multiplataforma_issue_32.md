# Reporte de QA — Entrega Final (`EF-QA`): Pruebas transaccionales extremo a extremo, resiliencia y validación multiplataforma (Issue #32)

**Universidad Autónoma de Aguascalientes (UAA)**  
**Centro de Ciencias Básicas — Proyecto Integrador de Sistemas Computacionales**

- **Responsable de QA:** Gael Emiliano Nafarrate López (`@Gael1435`)
- **Revisores:** Azael Fajardo (`@AzaelFajardo`), Francisco Javier (`@FranciscoJavierSV`)
- **Repositorio:** https://github.com/esimma-killer/esimma-killer

---

## 1. Alcance

| Tarea del issue #32 | Evidencia | Resultado |
|---|---|---|
| Carga y concurrencia en inscripciones y pagos | `backend/tests/test_qa_e2e_resilience_issue_32.py` | 0 sobrecupo, 0 huérfanos, 0 transacciones corruptas |
| Caída de nodo de campus (backend y cliente Flutter) | Backend: `degraded_fallback`; Flutter: `OfflineStatusBanner` + caché | Sin congelamiento, recuperación automática |
| Consistencia PostgreSQL vs auditoría MongoDB | Prueba de paridad + carga real en `postgres:17-alpine` | 0 inconsistencias |
| Validación Flutter Web, Android y Desktop | `frontend/test/qa_e2e_multiplataforma_issue_32_test.dart` + builds | Flujo completo sin desbordamientos |

Script reproducible: [`devops/scripts/run_qa_e2e_issue_32.sh`](../../devops/scripts/run_qa_e2e_issue_32.sh).

---

## 2. Defecto real detectado y corregido: condición de carrera en inscripciones y pagos

Las pruebas de estrés revelaron que `InscripcionService` y `PagoService` mutaban diccionarios compartidos sin sincronización. Con FastAPI atendiendo peticiones síncronas en un *thread pool*, dos hilos podían:

1. Leer `tiene_cupo_disponible` al mismo tiempo y ambos inscribir al último lugar (**sobrecupo**).
2. Iterar `self._inscripciones.values()` mientras otro hilo insertaba (`RuntimeError: dictionary changed size during iteration`).

**Corrección:** se agregó un `threading.RLock()` que envuelve toda lectura y mutación de estado en [`inscripcion_service.py`](../../backend/src/services/inscripcion_service.py) y [`pago_service.py`](../../backend/src/services/pago_service.py). La validación de cupo, duplicados, prerrequisitos y shard se ejecuta ahora como una sección crítica atómica (`_inscribir_alumno_atomico`, `_procesar_pago_atomico`), equivalente al `SELECT ... FOR UPDATE` del modelo relacional.

---

## 3. Pruebas de carga y concurrencia transaccional

| Escenario | Carga | Resultado medido |
|---|---|---|
| Competencia por cupo (`ISC-QA10`, cupo 10) | 30 hilos simultáneos, 15 *workers* | 10 inscritos, 20 rechazados con `SIN_CUPO`, `cupo_actual = 10`, 10 folios únicos, 0 sobrecupo |
| Inscripción duplicada (mismo alumno y materia) | 10 hilos simultáneos | 1 aceptada, 9 rechazadas con `INSCRIPCION_DUPLICADA`, `cupo_actual = 1` |
| Pagos multicampus (Central y Sur) | 40 pagos simultáneos, 12 *workers* | 32 `APROBADO`, 8 `RECHAZADO` (monto fuera de límite), 40 folios únicos, 40 registros de auditoría, 0 estados corruptos |

---

## 4. Simulación de caída de nodo de campus

### 4.1 Backend (router de shards y nodo analítico)
- **Cruce de campus:** inscribir a un alumno de Campus Central (1) en una materia de Campus Sur (2) responde `400 INSCRIPCION_INVALIDA` y el cupo de la materia destino permanece en 0 (sin escritura parcial).
- **Nodo MongoDB caído** (`mongodb://127.0.0.1:1`): el adaptador cambia a `degraded_fallback`; `/api/v1/analitica/metricas` y las 3 gráficas PNG de Matplotlib siguen respondiendo sin tumbar la API.

### 4.2 Cliente Flutter
- Se simula la caída del nodo con `ClientException` en el cliente HTTP.
- La interfaz muestra `OfflineStatusBanner` y sirve los cursos desde la caché local sin congelarse.
- Al restablecerse el nodo, el cliente sincroniza y oculta el banner (recuperación verificada).

---

## 5. Consistencia PostgreSQL vs auditoría MongoDB

### 5.1 Paridad lógica (pytest)
`SyntheticDataGenerator` produce el dataset relacional compatible con `01_schema.sql`; la prueba verifica 0 referencias huérfanas y paridad exacta, por campus, entre entregas relacionales y los eventos `eventos_entregas` y `logs_auditoria` de `esimma_analytics`.

### 5.2 Verificación en vivo sobre PostgreSQL 17
Contenedor efímero `postgres:17-alpine` con `01_schema.sql`, `02_vistas.sql`, `04_fragmentacion_sensible.sql` y un *seed* de 300 registros (semilla 32):

| Tabla | Registros | Campus 1 | Campus 2 |
|---|---|---|---|
| `campus` | 2 | — | — |
| `usuarios` | 80 | — | — |
| `materias` | 20 | — | — |
| `profesores_publico` | 20 | — | — |
| `alumnos` | 60 | 30 | 30 |
| `cursos` | 20 | — | — |
| `inscripciones` | 80 | 40 | 40 |
| `tareas` | 60 | — | — |
| `entregas` | 60 | 30 | 30 |
| `pagos` | 60 | 30 | 30 |

| Verificación de integridad | Resultado |
|---|---|
| Inscripciones con campus distinto al del alumno | 0 |
| Inscripciones con campus distinto al del curso | 0 |
| Entregas con campus distinto al de la tarea | 0 |
| Entregas con campus distinto al del alumno | 0 |
| Pagos con campus distinto al del usuario | 0 |
| Pagos con usuario inexistente | 0 |
| Inscripciones duplicadas (alumno, curso) | 0 |
| Cursos con sobrecupo | 0 |

---

## 6. Flujo extremo a extremo autenticado (API)

Recorrido completo con los 3 roles (alumno, profesor, coordinador): `login` JWT → `/auth/me` → `/informacion` → `/academico/materias` → bloqueo RBAC `403` → `/academico/inscripciones` → `/academico/entregas` con hash SHA-256 → `/pagos` → `/analitica/metricas` → 3 gráficas PNG → verificación de telemetría en tiempo real en MongoDB.

---

## 7. Validación multiplataforma Flutter

Flujo probado en cada perfil: Login → aprobación MFA (Microsoft Authenticator simulado) → Landing UAA → Aula Virtual (`DashboardScreen`) → Cursos → detalle del curso (sin exponer CURP ni correo privado, LFPDPPP) → **Tareas (`#29`)** → Perfil → cierre de sesión con limpieza de token y caché.

| Plataforma | Perfil de prueba | Build / Ejecutable | Resultado |
|---|---|---|---|
| Web (Chrome) | 1440 x 900 | `flutter build web --release --no-web-resources-cdn` | Flujo completo sin desbordamientos; build Web release generado |
| Móvil (Android) | 390 x 844, `TargetPlatform.android` | `flutter build apk --debug` | Flujo completo sin desbordamientos; `app-debug.apk` generado (154 MB, Gradle `assembleDebug`) |
| Escritorio (Linux / Windows) | 1920 x 1080, `TargetPlatform.linux` y `TargetPlatform.windows` | `flutter build linux --release` (binario nativo GTK/ELF `build/linux/x64/release/bundle/esimma_frontend` + `libapp.so` 7.7 MB + `libflutter_linux_gtk.so` 17 MB) + `flutter build windows --release` | Flujo completo sin desbordamientos en ambos perfiles; binario nativo de escritorio compilado y ejecutado sin fallos bajo servidor gráfico X11 (`xvfb-run`) |

---

## 8. Resultados de las suites

| Suite | Resultado |
|---|---|
| `ruff check` / `ruff format --check` | Sin observaciones |
| `bandit -r src/` | 0 hallazgos |
| `pytest` backend | 77/77, cobertura 92.26% |
| `flutter analyze --no-pub` | Sin observaciones (0 errores, 0 advertencias) |
| `flutter test` | 115/115 pruebas aprobadas |

---

## Anexo A. Declaración de uso de IA

Se utilizó un asistente de IA para apoyar el diseño de los escenarios de estrés, la redacción de las pruebas automatizadas y de este reporte. Todos los resultados fueron ejecutados y verificados por el responsable en contenedores Docker (`python:3.11-slim`, `postgres:17-alpine`, `ghcr.io/cirruslabs/flutter:stable`) antes de integrarse.
