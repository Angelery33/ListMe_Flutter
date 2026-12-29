import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:list_me/core/services/api_client.dart';
import 'package:list_me/core/services/auth_service.dart';
import 'package:list_me/core/services/token_storage.dart';

import 'support/fake_adapter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final dio = ApiClient.instance.dio;
  late int logouts;
  late StreamSubscription<void> subscription;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(
      {'access_token': 'viejo', 'refresh_token': 'refresco'},
    );
    logouts = 0;
    subscription = ApiClient.authLogoutStream.listen((_) => logouts++);
  });

  tearDown(() => subscription.cancel());

  FakeAdapter serve(Future<ResponseBody> Function(RequestOptions) onRequest) {
    final adapter = FakeAdapter(onRequest);
    dio.httpClientAdapter = adapter;
    AuthService.instance.httpClientAdapter = adapter;
    return adapter;
  }

  ResponseBody newTokens() =>
      json({'accessToken': 'nuevo', 'refreshToken': 'refresco2'});

  bool isRefresh(RequestOptions o) => o.path.endsWith('/auth/refresh');

  Matcher failsWith(int status) => throwsA(isA<DioException>()
      .having((e) => e.response?.statusCode, 'status', status));

  // Si algún handler quedara sin resolver, el timeout haría fallar el test.
  Future<T> bounded<T>(Future<T> future) =>
      future.timeout(const Duration(seconds: 5));

  test('refresca y reintenta con el token nuevo', () async {
    final adapter = serve((o) async {
      if (isRefresh(o)) return newTokens();
      return o.headers['Authorization'] == 'Bearer nuevo'
          ? json({'ok': true})
          : json({}, 401);
    });

    final response = await bounded(dio.get('/libraries'));

    expect(response.data, {'ok': true});
    expect(adapter.count('/auth/refresh'), 1);
  });

  test('un 401 persistente se reintenta una vez y no cierra la sesión',
      () async {
    final adapter = serve(
      (o) async => isRefresh(o) ? newTokens() : json({}, 401),
    );

    await expectLater(bounded(dio.get('/search/tmdb')), failsWith(401));

    expect(adapter.count('/search/tmdb'), 2);
    expect(adapter.count('/auth/refresh'), 1);
    expect(logouts, 0);
    expect(await TokenStorage.getRefreshToken(), 'refresco2');

    // Las peticiones siguientes no se quedan encoladas.
    await expectLater(bounded(dio.get('/search/tmdb')), failsWith(401));
  });

  test('las peticiones encoladas terminan aunque el reintento falle', () async {
    final refresh = Completer<ResponseBody>();
    final adapter = serve((o) async {
      if (isRefresh(o)) return refresh.future;
      return json({}, o.headers['Authorization'] == 'Bearer nuevo' ? 500 : 401);
    });

    final results = [
      expectLater(bounded(dio.get('/a')), failsWith(500)),
      expectLater(bounded(dio.get('/b')), failsWith(500)),
      expectLater(bounded(dio.get('/c')), failsWith(500)),
    ];
    await Future<void>.delayed(const Duration(milliseconds: 50));
    refresh.complete(newTokens());
    await Future.wait(results);

    expect(adapter.count('/auth/refresh'), 1);
  });

  test('las peticiones encoladas fallan si el refresco es rechazado', () async {
    final refresh = Completer<ResponseBody>();
    serve((o) async => isRefresh(o) ? refresh.future : json({}, 401));

    final results = [
      expectLater(bounded(dio.get('/a')), failsWith(401)),
      expectLater(bounded(dio.get('/b')), failsWith(401)),
    ];
    await Future<void>.delayed(const Duration(milliseconds: 50));
    refresh.complete(json({}, 401));
    await Future.wait(results);
    await Future<void>.delayed(Duration.zero);

    expect(logouts, 1);
    expect(await TokenStorage.getRefreshToken(), isNull);
  });

  test('el FormData se clona al reintentar', () async {
    final adapter = serve((o) async {
      if (isRefresh(o)) return newTokens();
      return o.headers['Authorization'] == 'Bearer nuevo'
          ? json({'ok': true})
          : json({}, 401);
    });

    final response = await bounded(dio.post(
      '/images/upload',
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes([1, 2, 3], filename: 'a.jpg'),
      }),
    ));

    expect(response.data, {'ok': true});
    expect(adapter.count('/images/upload'), 2);
  });

  for (final path in ['/auth/login', '/auth/register', '/auth/refresh']) {
    test('no intenta refrescar ante un 401 de $path', () async {
      final adapter = serve((o) async => json({}, 401));

      await expectLater(bounded(dio.post(path)), failsWith(401));

      expect(adapter.paths, [path]);
      expect(logouts, 0);
    });
  }
}
