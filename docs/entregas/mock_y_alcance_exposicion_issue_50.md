# Alcance real, datos mock y pendientes para la exposicion

**Proyecto:** E-SIIMA Killer (E-SIIMA 3) - UAA
**Rama:** `fix/pulido-frontend-ux-lenguaje-issue-50`
**PR:** #51
**Proposito:** documentar que partes de la demo son reales, cuales usan datos sinteticos y que no debe afirmarse como produccion durante la exposicion.

---

## 1. Resumen corto

La aplicacion ya tiene **endpoints reales, reglas de negocio y flujo completo de demonstracion**, pero la mayoria de los datos academicos viven **en memoria** y se reinician al apagar el backend. La Landing Page y algunos catalogos usan **datos estaticos**. El MFA y los pagos son **simulados por diseno**.

**No es una demo de solo botones:** inscripciones, pagos, tareas, entregas, calificaciones y horarios responden a traves de la API. Pero **no hay persistencia real en PostgreSQL/MongoDB para esos modulos**.

---

## 2. Que es mock, sintetico o no persistente

| Modulo / parte | Estado para la exposicion | Detalle |
|---|---|---|
| Inscripciones | Funcional, pero en memoria | `InscripcionService` guarda inscripciones en diccionarios. Al reiniciar el backend se pierden. |
| Pagos | Simulados por diseno | `PagoService` procesa pagos en memoria. No hay pasarela ni cargos reales. |
| Tareas | Funcional, pero en memoria | `InscripcionService` guarda tareas en memoria. Solo hay una tarea semilla (`TAR-001`). |
| Entregas | Funcional, pero en memoria | Se guardan en `_entregas`; se pierden al reiniciar. |
| Calificaciones por entrega | Funcional, pero en memoria | Se guardan en `_calificaciones_entrega`; no son calificaciones finales de materia. |
| Calificaciones finales / Kardex | Parcial | El endpoint de Kardex lee `_calificaciones`, pero **no existe endpoint ni pantalla para capturar la calificacion final de una materia**. El Kardex inicia vacio o con materias en curso. |
| Horario | Referencia generada | El endpoint existe, pero el horario se calcula de forma determinista desde las materias; no viene de un modulo administrativo real. |
| Analitica | Real si MongoDB esta disponible; si no, fallback sintetico | En local, si MongoDB no responde, se activa el respaldo en memoria. Las graficas de la demo salen de esos datos. |
| Usuarios / login | JWT real, usuarios en memoria | El almacen de usuarios (`_USERS`) es sintetico. El token JWT si es real. |
| MFA | Simulado | Genera un codigo de dos digitos; no usa Microsoft Authenticator real. |
| Avisos e informacion | Datos hardcodeados | `/api/v1/informacion` devuelve avisos y calendario fijos. La Landing usa ademas `PortalRepository` local. |
| Mapa, transporte, comedor, servicios, actividades y FAQ | Datos estaticos | No vienen del backend; son contenido local del portal. |
| Notificaciones | Derivadas en el cliente | Se construyen con tareas/entregas/avisos. No hay push ni persistencia de "leido". |
| Acta docente | Parcial | Lista entregas, no todos los alumnos inscritos. No hay cierre de acta ni exportacion. |
| Asignacion docente-grupo | No implementada | Un docente puede ver tareas/entregas de su campus, pero no se valida que sea el titular del grupo. |
| Carga de archivos | No implementada | Las entregas aceptan URL o texto; no se suben archivos binarios. |
| Deep links | Solo web | Funcionan con hash (`/#/aula/...`). En movil/escritorio no hay routing por URL. |
| Perfil | Minimo | Datos de cuenta y cierre de sesion; no hay edicion, preferencias ni seguridad avanzada. |
| Busqueda y paginacion | Parcial | Busqueda local en cursos/inscripciones; no hay busqueda global ni paginacion. |
| Contraste | Mejorado en modulos clave | Se agregaron variantes AA para tareas, acta, kardex, finanzas y calificaciones. No es una auditoria WCAG completa de toda la app. |

