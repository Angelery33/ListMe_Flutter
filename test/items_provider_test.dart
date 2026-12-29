import 'package:flutter_test/flutter_test.dart';
import 'package:list_me/data/attributes/attributes_repository.dart';
import 'package:list_me/data/items/item_model.dart';
import 'package:list_me/data/items/items_repository.dart';
import 'package:list_me/providers/items/items_provider.dart';

class _FakeItemsRepository implements ItemsRepository {
  @override
  Future<List<ItemModel>> getAllItems({int? libraryId}) async => const [
        ItemModel(id: 1, idLibrary: 7, name: 'Uno', currentProgress: 1),
      ].toList();

  @override
  Future<ItemModel> createItem(ItemModel item) async =>
      const ItemModel(id: 2, idLibrary: 7, name: 'Dos');

  @override
  Future<ItemModel> updateItem(int id, ItemModel item) async => item;

  @override
  Future<void> deleteItem(int id) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAttributesRepository implements AttributesRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late ItemsProvider provider;

  setUp(() async {
    provider =
        ItemsProvider(_FakeItemsRepository(), _FakeAttributesRepository());
    await provider.loadData(7);
  });

  /// Ejecuta [change] y comprueba que se publica una lista nueva sin tocar la anterior.
  Future<void> expectNewList(Future<void> Function() change) async {
    final before = provider.items;
    final snapshot = List.of(before);

    await change();

    expect(identical(provider.items, before), isFalse);
    expect(before, snapshot);
  }

  test('crear publica una lista nueva', () async {
    await expectNewList(() => provider
        .createItem(const ItemModel(idLibrary: 7, name: 'Dos')));
    expect(provider.items.map((i) => i.id), [1, 2]);
  });

  test('el +1 de progreso publica una lista nueva', () async {
    await expectNewList(
        () => provider.incrementProgress(provider.items.single));
    expect(provider.items.single.currentProgress, 2);
  });

  test('cambiar la portada en local publica una lista nueva', () async {
    await expectNewList(() async => provider.updateLocalItem(provider
        .items.single
        .copyWith(remoteImageUrl: 'https://example.com/a.jpg')));
    expect(provider.items.single.remoteImageUrl, 'https://example.com/a.jpg');
  });

  test('borrar publica una lista nueva', () async {
    await expectNewList(() => provider.deleteItem(1));
    expect(provider.items, isEmpty);
  });
}
