# Pulido frontend: navegacion, UX y lenguaje tecnico (Issue #50)

**Proyecto:** E-SIIMA Killer (E-SIIMA 3) - UAA
**Rama:** `fix/pulido-frontend-ux-lenguaje-issue-50` (desde `dev`)
**Fecha:** 3 de diciembre de 2026
**Issue:** #50 - `[PULIDO FRONTEND] Cerrar brechas de UX, navegacion y lenguaje tecnico`
**Referencia:** `AUDITORIA_FRONTEND_LUMENUAA.md`

---

## 1. Resumen

Se atendio la primera iteracion del pulido priorizando que ningun boton visible abra una pantalla equivocada y que la interfaz deje de exponer arquitectura interna. Ademas se conectaron los modulos de Inscripciones, Finanzas, Horario y Kardex, y se convirtio E-SIIMA en un hub accionable.

**Resultado:** `flutter analyze --no-pub` sin observaciones y `flutter test` con **121/121** pruebas aprobadas.

---

## 2. Navegacion y acciones muertas (C-01, A-01, A-02, C-10)

- Se creo `NavegacionPortal` (`lib/core/navigation/destinos_app.dart`) con un mapa tipado de acciones a `DestinoAula`.
- Las acciones de Landing Page ahora:
  1. Abren el modulo real (`Inscripciones`, `Finanzas`, `Horario`, `Kardex`, `Tareas`, `Perfil`, `Cursos`).
  2. Abren la biblioteca institucional en el navegador externo (`https://biblioteca.uaa.mx/`).
  3. Muestran un dialogo `Proximamente` cuando el modulo no existe.
- Ya no se abre el dashboard en Inicio para cualquier accion.
- Se agrego confirmacion unica de cierre de sesion en Landing, Aula Virtual y E-SIIMA.
- El menu de cuenta del dashboard ahora incluye `Cerrar sesion`.

## 3. Aula Virtual con vida (C-02, C-03, C-04, C-07, C-08)

### Inicio por rol
- Panel con indicadores distintos para alumno (tareas pendientes, materias inscritas, promedio) y docente (tareas publicadas, entregas por calificar, grupos).
- Accesos rapidos reales a Inscribirme, Pagar colegiatura, Mi horario, Kardex, Mis tareas, Publicar tarea y Revisar entregas.
- Las tarjetas de resumen cambian por rol.

### Inscripciones
- Catalogo con busqueda, filtros `Mi campus`, `Con cupo` y `Todas`.
- Detalle de cupo, creditos y prerrequisitos.
- Seccion `Mi carga academica`.
- Confirmacion con folio y cupo restante contra `POST /api/v1/academico/inscripciones`.
- Errores del backend mostrados en dialogo.

### Finanzas
- Resumen de total pagado, movimientos aprobados y rechazados.
- Formulario de pago simulado (concepto, monto y referencia) contra `POST /api/v1/pagos`.
- Resultado con folio, estatus y motivo de rechazo.
- Historial de pagos del alumno autenticado.
- Etiqueta visible `SIMULADO`.

### Horario
- Vista semanal de escritorio y lista por dia en movil/tablet.
- Dia actual resaltado, aula, docente, clave y rango horario.
- Construido de forma consistente desde la carga academica; se identifica como horario de referencia del periodo.

### Kardex
- Promedio general, creditos aprobados e inscritos, porcentaje de avance.
- Materias del periodo con calificacion o estado `En curso`.
- Historial de calificaciones por periodo.

### E-SIIMA
- Hub con tarjetas accionables a Inscripciones, Finanzas, Horario y Kardex.
- Estados `Disponible` y `Proximamente`.
- Corregido el calculo de ancho para dos columnas reales en escritorio.

## 4. Lenguaje tecnico (seccion 14 de la auditoria)

Se eliminaron de textos visibles:

| Antes | Ahora |
|---|---|
| `Campus Central - Shard 1` | `Campus Central` |
| `Datos en cache` | `Datos guardados` |
| `Cache offline` | `Datos guardados` |
| `Docente (profesor)` | `Docente` |
| `Hash de integridad` / hash SHA-256 | `Folio de entrega` |
| `Demo` en tareas y login | Eliminado / `Verificacion` |
| `La API de materias...` | `La informacion del docente titular esta en actualizacion.` |
| `Verifica que la API este activa` | `Verifica tu conexion e intenta nuevamente.` |
| `particionamiento por id_campus` | `Distribucion por campus` |
| Filas `Shard` en Perfil | Eliminadas |

Se eliminaron `campus_status_card.dart` y `campus_repository.dart` por ser codigo muerto con fugas de arquitectura.

Se agrego una prueba que recorre los textos del shell y falla si aparece un termino prohibido.

## 5. Campus y portal (C-09)

- El selector de campus sigue filtrando el contenido publico del portal.
- Si el campus elegido difiere del campus de la sesion, se muestra un aviso indicando que Aula Virtual conserva el campus de la sesion.

## 6. Archivos principales

- `core/navigation/destinos_app.dart`
- `core/navigation/enlaces_externos.dart`
- `presentation/screens/inscripciones_view.dart`
- `presentation/screens/finanzas_view.dart`
- `presentation/screens/horario_view.dart`
- `presentation/screens/kardex_view.dart`
- `presentation/widgets/inicio_rol_panel.dart`
- `presentation/widgets/dialogos_portal.dart`
- `presentation/screens/dashboard_screen.dart`
- `presentation/screens/landing_page_screen.dart`
- `presentation/screens/siima_placeholder_screen.dart`
- `main.dart`
- `pubspec.yaml` (`url_launcher`)

## 7. Pruebas

- `flutter analyze --no-pub`: sin observaciones.
- `flutter test`: **121/121** aprobadas.
- Nuevas pruebas:
  - `test/navegacion_destinos_test.dart`
  - Navegacion a Inscripciones, Finanzas, Horario y Kardex en `dashboard_screen_test.dart`.
  - Ausencia de terminos tecnicos en textos visibles.

## 8. Pendientes para siguientes iteraciones

- Conectar Tareas y Calificaciones al backend real (issue #29).
- Endpoint de horarios y acta docente.
- Centro de notificaciones.
- Deep links / rutas URL.
- Contraste AA de colores de estado en modo oscuro.
- Perfil ampliado y edicion de datos.
