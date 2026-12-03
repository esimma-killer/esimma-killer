import 'package:esimma_frontend/core/theme/app_theme.dart';
import 'package:esimma_frontend/data/repositories/mock_tareas_repository.dart';
import 'package:esimma_frontend/data/repositories/tareas_repository.dart';
import 'package:esimma_frontend/domain/entities/tarea_models.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:esimma_frontend/presentation/screens/tareas/tareas_alumno_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Repositorio que falla para validar el estado de error y el reintento
class _RepositorioError implements TareasRepository {
  @override
  Future<List<TareaApiModel>> listarTareas({
    required UsuarioSesion sesion,
  }) async {
    throw Exception('fallo simulado');
  }

  @override
  Future<List<EntregaApiModel>> listarEntregas({
    required UsuarioSesion sesion,
    String? idTarea,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<EntregaApiModel> entregarTarea({
    required UsuarioSesion sesion,
    required TareaApiModel tarea,
    required String archivoUrl,
    required String contenidoTexto,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<TareaApiModel> crearTarea({
    required UsuarioSesion sesion,
    required TareaDraft borrador,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<TareaApiModel> calificarEntrega({
    required UsuarioSesion sesion,
    required String idTarea,
    String? idEntrega,
    required double calificacion,
    required String retroalimentacion,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<List<CalificacionApiModel>> listarCalificaciones({
    required UsuarioSesion sesion,
    String? periodo,
  }) {
    throw UnimplementedError();
  }
}

void main() {
  final DateTime ahora = DateTime.utc(2026, 12, 2, 10);

  UsuarioSesion sesion({int? idCampus = 1}) {
    return UsuarioSesion(
      idUsuario: '1001',
      correoInstitucional: 'alumno.central@edu.uaa.mx',
      rolBackend: 'estudiante',
      idCampus: idCampus,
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
    TareasRepository? repository,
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
        child: TareasAlumnoView(
          sesion: sesion(),
          repository:
              repository ??
              MockTareasRepository(reloj: () => ahora, latencia: Duration.zero),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('muestra carga y luego la bandeja del alumno', (
    WidgetTester tester,
  ) async {
    final MockTareasRepository repository = MockTareasRepository(
      reloj: () => ahora,
      latencia: const Duration(milliseconds: 150),
    );

    await tester.pumpWidget(
      envolver(
        child: TareasAlumnoView(sesion: sesion(), repository: repository),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('tareas-loading')), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(find.byKey(const Key('tareas-loading')), findsNothing);
    expect(find.byKey(const Key('tareas-lista')), findsOneWidget);
    expect(find.byKey(const Key('tarea-card-TAR-001')), findsOneWidget);
  });

  testWidgets('filtra pendientes y vencidas sin perder la lista', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 1200);

    expect(find.byKey(const Key('tarea-card-TAR-001')), findsOneWidget);
    expect(find.byKey(const Key('tarea-card-TAR-002')), findsOneWidget);

    await tester.tap(find.text('Pendientes'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tarea-card-TAR-001')), findsOneWidget);
    expect(find.byKey(const Key('tarea-card-TAR-002')), findsNothing);

    await tester.tap(find.text('Vencidas'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tarea-card-TAR-004')), findsOneWidget);
    expect(find.byKey(const Key('tarea-card-TAR-001')), findsNothing);

    await tester.tap(find.text('Todas'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tarea-card-TAR-001')), findsOneWidget);
  });

  testWidgets('abre el detalle en hoja inferior en movil', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 390);

    await tester.tap(find.byKey(const Key('tarea-card-TAR-001')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tarea-detail-panel')), findsOneWidget);
    expect(
      find.text(
        'Documenta la organizacion distribuida de la informacion academica por campus.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('tarea-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tarea-detail-panel')), findsNothing);
  });

  testWidgets('muestra el detalle lateral en escritorio', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 1440);

    expect(find.byKey(const Key('tarea-detail-panel')), findsOneWidget);

    await tester.tap(find.byKey(const Key('tarea-card-TAR-003')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tarea-detail-panel')), findsOneWidget);
    expect(find.text('Calificacion'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('tarea-detail-panel')),
        matching: find.text('9.2'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('permite entregar una tarea y muestra el hash resultante', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 390);

    await tester.tap(find.byKey(const Key('tarea-card-TAR-001')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tarea-entregar-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('entrega-tarea-form')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('entrega-url-field')),
      'https://demo.uaa.mx/entrega-final.pdf',
    );
    await tester.tap(find.byKey(const Key('entrega-submit-button')));
    await tester.pumpAndSettle();

    expect(find.text('Entrega registrada'), findsOneWidget);
    expect(find.byKey(const Key('entrega-id-text')), findsOneWidget);
    expect(find.byKey(const Key('entrega-cerrar-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('entrega-cerrar-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('entrega-tarea-form')), findsNothing);
  });

  testWidgets('valida que la entrega tenga URL o contenido', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 390);

    await tester.tap(find.byKey(const Key('tarea-card-TAR-001')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tarea-entregar-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('entrega-submit-button')));
    await tester.pumpAndSettle();

    expect(
      find.text('Agrega una URL o el contenido de la entrega.'),
      findsOneWidget,
    );
  });

  testWidgets('muestra calificaciones y promedio del alumno', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 1200);

    await tester.tap(find.text('Calificaciones'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('calificaciones-alumno-view')), findsOneWidget);
    expect(find.byKey(const Key('promedio-alumno')), findsOneWidget);
    expect(find.text('8.8 / 10'), findsOneWidget);
    expect(find.text('Bases de Datos Distribuidas'), findsOneWidget);
    expect(find.text('Ingenieria de Software'), findsOneWidget);
  });

  testWidgets('muestra estado vacio y permite actualizar', (
    WidgetTester tester,
  ) async {
    // El campus 3 no tiene tareas en el mock, por eso la bandeja queda vacia.
    final UsuarioSesion sesionSur = UsuarioSesion(
      idUsuario: '2002',
      correoInstitucional: 'alumno.sur@edu.uaa.mx',
      rolBackend: 'estudiante',
      idCampus: 3,
      token: 'token-demo',
      expiraEn: ahora.add(const Duration(hours: 8)),
    );
    await tester.pumpWidget(
      envolver(
        child: TareasAlumnoView(
          sesion: sesionSur,
          repository: MockTareasRepository(
            reloj: () => ahora,
            latencia: Duration.zero,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tareas-vacio')), findsOneWidget);
    expect(find.text('Actualizar'), findsOneWidget);

    await tester.tap(find.text('Actualizar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tareas-vacio')), findsOneWidget);
  });

  testWidgets('muestra error y permite reintentar', (
    WidgetTester tester,
  ) async {
    await prepararVista(tester, width: 390, repository: _RepositorioError());

    expect(find.byKey(const Key('tareas-error')), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);

    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tareas-error')), findsOneWidget);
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

    expect(find.byKey(const Key('tareas-alumno-view')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
