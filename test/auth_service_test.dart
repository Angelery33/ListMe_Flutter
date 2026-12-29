import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:list_me/core/services/auth_service.dart';
import 'package:list_me/core/services/token_storage.dart';

import 'support/fake_adapter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(
      {'access_token': 'viejo', 'refresh_token': 'refresco'},
    );
  });

  Future<bool> refreshWith(Future<ResponseBody> Function() respond) {
    AuthService.instance.httpClientAdapter = FakeAdapter((_) => respond());
    return AuthService.instance.refreshToken();
  }

  test('guarda los tokens nuevos', () async {
    final ok = await refreshWith(
      () async => json({'accessToken': 'nuevo', 'refreshToken': 'refresco2'}),
    );

    expect(ok, isTrue);
    expect(await TokenStorage.getAccessToken(), 'nuevo');
    expect(await TokenStorage.getRefreshToken(), 'refresco2');
  });

  test('borra los tokens si el servidor rechaza el de refresco (401)',
      () async {
    expect(await refreshWith(() async => json({}, 401)), isFalse);
    expect(await TokenStorage.getAccessToken(), isNull);
    expect(await TokenStorage.getRefreshToken(), isNull);
  });

  for (final status in [400, 403, 429, 500, 502, 503]) {
    test('conserva los tokens ante un $status', () async {
      expect(await refreshWith(() async => json({}, status)), isFalse);
      expect(await TokenStorage.getRefreshToken(), 'refresco');
    });
  }

  test('conserva los tokens ante un error de red', () async {
    final ok = await refreshWith(() => throw DioException.connectionError(
          requestOptions: RequestOptions(path: '/auth/refresh'),
          reason: 'sin red',
        ));

    expect(ok, isFalse);
    expect(await TokenStorage.getRefreshToken(), 'refresco');
  });
}
