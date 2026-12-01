# ESIMMA Killer — Frontend Multiplataforma (Flutter)

Aplicacion cliente desarrollada en Flutter bajo el paradigma de base de codigo unica (**Single Codebase**) con soporte para Web, Android y Escritorio (Windows y Linux).

---

## 1. Arquitectura Modular

El codigo fuente dentro de `lib/` se divide en cuatro capas limpias y sencillas:

```text
lib/
├── core/
│   ├── constants/
│   │   └── app_constants.dart      # Constantes globales y URL base de la API
│   └── theme/
│       ├── app_colors.dart         # Paleta institucional UAA sobria y plana
│       └── app_theme.dart          # Configuracion de tema claro y oscuro
├── data/
│   └── repositories/
│       └── campus_repository.dart  # Repositorio de datos de campus (preparado para HTTP)
├── domain/
│   └── entities/
│       └── campus_info.dart        # Entidad de dominio para los nodos de campus
├── presentation/
│   ├── screens/
│   │   └── home_placeholder_screen.dart # Pantalla base responsiva inicial
│   └── widgets/
│       └── campus_status_card.dart      # Tarjeta plana de estado de campus
└── main.dart                       # Punto de entrada de la aplicacion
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
