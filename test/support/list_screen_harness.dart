import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:list_me/core/providers/responsive_provider.dart';
import 'package:list_me/core/providers/sidebar_provider.dart';
import 'package:list_me/data/attributes/attributes_repository.dart';
import 'package:list_me/data/items/item_model.dart';
import 'package:list_me/data/items/items_repository.dart';
import 'package:list_me/data/lists/list_model.dart';
import 'package:list_me/l10n/generated/app_localizations.dart';
import 'package:list_me/providers/items/items_provider.dart';
import 'package:list_me/providers/lists/lists_provider.dart';
import 'package:list_me/screens/lists/list_screen.dart';
import 'package:provider/provider.dart';

/// Llegan del servidor en un orden distinto al de su puntuación.
const _items = [
  ItemModel(id: 1, idLibrary: 7, name: 'Baja', score: 2),
  ItemModel(id: 2, idLibrary: 7, name: 'Alta', score: 9),
  ItemModel(id: 3, idLibrary: 7, name: 'Media', score: 5),
];

const testList =
    ListModel(id: 7, name: 'Pruebas', gradeable: true, canEdit: false);

class _FakeItemsRepository implements ItemsRepository {
  _FakeItemsRepository(this.items);

  final List<ItemModel> items;

  @override
  Future<List<ItemModel>> getAllItems({int? libraryId}) async => List.of(items);

  @override
  Future<ItemModel> createItem(ItemModel item) async => item;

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

class _FakeListsProvider extends ChangeNotifier implements ListsProvider {
  @override
  List<ListModel> get lists => const [testList];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ItemsProvider newItemsProvider([List<ItemModel> items = _items]) =>
    ItemsProvider(_FakeItemsRepository(items), _FakeAttributesRepository());

/// Abre [ListScreen] con [items] y un tamaño de ventana de [size].
Future<void> pumpListScreen(
  WidgetTester tester,
  ItemsProvider items, {
  Size size = const Size(400, 900),
  ListModel list = testList,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ItemsProvider>.value(value: items),
        ChangeNotifierProvider<ListsProvider>(
            create: (_) => _FakeListsProvider()),
        ChangeNotifierProvider(create: (_) => ResponsiveProvider()),
        ChangeNotifierProvider(create: (_) => SidebarProvider()),
      ],
      child: MaterialApp(
        locale: const Locale('es'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: ListScreen(listId: 7, listName: 'Pruebas', list: list),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Nombres de los elementos visibles, de arriba abajo.
List<String> visibleNames(WidgetTester tester) {
  final found = [
    for (final item in _items)
      if (find.text(item.name).evaluate().isNotEmpty) item.name,
  ];
  found.sort((a, b) => tester
      .getTopLeft(find.text(a))
      .dy
      .compareTo(tester.getTopLeft(find.text(b)).dy));
  return found;
}
