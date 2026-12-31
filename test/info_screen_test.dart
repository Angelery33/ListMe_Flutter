import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:list_me/l10n/generated/app_localizations.dart';
import 'package:list_me/screens/info/info_screen.dart';

void main() {
  testWidgets('muestra el aviso literal de TMDb en cualquier idioma',
      (tester) async {
    for (final locale in AppLocalizations.supportedLocales) {
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const InfoScreen(),
      ));
      await tester.pumpAndSettle();

      expect(
        find.text('This product uses TMDB and the TMDB APIs but is not '
            'endorsed, certified, or otherwise approved by TMDB.'),
        findsOneWidget,
      );
      for (final source in ['Google Books', 'MyAnimeList', 'MangaDex']) {
        expect(find.text(source), findsOneWidget);
      }
    }
  });
}
