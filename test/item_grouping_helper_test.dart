import 'package:flutter_test/flutter_test.dart';
import 'package:list_me/core/utils/item_grouping_helper.dart';
import 'package:list_me/data/items/item_model.dart';
import 'package:list_me/data/lists/list_model.dart';

const _items = [
  ItemModel(id: 1, idLibrary: 7, name: 'Uno', status: 'COMPLETED', genre: 'B'),
  ItemModel(
      id: 2,
      idLibrary: 7,
      name: 'Dos',
      status: 'IN_PROGRESS',
      genre: 'A',
      wishlist: true),
];

void main() {
  group('completado desactivado', () {
    test('agrupa por lista de deseos aunque haya estados guardados', () {
      final grouped = ItemGroupingHelper.groupItems(
        items: _items,
        list: const ListModel(name: 'L', supportsWishlist: true),
      );
      expect(grouped.keys, [kGroupKeyAcquired, kGroupKeyWishlist]);
    });

    test('sin lista de deseos agrupa por género', () {
      final grouped = ItemGroupingHelper.groupItems(
        items: _items,
        list: const ListModel(name: 'L', thematic: true, genreLayoutMode: 1),
      );
      expect(grouped.keys, ['A', 'B']);
    });

    test('sin ninguna de las dos muestra "Todos"', () {
      final grouped = ItemGroupingHelper.groupItems(
        items: _items,
        list: const ListModel(name: 'L'),
      );
      expect(grouped.keys, ['Todos']);
      expect(grouped['Todos'], hasLength(2));
    });

    test('al volver a activarlo reaparecen las secciones', () {
      final grouped = ItemGroupingHelper.groupItems(
        items: _items,
        list: const ListModel(name: 'L', supportsCompletion: true),
      );
      expect(grouped.keys, [kGroupKeyInProgress, kGroupKeyCompleted]);
      expect(_items.map((i) => i.status), ['COMPLETED', 'IN_PROGRESS']);
    });
  });
}
