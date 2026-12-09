import 'package:esimma_frontend/core/theme/app_theme.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:esimma_frontend/presentation/screens/siima_placeholder_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  UsuarioSesion sesion({String rol = 'profesor'}) {
    return UsuarioSesion(
      idUsuario: '2001',
      correoInstitucional: 'profesor.central@edu.uaa.mx',
      rolBackend: rol,
      idCampus: 1,
      token: 'preview',
      expiraEn: DateTime.now().add(const Duration(hours: 8)),
    );
  }

  Widget envolver({
    bool oscuro = false,
    VoidCallback? onToggleTheme,
    VoidCallback? onCerrarSesion,
    VoidCallback? onAbrirPortalPublico,
  }) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: oscuro ? ThemeMode.dark : ThemeMode.light,
      home: SiimaPlaceholderScreen(
        sesion: sesion(),
        isDarkMode: oscuro,
        onToggleTheme: onToggleTheme ?? () {},
        onCerrarSesion: onCerrarSesion ?? () {},
        onAbrirPortalPublico: onAbrirPortalPublico ?? () {},
      ),
    );
  }

  testWidgets('muestra el modulo E-SIIMA y sus accesos informativos', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(envolver());

    expect(find.byKey(const Key('siima-placeholder-screen')), findsOneWidget);
    expect(find.text('E-SIIMA'), findsWidgets);
    expect(find.text('Proximamente'), findsWidgets);
    expect(find.text('Inscripciones'), findsOneWidget);
    expect(find.text('Horario'), findsOneWidget);
    expect(find.text('Puntos humanistas'), findsOneWidget);
    expect(find.text('Anuncios y tramites'), findsOneWidget);
    expect(find.text('Hola, Docente'), findsOneWidget);
    expect(find.textContaining('Campus Central'), findsOneWidget);
  });

  testWidgets('ejecuta regreso, tema y cierre de sesion', (
    WidgetTester tester,
  ) async {
    int regreso = 0;
    int tema = 0;
    int cierre = 0;

    await tester.pumpWidget(
      envolver(
        onAbrirPortalPublico: () => regreso++,
        onToggleTheme: () => tema++,
        onCerrarSesion: () => cierre++,
      ),
    );

    await tester.tap(find.byKey(const Key('siima-back-button')));
    await tester.tap(find.byKey(const Key('siima-theme-toggle')));
    await tester.tap(find.byKey(const Key('siima-logout-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('logout-confirm-button')));
    await tester.pumpAndSettle();

    expect(regreso, 1);
    expect(tema, 1);
    expect(cierre, 1);
  });

  testWidgets('no desborda en movil, tablet, escritorio y pantalla grande', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final double ancho in <double>[360, 768, 1024, 1440, 1920, 2560]) {
      tester.view.physicalSize = Size(ancho, 900);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        envolver(
          onToggleTheme: () {},
          onCerrarSesion: () {},
          onAbrirPortalPublico: () {},
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'E-SIIMA en $ancho px');
    }
  });

  testWidgets('funciona en modo oscuro', (WidgetTester tester) async {
    await tester.pumpWidget(envolver(oscuro: true));
    expect(find.byKey(const Key('siima-placeholder-screen')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
