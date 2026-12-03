# Pulido frontend completo: navegacion, modulos academicos y lenguaje (Issue #50)

**Proyecto:** E-SIIMA Killer (E-SIIMA 3) - UAA
**Rama:** `fix/pulido-frontend-ux-lenguaje-issue-50`
**Fecha:** 3 de diciembre de 2026
**Issue:** #50 - `[PULIDO FRONTEND] Cerrar brechas de UX, navegacion y lenguaje tecnico`
**Referencia:** `AUDITORIA_FRONTEND_LUMENUAA.md`

---

## 1. Resumen

Se completo el pulido derivado de la auditoria de LumenUAA. La aplicacion ya no abre Aula Virtual en Inicio por error, expone lenguaje institucional en lugar de terminos tecnicos, conecta Tareas, Calificaciones, Horario, Inscripciones y Finanzas al backend real, agrega notificaciones, acta docente, panel de analitica y rutas URL con navegacion atras del navegador.

**Resultado:** `flutter analyze --no-pub` sin observaciones, `flutter test` con **125/125** pruebas, `pytest` con **104/104** pruebas ejecutadas (3 integraciones que requieren PostgreSQL real quedan omitidas) y cobertura backend **92.36%**.

---

## 2. Navegacion y acciones muertas (C-01, A-01, A-02, C-10)

- `NavegacionPortal` (`lib/core/navigation/destinos_app.dart`) resuelve cada accion del portal a un modulo real, a la biblioteca institucional o a un aviso `Proximamente`.
- Biblioteca Digital abre `https://biblioteca.uaa.mx/` con `url_launcher`.
- Confirmacion unica de cierre de sesion en Landing, Aula Virtual y E-SIIMA; el menu de cuenta incluye `Cerrar sesion`.
- El campus del portal avisa cuando difiere del campus de la sesion.

## 3. Aula Virtual completa

### Inicio por rol
- Alumno: tareas pendientes, materias inscritas, promedio y accesos rapidos.
- Docente: tareas publicadas, entregas por calificar, grupos y accesos rapidos.
- Coordinador: mismas metricas docentes y acceso al panel de analitica.

### Inscripciones
- Catalogo con busqueda, filtros, cupo, prerrequisitos y carga academica.
- Alta contra `POST /api/v1/academico/inscripciones` con folio y cupo restante.
- El backend valida que un alumno solo pueda inscribirse a si mismo.

### Finanzas
- Estado de cuenta, pago simulado contra `POST /api/v1/pagos`, resultado con folio y motivo de rechazo, historial de movimientos.

### Tareas y calificaciones reales
- Nuevos endpoints backend:
  - `GET/POST /api/v1/academico/tareas`
  - `GET /api/v1/academico/entregas`
  - `POST /api/v1/academico/entregas/{id_entrega}/calificar`
  - `GET /api/v1/academico/calificaciones`
- `TareasApiRepository` reemplaza el mock en la aplicacion real.
- El alumno entrega por URL o texto; el docente revisa, ve la URL, califica por entrega y guarda retroalimentacion por alumno.
- El backend valida fecha futura, ponderacion, rango de calificacion y pertenencia de la entrega.

### Horario real
- Nuevo endpoint `GET /api/v1/academico/horarios`, consumido por el dashboard con respaldo local si no responde.

### Kardex
- Promedio, creditos aprobados/inscritos, avance e historial por periodo desde `/academico/calificaciones`.

### Acta docente
- Pestana `Calificaciones` de Tareas convertida en acta por tarea: entregas, calificadas, pendientes y captura directa por alumno.

### Analitica para coordinador
- Nueva seccion `Analitica` con indicadores y graficas PNG de `/analitica/metricas` y `/analitica/graficas/{tipo}`.

### E-SIIMA
- Hub accionable a Inscripciones, Finanzas, Horario, Kardex y Analitica; Tramites y Puntos humanistas como `Proximamente`.

## 4. Notificaciones

- Campana con contador en el encabezado.
- Panel con tareas por entregar, entregas por calificar y avisos del campus.
- Navegacion directa al modulo correspondiente y detalle de avisos.

## 5. Rutas URL y deep links

- Rutas con hash: `/#/portal`, `/#/aula/inicio`, `/#/aula/tareas`, `/#/aula/inscripciones`, `/#/aula/finanzas`, `/#/aula/horario`, `/#/aula/kardex`, `/#/aula/analitica`, `/#/siima`.
- Refrescar la pagina conserva la seccion.
- El boton atras/adelante del navegador actualiza la pantalla.
- Validado en navegador real con recarga directa en `/#/aula/horario`.

## 6. Lenguaje tecnico

Eliminados de textos visibles: `Shard`, `Nodo`, `PostgreSQL`, `MongoDB`, `API`, `JWT`, `hash`, `cache`, `Demo`, `mock`, `fragmentacion`, `id_campus` y terminos equivalentes.

Cambios representativos:

| Antes | Ahora |
|---|---|
| `Campus Central - Shard 1` | `Campus Central` |
| `Datos en cache` | `Datos guardados` |
| `Docente (profesor)` | `Docente` |
| `Hash de integridad` | `Folio de entrega` |
| `Demo` | Eliminado |
| `particionamiento por id_campus` | `organizacion de datos por campus` |

Se eliminaron `campus_status_card.dart` y `campus_repository.dart`. Se agrego una prueba que falla si aparece un termino prohibido en la UI.

## 7. Validaciones y contraste

- Publicar tarea: selector de fecha, limites de longitud y validacion de suma de ponderaciones por materia.
- Entrega: validacion de URL `http/https`.
- Pago: monto > 0, referencia obligatoria y resultado aprobado/rechazado.
- Inscripcion: cupo, campus, prerrequisitos y errores del backend.
- Colores de estado con variantes de contraste AA en modo oscuro para tareas, acta, kardex, finanzas y calificaciones.

## 8. Pruebas

- `flutter analyze --no-pub`: sin observaciones.
- `flutter test`: **125/125**.
- `pytest`: **104 passed, 3 skipped**, cobertura **92.36%**.
- `ruff check` y `ruff format --check`: sin observaciones.
- `bandit -c pyproject.toml -r src/`: sin hallazgos.
- Build Web release y build Linux desktop release correctos.

## 9. Pendientes reales

- Persistencia de notificaciones leidas y envio push.
- Carga de archivos binarios para entregas (hoy URL o texto).
- Horarios y actas provenientes de un modulo administrativo formal.
- Autenticacion de docentes contra su carga academica real.
- Pruebas de carga del nuevo modulo de tareas a mayor volumen.
