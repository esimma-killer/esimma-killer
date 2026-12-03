# ESIMMA Killer — Frontend Multiplataforma (Flutter)

Aplicacion cliente desarrollada en Flutter bajo el paradigma de base de codigo unica (**Single Codebase**) con soporte para Web, Android y Escritorio (Windows y Linux).

---

## 1. Arquitectura Modular

El codigo fuente dentro de `lib/` se divide en cuatro capas limpias y sencillas:

```text
lib/
├── core/
│   ├── constants/
│   │   └── app_constants.dart            # Constantes globales y URL base de la API
│   ├── network/
│   │   └── api_client.dart               # Cliente HTTP JWT, refresh 401 y cache offline
│   ├── services/
│   │   ├── offline_cache_service.dart    # Respaldo local de respuestas GET (24h)
│   │   └── session_storage.dart          # Persistencia segura de sesion y tema
│   └── theme/
│       ├── app_colors.dart               # Paleta institucional UAA sobria y plana
│       └── app_theme.dart                # Configuracion de tema claro y oscuro
├── data/
│   └── repositories/
│       ├── api_portal_repository.dart    # Modelos tipados (Materia/Inscripcion/Aviso) y consultas REST
│       ├── http_auth_repository.dart     # Autenticacion real contra /api/v1/auth
│       ├── mock_auth_repository.dart     # Repositorio mock para pruebas locales
│       └── portal_repository.dart        # Datos de Landing Page y mapa interactivo
├── domain/
│   ├── entities/
│   │   └── usuario_sesion.dart           # Sesion autenticada con rol, campus y vigencia
│   └── exceptions/
│       ├── api_exception.dart            # Errores HTTP tipados (400, 401, 403, 404, 500+)
│       └── auth_exception.dart           # Errores de autenticacion y MFA
├── presentation/
│   ├── screens/
│   │   ├── login_screen.dart             # Inicio de sesion unificado @edu.uaa.mx
│   │   ├── landing_page_screen.dart      # Portal institucional LumenUAA y mapa
│   │   ├── dashboard_screen.dart         # Shell autenticado (Inicio, Cursos, Perfil)
│   │   └── course_detail_screen.dart     # Detalle academico y participantes de materia
│   └── widgets/
│       ├── course_card.dart              # Tarjeta plana de materia con barra de cupo
│       ├── course_participants_list.dart # Participantes sin datos sensibles (CURP/correo)
│       ├── dashboard_summary_card.dart   # Tarjeta plana de metrica real del dashboard
│       ├── empty_state_card.dart         # Estado vacio/error con una sola accion
│       ├── offline_status_banner.dart    # Banner plano de conectividad fuera de linea
│       └── section_loading_placeholder.dart # Marcador plano de carga inicial
└── main.dart                             # Punto de entrada de la aplicacion
```

---

## 2. Lineamientos de Diseno

- **Estetica institucional sobria y plana:** Uso de colores solidos sin gradientes, sin colores chillones y sin sombras o elevaciones 3D (`elevation: 0`).
- **Diseno responsivo:** Uso de `LayoutBuilder` y `ConstrainedBox` para adaptar la vista automaticamente a pantallas moviles y monitores de escritorio.

---

## 3. Comandos de Ejecucion y Verificacion

Desde el directorio `frontend/`:

1. **Instalar dependencias:**
   ```bash
   flutter pub get
   ```

2. **Ejecutar analisis estatico (linter):**
   ```bash
   flutter analyze
   ```

3. **Ejecutar pruebas unitarias de widgets:**
   ```bash
   flutter test
   ```

4. **Ejecutar la aplicacion por plataforma:**
   - **Web (Chrome, solo desarrollo):**
     ```bash
     flutter run -d chrome --web-hostname=127.0.0.1 --web-port=8080
     ```
   - **Escritorio (Windows):**
     ```bash
     flutter run -d windows
     ```
   - **Movil (Emulador o dispositivo Android):**
     ```bash
     flutter run -d android
     ```

---

## 4. Pruebas web en cualquier navegador o dispositivo

El modo `flutter run -d chrome` depende del depurador DWDS y solo funciona en la ventana de Chrome que abre Flutter. Para probar en Edge, Firefox, celular o cualquier dispositivo usa siempre un build release:

```bash
flutter build web --release --no-web-resources-cdn
```

Despues sirve la carpeta `build/web` con un servidor estatico:

```bash
cd build/web
python -m http.server 8090
```

Abre `http://127.0.0.1:8090` en el navegador que quieras. Este build no usa DWDS, no registra service worker y sirve CanvasKit localmente.

