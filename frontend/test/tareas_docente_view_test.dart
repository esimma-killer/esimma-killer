import 'package:esimma_frontend/core/theme/app_theme.dart';
import 'package:esimma_frontend/data/repositories/mock_tareas_repository.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:esimma_frontend/presentation/screens/tareas/tareas_docente_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime ahora = DateTime.utc(2026, 12, 2, 10);

  UsuarioSesion sesionDocente() {
    return UsuarioSesion(
      idUsuario: '2001',
      correoInstitucional: 'profesor.central@edu.uaa.mx',
      rolBackend: 'profesor',
      idCampus: 1,
      token: 'token-demo',
      expiraEn: ahora.add(const Duration(hours: 8)),
    );
  }

  Widget envolver({required Widget child, bool oscuro = false, Key? key}) {
    return MaterialApp(
      key: key,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: oscuro ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(body: child),
    );
  }

  Future<void> prepararVista(
    WidgetTester tester, {
    required double width,
    bool oscuro = false,
    Key? key,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      envolver(
        key: key,
        oscuro: oscuro,
        child: TareasDocenteView(
          sesion: sesionDocente(),
          repository: MockTareasRepository(
            reloj: () => ahora,
            latencia: Duration.zero,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('muestra la vista docente y el formulario de publicacion', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 1200);

    expect(find.byKey(const Key('tareas-docente-view')), findsOneWidget);
    expect(find.byKey(const Key('publicar-tarea-form')), findsOneWidget);
    expect(find.text('Publicar tarea'), findsWidgets);
  });

  testWidgets('publica una tarea y muestra confirmacion', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 1200);

    await tester.enterText(
      find.byKey(const Key('publicar-titulo-field')),
      'Practica de transacciones',
    );
    await tester.enterText(
      find.byKey(const Key('publicar-fecha-field')),
      '10/12/2026',
    );
    await tester.enterText(
      find.byKey(const Key('publicar-ponderacion-field')),
      '20',
    );
    await tester.tap(find.byKey(const Key('publicar-submit-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('publicar-exito')), findsOneWidget);
    expect(find.text('Tarea publicada'), findsOneWidget);
    expect(find.text('Practica de transacciones'), findsOneWidget);
  });

  testWidgets('valida que el titulo sea obligatorio', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 1200);

    await tester.tap(find.byKey(const Key('publicar-submit-button')));
    await tester.pumpAndSettle();

    expect(find.text('El titulo de la tarea es obligatorio.'), findsOneWidget);
  });

  testWidgets('lista entregas y permite calificarlas', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 1200);

    await tester.tap(find.text('Revisar'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('docente-revisar-lista')), findsOneWidget);
    expect(find.byKey(const Key('docente-entrega-ENT-002')), findsOneWidget);
    expect(find.byKey(const Key('docente-entrega-ENT-006')), findsOneWidget);

    await tester.tap(find.byKey(const Key('docente-calificar-ENT-002')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('calificar-entrega-form')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('calificar-nota-field')),
      '9.5',
    );
    await tester.enterText(
      find.byKey(const Key('calificar-feedback-field')),
      'Excelente arquitectura.',
    );
    await tester.tap(find.byKey(const Key('calificar-submit-button')));
    await tester.pumpAndSettle();

    expect(find.text('Calificacion guardada'), findsOneWidget);
    await tester.tap(find.byKey(const Key('calificar-cerrar-button')));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const Key('docente-entrega-ENT-002')),
        matching: find.textContaining('Calificacion: 9.5'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('muestra la seccion de calificaciones', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 1200);

    await tester.tap(find.text('Calificaciones'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('acta-docente-view')), findsOneWidget);
    expect(find.text('Acta de calificaciones'), findsOneWidget);
    expect(find.text('Practica 01: Organizacion de datos por campus'), findsWidgets);
  });

  testWidgets('muestra el acta docente con entregas y abre la calificacion', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 1200);

    await tester.tap(find.text('Calificaciones'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('acta-docente-view')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('acta-tarea-TAR-002')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('acta-entrega-ENT-002')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('acta-calificar-ENT-002')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('calificar-entrega-form')), findsOneWidget);
  });

  testWidgets('no desborda en anchos moviles, tablet y escritorio', (
    WidgetTester tester,
  ) async {
    for (final double ancho in <double>[360, 768, 1024, 1440, 1920, 2560]) {
      await prepararVista(tester, width: ancho, key: ValueKey<double>(ancho));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('funciona en modo oscuro sin desbordar', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 1024, oscuro: true);

    expect(find.byKey(const Key('tareas-docente-view')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