---

## 3. Que no se implemento

- Persistencia real en PostgreSQL/MongoDB para inscripciones, pagos, tareas, entregas y calificaciones.
- Captura y cierre de calificaciones finales de materia (Kardex real).
- MFA real.
- Carga de archivos binarios para entregas.
- Asignacion docente-grupo y permisos por grupo.
- Ventana de periodo de inscripciones, bajas y comprobante PDF.
- Pasarela de pago y estado de cuenta con saldo real.
- Notificaciones push y persistencia de leidas.
- Perfil editable, preferencias, seguridad y ayuda.
- Busqueda global y paginacion.
- Deep links en movil/escritorio.
- Horario administrativo real.

---

## 4. Que si se puede afirmar en la exposicion

- La app consume endpoints REST reales y aplica validaciones de backend.
- El login emite y renueva JWT reales; los roles alumno/docente/coordinador se respetan en los endpoints.
- El flujo demo completo funciona en una sola sesion:
  1. El alumno se inscribe y recibe folio.
  2. El alumno entrega una tarea.
  3. El docente revisa el acta y califica la entrega.
  4. El alumno paga una colegiatura simulada y recibe folio/estatus.
  5. Se consultan horario, kardex, notificaciones y analitica.
- El frontend tiene 125 pruebas, el backend 104 pruebas ejecutadas (3 integraciones que requieren PostgreSQL real quedan omitidas) y cobertura backend de 92.36%.
- Los builds Web release y Linux desktop release compilan.

---

## 5. Que evitar decir

| No decir | Decir |
|---|---|
| "Todo esta en PostgreSQL/MongoDB" | "Los endpoints son reales; la persistencia de estos modulos es en memoria para la demo." |
| "El MFA es real" | "El MFA es simulado para la demostracion." |
| "Los pagos son reales" | "El pago es una simulacion institucional, sin cargos reales." |
| "El Kardex tiene historial real" | "El Kardex lee calificaciones finales; la captura de acta final queda pendiente." |
| "Cada docente ve solo sus grupos" | "El filtro actual es por campus; la asignacion docente-grupo queda pendiente." |
| "Las notificaciones son push" | "Las notificaciones se derivan de tareas y avisos dentro de la app." |
| "Los deep links funcionan en todas las plataformas" | "Los deep links funcionan en la version web." |

---

## 6. Recomendaciones para la demo

1. **Levantar el backend una sola vez antes de exponer** y no reiniciarlo durante la presentacion: al reiniciar se pierden inscripciones, pagos, tareas, entregas y calificaciones.
2. Hacer el flujo en orden: inscripcion -> entrega -> calificacion -> pago -> horario/kardex.
3. Si se reinicia el backend, repetir el flujo o volver a cargar la semilla antes de mostrar.
4. No prometer persistencia entre dispositivos ni reinicios.
5. Si preguntan por el Kardex, explicar que la lectura ya existe y que la captura de calificaciones finales es el siguiente paso.
6. Si preguntan por produccion, separar claramente: "demo funcional en memoria" vs "integracion pendiente con PostgreSQL/MongoDB".

---

## 7. Referencias utiles para revisar

- `backend/src/api/dependencies.py`: servicios singleton en memoria.
- `backend/src/services/inscripcion_service.py`: semilla y almacenamiento de inscripciones/tareas/entregas/calificaciones.
- `backend/src/services/pago_service.py`: pagos simulados en memoria.
- `backend/src/core/database_mongo.py`: respaldo de analitica en memoria.
- `backend/src/api/routers/informacion.py`: avisos/calendario hardcodeados.
- `frontend/lib/data/repositories/portal_repository.dart`: datos estaticos de la Landing.
- `frontend/lib/data/repositories/tareas_api_repository.dart`: repositorio real usado por la app.
- `frontend/lib/data/repositories/mock_tareas_repository.dart`: solo pruebas, no produccion.
- `frontend/lib/presentation/screens/horario_view.dart`: horario de referencia si no hay respuesta.
