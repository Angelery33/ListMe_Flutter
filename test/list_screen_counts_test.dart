import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:list_me/data/items/item_model.dart';
import 'package:list_me/data/lists/list_model.dart';
import 'package:list_me/l10n/generated/app_localizations.dart';
import 'package:list_me/widgets/lists/detail/active_items_section.dart';
import 'package:list_me/widgets/lists/detail/list_section_header.dart';

import 'support/list_screen_harness.dart';

ItemModel _item(int id, String name, String status,
        {String genre = 'Drama', bool current = false}) =>
    ItemModel(
        id: id,
        idLibrary: 7,
        name: name,
        status: status,
        genre: genre,
        current: current);

void main() {
  final l10n = lookupAppLocalizations(const Locale('es'));

  Finder headerCount(String title, int count) => find.descendant(
        of: find.widgetWithText(ListSectionHeader, title.toUpperCase()),
        matching: find.text('$count'),
      );

  testWidgets('las cabeceras cuentan lo que muestra cada sección',
      (tester) async {
    final items = newItemsProvider([
      _item(1, 'Uno', 'PENDING'),
      _item(2, 'Dos', 'PENDING', genre: 'Terror'),
      _item(3, 'Tres', 'COMPLETED', current: true),
    ]);
    await pumpListScreen(tester, items,
        size: const Size(400, 2000),
        list: const ListModel(
            id: 7,
            name: 'Pruebas',
            canEdit: false,
            supportsCompletion: true,
            thematic: true,
            genreLayoutMode: 1));

    expect(headerCount(l10n.groupPending, 2), findsOneWidget);
    expect(headerCount(l10n.groupCompleted, 1), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(ActiveItemsSection), matching: find.text('1')),
        findsOneWidget);
    // Subgrupo por género dentro de "Pendiente".
    expect(
        find.descendant(
            of: find.widgetWithText(Row, 'TERROR'), matching: find.text('1')),
        findsOneWidget);

    // Plegada, la cabecera conserva su cifra.
    await tester.tap(find.text(l10n.groupPending.toUpperCase()));
    await tester.pumpAndSettle();
    expect(headerCount(l10n.groupPending, 2), findsOneWidget);

    items.setSearchQuery('dos');
    await tester.pumpAndSettle();
    expect(headerCount(l10n.groupPending, 1), findsOneWidget);
    items.setSearchQuery('');

    await items.updateItem(2, _item(2, 'Dos', 'COMPLETED', genre: 'Terror'));
    await tester.pumpAndSettle();
    expect(headerCount(l10n.groupPending, 1), findsOneWidget);
    expect(headerCount(l10n.groupCompleted, 2), findsOneWidget);

    await items.createItem(_item(4, 'Cuatro', 'PENDING'));
    await items.deleteItem(3);
    await tester.pumpAndSettle();
    expect(headerCount(l10n.groupPending, 2), findsOneWidget);
    expect(headerCount(l10n.groupCompleted, 1), findsOneWidget);
  });
}
