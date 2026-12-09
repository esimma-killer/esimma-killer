// Entidad de dominio que representa una sesion autenticada en LumenUAA
class UsuarioSesion {
  final String? idUsuario;
  final String? matricula;
  final String? nombreCompleto;
  final String correoInstitucional;
  final String rolBackend;
  final int? idCampus;
  final String token;
  final String? refreshToken;
  final DateTime expiraEn;

  const UsuarioSesion({
    this.idUsuario,
    this.matricula,
    this.nombreCompleto,
    required this.correoInstitucional,
    required this.rolBackend,
    required this.idCampus,
    required this.token,
    this.refreshToken,
    required this.expiraEn,
  });

  // Nombre visible del usuario, con respaldo legible a partir del correo
  String get nombreVisible {
    final String nombre = nombreCompleto?.trim() ?? '';
    if (nombre.isNotEmpty) {
      return nombre;
    }
    final String local = correoInstitucional.split('@').first.trim();
    if (local.isEmpty) {
      return rolEtiqueta;
    }
    final RegExpMatch? alumno = RegExp(r'^al(\d+)$').firstMatch(local);
    if (alumno != null) {
      return 'Alumno ${alumno.group(1)}';
    }
    final List<String> partes = local
        .split(RegExp(r'[._-]+'))
        .where((String parte) => parte.trim().isNotEmpty)
        .toList(growable: false);
    if (partes.isEmpty) {
      return rolEtiqueta;
    }
    return partes
        .map(
          (String parte) => parte.isEmpty
              ? parte
              : '${parte.substring(0, 1).toUpperCase()}${parte.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  // Devuelve una copia de la sesion actualizando tokens tras una renovacion JWT
  UsuarioSesion copiarConTokens({
    required String nuevoToken,
    String? nuevoRefreshToken,
    DateTime? nuevaExpiracion,
  }) {
    return UsuarioSesion(
      idUsuario: idUsuario,
      matricula: matricula,
      nombreCompleto: nombreCompleto,
      correoInstitucional: correoInstitucional,
      rolBackend: rolBackend,
      idCampus: idCampus,
      token: nuevoToken,
      refreshToken: nuevoRefreshToken ?? refreshToken,
      expiraEn: nuevaExpiracion ?? expiraEn,
    );
  }

  // Devuelve una copia de la sesion con el nombre visible actualizado
  UsuarioSesion copiarConNombre(String nuevoNombre) {
    return UsuarioSesion(
      idUsuario: idUsuario,
      matricula: matricula,
      nombreCompleto: nuevoNombre,
      correoInstitucional: correoInstitucional,
      rolBackend: rolBackend,
      idCampus: idCampus,
      token: token,
      refreshToken: refreshToken,
      expiraEn: expiraEn,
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
      case 'administrativo':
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
