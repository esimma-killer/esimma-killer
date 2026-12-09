import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/usuario_sesion.dart';

// Contrato minimo de almacenamiento clave-valor para pruebas y produccion
abstract class SecureKeyValueStore {
  Future<void> write({required String key, required String value});
  Future<String?> read({required String key});
  Future<void> delete({required String key});
  Future<Set<String>> keys();
}

// Adaptador por defecto que delega en shared_preferences (compatible con Web, Android, Windows y Linux)
class SharedPreferencesKeyValueStore implements SecureKeyValueStore {
  const SharedPreferencesKeyValueStore();

  @override
  Future<void> write({required String key, required String value}) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  @override
  Future<String?> read({required String key}) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  @override
  Future<void> delete({required String key}) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  @override
  Future<Set<String>> keys() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getKeys();
  }
}

// Servicio encargado de persistir la sesion JWT y la preferencia de tema sin guardar contrasenas
class SessionStorage {
  static const String _keyUserId = 'auth_user_id';
  static const String _keyMatricula = 'auth_matricula';
  static const String _keyNombre = 'auth_nombre';
  static const String _keyEmail = 'auth_email';
  static const String _keyRole = 'auth_role';
  static const String _keyCampus = 'auth_campus';
  static const String _keyToken = 'auth_token';
  static const String _keyRefreshToken = 'auth_refresh_token';
  static const String _keyExpira = 'auth_expira';
  static const String _keyDarkMode = 'pref_dark_mode';

  final SecureKeyValueStore _store;
  final DateTime Function() _reloj;
  bool _ultimaSesionExpiro = false;

  SessionStorage({SecureKeyValueStore? store, DateTime Function()? reloj})
    : _store = store ?? const SharedPreferencesKeyValueStore(),
      _reloj = reloj ?? DateTime.now;

  // Indica si la ultima llamada a restaurarSesion detecto una sesion vencida
  bool get ultimaSesionExpiro => _ultimaSesionExpiro;

  // Guarda la preferencia de modo oscuro para aplicarla automaticamente en futuras sesiones
  Future<void> guardarTemaOscuro(bool isDarkMode) async {
    try {
      await _store.write(
        key: _keyDarkMode,
        value: isDarkMode ? 'true' : 'false',
      );
    } on MissingPluginException {
      // Ignora falta de plugin nativo en pruebas de widget sin canal registrado
    } on PlatformException {
      // Evita fallos no controlados si el almacenamiento local no esta disponible
    }
  }

  // Carga la preferencia guardada de modo oscuro si existe
  Future<bool?> cargarTemaOscuro() async {
    try {
      final String? raw = await _store.read(key: _keyDarkMode);
      if (raw == 'true') {
        return true;
      }
      if (raw == 'false') {
        return false;
      }
      return null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  // Guarda los metadatos y tokens JWT de la sesion vigente sin almacenar la contrasena
  Future<void> guardarSesion(UsuarioSesion sesion) async {
    _ultimaSesionExpiro = false;
    try {
      if (sesion.idUsuario != null && sesion.idUsuario!.isNotEmpty) {
        await _store.write(key: _keyUserId, value: sesion.idUsuario!);
      } else {
        await _store.delete(key: _keyUserId);
      }
      if (sesion.matricula != null && sesion.matricula!.isNotEmpty) {
        await _store.write(key: _keyMatricula, value: sesion.matricula!);
      } else {
        await _store.delete(key: _keyMatricula);
      }
      if (sesion.nombreCompleto != null && sesion.nombreCompleto!.isNotEmpty) {
        await _store.write(key: _keyNombre, value: sesion.nombreCompleto!);
      } else {
        await _store.delete(key: _keyNombre);
      }
      await _store.write(key: _keyEmail, value: sesion.correoInstitucional);
      await _store.write(key: _keyRole, value: sesion.rolBackend);
      if (sesion.idCampus != null) {
        await _store.write(key: _keyCampus, value: sesion.idCampus.toString());
      } else {
        await _store.delete(key: _keyCampus);
      }
      await _store.write(key: _keyToken, value: sesion.token);
      if (sesion.refreshToken != null && sesion.refreshToken!.isNotEmpty) {
        await _store.write(key: _keyRefreshToken, value: sesion.refreshToken!);
      } else {
        await _store.delete(key: _keyRefreshToken);
      }
      await _store.write(
        key: _keyExpira,
        value: sesion.expiraEn.toIso8601String(),
      );
    } on MissingPluginException {
      // Ignora falta de plugin nativo en pruebas de widget sin canal registrado
    } on PlatformException {
      // Evita fallos no controlados si el almacenamiento local no esta disponible
    }
  }

  // Actualiza solo el nombre visible sin tocar tokens ni vigencia
  Future<void> actualizarNombre(String nombre) async {
    final String limpio = nombre.trim();
    try {
      if (limpio.isEmpty) {
        await _store.delete(key: _keyNombre);
      } else {
        await _store.write(key: _keyNombre, value: limpio);
      }
    } on MissingPluginException {
      // Ignora falta de plugin nativo en pruebas sin canal registrado
    } on PlatformException {
      // Evita interrupciones si el almacenamiento local no esta disponible
    }
  }

  // Restaura la sesion guardada o limpia los datos si ya expiro
  Future<UsuarioSesion?> restaurarSesion() async {
    _ultimaSesionExpiro = false;
    try {
      final String? idUsuario = await _store.read(key: _keyUserId);
      final String? matricula = await _store.read(key: _keyMatricula);
      final String? nombre = await _store.read(key: _keyNombre);
      final String? correo = await _store.read(key: _keyEmail);
      final String? rol = await _store.read(key: _keyRole);
      final String? campusRaw = await _store.read(key: _keyCampus);
      final String? token = await _store.read(key: _keyToken);
      final String? refreshToken = await _store.read(key: _keyRefreshToken);
      final String? expiraRaw = await _store.read(key: _keyExpira);

      if (correo == null ||
          rol == null ||
          token == null ||
          expiraRaw == null ||
          correo.isEmpty ||
          rol.isEmpty ||
          token.isEmpty) {
        return null;
      }

      final DateTime? expiraEn = DateTime.tryParse(expiraRaw);
      if (expiraEn == null) {
        await limpiarSesion();
        return null;
      }

      final UsuarioSesion sesion = UsuarioSesion(
        idUsuario: idUsuario,
        matricula: matricula,
        nombreCompleto: nombre,
        correoInstitucional: correo,
        rolBackend: rol,
        idCampus: campusRaw == null || campusRaw.isEmpty
            ? null
            : int.tryParse(campusRaw),
        token: token,
        refreshToken: refreshToken,
        expiraEn: expiraEn,
      );

      if (sesion.estaExpirada(_reloj())) {
        await limpiarSesion();
        _ultimaSesionExpiro = true;
        return null;
      }

      return sesion;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  // Borra las llaves de sesion conservando la preferencia visual del usuario
  Future<void> limpiarSesion() async {
    try {
      await _store.delete(key: _keyUserId);
      await _store.delete(key: _keyMatricula);
      await _store.delete(key: _keyEmail);
      await _store.delete(key: _keyRole);
      await _store.delete(key: _keyCampus);
      await _store.delete(key: _keyToken);
      await _store.delete(key: _keyRefreshToken);
      await _store.delete(key: _keyExpira);
      await _store.delete(key: _keyNombre);
    } on MissingPluginException {
      // Ignora falta de plugin nativo en pruebas sin canal registrado
    } on PlatformException {
      // Evita interrupciones al cerrar sesion si el almacenamiento no responde
    }
  }
}
