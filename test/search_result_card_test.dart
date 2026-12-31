import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:list_me/l10n/generated/app_localizations.dart';
import 'package:list_me/widgets/items/search/search_result_card.dart';

void main() {
  Widget card(Map<String, dynamic> item, VoidCallback onSelect) => MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SearchResultCard(
              item: item, columnWidth: 360, onSelect: onSelect),
        ),
      );

  testWidgets('el enlace a Google Books no selecciona el resultado',
      (tester) async {
    var selected = 0;
    await tester.pumpWidget(card({
      'name': 'Dune',
      'source': 'Google Books',
      'googleBooksUrl': 'https://books.google.com/books?id=x',
    }, () => selected++));

    await tester.tap(find.byIcon(Icons.open_in_new));
    await tester.pumpAndSettle();
    expect(selected, 0);

    await tester.tap(find.text('Dune'));
    expect(selected, 1);
  });

  testWidgets('las demás fuentes no llevan enlace', (tester) async {
    await tester
        .pumpWidget(card({'name': 'Dune', 'source': 'TMDb'}, () {}));

    expect(find.byIcon(Icons.open_in_new), findsNothing);
    expect(find.text('TMDb'), findsOneWidget);
  });
}
