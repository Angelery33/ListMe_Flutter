import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:list_me/l10n/generated/app_localizations.dart';
import 'package:list_me/widgets/items/entry/entry_image_picker.dart';

void main() {
  late List<String> events;

  Future<void> pump(WidgetTester tester, {bool canCrop = true}) {
    events = [];
    return tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: EntryImagePicker(
            existingImages: const ['guardada.jpg'],
            newImages: const ['nueva.jpg'],
            onPickImage: (_) {},
            onRemoveExisting: (i) => events.add('quitar guardada $i'),
            onRemoveNew: (i) => events.add('quitar nueva $i'),
            onSetFavorite: (i) => events.add('favorita $i'),
            onView: (i) => events.add('ver $i'),
            onCropNew: canCrop ? (i) => events.add('recortar $i') : null,
          ),
        ),
      ),
    );
  }

  testWidgets('tocar una miniatura la abre, guardada o pendiente', (
    tester,
  ) async {
    await pump(tester);
    final thumbnails = find.byType(ClipRRect);

    await tester.tap(thumbnails.at(0));
    await tester.tap(thumbnails.at(1));

    expect(events, ['ver 0', 'ver 1']);
  });

  testWidgets('los botones de la miniatura no abren la foto', (tester) async {
    await pump(tester);

    await tester.tap(find.byIcon(Icons.crop));
    await tester.tap(find.byIcon(Icons.star_border));
    await tester.tap(find.byIcon(Icons.close).last);

    expect(events, ['recortar 0', 'favorita 1', 'quitar nueva 0']);
  });

  testWidgets('sin recortador no se ofrece recortar', (tester) async {
    await pump(tester, canCrop: false);

    expect(find.byIcon(Icons.crop), findsNothing);
  });
}