Recomendaciones para desarrollo web:

- No refresques la pagina de `flutter run -d chrome` mientras compila; usa `R` para hot restart.
- No abras la URL de desarrollo en otro navegador ni en otra ventana; el modo debug se queda en blanco.
- En Windows, habilita el Modo para desarrolladores para que Flutter pueda crear los enlaces de los plugins.
- En Android, acepta el aviso de depuracion USB del telefono antes de ejecutar `flutter devices`.

---

## 5. Geolocalizacion

El mapa usa `geolocator` para el GPS real en Android, Windows, Linux y Web.

- **Android:** requiere los permisos `ACCESS_COARSE_LOCATION` y `ACCESS_FINE_LOCATION`, ya declarados en `android/app/src/main/AndroidManifest.xml`.
- **Web:** funciona en `localhost` o bajo HTTPS. En HTTP remoto el navegador bloquea la ubicacion y la app pasa a modo manual.
- **Windows:** requiere que el servicio de ubicacion del sistema este activo.
- **Linux:** usa Geoclue cuando esta disponible. Si no lo esta, la app continua en modo manual.

Si el usuario niega el permiso o el GPS no esta disponible, el mapa conserva el modo manual para elegir origen y destino.

---

## 6. Login mock (Issue #22)

La pantalla de inicio de sesion unificado (`LoginScreen`) es la puerta de entrada general de **LumenUAA** (tanto para la Landing Page como para E-SIIMA y Aula Virtual) y opera actualmente en modo mock alineado al contrato REST del issue `#19` (`POST /api/v1/auth/login` y `GET /api/v1/auth/me`).

- **Dominio permitido:** exclusivamente correos institucionales terminados en `@edu.uaa.mx` (normalizados con `trim()` y `toLowerCase()`).
- **Sin seleccion manual de rol ni campus:** ambos valores se deducen automaticamente del usuario autenticado (`estudiante` -> Alumno, `profesor` -> Docente, `coordinador` -> Administrativo).
- **Verificacion en dos pasos (demo):** tras validar credenciales se muestra un paso simulado de **Microsoft Authenticator** con coincidencia de numero de dos digitos (vigencia de 2 minutos) solo para demostracion.
- **Proteccion contra fuerza bruta:** cada intento fallido consecutivo duplica el tiempo de procesamiento (retardo progresivo exponencial hasta 8 segundos) y, al acumular 5 intentos fallidos, bloquea temporalmente la cuenta con enfriamiento progresivo (30s, 60s, 120s, 240s).
- **Persistencia de sesion y tema:** se guarda mediante `shared_preferences` (`auth_email`, `auth_role`, `auth_campus`, `auth_token`, `auth_expira` y `pref_dark_mode`) para mantener compatibilidad directa en Web, Android, Windows y Linux sin requerir C++ ATL. Nunca se almacena la contrasena. La preferencia de modo oscuro se aplica automaticamente al iniciar o cerrar sesion.
- **Vigencia del token mock:** los tokens generados localmente tienen formato `mock-<rol>-<campus>-<millis>` y expiran automaticamente a las **48 horas** (validado al iniciar, al reanudar la app y al abrir modulos); al expirar, el almacenamiento de sesion se limpia y la app vuelve al login.

### Credenciales mock de prueba

| Correo institucional | Contrasena | Rol backend | Etiqueta UI | Campus |
|---|---|---|---|---|
| `alumno.central@edu.uaa.mx` | `AlumnoCentral123!` | `estudiante` | Alumno | Campus Central (1) |
| `profesor.central@edu.uaa.mx` | `ProfesorCentral123!` | `profesor` | Docente | Campus Central (1) |
| `coordinador@edu.uaa.mx` | `Coordinador123!` | `coordinador` | Administrativo | Sin campus asignado |
| `al123456@edu.uaa.mx` | `Alumno123!` | `estudiante` | Alumno | Campus Central (1) |
| `docente00001@edu.uaa.mx` | `Docente123!` | `profesor` | Docente | Campus Central (1) |

*Nota para integracion backend:* los usuarios `al123456@edu.uaa.mx` y `docente00001@edu.uaa.mx` pertenecen al modo mock local (`MockAuthRepository`). Con la integracion HTTP del issue `#30`, la aplicacion usa por defecto `HttpAuthRepository` conectado directamente al backend FastAPI (`/api/v1/auth/login`, `/api/v1/auth/me` y `/api/v1/auth/refresh`), donde estan activas las cuentas sinteticas `alumno.central@edu.uaa.mx`, `profesor.central@edu.uaa.mx` y `coordinador@edu.uaa.mx`.

