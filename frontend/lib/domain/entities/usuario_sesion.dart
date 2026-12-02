// Entidad de dominio que representa una sesion autenticada en LumenUAA
class UsuarioSesion {
  final String? idUsuario;
  final String correoInstitucional;
  final String rolBackend;
  final int? idCampus;
  final String token;
  final String? refreshToken;
  final DateTime expiraEn;

  const UsuarioSesion({
    this.idUsuario,
    required this.correoInstitucional,
    required this.rolBackend,
    required this.idCampus,
    required this.token,
    this.refreshToken,
    required this.expiraEn,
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
    );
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

  // Devuelve el campus con su shard asignado para la vista de sesion activa
  String get campusConShard {
    if (idCampus == 1) {
      return 'Campus Central - Shard 1';
    }
    if (idCampus == 2) {
      return 'Campus Sur - Shard 2';
    }
    return 'Sin campus asignado';
  }

  // Indica si la sesion actual ya supero su fecha de expiracion
  bool estaExpirada([DateTime? referencia]) {
    final DateTime ahora = referencia ?? DateTime.now();
    return !expiraEn.isAfter(ahora);
  }
}
