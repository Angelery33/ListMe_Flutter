import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:list_me/core/utils/item_grouping_helper.dart';
import 'package:list_me/data/items/item_model.dart';
import 'package:list_me/data/lists/list_model.dart';

import 'support/list_screen_harness.dart';

void main() {
  testWidgets('al abrir ordena por puntuación aunque se eligiera otro orden',
      (tester) async {
    final items = newItemsProvider()..setSortOption(SortOption.nameAsc);

    await pumpListScreen(tester, items);

    expect(items.sortOption, SortOption.scoreHighLow);
    expect(visibleNames(tester), ['Alta', 'Media', 'Baja']);
  });

  testWidgets('el orden elegido se mantiene al volver de otra pantalla',
      (tester) async {
    final items = newItemsProvider();
    await pumpListScreen(tester, items);

    items.setSortOption(SortOption.scoreLowHigh);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pumpAndSettle();
    navigator.pop();
    await items.loadData(7);
    await tester.pumpAndSettle();

    expect(items.sortOption, SortOption.scoreLowHigh);
    expect(visibleNames(tester), ['Baja', 'Media', 'Alta']);
  });

  testWidgets('la tabla también arranca por puntuación', (tester) async {
    await pumpListScreen(tester, newItemsProvider(),
        size: const Size(1400, 900));

    await tester.tap(find.text('Vista tabla'));
    await tester.pumpAndSettle();

    expect(visibleNames(tester), ['Alta', 'Media', 'Baja']);
  });

  test('agrupado por género sin cabeceras conserva la puntuación', () {
    // Más de 32 elementos: con `List.sort` los empates de género se desordenan.
    final items = [
      for (var i = 0; i < 60; i++)
        ItemModel(
            id: i, idLibrary: 7, name: '$i', score: i.toDouble(), genre: 'G${i % 3}'),
    ];
    final sorted = ItemGroupingHelper.groupItems(
      items: items,
      list: const ListModel(name: 'L', thematic: true, genreLayoutMode: 2),
      sortOption: SortOption.scoreHighLow,
    )['Todos']!;

    for (var g = 0; g < 3; g++) {
      final scores =
          sorted.where((i) => i.genre == 'G$g').map((i) => i.score!).toList();
      expect(scores, [...scores]..sort((a, b) => b.compareTo(a)));
    }
  });
}
