import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:list_me/core/services/api_client.dart';
import 'package:list_me/core/services/auth_service.dart';
import 'package:list_me/core/services/token_storage.dart';
import 'package:list_me/data/profile/profile_repository.dart';
import 'package:list_me/data/system/system_repository.dart';
import 'package:list_me/providers/profile/profile_provider.dart';

import 'support/fake_adapter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(
      {'access_token': 'viejo', 'refresh_token': 'refresco'},
    );
  });

  Future<(ProfileProvider, FakeAdapter)> load(ResponseBody Function() onRename,
      {List<Object?>? sent}) async {
    final adapter = FakeAdapter((RequestOptions o) async {
      if (o.path.endsWith('/auth/me')) return json({'username': 'ana'});
      if (o.path.endsWith('/auth/profile')) {
        sent?.add((o.data as Map)['username']);
        return onRename();
      }
      if (o.path.endsWith('/auth/refresh')) {
        return json({'accessToken': 'nuevo', 'refreshToken': 'refresco2'});
      }
      return json({}, 404);
    });
    ApiClient.instance.dio.httpClientAdapter = adapter;
    AuthService.instance.httpClientAdapter = adapter;

    final provider = ProfileProvider(
      ProfileRepository(ApiClient.instance),
      SystemRepository(ApiClient.instance),
    );
    while (provider.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    return (provider, adapter);
  }

  test('recorta el nombre y renueva los tokens tras el cambio', () async {
    final sent = <Object?>[];
    final (provider, adapter) =
        await load(() => json({'username': 'eva'}), sent: sent);

    expect(await provider.updateUsername('  eva '), isTrue);

    expect(sent, ['eva']);
    expect(provider.user?.username, 'eva');
    expect(adapter.count('/auth/refresh'), 1);
    expect(await TokenStorage.getAccessToken(), 'nuevo');
  });

  test('expone el mensaje del servidor sin el prefijo', () async {
    final (provider, adapter) = await load(
      () => text('Error: El nombre de usuario ya está en uso', 400),
    );

    expect(await provider.updateUsername('eva'), isFalse);

    expect(provider.errorMessage, 'El nombre de usuario ya está en uso');
    expect(adapter.count('/auth/refresh'), 0);
  });

  test('sin mensaje del servidor deja que la pantalla ponga el genérico',
      () async {
    final (provider, _) = await load(() => json({'error': 'fallo'}, 500));

    expect(await provider.updateUsername('eva'), isFalse);

    expect(provider.errorMessage, isNull);
  });
}
