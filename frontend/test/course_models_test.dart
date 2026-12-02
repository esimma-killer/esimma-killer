import 'package:esimma_frontend/data/repositories/api_portal_repository.dart';
import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Modelos tipados de API (MateriaApiModel, InscripcionApiModel y AvisoApiModel)', () {
    test('MateriaApiModel.fromJson parsea todos los campos de MateriaResponse', () {
      final MateriaApiModel materia = MateriaApiModel.fromJson(
        <String, dynamic>{
          'clave': 'ISC-601',
          'nombre': 'Sistemas Distribuidos',
          'creditos': 8,
          'id_campus': 1,
          'campus_nombre': 'Campus Central',
          'periodo_semestral': '2026-2',
          'cupo_maximo': 30,
          'cupo_actual': 18,
          'lugares_disponibles': 12,
          'tiene_cupo_disponible': true,
          'prerrequisitos': <String>['ISC-401', 'ISC-502'],
        },
      );

      expect(materia.clave, 'ISC-601');
      expect(materia.nombre, 'Sistemas Distribuidos');
      expect(materia.creditos, 8);
      expect(materia.idCampus, 1);
      expect(materia.campusNombre, 'Campus Central');
      expect(materia.periodoSemestral, '2026-2');
      expect(materia.cupoMaximo, 30);
      expect(materia.cupoActual, 18);
      expect(materia.lugaresDisponibles, 12);
      expect(materia.cupoDisponible, 12);
      expect(materia.tieneCupoDisponible, isTrue);
      expect(materia.prerrequisitos, <String>['ISC-401', 'ISC-502']);
      expect(materia.porcentajeDisponibilidad, closeTo(0.4, 0.001));
      expect(materia.porcentajeOcupacion, closeTo(0.6, 0.001));
    });

    test('MateriaApiModel.fromJson tolera formato legado con cupo_disponible y sin campus_nombre', () {
      final MateriaApiModel materia = MateriaApiModel.fromJson(
        <String, dynamic>{
          'clave': 'AUT-204',
          'nombre': 'Sistemas Embebidos',
          'creditos': 6,
          'id_campus': 2,
          'periodo_semestral': '2026-2',
          'cupo_maximo': 25,
          'cupo_disponible': 0,
        },
      );

      expect(materia.campusNombre, 'Campus Sur');
      expect(materia.lugaresDisponibles, 0);
      expect(materia.cupoActual, 25);
      expect(materia.tieneCupoDisponible, isFalse);
      expect(materia.prerrequisitos, isEmpty);

      final MateriaApiModel centralCorto = MateriaApiModel.fromJson(
        <String, dynamic>{
          'clave': 'ISC-601',
          'nombre': 'Bases de Datos Distribuidas',
          'creditos': 8,
          'id_campus': 1,
          'campus_nombre': 'CENTRAL',
          'periodo_semestral': '2026-2',
          'cupo_maximo': 30,
          'lugares_disponibles': 30,
        },
      );
      expect(centralCorto.campusNombre, 'Campus Central');
    });

    test('InscripcionApiModel.fromJson parsea todos los campos de InscripcionResponse', () {
      final InscripcionApiModel confirmada = InscripcionApiModel.fromJson(
        <String, dynamic>{
          'folio': 'INS-2026-001',
          'alumno_matricula': 'ID345678',
          'alumno_nombre': 'Gael Emiliano Nefarole',
          'materia_clave': 'ISC-601',
          'materia_nombre': 'Sistemas Distribuidos',
          'id_campus': 1,
          'periodo': '2026-2',
          'fecha_inscripcion': '2026-08-12T10:30:00',
          'estado': 'CONFIRMADA',
          'cupo_restante': 11,
        },
      );

      expect(confirmada.folio, 'INS-2026-001');
      expect(confirmada.alumnoMatricula, 'ID345678');
      expect(confirmada.alumnoNombre, 'Gael Emiliano Nefarole');
      expect(confirmada.materiaClave, 'ISC-601');
      expect(confirmada.materiaNombre, 'Sistemas Distribuidos');
      expect(confirmada.idCampus, 1);
      expect(confirmada.periodo, '2026-2');
      expect(confirmada.fechaInscripcion, '2026-08-12T10:30:00');
      expect(confirmada.estado, 'CONFIRMADA');
      expect(confirmada.cupoRestante, 11);
      expect(confirmada.estaActiva, isTrue);

      final InscripcionApiModel cancelada = InscripcionApiModel.fromJson(
        <String, dynamic>{
          'folio': 'INS-2026-002',
          'alumno_matricula': 'ID111111',
          'alumno_nombre': 'Alumno Baja',
          'materia_clave': 'ISC-601',
          'materia_nombre': 'Sistemas Distribuidos',
          'id_campus': 1,
          'periodo': '2026-2',
          'fecha_inscripcion': '2026-08-13T09:00:00',
          'estado': 'CANCELADA',
        },
      );
      expect(cancelada.estaActiva, isFalse);
      expect(cancelada.cupoRestante, isNull);
    });

    test('AvisoApiModel.extraerDesdeInformacion prioriza el campus y respeta limite', () {
      final Map<String, dynamic> payload = <String, dynamic>{
        'avisos': <Map<String, dynamic>>[
          <String, dynamic>{
            'id_aviso': 'A1',
            'titulo': 'Aviso Central 1',
            'resumen': 'Resumen 1',
            'id_campus': 1,
            'fecha_publicacion': '2026-11-14',
          },
          <String, dynamic>{
            'id_aviso': 'A2',
            'titulo': 'Aviso Sur 1',
            'resumen': 'Resumen 2',
            'id_campus': 2,
            'fecha_publicacion': '2026-11-15',
          },
          <String, dynamic>{
            'id_aviso': 'A3',
            'titulo': 'Aviso Sur 2',
            'resumen': 'Resumen 3',
            'id_campus': 2,
            'fecha_publicacion': '2026-11-16',
          },
          <String, dynamic>{
            'id_aviso': 'A4',
            'titulo': 'Aviso Central 2',
            'resumen': 'Resumen 4',
            'id_campus': 1,
            'fecha_publicacion': '2026-11-17',
          },
        ],
      };

      final List<AvisoApiModel> avisosSur =
          AvisoApiModel.extraerDesdeInformacion(
            payload,
            idCampus: 2,
            limite: 3,
          );
      expect(avisosSur, hasLength(3));
      expect(avisosSur[0].idAviso, 'A2');
      expect(avisosSur[1].idAviso, 'A3');
      expect(avisosSur[2].idAviso, 'A1');

      final InformacionDashboardApiModel resumenInfo =
          InformacionDashboardApiModel.fromPayload(
            <String, dynamic>{
              'periodo_actual': '2026-2',
              'avisos': payload['avisos'],
              'calendario_escolar': <Map<String, dynamic>>[
                <String, dynamic>{
                  'evento': 'Fin de Cursos',
                  'fecha': '2026-12-11',
                },
              ],
            },
            idCampus: 1,
          );
      expect(resumenInfo.periodoActual, '2026-2');
      expect(resumenInfo.eventosCalendario, hasLength(1));
      expect(resumenInfo.eventosCalendario.first.fecha?.day, 11);
    });
  });

  group('CursoHelpers: filtros, participantes y metricas del dashboard', () {
    const List<MateriaApiModel> materiasDemo = <MateriaApiModel>[
      MateriaApiModel(
        clave: 'ISC-601',
        nombre: 'Sistemas Distribuidos',
        creditos: 8,
        idCampus: 1,
        campusNombre: 'Campus Central',
        periodoSemestral: '2026-2',
        cupoMaximo: 30,
        cupoActual: 18,
        lugaresDisponibles: 12,
        tieneCupoDisponible: true,
        prerrequisitos: <String>['ISC-401'],
      ),
      MateriaApiModel(
        clave: 'ISC-602',
        nombre: 'Bases de Datos Avanzadas',
        creditos: 8,
        idCampus: 1,
        campusNombre: 'Campus Central',
        periodoSemestral: '2026-2',
        cupoMaximo: 30,
        cupoActual: 30,
        lugaresDisponibles: 0,
        tieneCupoDisponible: false,
      ),
      MateriaApiModel(
        clave: 'AUT-301',
        nombre: 'Control Automotriz',
        creditos: 6,
        idCampus: 2,
        campusNombre: 'Campus Sur',
        periodoSemestral: '2026-2',
        cupoMaximo: 25,
        cupoActual: 10,
        lugaresDisponibles: 15,
        tieneCupoDisponible: true,
      ),
    ];

    const List<InscripcionApiModel> inscripcionesDemo = <InscripcionApiModel>[
      InscripcionApiModel(
        folio: 'INS-1',
        alumnoMatricula: 'ID123456',
        alumnoNombre: 'Alumno Uno',
        materiaClave: 'ISC-601',
        materiaNombre: 'Sistemas Distribuidos',
        idCampus: 1,
        periodo: '2026-2',
        fechaInscripcion: '2026-08-12',
        estado: 'CONFIRMADA',
      ),
      InscripcionApiModel(
        folio: 'INS-2',
        alumnoMatricula: 'ID654321',
        alumnoNombre: 'Alumno Dos',
        materiaClave: 'ISC-601',
        materiaNombre: 'Sistemas Distribuidos',
        idCampus: 1,
        periodo: '2026-2',
        fechaInscripcion: '2026-08-12',
        estado: 'CONFIRMADA',
      ),
      InscripcionApiModel(
        folio: 'INS-3',
        alumnoMatricula: 'ID123456',
        alumnoNombre: 'Alumno Uno Duplicado',
        materiaClave: 'ISC-601',
        materiaNombre: 'Sistemas Distribuidos',
        idCampus: 1,
        periodo: '2026-2',
        fechaInscripcion: '2026-08-13',
        estado: 'CONFIRMADA',
      ),
      InscripcionApiModel(
        folio: 'INS-4',
        alumnoMatricula: 'ID999999',
        alumnoNombre: 'Alumno Baja',
        materiaClave: 'ISC-601',
        materiaNombre: 'Sistemas Distribuidos',
        idCampus: 1,
        periodo: '2026-2',
        fechaInscripcion: '2026-08-13',
        estado: 'CANCELADA',
      ),
      InscripcionApiModel(
        folio: 'INS-5',
        alumnoMatricula: 'ID777777',
        alumnoNombre: 'Alumno Sur',
        materiaClave: 'AUT-301',
        materiaNombre: 'Control Automotriz',
        idCampus: 2,
        periodo: '2026-2',
        fechaInscripcion: '2026-08-12',
        estado: 'CONFIRMADA',
      ),
    ];

    test('Filtra materias por texto en clave o nombre sin distinguir mayusculas', () {
      final List<MateriaApiModel> porClave = CursoHelpers.filtrarMaterias(
        materias: materiasDemo,
        consulta: ' isc-602 ',
      );
      expect(porClave.map((MateriaApiModel m) => m.clave), <String>['ISC-602']);

      final List<MateriaApiModel> porNombre = CursoHelpers.filtrarMaterias(
        materias: materiasDemo,
        consulta: 'distribuidos',
      );
      expect(porNombre.map((MateriaApiModel m) => m.clave), <String>[
        'ISC-601',
      ]);
    });

    test('Filtra materias por disponibilidad de cupo y por campus del usuario', () {
      final List<MateriaApiModel> conCupo = CursoHelpers.filtrarMaterias(
        materias: materiasDemo,
        filtro: FiltroCursos.conCupo,
      );
      expect(conCupo.map((MateriaApiModel m) => m.clave), <String>[
        'ISC-601',
        'AUT-301',
      ]);

      final List<MateriaApiModel> miCampus = CursoHelpers.filtrarMaterias(
        materias: materiasDemo,
        filtro: FiltroCursos.miCampus,
        idCampusUsuario: 1,
      );
      expect(miCampus.map((MateriaApiModel m) => m.clave), <String>[
        'ISC-601',
        'ISC-602',
      ]);
    });

    test('Agrupa participantes activos por materia y campus sin duplicar matriculas', () {
      final Map<String, List<InscripcionApiModel>> agrupadoCentral =
          CursoHelpers.agruparParticipantesPorMateria(
            inscripcionesDemo,
            idCampus: 1,
          );
      expect(agrupadoCentral.keys, <String>['ISC-601']);
      expect(agrupadoCentral['ISC-601'], hasLength(2));
      expect(
        agrupadoCentral['ISC-601']!
            .map((InscripcionApiModel i) => i.alumnoMatricula)
            .toList(),
        <String>['ID123456', 'ID654321'],
      );

      final List<InscripcionApiModel> participantesSur =
          CursoHelpers.participantesDeMateria(
            inscripciones: inscripcionesDemo,
            materiaClave: 'AUT-301',
            idCampus: 2,
          );
      expect(participantesSur, hasLength(1));
      expect(participantesSur.first.alumnoNombre, 'Alumno Sur');
    });

    test('Identifica al usuario actual por idUsuario o matricula numerica en correo', () {
      final UsuarioSesion sesionAlumno = UsuarioSesion(
        idUsuario: '1001',
        correoInstitucional: 'al123456@edu.uaa.mx',
        rolBackend: 'estudiante',
        idCampus: 1,
        token: 'jwt',
        expiraEn: DateTime(2026, 12, 5),
      );

      expect(
        CursoHelpers.esUsuarioActual(inscripcionesDemo[0], sesionAlumno),
        isTrue,
      );
      expect(
        CursoHelpers.esUsuarioActual(inscripcionesDemo[1], sesionAlumno),
        isFalse,
      );
    });

    test('Calcula conteos reales del resumen del dashboard para alumno y coordinador', () {
      final UsuarioSesion alumnoCentral = UsuarioSesion(
        idUsuario: '1001',
        correoInstitucional: 'alumno.central@edu.uaa.mx',
        rolBackend: 'estudiante',
        idCampus: 1,
        token: 'jwt',
        expiraEn: DateTime(2026, 12, 5),
      );

      final DashboardResumenDatos resumenAlumno =
          CursoHelpers.calcularResumenDashboard(
            materias: materiasDemo,
            inscripciones: inscripcionesDemo,
            sesion: alumnoCentral,
            desdeCache: false,
            sinConexion: false,
          );
      expect(resumenAlumno.totalMateriasCampus, 2);
      expect(resumenAlumno.totalInscripcionesActivas, 3);
      expect(resumenAlumno.campusYShard, 'Campus Central - Shard 1');
      expect(resumenAlumno.etiquetaConexion, 'En linea');

      final UsuarioSesion coordinador = UsuarioSesion(
        idUsuario: '9001',
        correoInstitucional: 'coordinador@edu.uaa.mx',
        rolBackend: 'coordinador',
        idCampus: null,
        token: 'jwt',
        expiraEn: DateTime(2026, 12, 5),
      );

      final DashboardResumenDatos resumenCoord =
          CursoHelpers.calcularResumenDashboard(
            materias: materiasDemo,
            inscripciones: inscripcionesDemo,
            sesion: coordinador,
            desdeCache: true,
            sinConexion: false,
          );
      expect(resumenCoord.totalMateriasCampus, 3);
      expect(resumenCoord.totalInscripcionesActivas, 4);
      expect(resumenCoord.etiquetaConexion, 'Cache offline');
    });
  });
}
