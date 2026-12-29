import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:list_me/core/services/auth_service.dart';
import 'package:list_me/core/config/constants.dart';
import 'package:list_me/core/services/logger_service.dart';
import 'package:list_me/core/services/token_storage.dart';

/// Cliente HTTP singleton basado en [Dio] que maneja la autenticación JWT,
/// el refresco transparente de tokens y el encolado de solicitudes.
///
/// Cada solicitud saliente adjunta automáticamente el token Bearer almacenado.
/// Cuando el servidor devuelve un 401 con un encabezado `x-token-expired` (o un
/// mensaje "Unauthorized"), el cliente intenta un refresco silencioso del token a través de
/// [AuthService] y reintenta la solicitud original. Las solicitudes concurrentes que
/// llegan durante un refresco se encolan y se vuelven a ejecutar una vez que el nuevo token esté
/// disponible.
class ApiClient {
  /// Instancia global singleton.
  static final ApiClient instance = ApiClient._();
  static final LoggerService _logger = LoggerService.instance;
  late final Dio _dio;
  final AuthService _authService = AuthService.instance;
  bool _isRefreshing = false;
  static const _retriedKey = 'auth_retried';
  static const _noRefreshPaths = ['/auth/login', '/auth/register', '/auth/refresh'];
  final List<Completer<bool>> _queuedRequests = [];

  // Controlador que emite un evento cuando la sesión expira sin poder renovarse,
  // para que AuthProvider pueda redirigir al login sin depender de la jerarquía de widgets.
  final StreamController<void> _logoutController = StreamController<void>.broadcast();

  /// Stream que emite cuando el refresh falla y los tokens son borrados.
  /// [AuthProvider] escucha este stream para redirigir al login automáticamente.
  static Stream<void> get authLogoutStream => instance._logoutController.stream;

  ApiClient._() {
    _dio = Dio(
      BaseOptions(
        baseUrl: AppConstants.baseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await TokenStorage.getAccessToken();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) async {
          _logger.error('API Error: ${e.message} (Status: ${e.response?.statusCode})', e, e.stackTrace);

          final request = e.requestOptions;
          if (e.response?.statusCode == 401 &&
              request.extra[_retriedKey] != true &&
              !_noRefreshPaths.any(request.uri.path.endsWith)) {
            _logger.warning('Token expirado o inválido (401), intentando refresh...');

            if (_isRefreshing) {
              _logger.debug('Refresh en progreso, encolando solicitud...');
              final completer = Completer<bool>();
              _queuedRequests.add(completer);
              final success = await completer.future;

              if (success) return _retry(e, handler);
              return handler.next(e);
            }

            _isRefreshing = true;
            bool refreshSuccess = false;
            try {
              refreshSuccess = await _authService.refreshToken();

              if (!refreshSuccess) {
                // Solo forzar logout si los tokens ya fueron borrados (servidor los rechazó).
                // En cualquier otro fallo los tokens siguen en storage — no desconectamos.
                final stillHasTokens = await TokenStorage.getRefreshToken() != null;
                if (!stillHasTokens) {
                  _logger.warning('No se pudo refrescar el token, redirigiendo a login');
                  _logoutController.add(null);
                } else {
                  _logger.warning('Refresh falló pero tokens conservados, propagando error 401');
                }
              }
            } catch (refreshError) {
              _logger.error('Error al gestionar el refresh', refreshError);
            } finally {
              // Se libera antes de reintentar para no bloquear otras peticiones.
              _isRefreshing = false;
              _processQueuedRequests(success: refreshSuccess);
            }

            if (refreshSuccess) {
              _logger.info('Token refrescado exitosamente, reintentando solicitud...');
              return _retry(e, handler);
            }
          }
          return handler.next(e);
        },
      ),
    );

    // Solo en depuración, y sin cabeceras ni cuerpos (pueden contener tokens
    // y datos personales).
    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(
          requestHeader: false,
          requestBody: false,
          responseHeader: false,
          responseBody: false,
        ),
      );
    }
  }

  /// Reintenta una única vez la petición de [error] con el token actual y
  /// resuelve siempre [handler], también si el reintento falla.
  Future<void> _retry(DioException error, ErrorInterceptorHandler handler) async {
    try {
      final token = await TokenStorage.getAccessToken();
      if (token == null) return handler.next(error);

      final request = error.requestOptions;
      request.extra[_retriedKey] = true;
      request.headers['Authorization'] = 'Bearer $token';
      // Un FormData ya enviado no se puede volver a enviar.
      final data = request.data;
      if (data is FormData) request.data = data.clone();

      return handler.resolve(await _dio.fetch(request));
    } on DioException catch (retryError) {
      return handler.next(retryError);
    } catch (retryError) {
      _logger.error('Error al reintentar la solicitud', retryError);
      return handler.next(error);
    }
  }

  /// La instancia subyacente de [Dio], expuesta para que los repositorios puedan realizar solicitudes
  /// tipadas mientras siguen beneficiándose de los interceptores de autenticación.
  Dio get dio => _dio;

  /// Libera el [StreamController] interno. Solo necesario en tests o si se
  /// reinicia el singleton de forma explícita.
  void dispose() {
    _logoutController.close();
  }

  /// Resuelve todas las peticiones encoladas con [success].
  ///
  /// Cuando [success] es `false` las peticiones encoladas propagan el error
  /// original en lugar de reintentar con un token inexistente.
  void _processQueuedRequests({bool success = false}) {
    for (final completer in _queuedRequests) {
      if (!completer.isCompleted) {
        completer.complete(success);
      }
    }
    _queuedRequests.clear();
  }
}