---

## 7. Cliente HTTP y Cache Fuera de Linea (Issue #30)

La capa de red del cliente Flutter esta centralizada en `lib/core/network/api_client.dart` y `lib/core/services/offline_cache_service.dart`:

- **URL base configurable:** usa por defecto `http://127.0.0.1:8000/api/v1` y puede personalizarse en tiempo de compilacion con `--dart-define=API_BASE_URL=http://<IP_LOCAL>:8000/api/v1` (por ejemplo, para probar desde Android fisico en la misma red Wi-Fi).
- **Inyeccion automatica de JWT:** agrega `Authorization: Bearer <access_token>` y `X-Campus-ID` en cada peticion autenticada.
- **Renovacion y manejo de 401:** ante un `HTTP 401`, intenta renovar una vez el token con `POST /api/v1/auth/refresh`; si falla, limpia la sesion y redirige automaticamente a `LoginScreen`.
- **Manejo centralizado de errores:** traduce `400`, `401`, `403`, `404`, `500+`, timeouts y falta de conexion a `ApiException` con mensajes claros sin congelar la app.
- **Cache fuera de linea:** las consultas `GET` (`ApiClient.getConCache`) persisten su ultima respuesta en `SharedPreferences`. Si se pierde la red, sirven automaticamente el respaldo en cache y muestran el banner plano `OfflineStatusBanner` con boton `Reintentar`.

### Levantar el backend FastAPI localmente para probar contra la API real

Desde `backend/`:

```bash
uvicorn src.main:app --host 0.0.0.0 --port 8000 --reload
```

---

## 8. Dashboard Institucional y Modulo de Cursos - Aula Virtual (Issues #28 y #50)

Al iniciar sesion y pulsar **AULA VIRTUAL** en el encabezado de la Landing Page, el usuario accede al shell autenticado `DashboardScreen`, conectado a la API REST (`/api/v1/academico/materias`, `/api/v1/academico/inscripciones` y `/api/v1/informacion`) con respaldo automatico de datos guardados.

El boton **E-SIIMA** abre el hub administrativo `SiimaPlaceholderScreen`, con acceso directo a Inscripciones, Finanzas, Horario y Kardex, y estados explicitos para los modulos que siguen en preparacion.

### Secciones autenticadas

1. **Inicio:** banner institucional del campus, panel de resumen por rol (tareas pendientes, materias inscritas, promedio o entregas por calificar), accesos rapidos reales, 4 metricas del campus, avisos y tarjetas de cursos. Incluye el desplegable **Calendario** con las fechas clave de `/api/v1/informacion`.
2. **Cursos:** listado responsivo de materias con busqueda local, filtros (`Todas`, `Con cupo`, `Mi campus`), `RefreshIndicator`, indicador `Datos guardados` cuando la respuesta proviene del respaldo local y estado vacio con accion `Limpiar filtros`.
3. **Detalle de materia y participantes (`CourseDetailScreen`):** metadatos completos, cupo, prerrequisitos y companeros agrupados por campus mostrando exclusivamente nombre y matricula (nunca CURP ni correo, marcando al usuario actual con `Tu`).
4. **Tareas:** modulo de Aula Virtual con vistas separadas para alumno y docente. Ver seccion 9.
5. **Inscripciones:** catalogo con cupo, filtros, carga academica del alumno y confirmacion con folio contra `POST /api/v1/academico/inscripciones`.
6. **Finanzas:** estado de cuenta, pago simulado contra `POST /api/v1/pagos`, resultado con folio/estatus y historial de movimientos.
7. **Horario:** vista semanal de referencia construida desde la carga academica, con dia actual resaltado y detalle de aula y docente.
8. **Kardex:** promedio, creditos aprobados, avance e historial de calificaciones por periodo.
9. **Perfil:** resumen de cuenta (`correo`, `rol`, `campus`, vigencia de sesion), accesos a los modulos y boton unico de `Cerrar sesion` con confirmacion que limpia la sesion y los datos guardados. El interruptor de modo claro/oscuro y el boton `Portal UAA` viven en el encabezado institucional.

### Breakpoints responsivos del shell

| Ancho de pantalla | Navegacion | Disposicion de contenido |
|---|---|---|
| `< 700 px` | Barra inferior con Inicio, Cursos, Tareas, Finanzas, Perfil y `Mas` | 1 columna, margen horizontal 16 px |
| `700 - 1023 px` | Rail lateral compacto (`NavigationRail`) | 2 columnas, margen horizontal 24 px |
| `1024 - 1599 px` | Sidebar lateral fijo (240 px) | 3 columnas fluidas, margen horizontal 28 px |
| `>= 1600 px` | Sidebar lateral fijo (248 px) + contenido centrado | Ancho maximo 1520 px, 3 columnas amplias |

