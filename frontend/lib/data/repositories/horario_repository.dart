import '../../domain/entities/usuario_sesion.dart';
import '../repositories/api_portal_repository.dart';

// Dia de la semana usado por el horario semanal
enum DiaHorario { lunes, martes, miercoles, jueves, viernes }

// Etiqueta visible de cada dia
extension DiaHorarioEtiqueta on DiaHorario {
  String get etiqueta {
    switch (this) {
      case DiaHorario.lunes:
        return 'Lunes';
      case DiaHorario.martes:
        return 'Martes';
      case DiaHorario.miercoles:
        return 'Miercoles';
      case DiaHorario.jueves:
        return 'Jueves';
      case DiaHorario.viernes:
        return 'Viernes';
    }
  }
}

// Bloque de una materia dentro del horario semanal
class BloqueHorario {
  final String materiaClave;
  final String materiaNombre;
  final DiaHorario dia;
  final String horaInicio;
  final String horaFin;
  final String aula;
  final String docente;
  final int idCampus;

  const BloqueHorario({
    required this.materiaClave,
    required this.materiaNombre,
    required this.dia,
    required this.horaInicio,
    required this.horaFin,
    required this.aula,
    required this.docente,
    required this.idCampus,
  });

  // Texto corto del rango horario
  String get rangoHorario => '$horaInicio - $horaFin';
}

// Genera un horario de referencia consistente a partir de la carga academica
class HorarioRepository {
  const HorarioRepository._();

  static const List<String> _horasInicio = <String>[
    '07:00',
    '09:00',
    '11:00',
    '13:00',
    '15:00',
    '17:00',
  ];
  static const List<String> _horasFin = <String>[
    '08:40',
    '10:40',
    '12:40',
    '14:40',
    '16:40',
    '18:40',
  ];

  // Construye el horario semanal a partir de los bloques devueltos por el backend
  static List<BloqueHorario> desdeJson(List<Map<String, dynamic>> items) {
    final List<BloqueHorario> bloques = <BloqueHorario>[];
    for (final Map<String, dynamic> item in items) {
      final String diaRaw = (item['dia'] ?? '').toString().toUpperCase();
      final DiaHorario? dia = switch (diaRaw) {
        'LUNES' => DiaHorario.lunes,
        'MARTES' => DiaHorario.martes,
        'MIERCOLES' || 'MIÉRCOLES' => DiaHorario.miercoles,
        'JUEVES' => DiaHorario.jueves,
        'VIERNES' => DiaHorario.viernes,
        _ => null,
      };
      if (dia == null) {
        continue;
      }
      bloques.add(
        BloqueHorario(
          materiaClave: (item['materia_clave'] ?? '').toString(),
          materiaNombre: (item['materia_nombre'] ?? '').toString(),
          dia: dia,
          horaInicio: (item['hora_inicio'] ?? '').toString(),
          horaFin: (item['hora_fin'] ?? '').toString(),
          aula: (item['aula'] ?? '').toString(),
          docente: (item['docente'] ?? '').toString(),
          idCampus: (item['id_campus'] as num?)?.toInt() ?? 1,
        ),
      );
    }
    return bloques;
  }

  // Construye el horario semanal a partir de las materias del campus de la sesion
  static List<BloqueHorario> obtenerHorario({
    required List<MateriaApiModel> materias,
    required UsuarioSesion sesion,
  }) {
    final List<MateriaApiModel> delCampus = materias
        .where(
          (MateriaApiModel materia) =>
              sesion.idCampus == null || materia.idCampus == sesion.idCampus,
        )
        .toList(growable: false);

    final List<BloqueHorario> bloques = <BloqueHorario>[];
    for (int i = 0; i < delCampus.length; i++) {
      final MateriaApiModel materia = delCampus[i];
      final int diaIndex = i % DiaHorario.values.length;
      final int slot = (i ~/ DiaHorario.values.length) % _horasInicio.length;
      bloques.add(
        BloqueHorario(
          materiaClave: materia.clave,
          materiaNombre: materia.nombre,
          dia: DiaHorario.values[diaIndex],
          horaInicio: _horasInicio[slot],
          horaFin: _horasFin[slot],
          aula: 'Aula ${100 + (materia.clave.hashCode.abs() % 40)}',
          docente: 'Docente del grupo',
          idCampus: materia.idCampus,
        ),
      );
    }
    return bloques;
  }
}
