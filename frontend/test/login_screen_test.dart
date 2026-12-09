import 'package:esimma_frontend/core/services/session_storage.dart';
import 'package:esimma_frontend/core/theme/app_colors.dart';
import 'package:esimma_frontend/core/theme/app_theme.dart';
import 'package:esimma_frontend/data/repositories/auth_repository.dart';
import 'package:esimma_frontend/data/repositories/mock_auth_repository.dart';
import 'package:esimma_frontend/domain/entities/portal_models.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:esimma_frontend/domain/exceptions/auth_exception.dart';
import 'package:esimma_frontend/main.dart';
import 'package:esimma_frontend/presentation/screens/dashboard_screen.dart';
import 'package:esimma_frontend/presentation/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Almacen en memoria para validar persistencia, tema y expiracion sin canal nativo
class _MemoriaSecureStore implements SecureKeyValueStore {
  final Map<String, String> datos = <String, String>{};

  @override
  Future<void> write({required String key, required String value}) async {
    datos[key] = value;
  }

  @override
  Future<String?> read({required String key}) async {
    return datos[key];
  }

  @override
  Future<void> delete({required String key}) async {
    datos.remove(key);
  }

  @override
  Future<Set<String>> keys() async {
    return datos.keys.toSet();
  }
}

void main() {
  // Crea un repositorio mock rapido respaldado por almacenamiento en memoria
  MockAuthRepository crearRepositorioPrueba({
    _MemoriaSecureStore? store,
    DateTime Function()? reloj,
  }) {
    final SessionStorage storage = SessionStorage(
      store: store ?? _MemoriaSecureStore(),
      reloj: reloj,
    );
    return MockAuthRepository(
      storage: storage,
      latenciaSimulada: Duration.zero,
      reloj: reloj,
    );
  }

  // Envuelve LoginScreen en un MaterialApp con el tema seleccionado
  Widget envolverLogin({
    required AuthRepository repository,
    required ValueChanged<UsuarioSesion> onLoginExitoso,
    bool isDarkMode = false,
  }) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: LoginScreen(
        onLoginExitoso: onLoginExitoso,
        authRepository: repository,
      ),
    );
  }

  group('Validacion de correo institucional @edu.uaa.mx', () {
    test('Rechaza correos externos y dominios distintos a @edu.uaa.mx', () {
      expect(esCorreoInstitucionalAprobado('usuario@gmail.com'), isFalse);
      expect(esCorreoInstitucionalAprobado('usuario@hotmail.com'), isFalse);
      expect(esCorreoInstitucionalAprobado('usuario@uaa.mx'), isFalse);
      expect(esCorreoInstitucionalAprobado('usuario@correo.uaa.mx'), isFalse);
    });

    test('Rechaza formato de alumno incompleto como al123@edu.uaa.mx', () {
      expect(esCorreoInstitucionalAprobado('al123@edu.uaa.mx'), isFalse);
      expect(esCorreoInstitucionalAprobado('al12345@edu.uaa.mx'), isFalse);
      expect(esCorreoInstitucionalAprobado('al1234567@edu.uaa.mx'), isFalse);
      expect(esCorreoInstitucionalAprobado('al 123456@edu.uaa.mx'), isFalse);
    });

    test(
      'Acepta todos los patrones institucionales y casos demo aprobados',
      () {
        expect(esCorreoInstitucionalAprobado('al123456@edu.uaa.mx'), isTrue);
        expect(
          esCorreoInstitucionalAprobado('  AL123456@EDU.UAA.MX  '),
          isTrue,
        );
        expect(
          esCorreoInstitucionalAprobado('alumno.central@edu.uaa.mx'),
          isTrue,
        );
        expect(
          esCorreoInstitucionalAprobado('docente00001@edu.uaa.mx'),
          isTrue,
        );
        expect(
          esCorreoInstitucionalAprobado('profesor.central@edu.uaa.mx'),
          isTrue,
        );
        expect(esCorreoInstitucionalAprobado('coordinador@edu.uaa.mx'), isTrue);
        expect(
          esCorreoInstitucionalAprobado('francisco.sanchez@edu.uaa.mx'),
          isTrue,
        );
      },
    );
  });

  group('LoginScreen, Microsoft Authenticator mock y sesion de 48 horas', () {
    testWidgets(
      'Inicia directamente en Bienvenido / Portal Academico sin pistas ni botones innecesarios',
      (WidgetTester tester) async {
        final MockAuthRepository repo = crearRepositorioPrueba();

        await tester.pumpWidget(EsimmaApp(authRepository: repo));
        await tester.pumpAndSettle();

        expect(find.text('Bienvenido'), findsOneWidget);
        expect(find.text('Portal Academico'), findsOneWidget);
        expect(find.text('Ingresar al portal'), findsNothing);
        expect(find.text('Volver al inicio'), findsNothing);
        expect(
          find.text('Solo correos institucionales @edu.uaa.mx'),
          findsNothing,
        );
        expect(find.text('Cambiar a modo oscuro'), findsNothing);
        expect(find.textContaining('Inicia sesion para acceder'), findsNothing);
        expect(find.textContaining('terminado en @edu.uaa.mx'), findsNothing);

        final TextField correoField = tester.widget<TextField>(
          find.byKey(const Key('login-correo-field')),
        );
        expect(correoField.decoration?.helperText, isNull);
        expect(correoField.decoration?.hintText, isNull);
      },
    );

    testWidgets('Rechaza usuario@gmail.com y al123@edu.uaa.mx en la UI', (
      WidgetTester tester,
    ) async {
      final _MemoriaSecureStore store = _MemoriaSecureStore();
      final MockAuthRepository repo = crearRepositorioPrueba(store: store);
      UsuarioSesion? sesionRecibida;

      await tester.pumpWidget(
        envolverLogin(
          repository: repo,
          onLoginExitoso: (UsuarioSesion s) => sesionRecibida = s,
        ),
      );

      await tester.enterText(
        find.byKey(const Key('login-correo-field')),
        'usuario@gmail.com',
      );
      await tester.enterText(
        find.byKey(const Key('login-clave-field')),
        'Alumno123!',
      );
      await tester.tap(find.byKey(const Key('login-submit-button')));
      await tester.pumpAndSettle();

      expect(find.text('Correo institucional no valido.'), findsOneWidget);
      expect(sesionRecibida, isNull);
      expect(store.datos, isEmpty);

      await tester.enterText(
        find.byKey(const Key('login-correo-field')),
        'al123@edu.uaa.mx',
      );
      await tester.tap(find.byKey(const Key('login-submit-button')));
      await tester.pumpAndSettle();

      expect(find.text('Correo institucional no valido.'), findsOneWidget);
      expect(sesionRecibida, isNull);
    });

    testWidgets(
      'Completa paso Microsoft Authenticator mock y entra a Landing + Aula Virtual por rol',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(820, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final List<(String, String, String, String)> casos =
            <(String, String, String, String)>[
              (
                'al123456@edu.uaa.mx',
                'Alumno123!',
                'Alumno de Prueba',
                'Campus Central',
              ),
              (
                'alumno.central@edu.uaa.mx',
                'AlumnoCentral123!',
                'Gael Emiliano Nafarrate',
                'Campus Central',
              ),
              (
                'docente00001@edu.uaa.mx',
                'Docente123!',
                'Docente de Prueba',
                'Campus Central',
              ),
              (
                'profesor.central@edu.uaa.mx',
                'ProfesorCentral123!',
                'David Montoya',
                'Campus Central',
              ),
              (
                'coordinador@edu.uaa.mx',
                'Coordinador123!',
                'Francisco Javier Sanchez',
                'Sin campus asignado',
              ),
            ];

        for (final (String correo, String clave, String nombre, String campus)
            in casos) {
          final _MemoriaSecureStore store = _MemoriaSecureStore();
          final MockAuthRepository repo = crearRepositorioPrueba(store: store);

          await tester.pumpWidget(
            EsimmaApp(
              key: ValueKey<String>('caso-$correo'),
              authRepository: repo,
            ),
          );
          await tester.pumpAndSettle();

          await tester.enterText(
            find.byKey(const Key('login-correo-field')),
            correo,
          );
          await tester.enterText(
            find.byKey(const Key('login-clave-field')),
            clave,
          );
          await tester.tap(find.byKey(const Key('login-submit-button')));
          await tester.pumpAndSettle();

          // Verifica que aparezca el paso mock de Microsoft Authenticator
          expect(find.text('Microsoft Authenticator'), findsOneWidget);
          expect(
            find.byKey(const Key('mfa-verification-code')),
            findsOneWidget,
          );

          await tester.tap(find.byKey(const Key('mfa-approve-button')));
          await tester.pump(const Duration(milliseconds: 300));

          // Al autenticar entra directamente a la Landing Page sin pedir otro login
          expect(find.text('TU RESUMEN DE HOY EN LA UAA'), findsOneWidget);
          expect(store.datos['auth_email'], correo);
          expect(store.datos.containsKey('password'), isFalse);
          expect(store.datos.values.contains(clave), isFalse);

          // Al pulsar AULA VIRTUAL abre el Dashboard institucional del rol inmediatamente
          await tester.tap(find.text('AULA VIRTUAL').first);
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.byType(DashboardScreen), findsOneWidget);
          expect(find.text('Bienvenido, $nombre'), findsOneWidget);
          expect(
            find.descendant(
              of: find.byKey(const Key('dashboard-campus-chip')),
              matching: find.text(campus),
            ),
            findsOneWidget,
          );
        }
      },
    );

    testWidgets(
      'Contrasena incorrecta muestra error en statusError y no pasa a Authenticator',
      (WidgetTester tester) async {
        final _MemoriaSecureStore store = _MemoriaSecureStore();
        final MockAuthRepository repo = crearRepositorioPrueba(store: store);
        UsuarioSesion? sesionRecibida;

        await tester.pumpWidget(
          envolverLogin(
            repository: repo,
            onLoginExitoso: (UsuarioSesion s) => sesionRecibida = s,
          ),
        );

        await tester.enterText(
          find.byKey(const Key('login-correo-field')),
          'al123456@edu.uaa.mx',
        );
        await tester.enterText(
          find.byKey(const Key('login-clave-field')),
          'ClaveIncorrecta99',
        );
        await tester.tap(find.byKey(const Key('login-submit-button')));
        await tester.pumpAndSettle();

        final Finder errorFinder = find.byKey(const Key('login-error-text'));
        expect(errorFinder, findsOneWidget);
        expect(find.text('Correo o contrasena incorrectos.'), findsOneWidget);
        expect(find.text('Microsoft Authenticator'), findsNothing);

        final Text errorText = tester.widget<Text>(errorFinder);
        expect(errorText.style?.color, AppColors.statusError);
        expect(sesionRecibida, isNull);
        expect(store.datos, isEmpty);
      },
    );

    testWidgets(
      'Sesion dura 48 horas, conserva tema oscuro automaticamente y vuelve a login al expirar',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(820, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final _MemoriaSecureStore store = _MemoriaSecureStore();
        DateTime relojActual = DateTime(2026, 12, 1, 10, 0);

        final MockAuthRepository repo1 = crearRepositorioPrueba(
          store: store,
          reloj: () => relojActual,
        );

        await tester.pumpWidget(
          EsimmaApp(authRepository: repo1, reloj: () => relojActual),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('login-correo-field')),
          'al123456@edu.uaa.mx',
        );
        await tester.enterText(
          find.byKey(const Key('login-clave-field')),
          'Alumno123!',
        );
        await tester.tap(find.byKey(const Key('login-submit-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('mfa-approve-button')));
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('TU RESUMEN DE HOY EN LA UAA'), findsOneWidget);

        // Activa modo oscuro dentro de la sesion para confirmar persistencia automatica
        await repo1.guardarTemaOscuro(true);

        // 47 horas despues la sesion sigue vigente (dura 48h)
        relojActual = DateTime(2026, 12, 3, 9, 0);
        final MockAuthRepository repo2 = crearRepositorioPrueba(
          store: store,
          reloj: () => relojActual,
        );

        await tester.pumpWidget(
          EsimmaApp(
            key: const ValueKey<String>('reinicio-47h'),
            authRepository: repo2,
            reloj: () => relojActual,
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('TU RESUMEN DE HOY EN LA UAA'), findsOneWidget);

        // 49 horas despues la sesion expiro, limpia storage y abre Login en modo oscuro automatico
        relojActual = DateTime(2026, 12, 3, 11, 0);
        final MockAuthRepository repo3 = crearRepositorioPrueba(
          store: store,
          reloj: () => relojActual,
        );

        await tester.pumpWidget(
          EsimmaApp(
            key: const ValueKey<String>('reinicio-49h'),
            authRepository: repo3,
            reloj: () => relojActual,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Bienvenido'), findsOneWidget);
        expect(
          find.text('Tu sesion expiro. Inicia sesion nuevamente.'),
          findsOneWidget,
        );
        expect(store.datos['auth_token'], isNull);
        expect(store.datos['pref_dark_mode'], 'true');

        final Scaffold scaffold = tester.widget<Scaffold>(
          find.byType(Scaffold),
        );
        expect(scaffold.backgroundColor, AppColors.darkBackground);
      },
    );

    testWidgets(
      'Rechaza contrasenas que superan los 72 bytes UTF-8 de bcrypt',
      (WidgetTester tester) async {
        final MockAuthRepository repo = crearRepositorioPrueba();

        await tester.pumpWidget(
          envolverLogin(repository: repo, onLoginExitoso: (_) {}),
        );

        await tester.enterText(
          find.byKey(const Key('login-correo-field')),
          'al123456@edu.uaa.mx',
        );
        await tester.enterText(
          find.byKey(const Key('login-clave-field')),
          'ñ' * 40,
        );
        await tester.tap(find.byKey(const Key('login-submit-button')));
        await tester.pumpAndSettle();

        expect(
          find.text('La contrasena debe tener entre 8 y 72 caracteres.'),
          findsOneWidget,
        );
        expect(find.text('Microsoft Authenticator'), findsNothing);
      },
    );

    testWidgets('Boton de visibilidad alterna obscureText en la contrasena', (
      WidgetTester tester,
    ) async {
      final MockAuthRepository repo = crearRepositorioPrueba();

      await tester.pumpWidget(
        envolverLogin(repository: repo, onLoginExitoso: (_) {}),
      );

      TextField campoClave = tester.widget<TextField>(
        find.byKey(const Key('login-clave-field')),
      );
      expect(campoClave.obscureText, isTrue);

      await tester.tap(find.byKey(const Key('login-toggle-password')));
      await tester.pump();

      campoClave = tester.widget<TextField>(
        find.byKey(const Key('login-clave-field')),
      );
      expect(campoClave.obscureText, isFalse);

      await tester.tap(find.byKey(const Key('login-toggle-password')));
      await tester.pump();

      campoClave = tester.widget<TextField>(
        find.byKey(const Key('login-clave-field')),
      );
      expect(campoClave.obscureText, isTrue);
    });

    testWidgets(
      'Sin desbordamiento en anchos 360, 768, 1024, 1440 y 1920 px (login y MFA)',
      (WidgetTester tester) async {
        const List<double> anchos = <double>[360, 768, 1024, 1440, 1920];
        final MockAuthRepository repo = crearRepositorioPrueba();

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final double ancho in anchos) {
          tester.view.physicalSize = Size(ancho, 800);
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            envolverLogin(repository: repo, onLoginExitoso: (_) {}),
          );
          await tester.pumpAndSettle();

          expect(find.text('Bienvenido'), findsOneWidget);
          expect(tester.takeException(), isNull);

          // Verifica tambien que el paso de Microsoft Authenticator no desborda
          await tester.enterText(
            find.byKey(const Key('login-correo-field')),
            'al123456@edu.uaa.mx',
          );
          await tester.enterText(
            find.byKey(const Key('login-clave-field')),
            'Alumno123!',
          );
          await tester.tap(find.byKey(const Key('login-submit-button')));
          await tester.pumpAndSettle();

          expect(find.text('Microsoft Authenticator'), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.tap(find.byKey(const Key('mfa-cancel-button')));
          await tester.pumpAndSettle();
        }
      },
    );

    testWidgets(
      'Responde a tema claro y oscuro conservando AppColors.statusError',
      (WidgetTester tester) async {
        final MockAuthRepository repo = crearRepositorioPrueba();

        for (final bool darkMode in <bool>[false, true]) {
          await tester.pumpWidget(
            envolverLogin(
              repository: repo,
              isDarkMode: darkMode,
              onLoginExitoso: (_) {},
            ),
          );
          await tester.pumpAndSettle();

          final Scaffold scaffold = tester.widget<Scaffold>(
            find.byType(Scaffold),
          );
          expect(
            scaffold.backgroundColor,
            darkMode ? AppColors.darkBackground : AppColors.lightBackground,
          );

          await tester.enterText(
            find.byKey(const Key('login-correo-field')),
            'al123456@edu.uaa.mx',
          );
          await tester.enterText(
            find.byKey(const Key('login-clave-field')),
            'ClaveMala999',
          );
          await tester.tap(find.byKey(const Key('login-submit-button')));
          await tester.pumpAndSettle();

          final Text errorText = tester.widget<Text>(
            find.byKey(const Key('login-error-text')),
          );
          expect(errorText.style?.color, AppColors.statusError);
        }
      },
    );

    test(
      'Aplica retardo progresivo exponencial y bloqueo temporal progresivo ante fuerza bruta',
      () async {
        DateTime relojActual = DateTime(2026, 12, 1, 10, 0, 0);
        final MockAuthRepository repoConLatencia = MockAuthRepository(
          storage: SessionStorage(
            store: _MemoriaSecureStore(),
            reloj: () => relojActual,
          ),
          latenciaSimulada: const Duration(milliseconds: 10),
          reloj: () => relojActual,
        );

        const String correo = 'al123456@edu.uaa.mx';

        // Antes de fallar: retardo base 1x (10ms)
        expect(
          repoConLatencia.calcularRetardoProgresivo(correo),
          const Duration(milliseconds: 10),
        );

        // 4 intentos fallidos consecutivos duplican el retardo exponencialmente: 20, 40, 80, 160ms
        for (int intento = 1; intento <= 4; intento++) {
          await expectLater(
            repoConLatencia.solicitarDesafioMfa(
              correo: correo,
              password: 'ClaveIncorrecta$intento',
            ),
            throwsA(isA<AuthException>()),
          );
          expect(
            repoConLatencia.calcularRetardoProgresivo(correo),
            Duration(milliseconds: 10 * (1 << intento)),
          );
        }

        // El 5to intento fallido activa bloqueo temporal de 30 segundos
        await expectLater(
          repoConLatencia.solicitarDesafioMfa(
            correo: correo,
            password: 'ClaveIncorrecta5',
          ),
          throwsA(
            predicate<AuthException>(
              (AuthException e) => e.message.contains('Espera 30 segundos'),
            ),
          ),
        );

        // Incluso con la contrasena correcta, sigue bloqueado mientras no pasen los 30s
        relojActual = relojActual.add(const Duration(seconds: 10));
        await expectLater(
          repoConLatencia.solicitarDesafioMfa(
            correo: correo,
            password: 'Alumno123!',
          ),
          throwsA(
            predicate<AuthException>(
              (AuthException e) => e.message.contains('Espera 20 segundos'),
            ),
          ),
        );

        // Pasados los 30s permite autenticar correctamente y reinicia los contadores
        relojActual = relojActual.add(const Duration(seconds: 25));
        final DesafioMfa desafio = await repoConLatencia.solicitarDesafioMfa(
          correo: correo,
          password: 'Alumno123!',
        );
        expect(desafio.correoInstitucional, correo);
        expect(repoConLatencia.intentosFallidosPara(correo), 0);
        expect(
          repoConLatencia.calcularRetardoProgresivo(correo),
          const Duration(milliseconds: 10),
        );
      },
    );

    testWidgets(
      'Valida campos vacios, desactiva autocorreccion y limpia contrasena al cancelar MFA',
      (WidgetTester tester) async {
        final MockAuthRepository repo = crearRepositorioPrueba();

        await tester.pumpWidget(
          envolverLogin(repository: repo, onLoginExitoso: (_) {}),
        );

        // Verifica AutofillGroup y teclado endurecido
        expect(find.byType(AutofillGroup), findsOneWidget);
        final TextField correoField = tester.widget<TextField>(
          find.byKey(const Key('login-correo-field')),
        );
        final TextField claveField = tester.widget<TextField>(
          find.byKey(const Key('login-clave-field')),
        );
        expect(correoField.autocorrect, isFalse);
        expect(correoField.enableSuggestions, isFalse);
        expect(claveField.autocorrect, isFalse);
        expect(claveField.enableSuggestions, isFalse);

        // Campos vacios muestran mensaje claro sin tachar de formato invalido
        await tester.tap(find.byKey(const Key('login-submit-button')));
        await tester.pumpAndSettle();
        expect(find.text('Ingresa tu correo institucional.'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('login-correo-field')),
          'al123456@edu.uaa.mx',
        );
        await tester.tap(find.byKey(const Key('login-submit-button')));
        await tester.pumpAndSettle();
        expect(find.text('Ingresa tu contrasena.'), findsOneWidget);

        // Muestra contrasena, avanza a MFA y cancela: debe volver limpia y oculta
        await tester.enterText(
          find.byKey(const Key('login-clave-field')),
          'Alumno123!',
        );
        await tester.tap(find.byKey(const Key('login-toggle-password')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('login-submit-button')));
        await tester.pumpAndSettle();

        expect(find.text('Microsoft Authenticator'), findsOneWidget);
        await tester.tap(find.byKey(const Key('mfa-cancel-button')));
        await tester.pumpAndSettle();

        final TextField claveDespues = tester.widget<TextField>(
          find.byKey(const Key('login-clave-field')),
        );
        expect(claveDespues.controller?.text, isEmpty);
        expect(claveDespues.obscureText, isTrue);
      },
    );

    testWidgets(
      'Desafio MFA expirado tras 2 minutos regresa al login con aviso claro',
      (WidgetTester tester) async {
        DateTime relojActual = DateTime(2026, 12, 1, 10, 0, 0);
        final MockAuthRepository repo = crearRepositorioPrueba(
          reloj: () => relojActual,
        );
        UsuarioSesion? sesionRecibida;

        await tester.pumpWidget(
          envolverLogin(
            repository: repo,
            onLoginExitoso: (UsuarioSesion s) => sesionRecibida = s,
          ),
        );

        await tester.enterText(
          find.byKey(const Key('login-correo-field')),
          'al123456@edu.uaa.mx',
        );
        await tester.enterText(
          find.byKey(const Key('login-clave-field')),
          'Alumno123!',
        );
        await tester.tap(find.byKey(const Key('login-submit-button')));
        await tester.pumpAndSettle();
        expect(find.text('Microsoft Authenticator'), findsOneWidget);

        // Avanza 3 minutos (> 2 minutos de vigencia MFA)
        relojActual = relojActual.add(const Duration(minutes: 3));
        await tester.tap(find.byKey(const Key('mfa-approve-button')));
        await tester.pumpAndSettle();

        expect(sesionRecibida, isNull);
        expect(find.text('Microsoft Authenticator'), findsNothing);
        expect(
          find.text(
            'La solicitud de verificacion expiro. Inicia sesion nuevamente.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Alumno autenticado no puede cambiar a Profesor y la sesion expirada en ejecucion vuelve a login',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(820, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final _MemoriaSecureStore store = _MemoriaSecureStore();
        DateTime relojActual = DateTime(2026, 12, 1, 10, 0, 0);
        final MockAuthRepository repo = crearRepositorioPrueba(
          store: store,
          reloj: () => relojActual,
        );

        await tester.pumpWidget(
          EsimmaApp(authRepository: repo, reloj: () => relojActual),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('login-correo-field')),
          'al123456@edu.uaa.mx',
        );
        await tester.enterText(
          find.byKey(const Key('login-clave-field')),
          'Alumno123!',
        );
        await tester.tap(find.byKey(const Key('login-submit-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('mfa-approve-button')));
        await tester.pump(const Duration(milliseconds: 300));

        // Abre el menu de cuenta: debe mostrar correo y Cerrar sesion, sin perfiles de profesor
        await tester.tap(
          find.byWidgetPredicate(
            (Widget widget) => widget is PopupMenuButton<SesionUsuarioUaa>,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('al123456@edu.uaa.mx'), findsOneWidget);
        expect(find.text('Cerrar sesion'), findsOneWidget);
        expect(find.textContaining('Prof.'), findsNothing);

        // Cierra el menu desplegable tocando fuera
        await tester.tapAt(const Offset(10, 10));
        await tester.pump(const Duration(milliseconds: 300));

        // Avanza 49 horas con la app abierta y pulsa AULA VIRTUAL: debe expulsar al login
        relojActual = relojActual.add(const Duration(hours: 49));
        await tester.tap(find.text('AULA VIRTUAL').first);
        await tester.pumpAndSettle();

        expect(find.text('Bienvenido'), findsOneWidget);
        expect(
          find.text('Tu sesion expiro. Inicia sesion nuevamente.'),
          findsOneWidget,
        );
      },
    );
  });
}