### Pruebas automatizadas del modulo

```bash
flutter analyze
flutter test test/course_models_test.dart test/dashboard_screen_test.dart
flutter test
flutter build web --release --no-web-resources-cdn
```

---

## 9. Aula Virtual: Tareas y Calificaciones - Datos mock (Issue #29)

La seccion **Tareas** del dashboard ya esta integrada y cambia de vista segun el rol:

- **Alumno:** bandeja de tareas, filtros, detalle, entrega con URL o contenido, confirmacion con folio de entrega, calificaciones por materia y promedio.
- **Docente:** publicacion de tareas, revision de entregas, calificacion de 0 a 10 y retroalimentacion.
- **Coordinador:** usa la vista docente como apoyo administrativo.

### Limitacion actual importante

**Aula Virtual usa datos mock locales, no datos reales ni persistencia del backend.**

- El repositorio `MockTareasRepository` genera tareas, entregas y calificaciones sinteticas.
- `EsimmaApp` conserva una sola instancia del mock durante la ejecucion, por lo que el flujo docente -> alumno funciona al cerrar e iniciar sesion en la misma pestaña o ventana, sin recargar.
- Recargar la pagina, abrir otra pestaña o reiniciar la aplicacion crea un mock nuevo y borra las tareas publicadas.
- El folio mostrado por el repositorio local es demostrativo; el SHA-256 real lo calcula `POST /api/v1/academico/entregas`.
- El backend actual solo expone `POST /api/v1/academico/entregas`; no existen aun los endpoints de lectura de tareas y calificaciones.
- Para persistencia definitiva entre dispositivos o reinicios hace falta implementar el backend de tareas y calificaciones.

### Limitaciones funcionales conocidas

- La vista de revision docente muestra los metadatos de la entrega, pero aun no la URL ni el texto.
- La calificacion del mock se guarda en la tarea, no por entrega ni por alumno.
- La pestaña Calificaciones del docente es una vista de apoyo del alumno de demostracion, no un resumen del grupo.
- El formulario de publicacion toma las materias de las tareas existentes y no de la carga academica real.
- No hay carga de archivos ni envio de texto sin URL compatible con el endpoint real.

Estas limitaciones son las que deben considerarse al probar la demo y al planear la integracion con el backend.

### Pruebas del modulo

```bash
flutter test test/tarea_models_test.dart
flutter test test/mock_tareas_repository_test.dart
flutter test test/tareas_alumno_view_test.dart
flutter test test/tareas_docente_view_test.dart
flutter test test/tareas_shared_mock_test.dart
flutter test test/siima_placeholder_screen_test.dart
flutter test test/siima_routing_test.dart
flutter test
```

La pantalla **E-SIIMA** funciona como hub: Inscripciones, Finanzas, Horario y Kardex abren su modulo real; Tramites y Puntos humanistas muestran `Proximamente`.

---

## 10. Pulido de navegacion, UX y lenguaje (Issue #50)

El pulido corrige las brechas detectadas en la auditoria del frontend:

- Las acciones de la Landing Page ya no abren Aula Virtual en Inicio por error. Un mapa tipado (`NavegacionPortal`) resuelve cada accion a un modulo real, a la biblioteca institucional (`https://biblioteca.uaa.mx/`) o a un aviso `Proximamente`.
- Se eliminaron de la interfaz los terminos internos (`Shard`, `Nodo`, `API`, `JWT`, `hash`, `cache`, `Demo`). Se muestran textos como `Campus Central`, `Datos guardados` y `Folio de entrega`.
- El cierre de sesion usa un unico dialogo de confirmacion en Landing, Aula Virtual y E-SIIMA.
- El selector de campus del portal avisa cuando el campus de Aula Virtual difiere del campus de la sesion.
- El teclado movil usa una barra inferior con `Mas` para Inscripciones, Horario, Kardex y Calendario.
- Se agregaron pruebas de navegacion, de ausencia de terminos tecnicos y de las nuevas vistas.

### Limitaciones de esta iteracion

- Tareas y calificaciones siguen usando el repositorio local en memoria del issue #29.
- Horario es un horario de referencia generado desde la carga academica; no existe aun un endpoint de horarios.
- Finanzas usa el endpoint real de pagos simulados, pero el estado de cuenta se construye con los movimientos registrados.
- Notificaciones, deep links, acta docente y contraste AA en modo oscuro quedan para una siguiente iteracion.
