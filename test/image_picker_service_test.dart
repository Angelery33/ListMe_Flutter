import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:list_me/core/services/image_picker_service.dart';

/// Selector falso: responde a cualquier elección con [answer].
class _FakePicker implements ImagePicker {
  _FakePicker(this.answer);

  final Future<List<XFile>> Function() answer;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #pickMultiImage) return answer();
    if (invocation.memberName == #pickImage) {
      return answer().then((files) => files.isEmpty ? null : files.first);
    }
    return super.noSuchMethod(invocation);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
  final permissionCalls = <String>[];
  final service = ImagePickerService();

  setUp(() {
    permissionCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissions, (call) async {
      permissionCalls.add(call.method);
      // Permiso denegado para lo que se pida.
      return {for (final p in call.arguments as List) p as int: 0};
    });
  });

  test('la galería entrega varias fotos sin pedir permisos', () async {
    service.picker = _FakePicker(
      () async => [XFile('a.jpg'), XFile('b.jpg')],
    );

    final photos = await service.pickItemPhotos(ImageSource.gallery);

    expect(photos.map((p) => p.path), ['a.jpg', 'b.jpg']);
    expect(permissionCalls, isEmpty);
  });

  test('una foto pendiente no la pisa otra con el mismo nombre', () async {
    final cache = Directory.systemTemp.createTempSync('picker_test_');
    addTearDown(() => cache.deleteSync(recursive: true));
    final resized = File('${cache.path}/scaled_foto.jpg');
    service.picker = _FakePicker(() async => [XFile(resized.path)]);

    resized.writeAsStringSync('primera');
    final first = await service.pickItemPhotos(ImageSource.gallery);
    resized.writeAsStringSync('segunda');
    final second = await service.pickItemPhotos(ImageSource.gallery);

    expect(File(first.single.path).readAsStringSync(), 'primera');
    expect(File(second.single.path).readAsStringSync(), 'segunda');
    expect(first.single.name, 'scaled_foto.jpg');
  });

  test('cancelar la galería no es un error', () async {
    service.picker = _FakePicker(() async => []);

    expect(await service.pickItemPhotos(ImageSource.gallery), isEmpty);
  });

  test('una foto que no se puede leer avisa en vez de perderse', () async {
    service.picker = _FakePicker(
      () async => throw PlatformException(code: 'no_valid_image_uri'),
    );

    expect(
      service.pickItemPhotos(ImageSource.gallery),
      throwsA(isA<ImagePickException>()),
    );
  });

  test('un selector ya abierto no muestra error', () async {
    service.picker = _FakePicker(
      () async => throw PlatformException(code: 'already_active'),
    );

    expect(await service.pickItemPhotos(ImageSource.gallery), isEmpty);
  });

  test('la cámara sin permiso avisa', () async {
    service.picker = _FakePicker(() async => [XFile('a.jpg')]);

    await expectLater(
      service.pickItemPhotos(ImageSource.camera),
      throwsA(isA<ImagePickException>()),
    );
    expect(permissionCalls, ['requestPermissions']);
  });
}
