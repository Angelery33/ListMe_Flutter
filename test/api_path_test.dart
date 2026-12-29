import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:list_me/core/services/api_client.dart';
import 'package:list_me/data/friends/friends_repository.dart';
import 'package:list_me/data/items/items_repository.dart';

/// Adaptador que guarda la URI final de cada petición sin salir a la red.
class _RecordingAdapter implements HttpClientAdapter {
  final List<Uri> uris = [];
  Object body = const <String, dynamic>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    uris.add(options.uri);
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _RecordingAdapter adapter;
  late FriendsRepository friends;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    adapter = _RecordingAdapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;
    friends = FriendsRepository(ApiClient.instance);
  });

  const names = [
    'ana',
    'Ana María',
    'josé@correo.com',
    'a+b',
    '100%',
    'what?x=1#y',
    'x/../../auth/account',
    r'..\..\auth',
    '%2e%2e',
  ];

  test('el nombre viaja como un único segmento de la ruta', () async {
    for (final name in names) {
      adapter.uris.clear();

      await friends.removeFriend(name);

      final uri = adapter.uris.single;
      expect(uri.pathSegments, ['api', 'v1', 'friends', name], reason: name);
      expect(uri.hasQuery, isFalse, reason: name);
      expect(uri.hasFragment, isFalse, reason: name);
    }
  });

  test('las solicitudes de amistad codifican el nombre igual', () async {
    adapter.body = {
      'id': 1,
      'senderId': 1,
      'senderUsername': 'a',
      'receiverId': 2,
      'receiverUsername': 'b',
      'status': 'PENDING',
    };

    // Solo interesa la URI: el cuerpo simulado puede no cubrir todo el modelo.
    try {
      await friends.sendRequest('x/../../auth/account');
    } on TypeError catch (_) {}

    expect(adapter.uris.single.pathSegments,
        ['api', 'v1', 'friends', 'request', 'x/../../auth/account']);
  });

  test('rechaza "", "." y ".." sin llegar a enviar la petición', () async {
    for (final name in ['', '.', '..']) {
      await expectLater(friends.removeFriend(name), throwsArgumentError);
      await expectLater(friends.sendRequest(name), throwsArgumentError);
    }
    expect(adapter.uris, isEmpty);
  });

  test('el identificador de lista remota se codifica', () async {
    adapter.body = const <dynamic>[];
    final items = ItemsRepository(ApiClient.instance);

    await items.getItemsByRemoteId('../../auth/me');

    expect(adapter.uris.single.pathSegments,
        ['api', 'v1', 'items', 'library', 'remote', '../../auth/me']);
  });
}
