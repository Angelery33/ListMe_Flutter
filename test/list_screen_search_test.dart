import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/list_screen_harness.dart';

void main() {
  testWidgets('cerrar el buscador quita el filtro', (tester) async {
    final items = newItemsProvider();
    await pumpListScreen(tester, items);

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'med');
    await tester.pumpAndSettle();
    // `find.text` también ve el texto escrito en el campo.
    expect(items.searchQuery, 'med');
    expect(visibleNames(tester), ['Media']);

    await tester.tap(find.byIcon(Icons.search_off));
    await tester.pumpAndSettle();

    expect(items.searchQuery, isEmpty);
    expect(visibleNames(tester), ['Alta', 'Media', 'Baja']);

    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
  });
}
