import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../domain/exceptions/api_exception.dart';
import '../constants/app_constants.dart';
import '../services/offline_cache_service.dart';

// Resultado tipado de una consulta que puede provenir de la API o del cache offline
class RespuestaApi<T> {
  final T datos;
  final bool desdeCache;
  final DateTime actualizadoEn;

  const RespuestaApi({
    required this.datos,
    required this.desdeCache,
    required this.actualizadoEn,
  });
}

// Cliente HTTP centralizado con inyeccion de Bearer JWT, renovacion en 401 y cache offline
class ApiClient {
  final String baseUrl;
  final http.Client _httpClient;
  final OfflineCacheService _cacheService;
  final Duration timeout;
  final DateTime Function() _reloj;

  // Callbacks configurables para inyectar sesion, renovar token y notificar expiracion
  Future<String?> Function()? tokenProvider;
  Future<int?> Function()? campusIdProvider;
  Future<String?> Function()? onRefreshToken;
  Future<void> Function(String motivo)? onSesionExpirada;
  void Function(ApiException error)? onErrorHttp;

  // Comparte una sola renovacion JWT entre peticiones concurrentes con 401
  Future<String?>? _refreshEnCurso;

  // Estado observable de conectividad para mostrar u ocultar el banner fuera de linea
  final ValueNotifier<bool> modoOfflineNotifier = ValueNotifier<bool>(false);

  // Expone el cache para que el cierre de sesion pueda borrar datos del usuario anterior
  OfflineCacheService get cacheService => _cacheService;

  ApiClient({
    String? baseUrl,
    http.Client? httpClient,
    OfflineCacheService? cacheService,
    this.timeout = const Duration(seconds: 10),
    DateTime Function()? reloj,
    this.tokenProvider,
    this.campusIdProvider,
    this.onRefreshToken,
    this.onSesionExpirada,
  }) : baseUrl = _normalizarBaseUrl(baseUrl ?? AppConstants.apiBaseUrl),
       _httpClient = httpClient ?? http.Client(),
       _cacheService = cacheService ?? OfflineCacheService(),
       _reloj = reloj ?? DateTime.now;

  // Elimina diagonales finales redundantes para construir rutas limpias
  static String _normalizarBaseUrl(String raw) {
    final String limpio = raw.trim();
    if (limpio.endsWith('/')) {
      return limpio.substring(0, limpio.length - 1);
    }
    return limpio;
  }

  // Indica si la ultima operacion de red detecto ausencia de conexion
  bool get estaFueraDeLinea => modoOfflineNotifier.value;

  // Construye la URI final combinando baseUrl, ruta relativa y parametros de consulta
  Uri _construirUri(String ruta, {Map<String, String>? queryParameters}) {
    final String rutaNormalizada = ruta.startsWith('/') ? ruta : '/$ruta';
    final Uri uri = Uri.parse('$baseUrl$rutaNormalizada');
    if (queryParameters == null || queryParameters.isEmpty) {
      return uri;
    }
    return uri.replace(
      queryParameters: <String, String>{
        ...uri.queryParameters,
        ...queryParameters,
      },
    );
  }

  // Construye encabezados estandar inyectando automaticamente Bearer JWT y X-Campus-ID
  Future<Map<String, String>> _construirEncabezados({
    required bool incluirAuth,
    String? tokenExplicito,
    Map<String, String>? extraHeaders,
  }) async {
    final Map<String, String> headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };

    if (incluirAuth) {
      final String? token = tokenExplicito ?? await tokenProvider?.call();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      final int? campusId = await campusIdProvider?.call();
      if (campusId != null) {
        headers['X-Campus-ID'] = campusId.toString();
      }
    }

