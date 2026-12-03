import 'package:esimma_frontend/data/repositories/mock_tareas_repository.dart';
import 'package:esimma_frontend/domain/entities/tarea_models.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:esimma_frontend/domain/exceptions/tareas_exception.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime ahora = DateTime.utc(2026, 12, 2, 10);

  UsuarioSesion sesion({
    String rol = 'estudiante',
    int? idCampus = 1,
    String? idUsuario = '1001',
    String correo = 'alumno.central@edu.uaa.mx',
  }) {
    return UsuarioSesion(
      idUsuario: idUsuario,
      correoInstitucional: correo,
      rolBackend: rol,
      idCampus: idCampus,
      token: 'token-demo',
      expiraEn: ahora.add(const Duration(hours: 8)),
    );
  }

  MockTareasRepository repo() {
    return MockTareasRepository(reloj: () => ahora, latencia: Duration.zero);
  }

  group('Listado de tareas y entregas', () {
    test('el alumno solo ve las tareas de su campus', () async {
      final MockTareasRepository repository = repo();

      final List<TareaApiModel> central = await repository.listarTareas(
        sesion: sesion(),
      );
      final List<TareaApiModel> sur = await repository.listarTareas(
        sesion: sesion(idCampus: 2, correo: 'alumno.sur@edu.uaa.mx'),
      );

      expect(central.map((TareaApiModel t) => t.idTarea), contains('TAR-001'));
      expect(
        central.map((TareaApiModel t) => t.idTarea),
        isNot(contains('TAR-005')),
      );
      expect(sur.map((TareaApiModel t) => t.idTarea), contains('TAR-005'));
    });

    test('el alumno ve sus entregas y el docente ve las del grupo', () async {
      final MockTareasRepository repository = repo();
      final UsuarioSesion alumno = sesion();
      final UsuarioSesion docente = sesion(
        rol: 'profesor',
        idUsuario: '2001',
        correo: 'profesor.central@edu.uaa.mx',
      );

      final List<EntregaApiModel> delAlumno = await repository.listarEntregas(
        sesion: alumno,
      );
      final List<EntregaApiModel> delGrupo = await repository.listarEntregas(
        sesion: docente,
      );

      expect(
        delAlumno.map((EntregaApiModel e) => e.idEntrega),
        contains('ENT-002'),
      );
      expect(delGrupo.length, greaterThan(delAlumno.length));
    });
  });

  group('Entrega de tareas', () {
    test('registra una entrega a tiempo y actualiza la tarea', () async {
      final MockTareasRepository repository = repo();
      final UsuarioSesion alumno = sesion();
      final TareaApiModel tarea = (await repository.listarTareas(
        sesion: alumno,
      )).firstWhere((TareaApiModel item) => item.idTarea == 'TAR-001');

      final EntregaApiModel entrega = await repository.entregarTarea(
        sesion: alumno,
        tarea: tarea,
        archivoUrl: 'https://demo.uaa.mx/entrega.pdf',
        contenidoTexto: 'contenido de prueba',
      );

      expect(entrega.estadoPuntualidad, EstadoPuntualidad.aTiempo);
      expect(entrega.hashSha256.length, 64);
      expect(entrega.esDemo, isTrue);
      final TareaApiModel actualizada = (await repository.listarTareas(
        sesion: alumno,
      )).firstWhere((TareaApiModel item) => item.idTarea == 'TAR-001');
      expect(actualizada.estado, EstadoTarea.entregada);
      expect(actualizada.idEntrega, entrega.idEntrega);
    });

    test('marca como tardia una entrega despues de la fecha limite', () async {
      final MockTareasRepository repository = repo();
      final UsuarioSesion alumno = sesion();
      final TareaApiModel vencida = (await repository.listarTareas(
        sesion: alumno,
      )).firstWhere((TareaApiModel item) => item.idTarea == 'TAR-004');

      final EntregaApiModel entrega = await repository.entregarTarea(
        sesion: alumno,
        tarea: vencida,
        archivoUrl: 'https://demo.uaa.mx/tardia.pdf',
        contenidoTexto: '',
      );

      expect(entrega.estadoPuntualidad, EstadoPuntualidad.tardia);
    });

    test('rechaza una entrega duplicada o sin contenido', () async {
      final MockTareasRepository repository = repo();
      final UsuarioSesion alumno = sesion();
      final TareaApiModel tarea = (await repository.listarTareas(
        sesion: alumno,
      )).firstWhere((TareaApiModel item) => item.idTarea == 'TAR-001');

      await expectLater(
        repository.entregarTarea(
          sesion: alumno,
          tarea: tarea,
          archivoUrl: '',
          contenidoTexto: '',
        ),
        throwsA(isA<TareasException>()),
      );

      await repository.entregarTarea(
        sesion: alumno,
        tarea: tarea,
        archivoUrl: '',
        contenidoTexto: 'texto valido',
      );
      await expectLater(
        repository.entregarTarea(
          sesion: alumno,
          tarea: tarea,
          archivoUrl: '',
          contenidoTexto: 'otra entrega',
        ),
        throwsA(isA<TareasException>()),
      );
    });

    test(
      'solo el alumno puede entregar y solo el docente puede calificar',
      () async {
        final MockTareasRepository repository = repo();
        final UsuarioSesion alumno = sesion();
        final UsuarioSesion docente = sesion(
          rol: 'profesor',
          idUsuario: '2001',
          correo: 'profesor.central@edu.uaa.mx',
        );
        final TareaApiModel tarea = (await repository.listarTareas(
          sesion: alumno,
        )).firstWhere((TareaApiModel item) => item.idTarea == 'TAR-001');

        await expectLater(
          repository.entregarTarea(
            sesion: docente,
            tarea: tarea,
            archivoUrl: 'https://demo.uaa.mx/entrega.pdf',
            contenidoTexto: '',
          ),
          throwsA(isA<TareasException>()),
        );
        await expectLater(
          repository.calificarEntrega(
            sesion: alumno,
            idTarea: 'TAR-002',
            calificacion: 9,
            retroalimentacion: 'Bien',
          ),
          throwsA(isA<TareasException>()),
        );
      },
    );
  });

  group('Persistencia compartida entre roles', () {
    test(
      'una tarea publicada por docente y entregada por alumno se conserva',
      () async {
        final MockTareasRepository repository = repo();
        final UsuarioSesion docente = sesion(
          rol: 'profesor',
          idUsuario: '2001',
          correo: 'profesor.central@edu.uaa.mx',
        );
        final UsuarioSesion alumno = sesion();

        final TareaApiModel publicada = await repository.crearTarea(
          sesion: docente,
          borrador: TareaDraft(
            materiaClave: 'ISC-601',
            materiaNombre: 'Bases de Datos Distribuidas',
            titulo: 'Tarea compartida',
            descripcion: 'Debe sobrevivir al cambio de usuario.',
            fechaLimite: ahora.add(const Duration(days: 3)),
            ponderacion: 20,
            idCampus: 1,
          ),
        );

        final List<TareaApiModel> tareasAlumno = await repository.listarTareas(
          sesion: alumno,
        );
        expect(tareasAlumno.first.idTarea, publicada.idTarea);
        final TareaApiModel tareaAlumno = tareasAlumno.firstWhere(
          (TareaApiModel item) => item.idTarea == publicada.idTarea,
        );
        final EntregaApiModel entrega = await repository.entregarTarea(
          sesion: alumno,
          tarea: tareaAlumno,
          archivoUrl: 'https://demo.uaa.mx/compartida.pdf',
          contenidoTexto: '',
        );

        final List<EntregaApiModel> entregasDocente = await repository
            .listarEntregas(sesion: docente, idTarea: publicada.idTarea);
        expect(
          entregasDocente.map((EntregaApiModel item) => item.idEntrega),
          contains(entrega.idEntrega),
        );

        await repository.calificarEntrega(
          sesion: docente,
          idTarea: publicada.idTarea,
          calificacion: 9.0,
          retroalimentacion: 'Entrega revisada.',
        );
        final TareaApiModel calificada =
            (await repository.listarTareas(sesion: alumno)).firstWhere(
              (TareaApiModel item) => item.idTarea == publicada.idTarea,
            );
        expect(calificada.estado, EstadoTarea.calificada);
        expect(calificada.calificacion, 9.0);
      },
    );
  });

  group('Publicacion y calificacion docente', () {
    test('el docente publica una tarea y aparece en el listado', () async {
      final MockTareasRepository repository = repo();
      final UsuarioSesion docente = sesion(
        rol: 'profesor',
        idUsuario: '2001',
        correo: 'profesor.central@edu.uaa.mx',
      );

      final TareaApiModel creada = await repository.crearTarea(
        sesion: docente,
        borrador: TareaDraft(
          materiaClave: 'ISC-601',
          materiaNombre: 'Bases de Datos Distribuidas',
          titulo: 'Nueva practica',
          descripcion: 'Descripcion de la practica',
          fechaLimite: ahora.add(const Duration(days: 3)),
          ponderacion: 15,
          idCampus: 1,
        ),
      );

      final List<TareaApiModel> tareas = await repository.listarTareas(
        sesion: docente,
      );
      expect(tareas.first.idTarea, creada.idTarea);
      expect(
        tareas.map((TareaApiModel t) => t.idTarea),
        contains(creada.idTarea),
      );
      expect(creada.estado, EstadoTarea.pendiente);
    });

    test('el alumno no puede publicar tareas', () async {
      final MockTareasRepository repository = repo();

      await expectLater(
        repository.crearTarea(
          sesion: sesion(),
          borrador: TareaDraft(
            materiaClave: 'ISC-601',
            materiaNombre: 'Bases de Datos',
            titulo: 'Intento',
            descripcion: '',
            fechaLimite: ahora.add(const Duration(days: 1)),
            ponderacion: 10,
            idCampus: 1,
          ),
        ),
        throwsA(isA<TareasException>()),
      );
    });

    test('rechaza calificaciones fuera del rango 0-10', () async {
      final MockTareasRepository repository = repo();
      final UsuarioSesion docente = sesion(
        rol: 'profesor',
        idUsuario: '2001',
        correo: 'profesor.central@edu.uaa.mx',
      );

      await expectLater(
        repository.calificarEntrega(
          sesion: docente,
          idTarea: 'TAR-002',
          calificacion: 10.5,
          retroalimentacion: 'Invalida',
        ),
        throwsA(isA<TareasException>()),
      );
    });

    test(
      'el docente califica y actualiza el resumen de calificaciones',
      () async {
        final MockTareasRepository repository = repo();
        final UsuarioSesion docente = sesion(
          rol: 'profesor',
          idUsuario: '2001',
          correo: 'profesor.central@edu.uaa.mx',
        );

        final TareaApiModel calificada = await repository.calificarEntrega(
          sesion: docente,
          idTarea: 'TAR-002',
          calificacion: 9.5,
          retroalimentacion: 'Excelente arquitectura.',
        );

        expect(calificada.estado, EstadoTarea.calificada);
        expect(calificada.calificacion, 9.5);
        final List<CalificacionApiModel> calificaciones = await repository
            .listarCalificaciones(sesion: docente, periodo: '2026-2');
        final CalificacionApiModel isc605 = calificaciones.firstWhere(
          (CalificacionApiModel item) => item.materiaClave == 'ISC-605',
        );
        expect(isc605.valor, 9.5);
        expect(isc605.retroalimentacion, 'Excelente arquitectura.');
      },
    );
  });
}
