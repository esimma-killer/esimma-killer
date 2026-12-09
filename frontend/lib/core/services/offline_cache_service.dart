import 'dart:convert';

import 'package:flutter/services.dart';

import 'session_storage.dart';

// Registro individual almacenado en cache local con marca temporal
class RegistroCache {
  final Object? datos;
  final DateTime guardadoEn;

  const RegistroCache({required this.datos, required this.guardadoEn});
}

// Servicio de cache local fuera de linea respaldado por SharedPreferences
class OfflineCacheService {
  static const String prefijoCache = 'offline_cache_';
  static const Duration ttlPredeterminado = Duration(hours: 24);

  final SecureKeyValueStore _store;
  final DateTime Function() _reloj;
  final Duration ttlMaximo;

  OfflineCacheService({
    SecureKeyValueStore? store,
    DateTime Function()? reloj,
    this.ttlMaximo = ttlPredeterminado,
  }) : _store = store ?? const SharedPreferencesKeyValueStore(),
       _reloj = reloj ?? DateTime.now;

  // Guarda una respuesta JSON junto con su fecha de actualizacion
  Future<void> guardarJson(String clave, Object? datos) async {
    try {
      final String payload = jsonEncode(<String, Object?>{
        'guardado_en': _reloj().toIso8601String(),
        'datos': datos,
      });
      await _store.write(key: '$prefijoCache$clave', value: payload);
    } on MissingPluginException {
      // Ignora falta de plugin nativo en pruebas sin canal registrado
    } on PlatformException {
      // Evita fallos no controlados si el almacenamiento local no responde
    }
  }

  // Recupera una entrada JSON previamente guardada en cache
  Future<RegistroCache?> leerJson(String clave) async {
    try {
      final String? raw = await _store.read(key: '$prefijoCache$clave');
      if (raw == null || raw.isEmpty) {
        return null;
      }

      final Object? decodificado = jsonDecode(raw);
      if (decodificado is! Map<String, dynamic>) {
        return null;
      }

      final String? fechaRaw = decodificado['guardado_en'] as String?;
      final DateTime? guardadoEn = fechaRaw == null
          ? null
          : DateTime.tryParse(fechaRaw);
      if (guardadoEn == null) {
        return null;
      }

      // Descarta entradas vencidas para no mostrar datos de sesiones anteriores
      if (!guardadoEn.add(ttlMaximo).isAfter(_reloj())) {
        await eliminarClave(clave);
        return null;
      }

      return RegistroCache(
        datos: decodificado['datos'],
        guardadoEn: guardadoEn,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on FormatException {
      return null;
    }
  }

  // Elimina una clave puntual del cache local
  Future<void> eliminarClave(String clave) async {
    try {
      await _store.delete(key: '$prefijoCache$clave');
    } on MissingPluginException {
      // Ignora falta de plugin nativo en pruebas sin canal registrado
    } on PlatformException {
      // Evita fallos no controlados al limpiar cache
    }
  }

  // Borra todas las entradas de cache para evitar fugas entre usuarios
  Future<void> limpiarTodo() async {
    try {
      final Set<String> claves = await _store.keys();
      for (final String clave in claves) {
        if (clave.startsWith(prefijoCache)) {
          await _store.delete(key: clave);
        }
      }
    } on MissingPluginException {
      // Ignora falta de plugin nativo en pruebas sin canal registrado
    } on PlatformException {
      // Evita fallos no controlados al limpiar cache
    }
  }
}