    if (extraHeaders != null) {
      headers.addAll(extraHeaders);
    }
    return headers;
  }

  // Ejecuta una solicitud GET devolviendo JSON decodificado
  Future<Object?> getJson(
    String ruta, {
    Map<String, String>? queryParameters,
    bool incluirAuth = true,
    String? tokenExplicito,
    bool permitirReintentoRefresh = true,
  }) {
    return _ejecutarSolicitud(
      metodo: 'GET',
      ruta: ruta,
      queryParameters: queryParameters,
      incluirAuth: incluirAuth,
      tokenExplicito: tokenExplicito,
      permitirReintentoRefresh: permitirReintentoRefresh,
    );
  }

  // Ejecuta una solicitud POST enviando cuerpo JSON y devolviendo JSON decodificado
  Future<Object?> postJson(
    String ruta, {
    Map<String, Object?>? body,
    Map<String, String>? queryParameters,
    bool incluirAuth = true,
    String? tokenExplicito,
    bool permitirReintentoRefresh = true,
  }) {
    return _ejecutarSolicitud(
      metodo: 'POST',
      ruta: ruta,
      body: body,
      queryParameters: queryParameters,
      incluirAuth: incluirAuth,
      tokenExplicito: tokenExplicito,
      permitirReintentoRefresh: permitirReintentoRefresh,
    );
  }

  // Ejecuta una consulta GET con respaldo automatico en cache local si no hay conexion
  Future<RespuestaApi<T>> getConCache<T>({
    required String ruta,
    required String claveCache,
    required T Function(Object? json) parser,
    Map<String, String>? queryParameters,
    bool incluirAuth = true,
  }) async {
    try {
      final Object? json = await getJson(
        ruta,
        queryParameters: queryParameters,
        incluirAuth: incluirAuth,
      );
      await _cacheService.guardarJson(claveCache, json);
      return RespuestaApi<T>(
        datos: parser(json),
        desdeCache: false,
        actualizadoEn: _reloj(),
      );
    } on ApiException catch (excepcion) {
      if (!excepcion.esFalloDeRed) {
        rethrow;
      }

      final RegistroCache? respaldo = await _cacheService.leerJson(claveCache);
      if (respaldo != null) {
        modoOfflineNotifier.value = true;
        return RespuestaApi<T>(
          datos: parser(respaldo.datos),
          desdeCache: true,
          actualizadoEn: respaldo.guardadoEn,
        );
      }
      rethrow;
    }
  }

  // Verifica conectividad real consultando el endpoint publico /health
  Future<bool> verificarConectividad() async {
    try {
      await getJson(
        '/health',
        incluirAuth: false,
        permitirReintentoRefresh: false,
      );
      modoOfflineNotifier.value = false;
      return true;
    } on ApiException {
      return false;
    }
  }

  // Comparte una unica renovacion entre todas las peticiones que reciban 401
  Future<String?> _renovarTokenCompartido() {
    final Future<String?>? existente = _refreshEnCurso;
    if (existente != null) {
      return existente;
    }

    late final Future<String?> compartido;
    compartido = _ejecutarRenovacion().whenComplete(() {
      if (identical(_refreshEnCurso, compartido)) {
        _refreshEnCurso = null;
      }
    });
    _refreshEnCurso = compartido;
    return compartido;
  }

  // Ejecuta la renovacion real sin propagar excepciones inesperadas al llamador
  Future<String?> _ejecutarRenovacion() async {
    try {
      return await onRefreshToken?.call();
    } catch (_) {
      return null;
    }
  }

  // Muestra el aviso global solo para errores que requieren atencion del usuario
  void _notificarErrorHttp(ApiException error) {
    if (error.requiereAvisoGlobal) {
      onErrorHttp?.call(error);
    }
  }

  // Ejecuta la peticion HTTP con guardia local de sesion, interceptor 401/refresh y errores
  Future<Object?> _ejecutarSolicitud({
    required String metodo,
    required String ruta,
    Map<String, Object?>? body,
    Map<String, String>? queryParameters,
    required bool incluirAuth,
    String? tokenExplicito,
    required bool permitirReintentoRefresh,
  }) async {
    final Uri uri = _construirUri(ruta, queryParameters: queryParameters);
    final Map<String, String> headers = await _construirEncabezados(
      incluirAuth: incluirAuth,
      tokenExplicito: tokenExplicito,
    );

    // Bloquea en cliente cualquier peticion a rutas privadas si no existe token Bearer activo
    if (incluirAuth && !headers.containsKey('Authorization')) {
      const ApiException sinSesion = ApiException(
        type: ApiErrorType.noAutorizado,
        statusCode: 401,
        message: 'Debes iniciar sesion para acceder a este recurso.',
      );
      if (onSesionExpirada != null) {
        await onSesionExpirada!.call(sinSesion.message);
      }
      throw sinSesion;
    }

    final http.Response response;
    try {
      if (metodo == 'GET') {
        response = await _httpClient
            .get(uri, headers: headers)
            .timeout(timeout);
      } else {
        response = await _httpClient
            .post(
              uri,
              headers: headers,
              body: body == null ? null : jsonEncode(body),
            )
            .timeout(timeout);
      }
    } on TimeoutException {
      modoOfflineNotifier.value = true;
      const ApiException error = ApiException(
        type: ApiErrorType.tiempoAgotado,
        message:
            'El servidor tardo demasiado en responder. Verifica tu conexion e intenta nuevamente.',
      );
      _notificarErrorHttp(error);
      throw error;
    } on http.ClientException {
      modoOfflineNotifier.value = true;
      throw const ApiException(
        type: ApiErrorType.sinConexion,
        message:
            'No hay conexion con el servidor institucional. Revisa tu red o usa el modo fuera de linea.',
      );
    } catch (_) {
      modoOfflineNotifier.value = true;
      throw const ApiException(
        type: ApiErrorType.sinConexion,
        message: 'No fue posible establecer comunicacion con el servidor.',
      );
    }

    // Si el servidor respondio, la conectividad de red esta activa
    modoOfflineNotifier.value = false;

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return _decodificarCuerpo(response.body);
    }

    // Manejo centralizado de 401: intenta renovar token una sola vez antes de cerrar sesion
    if (response.statusCode == 401 &&
        incluirAuth &&
        permitirReintentoRefresh &&
        onRefreshToken != null) {
      final String? nuevoToken = await _renovarTokenCompartido();
      if (nuevoToken != null && nuevoToken.isNotEmpty) {
        return _ejecutarSolicitud(
          metodo: metodo,
          ruta: ruta,
          body: body,
          queryParameters: queryParameters,
          incluirAuth: incluirAuth,
          tokenExplicito: nuevoToken,
          permitirReintentoRefresh: false,
        );
      }
    }

    final ApiException errorMapeado = _mapearErrorHttp(response);
    _notificarErrorHttp(errorMapeado);
    if (errorMapeado.requiereReautenticacion &&
        incluirAuth &&
        onSesionExpirada != null) {
      await onSesionExpirada!.call(errorMapeado.message);
    }
    throw errorMapeado;
  }

  // Decodifica la respuesta JSON tolerando respuestas vacias
  Object? _decodificarCuerpo(String body) {
    if (body.trim().isEmpty) {
      return null;
    }
    try {
      return jsonDecode(body);
    } on FormatException {
      return body;
    }
  }

  // Traduce codigos HTTP 400, 401, 403, 404 y 500+ a mensajes claros para el usuario
  ApiException _mapearErrorHttp(http.Response response) {
    final int status = response.statusCode;
    final Object? payload = _decodificarCuerpo(response.body);
    final String? detalle = _extraerMensajeError(payload);
    final String? codigo = payload is Map<String, dynamic>
        ? payload['error'] as String?
        : null;

    switch (status) {
      case 400:
      case 422:
        return ApiException(
          type: ApiErrorType.validacion,
          statusCode: status,
          codigoBackend: codigo,
          message:
              detalle ??
              'Los datos enviados no cumplen con las validaciones del sistema.',
        );
      case 401:
        return ApiException(
          type: ApiErrorType.noAutorizado,
          statusCode: status,
          codigoBackend: codigo,
          message:
              detalle ??
              'Tu sesion expiro o no es valida. Inicia sesion nuevamente.',
        );
      case 403:
        return ApiException(
          type: ApiErrorType.sinPermisos,
          statusCode: status,
          codigoBackend: codigo,
          message:
              detalle ??
              'No cuentas con permisos suficientes para esta accion.',
        );
      case 404:
        return ApiException(
          type: ApiErrorType.noEncontrado,
          statusCode: status,
          codigoBackend: codigo,
          message:
              detalle ??
              'El recurso solicitado no fue encontrado en el campus.',
        );
      default:
        if (status >= 500) {
          return ApiException(
            type: ApiErrorType.servidor,
            statusCode: status,
            codigoBackend: codigo,
            message:
                detalle ??
                'Ocurrio un error interno en el servidor (HTTP $status). Intenta mas tarde.',
          );
        }
        return ApiException(
          type: ApiErrorType.desconocido,
          statusCode: status,
          codigoBackend: codigo,
          message:
              detalle ?? 'No se pudo completar la solicitud (HTTP $status).',
        );
    }
  }

  // Extrae mensajes de error tanto de HTTPException (detail) como de DominioError (mensaje)
  String? _extraerMensajeError(Object? payload) {
    if (payload is Map<String, dynamic>) {
      final Object? detail = payload['detail'];
      if (detail is String && detail.trim().isNotEmpty) {
        return detail.trim();
      }
      final Object? mensaje = payload['mensaje'];
      if (mensaje is String && mensaje.trim().isNotEmpty) {
        return mensaje.trim();
      }
      final Object? message = payload['message'];
      if (message is String && message.trim().isNotEmpty) {
        return message.trim();
      }
    }
    return null;
  }

  // Libera el cliente HTTP y el notificador de conectividad
  void dispose() {
    _httpClient.close();
    modoOfflineNotifier.dispose();
  }
}
