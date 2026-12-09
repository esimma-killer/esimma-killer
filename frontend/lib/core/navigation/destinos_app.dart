// Destinos internos de Aula Virtual a los que puede apuntar una accion del portal
enum DestinoAula {
  inicio,
  cursos,
  tareas,
  tareasPublicar,
  tareasRevisar,
  inscripciones,
  finanzas,
  horario,
  kardex,
  analitica,
  perfil,
  siima,
}

// Etiquetas legibles usadas en titulos, dialogos y accesos rapidos
extension DestinoAulaEtiqueta on DestinoAula {
  String get etiqueta {
    switch (this) {
      case DestinoAula.inicio:
        return 'Inicio';
      case DestinoAula.cursos:
        return 'Cursos';
      case DestinoAula.tareas:
        return 'Tareas';
      case DestinoAula.tareasPublicar:
        return 'Publicar tarea';
      case DestinoAula.tareasRevisar:
        return 'Revisar entregas';
      case DestinoAula.inscripciones:
        return 'Inscripciones';
      case DestinoAula.finanzas:
        return 'Finanzas';
      case DestinoAula.horario:
        return 'Horario';
      case DestinoAula.kardex:
        return 'Kardex';
      case DestinoAula.analitica:
        return 'Analitica';
      case DestinoAula.perfil:
        return 'Perfil';
      case DestinoAula.siima:
        return 'E-SIIMA';
    }
  }

  // Indica si el destino vive dentro del shell de Aula Virtual
  bool get esAulaVirtual => this != DestinoAula.siima;
}

// Resuelve etiquetas del portal a destinos reales para evitar abrir Inicio por error
class NavegacionPortal {
  const NavegacionPortal._();

  // Biblioteca institucional real de la UAA
  static const String urlBiblioteca = 'https://biblioteca.uaa.mx/';

  // Enlaces externos oficiales que el portal puede abrir en el navegador
  static const Map<String, String> _enlacesExternos = <String, String>{
    'biblioteca': urlBiblioteca,
    'biblioteca digital': urlBiblioteca,
    'biblioteca digital y bases cientificas': urlBiblioteca,
    'acervo digital': urlBiblioteca,
  };

  // Devuelve la URL externa cuando la accion debe salir de la aplicacion
  static String? enlaceExternoPara(String accion) {
    final String clave = normalizar(accion);
    for (final MapEntry<String, String> entry in _enlacesExternos.entries) {
      if (clave.contains(entry.key)) {
        return entry.value;
      }
    }
    return null;
  }

  // Traduce una accion visible del portal a un destino interno concreto
  static DestinoAula? destinoParaAccion(String accion) {
    final String clave = normalizar(accion);

    if (clave == 'e-siima' || clave.contains('e-siima')) {
      return DestinoAula.siima;
    }
    if (clave.contains('inscrip')) {
      return DestinoAula.inscripciones;
    }
    if (clave.contains('pagar') ||
        clave.contains('pago') ||
        clave.contains('colegiatura') ||
        clave.contains('finanzas') ||
        clave.contains('adeudo') ||
        clave.contains('estado de cuenta')) {
      return DestinoAula.finanzas;
    }
    if (clave.contains('publicar tarea')) {
      return DestinoAula.tareasPublicar;
    }
    if (clave.contains('revisar entrega') ||
        clave.contains('entrega recibida') ||
        clave.contains('lista de grupo') ||
        clave.contains('asistencia')) {
      return DestinoAula.tareasRevisar;
    }
    if (clave.contains('kardex') ||
        clave.contains('calificacion') ||
        clave.contains('acta')) {
      if (clave.contains('capturar') ||
          clave.contains('acta') ||
          clave.contains('grupo')) {
        return DestinoAula.tareasRevisar;
      }
      return DestinoAula.kardex;
    }
    if (clave.contains('material de clase') || clave.contains('material')) {
      return DestinoAula.cursos;
    }
    if (clave.contains('horario') || clave.contains('clase')) {
      return DestinoAula.horario;
    }
    if (clave.contains('subir tarea') ||
        clave.contains('entrega de tarea') ||
        clave.contains('tarea')) {
      return DestinoAula.tareas;
    }
    if (clave.contains('aula virtual') || clave == 'aula') {
      return DestinoAula.inicio;
    }
    if (clave.contains('aviso')) {
      return DestinoAula.inicio;
    }
    if (clave.contains('analitica') || clave.contains('indicador')) {
      return DestinoAula.analitica;
    }
    if (clave.contains('perfil')) {
      return DestinoAula.perfil;
    }
    if (clave.contains('curso') || clave.contains('materia')) {
      return DestinoAula.cursos;
    }
    return null;
  }

  // Indica si la accion corresponde a un modulo que aun no existe
  static bool esProximamente(String accion) {
    return destinoParaAccion(accion) == null &&
        enlaceExternoPara(accion) == null;
  }

  // Normaliza texto para comparaciones tolerantes a acentos y mayusculas
  static String normalizar(String valor) {
    return valor
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n')
        .trim();
  }
}
