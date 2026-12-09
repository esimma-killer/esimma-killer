import 'dart:async';

import 'package:esimma_frontend/core/services/geolocation_service.dart';
import 'package:esimma_frontend/data/repositories/portal_repository.dart';
import 'package:esimma_frontend/domain/entities/aviso_institucional.dart';
import 'package:esimma_frontend/domain/entities/portal_models.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:esimma_frontend/main.dart';
import 'package:esimma_frontend/presentation/widgets/building_info_sheet.dart';
import 'package:esimma_frontend/presentation/widgets/interactive_campus_map_section.dart';
import 'package:esimma_frontend/presentation/widgets/notices_carousel.dart';
import 'package:esimma_frontend/presentation/widgets/university_activities_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Crea una sesion de prueba vigente para probar la Landing Page autenticada
UsuarioSesion _sesionPruebaLanding() {
  return UsuarioSesion(
    correoInstitucional: 'al123456@edu.uaa.mx',
    nombreCompleto: 'Angel Azael Fajardo Espino',
    rolBackend: 'estudiante',
    idCampus: 1,
    token: 'mock-estudiante-1-test',
    expiraEn: DateTime.now().add(const Duration(hours: 48)),
  );
}

// Suite de pruebas de widget y rutas peatonales para validar el Portal UAA
void main() {
  testWidgets(
    'Renderiza TU RESUMEN DE HOY EN LA UAA sin adeudos null y oculta flechas del carrusel por defecto',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        EsimmaApp(sesionInicial: _sesionPruebaLanding()),
      );

      // Verifica el titulo limpio del resumen diario sin texto extra de sin adeudos
      expect(find.text('TU RESUMEN DE HOY EN LA UAA'), findsOneWidget);
      expect(find.text('PROXIMA CLASE DE HOY'), findsOneWidget);
      expect(find.text('ENTREGA PENDIENTE EN AULA VIRTUAL'), findsOneWidget);
      expect(find.text('ADEUDO PENDIENTE EN CAJAS / FINANZAS'), findsNothing);

      // Verifica que no exista el boton Ver Ambos Campus y solo esten Campus Central y Campus Sur
      expect(find.text('Ver Ambos Campus'), findsNothing);
      expect(find.text('Campus Central'), findsOneWidget);
      expect(find.text('Campus Sur'), findsOneWidget);

      // Verifica que el selector de sesion muestre el nombre y no solo el rol
      final String nombreSesion = const PortalRepository()
          .obtenerPerfilesPrueba()
          .first
          .nombre;
      expect(
        find.descendant(
          of: find.byWidgetPredicate(
            (Widget widget) => widget is PopupMenuButton<SesionUsuarioUaa>,
          ),
          matching: find.text(nombreSesion),
        ),
        findsOneWidget,
      );

      // Verifica que las flechas del carrusel esten ocultas mientras no este seleccionado
      expect(find.byIcon(Icons.chevron_left), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsNothing);

      // Verifica la columna diferenciada de Recursos y Biblioteca
      expect(find.text('RECURSOS Y BIBLIOTECA'), findsOneWidget);
    },
  );

  test('Calcula rutas peatonales exactas por pasillos hacia edificios individuales como 38, 43 y 202', () {
    const PortalRepository repo = PortalRepository();

    // Verifica que los edificios 38 y 43 tengan nodos y rutas distintas y exactas
    final RutaPeatonalUaa ruta38 = repo.calcularRutaPeatonal(
      idCampus: 1,
      idNodoOrigen: 'CEN-B-ACCESO_SUR',
      idNodoDestino: 'CEN-B-38',
    );
    final RutaPeatonalUaa ruta43 = repo.calcularRutaPeatonal(
      idCampus: 1,
      idNodoOrigen: 'CEN-B-ACCESO_SUR',
      idNodoDestino: 'CEN-B-43',
    );
    expect(ruta38.destino.codigo, 'EDIF 38');
    expect(ruta43.destino.codigo, 'EDIF 43');
    expect(ruta38.destino.posX, isNot(equals(ruta43.destino.posX)));
    expect(ruta38.puntosTrayecto.last.id, 'CEN-B-38');
    expect(ruta43.puntosTrayecto.last.id, 'CEN-B-43');

    // Verifica que las rutas hacia edificios 300 y 400 crucen por el Tunel 208 y rodeen por la Unidad Deportiva
    final RutaPeatonalUaa ruta401 = repo.calcularRutaPeatonal(
      idCampus: 1,
      idNodoOrigen: 'CEN-B-ACCESO_SUR',
      idNodoDestino: 'CEN-B-401',
    );
    final List<String> ids401 = ruta401.puntosTrayecto
        .map((NodoPasilloUaa n) => n.id)
        .toList();
    expect(
      ids401,
      containsAll(<String>[
        'CEN-W-268',
        'CEN-W-269',
        'CEN-W-270',
        'CEN-W-136',
        'CEN-W-142',
      ]),
    );

    // Verifica que las rutas al oriente de Av. Aguascalientes Norte crucen por el Tunel 22 (CEN-W-273 -> CEN-W-274)
    final RutaPeatonalUaa ruta101 = repo.calcularRutaPeatonal(
      idCampus: 1,
      idNodoOrigen: 'CEN-B-ACCESO_SUR',
      idNodoDestino: 'CEN-B-101',
    );
    final List<String> ids101 = ruta101.puntosTrayecto
        .map((NodoPasilloUaa n) => n.id)
        .toList();
    expect(
      ids101,
      containsAll(<String>['CEN-W-273', 'CEN-W-274', 'CEN-W-275']),
    );

    // Ruta en Campus Sur: Acceso Sur -> Taller 17 (Ingenieria Automotriz)
    final RutaPeatonalUaa rutaSur = repo.calcularRutaPeatonal(
      idCampus: 2,
      idNodoOrigen: 'SUR-B-ACCESO_SUR',
      idNodoDestino: 'SUR-B-17',
    );
    expect(rutaSur.origen.idNodo, 'SUR-B-ACCESO_SUR');
    expect(rutaSur.destino.idNodo, 'SUR-B-17');
    expect(rutaSur.puntosTrayecto.length, greaterThanOrEqualTo(5));
    expect(rutaSur.distanciaMetros, greaterThan(100));

    // Verifica deteccion automatica de GPS dentro y fuera del campus UAA con entrada sugerida
    final ProyeccionUbicacionUaa dentroUaa =
        GeolocationServiceUaa.proyectarGpsAlMapa(
          latitud: 21.9125,
          longitud: -102.3155,
          idCampusActivo: 1,
        );
    expect(dentroUaa.estaDentroDelCampus, isTrue);

    final ProyeccionUbicacionUaa fueraUaa =
        GeolocationServiceUaa.proyectarGpsAlMapa(
          latitud: 21.8820,
          longitud: -102.2910,
          idCampusActivo: 1,
        );
    expect(fueraUaa.estaDentroDelCampus, isFalse);
    expect(fueraUaa.distanciaAlCampusMetros, greaterThan(1000));
    expect(fueraUaa.entradaMasCercana.idNodoEdificio, isNotEmpty);
  });

  test('Incluye perfiles de alumno y docente con nombre para el selector', () {
    final List<SesionUsuarioUaa> perfiles = const PortalRepository()
        .obtenerPerfilesPrueba();

    expect(
      perfiles.any(
        (SesionUsuarioUaa sesion) =>
            !sesion.esProfesor && sesion.nombre == 'Angel Azael Fajardo Espino',
      ),
      isTrue,
    );
    expect(
      perfiles.any(
        (SesionUsuarioUaa sesion) =>
            sesion.esProfesor && sesion.nombre == 'Dr. David Montoya',
      ),
      isTrue,
    );
  });

  testWidgets(
    'Renderiza la landing en ancho de telefono sin desbordar el encabezado',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        EsimmaApp(sesionInicial: _sesionPruebaLanding()),
      );
      await tester.pump(const Duration(milliseconds: 200));

      final String nombreSesion = const PortalRepository()
          .obtenerPerfilesPrueba()
          .first
          .nombre;
      expect(
        find.descendant(
          of: find.byWidgetPredicate(
            (Widget widget) => widget is PopupMenuButton<SesionUsuarioUaa>,
          ),
          matching: find.text(nombreSesion),
        ),
        findsOneWidget,
      );

      // En celular el cambio de tema vive dentro del menu hamburguesa
      await tester.tap(find.byTooltip('Abrir menu de secciones'));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar a modo oscuro'), findsOneWidget);
      expect(find.byType(Switch), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Renderiza el mapa interactivo y la capa base vectorial sin excepciones',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InteractiveCampusMapSection(
              repository: PortalRepository(),
              initialCampusId: 1,
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 700));

      expect(find.byType(InteractiveCampusMapSection), findsOneWidget);
      expect(find.text('Simular avance en ruta'), findsNothing);
      expect(find.text('Probar GPS con clic'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Muestra filtro desplegable de actividades en celular', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: UniversityActivitiesSection(
              todasLasActividades: const PortalRepository()
                  .obtenerActividades(),
              onInscribirseActividad: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'A-06 limpia el destino al aplicar un filtro incompatible y lo conserva si es compatible',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InteractiveCampusMapSection(
              repository: PortalRepository(),
              initialCampusId: 1,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));

      await tester.tap(find.text('Guardado'));
      await tester.pump(const Duration(milliseconds: 300));

      final Finder listaFrecuentes = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('EDIF 65'),
        120,
        scrollable: listaFrecuentes.first,
      );
      await tester.tap(find.text('EDIF 65'));
      await tester.pump(const Duration(milliseconds: 300));

      String textoBusqueda() => tester
          .widget<TextField>(find.byType(TextField))
          .controller!
          .text;

      expect(textoBusqueda(), contains('EDIF 65'));

      // Un filtro compatible conserva el destino seleccionado
      await tester.tap(find.text('Bibliotecas'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(textoBusqueda(), contains('EDIF 65'));

      // Un filtro que excluye al edificio destino limpia la seleccion y la guia visual
      await tester.tap(find.text('Administrativos'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(textoBusqueda(), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'A-01 actualiza el servicio cercano y el destino al cambiar el punto de origen',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 2000);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 0.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InteractiveCampusMapSection(
              repository: PortalRepository(),
              initialCampusId: 1,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));

      // Abre el panel de rutas para poder leer y cambiar el origen
      await tester.tap(find.text('Rutas'));
      await tester.pumpAndSettle();

      // Activa el servicio cercano de estacionamiento desde el control derecho
      await tester.tap(find.byTooltip('Servicios cercanos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Estacionamiento'));
      await tester.pumpAndSettle();

      String? destinoActual() {
        final Finder texto = find.textContaining('Destino:');
        if (texto.evaluate().isEmpty) {
          return null;
        }
        return tester.widget<Text>(texto.first).data;
      }

      final String? destinoInicial = destinoActual();
      expect(destinoInicial, isNotNull);
      expect(destinoInicial, contains('Destino: EDIF'));

      // Cambia el origen a una entrada distinta y espera el recalculo del servicio
      await tester.tap(find.byKey(const Key('selector-origen')));
      await tester.pumpAndSettle();
      expect(find.text('Seleccionar punto de origen'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Acceso Norte (Edif. 300)'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Origen: ACCESO NORTE'), findsOneWidget);
      expect(find.byType(DropdownButton<String>), findsNothing);

      final String? destinoNuevo = destinoActual();
      expect(destinoNuevo, isNotNull);
      expect(destinoNuevo, contains('Destino: EDIF'));
      expect(destinoNuevo, isNot(equals(destinoInicial)));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'A-03 selecciona origen desde entradas y busqueda sin listas interminables',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 2000);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 0.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InteractiveCampusMapSection(
              repository: PortalRepository(),
              initialCampusId: 1,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));

      await tester.tap(find.text('Rutas'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('selector-origen')));
      await tester.pumpAndSettle();

      expect(find.text('Seleccionar punto de origen'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Acceso Principal (Av. Universidad)'),
        ),
        findsOneWidget,
      );

      // Permite buscar cualquier edificio sin desplegar los 150+
      await tester.enterText(
        find.byKey(const Key('buscador-origen')),
        '110',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('EDIF 110'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Origen: EDIF 110'), findsOneWidget);
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'A-03 conserva el origen manual al elegir un destino',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 2000);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 0.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InteractiveCampusMapSection(
              repository: PortalRepository(),
              initialCampusId: 1,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));

      await tester.tap(find.text('Rutas'));
      await tester.pumpAndSettle();

      // El usuario elige un edificio comun como ubicacion actual
      await tester.tap(find.byKey(const Key('selector-origen')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('buscador-origen')),
        '56',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('EDIF 56'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Origen: EDIF 56'), findsOneWidget);

      // Al elegir un destino no debe volver a una entrada oficial
      await tester.tap(find.text('Guardado'));
      await tester.pumpAndSettle();
      final Finder listaFrecuentes = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('EDIF 65'),
        120,
        scrollable: listaFrecuentes.first,
      );
      await tester.tap(find.text('EDIF 65'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Origen: EDIF 56'), findsOneWidget);
      expect(find.textContaining('Destino: EDIF 65'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'A-05 ubica el marcador de destino en el borde del edificio y no en su centro',
    () {
      final EdificioMapaUaa biblioteca = const PortalRepository()
          .obtenerEdificiosMapa(idCampus: 1)
          .firstWhere((EdificioMapaUaa e) => e.idNodo == 'CEN-B-65');

      // El pasillo de la Biblioteca (65) llega desde el sur
      final PuntoMapaUaa acceso = puntoAccesoEnPoligono(
        biblioteca,
        const PuntoMapaUaa(0.468, 0.782),
      );

      expect(acceso.x, closeTo(0.468, 0.003));
      expect(acceso.y, closeTo(0.779, 0.002));
      expect(acceso.y, greaterThan(biblioteca.posY));
      expect(acceso.x, isNot(equals(biblioteca.posX)));
      expect(acceso.y, isNot(equals(biblioteca.posY)));
    },
  );

  test(
    'A-02 simplifica rodeos cercanos sin atravesar edificios',
    () {
      final RutaPeatonalUaa ruta = const PortalRepository().calcularRutaPeatonal(
        idCampus: 1,
        idNodoOrigen: 'CEN-B-110',
        idNodoDestino: 'CEN-B-112',
      );
      final List<String> ids = ruta.puntosTrayecto
          .map((NodoPasilloUaa n) => n.id)
          .toList();

      // Se elimina el nodo de rodeo innecesario del pasillo
      expect(ids, isNot(contains('CEN-W-230')));
      // Se conserva el recorrido valido alrededor del Edificio 112
      expect(ids, containsAll(<String>['CEN-W-275', 'CEN-W-129']));
      expect(ruta.distanciaMetros, lessThan(60));
      expect(ids.first, 'CEN-B-110');
      expect(ids.last, 'CEN-B-112');
    },
  );

  test(
    'GPS: la proyeccion de Campus Central ubica cada entrada oficial cerca de su punto en el mapa',
    () {
      for (final EntradaSugeridaUaa entrada
          in GeolocationServiceUaa.entradasCampusCentral) {
        final ProyeccionUbicacionUaa proyeccion =
            GeolocationServiceUaa.proyectarGpsAlMapa(
              latitud: entrada.latitudReal,
              longitud: entrada.longitudReal,
              idCampusActivo: 1,
            );

        expect(
          (proyeccion.posX - entrada.posX).abs(),
          lessThan(0.09),
          reason: 'Desviacion X en ${entrada.nombreCorto}',
        );
        expect(
          (proyeccion.posY - entrada.posY).abs(),
          lessThan(0.09),
          reason: 'Desviacion Y en ${entrada.nombreCorto}',
        );
      }
    },
  );

  testWidgets(
    'A-04 muestra la ficha de informacion del edificio en pantallas pequenas',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final EdificioMapaUaa biblioteca = const PortalRepository()
          .obtenerEdificiosMapa(idCampus: 1)
          .firstWhere((EdificioMapaUaa e) => e.idNodo == 'CEN-B-65');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: BuildingInfoSheet(edificio: biblioteca),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('EDIF 65'), findsOneWidget);
      expect(find.text(biblioteca.nombre), findsWidgets);
      expect(find.text(biblioteca.zona), findsOneWidget);
      expect(find.text('Tramites y servicios'), findsOneWidget);
      expect(find.text(biblioteca.salonesReferencia), findsOneWidget);
      expect(find.text('Horario de atencion'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'A-04 abre la informacion con pulsacion prolongada sin alterar la navegacion',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InteractiveCampusMapSection(
              repository: PortalRepository(),
              initialCampusId: 1,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));

      String textoBusqueda() => tester
          .widget<TextField>(find.byType(TextField))
          .controller!
          .text;
      expect(textoBusqueda(), isEmpty);

      // Reconstruye la coordenada global del Edificio 65 usando el encuadre real
      final Finder visor = find.byType(InteractiveViewer);
      final Offset visorOrigen = tester.getTopLeft(visor);
      final Size visorTamano = tester.getSize(visor);
      const double aspecto = 1692.0 / 1650.0;
      double imgW = visorTamano.width;
      double imgH = visorTamano.width / aspecto;
      if (imgH > visorTamano.height) {
        imgH = visorTamano.height;
        imgW = visorTamano.height * aspecto;
      }
      final double offsetX = (visorTamano.width - imgW) / 2.0;
      final double offsetY = (visorTamano.height - imgH) / 2.0;

      final EdificioMapaUaa biblioteca = const PortalRepository()
          .obtenerEdificiosMapa(idCampus: 1)
          .firstWhere((EdificioMapaUaa e) => e.idNodo == 'CEN-B-65');
      final double localX = offsetX + biblioteca.posX * imgW;
      final double localY = offsetY + biblioteca.posY * imgH;

      final Matrix4 matriz = tester
          .widget<InteractiveViewer>(visor)
          .transformationController!
          .value;
      final double destinoX =
          matriz.storage[0] * localX +
          matriz.storage[4] * localY +
          matriz.storage[12];
      final double destinoY =
          matriz.storage[1] * localX +
          matriz.storage[5] * localY +
          matriz.storage[13];

      await tester.longPressAt(
        visorOrigen + Offset(destinoX, destinoY),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(BuildingInfoSheet), findsOneWidget);
      expect(find.text('EDIF 65'), findsOneWidget);
      // La pulsacion prolongada no debe seleccionar destino ni mostrar ruta
      expect(textoBusqueda(), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'B-01 permite deslizar el carrusel con gesto horizontal sin romper el scroll vertical',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final List<AvisoInstitucional> avisos = const PortalRepository()
          .obtenerAvisos(idCampusFiltro: 1);
      expect(avisos.length, greaterThanOrEqualTo(2));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NoticesCarousel(avisos: avisos)),
        ),
      );
      await tester.pump();

      expect(find.text(avisos[0].titulo), findsOneWidget);
      expect(find.text(avisos[1].titulo), findsNothing);

      // Desliza hacia la izquierda para avanzar al siguiente aviso
      await tester.fling(
        find.byType(NoticesCarousel),
        const Offset(-320, 0),
        1200,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.text(avisos[1].titulo), findsOneWidget);

      // Un gesto vertical no debe cambiar la diapositiva visible
      await tester.fling(
        find.byType(NoticesCarousel),
        const Offset(0, -220),
        800,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.text(avisos[1].titulo), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'B-02 permite acceder con flechas a los filtros recortados en ventana pequena',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(760, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InteractiveCampusMapSection(
              repository: PortalRepository(),
              initialCampusId: 1,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('chipsScrollDerecha')),
        findsOneWidget,
      );

      // Recorre la barra con la flecha hasta exponer el ultimo filtro
      for (int i = 0; i < 8; i++) {
        final Finder flechaDerecha = find.byKey(
          const ValueKey<String>('chipsScrollDerecha'),
        );
        if (flechaDerecha.evaluate().isEmpty) {
          break;
        }
        await tester.tap(flechaDerecha);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 320));
        await tester.pump();
      }

      expect(find.text('Otros'), findsWidgets);
      expect(
        find.byKey(const ValueKey<String>('chipsScrollIzquierda')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'B-02 la landing page no desborda en ventana pequena de escritorio',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(820, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        EsimmaApp(sesionInicial: _sesionPruebaLanding()),
      );
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.text('TU RESUMEN DE HOY EN LA UAA'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'D-01 las sugerencias del mapa usan Material y no ocultan el ink splash',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InteractiveCampusMapSection(
              repository: PortalRepository(),
              initialCampusId: 1,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));

      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '38');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Estoy aqui'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Modo manual en celular muestra barra compacta con Seleccionar, chip Ruta manual y no reabre tarjeta con cambios GPS',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final _FakeGeolocationService fakeGps = _FakeGeolocationService();
      addTearDown(fakeGps.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InteractiveCampusMapSection(
              repository: const PortalRepository(),
              initialCampusId: 1,
              geolocationService: fakeGps,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Emite lectura GPS fuera de la UAA para entrar a modo manual
      fakeGps.emitirLectura(
        const LecturaGpsUsuario(
          latitud: 21.8820,
          longitud: -102.2910,
          precisionMetros: 15,
        ),
      );
      await tester.pumpAndSettle();

      // Debe verse la barra compacta de una sola linea y NO la tarjeta grande ni el banner duplicado
      expect(find.byKey(const Key('barra-modo-manual-compacta')), findsOneWidget);
      expect(find.text('Modo manual · Elige origen y destino'), findsOneWidget);
      expect(find.text('Seleccionar'), findsOneWidget);
      expect(find.byKey(const Key('selector-origen')), findsNothing);
      expect(find.textContaining('Fuera de la UAA'), findsNothing);

      // Al pulsar Seleccionar se abre la tarjeta completa con origen y destino
      await tester.tap(find.byKey(const Key('boton-seleccionar-ruta-manual')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('selector-origen')), findsOneWidget);
      expect(find.byKey(const Key('barra-modo-manual-compacta')), findsNothing);

      // Al cerrar la tarjeta con X vuelve a la barra compacta
      await tester.tap(find.byTooltip('Cerrar selector de ruta'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('selector-origen')), findsNothing);
      expect(find.byKey(const Key('barra-modo-manual-compacta')), findsOneWidget);

      // Al elegir un origen desde la tarjeta vuelve automaticamente a la barra compacta
      await tester.tap(find.byKey(const Key('boton-seleccionar-ruta-manual')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('selector-origen')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Acceso Norte (Edif. 300)'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('selector-origen')), findsNothing);
      expect(find.byKey(const Key('barra-modo-manual-compacta')), findsOneWidget);

      // Al cerrar la barra compacta con X deja el chip flotante persistente Ruta manual
      await tester.tap(find.byKey(const Key('cerrar-barra-modo-manual')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('barra-modo-manual-compacta')), findsNothing);
      expect(find.byKey(const Key('chip-ruta-manual')), findsOneWidget);
      expect(find.text('Ruta manual'), findsOneWidget);

      // Un nuevo evento GPS no debe reabrir la tarjeta completa
      fakeGps.emitirError(true, 'Permiso denegado');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('selector-origen')), findsNothing);
      expect(find.byKey(const Key('chip-ruta-manual')), findsOneWidget);

      // Al tocar el chip Ruta manual se vuelve a mostrar la barra compacta
      await tester.tap(find.byKey(const Key('chip-ruta-manual')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('barra-modo-manual-compacta')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Modo manual en escritorio conserva la tarjeta completa y no la reabre tras cerrarla',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final _FakeGeolocationService fakeGps = _FakeGeolocationService();
      addTearDown(fakeGps.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InteractiveCampusMapSection(
              repository: const PortalRepository(),
              initialCampusId: 1,
              geolocationService: fakeGps,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      fakeGps.emitirError(true, 'GPS no disponible');
      await tester.pumpAndSettle();

      // En escritorio se conserva la tarjeta completa en modo manual
      expect(find.byKey(const Key('selector-origen')), findsOneWidget);
      expect(find.byKey(const Key('barra-modo-manual-compacta')), findsNothing);

      // Si el usuario cierra la tarjeta, un nuevo evento de GPS no vuelve a abrirla
      await tester.tap(find.byTooltip('Cerrar selector de ruta'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('selector-origen')), findsNothing);

      fakeGps.emitirLectura(
        const LecturaGpsUsuario(
          latitud: 21.8820,
          longitud: -102.2910,
          precisionMetros: 12,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('selector-origen')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

// Servicio de geolocalizacion controlado para pruebas de modo manual y cambios de GPS
class _FakeGeolocationService extends GeolocationServiceUaa {
  final StreamController<LecturaGpsUsuario> _controller =
      StreamController<LecturaGpsUsuario>.broadcast();
  void Function(bool permisoDenegado, String mensaje)? _onError;

  @override
  Stream<LecturaGpsUsuario> iniciarSeguimientoTiempoReal({
    required void Function(bool permisoDenegado, String mensaje) onError,
  }) {
    _onError = onError;
    return _controller.stream;
  }

  void emitirLectura(LecturaGpsUsuario lectura) {
    if (!_controller.isClosed) {
      _controller.add(lectura);
    }
  }

  void emitirError(bool permisoDenegado, String mensaje) {
    _onError?.call(permisoDenegado, mensaje);
  }

  @override
  void detenerSeguimiento() {}

  void dispose() {
    _controller.close();
  }
}
