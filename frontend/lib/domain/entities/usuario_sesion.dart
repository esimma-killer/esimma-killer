// Entidad de dominio que representa una sesion autenticada en LumenUAA
class UsuarioSesion {
  final String? idUsuario;
  final String correoInstitucional;
  final String rolBackend;
  final int? idCampus;
  final String token;
  final String? refreshToken;
  final DateTime expiraEn;
  final String? nombreCompleto;

  const UsuarioSesion({
    this.idUsuario,
    required this.correoInstitucional,
    required this.rolBackend,
    required this.idCampus,
    required this.token,
    this.refreshToken,
    required this.expiraEn,
    this.nombreCompleto,
  });

  // Devuelve una copia de la sesion actualizando tokens tras una renovacion JWT
  UsuarioSesion copiarConTokens({
    required String nuevoToken,
    String? nuevoRefreshToken,
    DateTime? nuevaExpiracion,
  }) {
    return UsuarioSesion(
      idUsuario: idUsuario,
      correoInstitucional: correoInstitucional,
      rolBackend: rolBackend,
      idCampus: idCampus,
      token: nuevoToken,
      refreshToken: nuevoRefreshToken ?? refreshToken,
      expiraEn: nuevaExpiracion ?? expiraEn,
      nombreCompleto: nombreCompleto,
    );
  }

  // Devuelve una copia de la sesion con el nombre visible actualizado
  UsuarioSesion copiarConNombre(String nuevoNombre) {
    return UsuarioSesion(
      idUsuario: idUsuario,
      correoInstitucional: correoInstitucional,
      rolBackend: rolBackend,
      idCampus: idCampus,
      token: token,
      refreshToken: refreshToken,
      expiraEn: expiraEn,
      nombreCompleto: nuevoNombre,
    );
  }

  // Nombre legible para encabezados; usa el correo solo como respaldo
  String get nombreVisible {
    final String nombre = (nombreCompleto ?? '').trim();
    if (nombre.isNotEmpty) {
      return nombre;
    }

    final String local = correoInstitucional.split('@').first.trim();
    final String limpio = local.replaceAll(RegExp(r'[0-9._-]+'), ' ').trim();
    if (limpio.isEmpty) {
      return rolEtiqueta;
    }

    return limpio
        .split(RegExp(r'\s+'))
        .where((String parte) => parte.isNotEmpty)
        .map(
          (String parte) =>
              '${parte[0].toUpperCase()}${parte.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  // Devuelve la etiqueta visible del rol segun el contrato del backend
  String get rolEtiqueta {
    switch (rolBackend) {
      case 'estudiante':
        return 'Alumno';
      case 'profesor':
        return 'Docente';
      case 'coordinador':
        return 'Administrativo';
      default:
        return 'Usuario';
    }
  }

  // Devuelve el nombre legible del campus asignado al usuario
  String get campusEtiqueta {
    switch (idCampus) {
      case 1:
        return 'Campus Central';
      case 2:
        return 'Campus Sur';
      default:
        return 'Sin campus asignado';
    }
  }

  // Nombre legible del campus usado en encabezados y resumenes
  String get campusNombre => campusEtiqueta;

  // Alias compatible con codigo previo; nunca expone detalles tecnicos
  String get campusConShard => campusEtiqueta;

  // Indica si la sesion actual ya supero su fecha de expiracion
  bool estaExpirada([DateTime? referencia]) {
    final DateTime ahora = referencia ?? DateTime.now();
    return !expiraEn.isAfter(ahora);
  }
}
