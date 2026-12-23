import 'dart:async';
import 'dart:convert';

import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/shopping/data/drift_shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_recommendations.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:ahorra_app/features/shopping/presentation/list_form_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeShoppingRepository implements ShoppingRepository {
  _FakeShoppingRepository({
    List<ShoppingList>? initialLists,
    Map<String, List<ShoppingListItem>>? initialItemsByList,
    this.deferLists = false,
    this.listsError,
  }) : _lists = initialLists ?? const [],
       _itemsByList = initialItemsByList ?? const {};

  final List<ShoppingList> _lists;
  final Map<String, List<ShoppingListItem>> _itemsByList;
  final bool deferLists;
  final Object? listsError;
  final _listsController = StreamController<List<ShoppingList>>.broadcast();

  @override
  Stream<List<ShoppingList>> watchOpenLists() async* {
    if (listsError != null) {
      yield* Stream<List<ShoppingList>>.error(listsError!);
      return;
    }
    if (!deferLists) {
      yield _lists;
    }
    yield* _listsController.stream;
  }

  @override
  Stream<List<ShoppingList>> watchTemplates() async* {
    if (listsError != null) {
      yield* Stream<List<ShoppingList>>.error(listsError!);
      return;
    }
    if (!deferLists) {
      yield _lists.where((list) => list.isTemplate).toList();
    }
    yield* _listsController.stream.map(
      (all) => all.where((list) => list.isTemplate).toList(),
    );
  }

  @override
  Stream<List<ShoppingList>> watchOpenPurchases() async* {
    if (listsError != null) {
      yield* Stream<List<ShoppingList>>.error(listsError!);
      return;
    }
    if (!deferLists) {
      yield _lists.where((list) => !list.isTemplate).toList();
    }
    yield* _listsController.stream.map(
      (all) => all.where((list) => !list.isTemplate).toList(),
    );
  }

  @override
  Stream<ShoppingList?> watchList(String listId) async* {
    for (final list in _lists) {
      if (list.id == listId) {
        yield list;
        return;
      }
    }
    yield null;
  }

  @override
  Stream<List<ShoppingListItem>> watchListItems(String listId) async* {
    yield _itemsByList[listId] ?? const [];
  }

  @override
  Stream<List<Product>> watchActiveProducts() async* {
    yield const [];
  }

  @override
  Stream<List<PurchaseRecord>> watchPurchaseRecords() async* {
    yield const [];
  }

  @override
  Stream<Map<String, PurchaseRates>> watchListPurchaseRates(
    String listId,
  ) async* {
    yield const {};
  }

  @override
  Future<Product> createProduct({
    required String name,
    required ProductUnit unit,
    Decimal? lastPrice,
    ShoppingCurrency? lastPriceCurrency,
  }) => throw UnimplementedError();

  @override
  Future<Product> updateProduct({
    required String productId,
    required String name,
    required ProductUnit unit,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingList> setListKind({
    required String listId,
    required bool isTemplate,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingList> createList({required String name}) =>
      throw UnimplementedError();

  @override
  Future<ShoppingList> createTemplate({required String name}) =>
      throw UnimplementedError();

  @override
  Future<ShoppingList> startPurchaseFromTemplate({
    required String templateId,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingList> renameList({
    required String listId,
    required String name,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingListItem> addItem({
    required String listId,
    required String productId,
    required Decimal quantity,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingListItem> updateItemQuantity({
    required String itemId,
    required Decimal quantity,
  }) => throw UnimplementedError();

  @override
  Future<void> removeItem({required String itemId}) =>
      throw UnimplementedError();

  @override
  Future<ShoppingListItem> buyItem({
    required String itemId,
    Decimal? price,
    ShoppingCurrency? currency,
  }) => throw UnimplementedError();

  @override
  Future<ShoppingListItem> unbuyItem({required String itemId}) =>
      throw UnimplementedError();

  @override
  Future<ShoppingList> closeList({
    required String listId,
    required String categoryId,
    DateTime? spentOn,
  }) => throw UnimplementedError();

  void dispose() {
    _listsController.close();
  }
}

ShoppingList _list({
  required String id,
  required String name,
  bool isTemplate = false,
}) {
  final timestamp = DateTime.utc(2026, 12, 8, 12);
  return ShoppingList(
    id: id,
    name: name,
    status: ShoppingListStatus.open,
    isTemplate: isTemplate,
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}

ShoppingListItem _item({
  required String id,
  required String listId,
  required String productId,
  ShoppingItemStatus status = ShoppingItemStatus.pending,
}) {
  final timestamp = DateTime.utc(2026, 12, 8, 12);
  return ShoppingListItem(
    id: id,
    listId: listId,
    productId: productId,
    quantity: Decimal.one,
    status: status,
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}

Widget _buildScreen({
  required ShoppingRepository repository,
  ValueChanged<ShoppingList>? onOpenList,
  Future<void> Function(BuildContext context)? onCreateList,
  VoidCallback? onOpenSuggestions,
  double textScale = 1.0,
}) {
  return ProviderScope(
    child: MaterialApp(
      theme: AhorraTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Builder(
        builder: (screenContext) => ShoppingScreen(
          repository: repository,
          onOpenList: onOpenList ?? (_) {},
          onCreateList: () async {
            if (onCreateList != null) {
              await onCreateList(screenContext);
              return;
            }
            final created = await showListFormSheet(
              context: screenContext,
              repository: repository,
            );
            if (created != null && onOpenList != null) {
              onOpenList(created);
            }
          },
          onOpenSuggestions: onOpenSuggestions,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'shopping tab with no lists shows "No shopping lists yet" and "Create list"',
    (tester) async {
      final repo = _FakeShoppingRepository();
      addTearDown(repo.dispose);

      await tester.pumpWidget(_buildScreen(repository: repo));
      await tester.pumpAndSettle();

      expect(find.text('Shopping'), findsOneWidget);
      expect(find.text('No shopping lists yet'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Create list'), findsOneWidget);
    },
  );

  testWidgets(
    'loading shows skeleton without spinner; error shows short copy',
    (tester) async {
      final loadingRepo = _FakeShoppingRepository(deferLists: true);
      addTearDown(loadingRepo.dispose);

      await tester.pumpWidget(_buildScreen(repository: loadingRepo));
      await tester.pump();

      expect(find.byKey(ShoppingScreen.skeletonKey), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      final errorRepo = _FakeShoppingRepository(
        listsError: StateError('db fail'),
      );
      addTearDown(errorRepo.dispose);

      await tester.pumpWidget(_buildScreen(repository: errorRepo));
      await tester.pumpAndSettle();

      expect(find.text('Could not load shopping lists.'), findsOneWidget);
      expect(find.textContaining('db fail'), findsNothing);
    },
  );

  testWidgets(
    'populated shopping tab shows open lists with pending item count and "New list" button',
    (tester) async {
      final repo = _FakeShoppingRepository(
        initialLists: [
          _list(id: 'list-2', name: 'Pharmacy'),
          _list(id: 'list-1', name: 'Weekly groceries'),
        ],
        initialItemsByList: {
          'list-2': [
            _item(id: 'i-1', listId: 'list-2', productId: 'p-1'),
            _item(
              id: 'i-2',
              listId: 'list-2',
              productId: 'p-2',
              status: ShoppingItemStatus.bought,
            ),
          ],
          'list-1': [
            _item(id: 'i-3', listId: 'list-1', productId: 'p-3'),
            _item(id: 'i-4', listId: 'list-1', productId: 'p-4'),
          ],
        },
      );
      addTearDown(repo.dispose);
      ShoppingList? opened;

      await tester.pumpWidget(
        _buildScreen(repository: repo, onOpenList: (list) => opened = list),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(OutlinedButton, 'New list'), findsOneWidget);
      expect(find.text('Pharmacy'), findsOneWidget);
      expect(find.text('1 item'), findsOneWidget);
      expect(find.text('Weekly groceries'), findsOneWidget);
      expect(find.text('2 items'), findsOneWidget);

      final pharmacyY = tester.getTopLeft(find.text('Pharmacy')).dy;
      final groceriesY = tester.getTopLeft(find.text('Weekly groceries')).dy;
      expect(pharmacyY, lessThan(groceriesY));

      await tester.tap(find.text('Weekly groceries'));
      await tester.pumpAndSettle();
      expect(opened?.id, 'list-1');
    },
  );

  testWidgets(
    'creating a list with a valid name adds it to Drift with sync enqueued and opens it; blank name shows inline error and writes nothing',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final queue = SyncQueue(db);
      final repository = DriftShoppingRepository(
        database: db,
        syncQueue: queue,
        now: () => DateTime.utc(2026, 12, 8, 12),
      );
      addTearDown(db.close);

      ShoppingList? openedList;

      try {
        await tester.pumpWidget(
          _buildScreen(
            repository: repository,
            onOpenList: (list) => openedList = list,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Create list'));
        await tester.pumpAndSettle();

        // Blank name shows inline error and writes nothing.
        await tester.enterText(find.byKey(ListFormSheet.nameFieldKey), '   ');
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(
          find.text('List name must be between 1 and 80 characters.'),
          findsOneWidget,
        );
        expect(await db.select(db.shoppingLists).get(), isEmpty);
        expect(await db.select(db.syncOutbox).get(), isEmpty);

        // Valid name saves to Drift, queues sync, closes sheet, and opens list.
        await tester.enterText(
          find.byKey(ListFormSheet.nameFieldKey),
          '  Weekend Market  ',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.byType(ListFormSheet), findsNothing);
        expect(find.text('Weekend Market'), findsOneWidget);
        expect(find.text('0 items'), findsOneWidget);
        expect(openedList?.name, 'Weekend Market');

        final storedLists = await db.select(db.shoppingLists).get();
        expect(storedLists, hasLength(1));
        expect(storedLists.single.name, 'Weekend Market');

        final outbox = await (db.select(
          db.syncOutbox,
        )..orderBy([(t) => OrderingTerm.asc(t.seq)])).get();
        expect(outbox, hasLength(1));
        expect(outbox.single.entity, 'shopping_list');
        expect(outbox.single.entityId, storedLists.single.id);
        expect(outbox.single.operation, 'upsert');
        expect(jsonDecode(outbox.single.payload), {
          'name': 'Weekend Market',
          'is_template': false,
        });
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    },
  );

  testWidgets(
    'renders without overflow at 360 dp width and 2.0 text scale in empty and populated states',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final emptyRepo = _FakeShoppingRepository();
      addTearDown(emptyRepo.dispose);

      await tester.pumpWidget(
        _buildScreen(repository: emptyRepo, textScale: 2.0),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('No shopping lists yet'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Create list'), findsOneWidget);

      final populatedRepo = _FakeShoppingRepository(
        initialLists: [
          _list(
            id: 'list-1',
            name: 'Supermarket groceries for the whole family weekend',
          ),
        ],
        initialItemsByList: {
          'list-1': [_item(id: 'i-1', listId: 'list-1', productId: 'p-1')],
        },
      );
      addTearDown(populatedRepo.dispose);

      await tester.pumpWidget(
        _buildScreen(repository: populatedRepo, textScale: 2.0),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(OutlinedButton, 'New list'), findsOneWidget);
      expect(find.text('1 item'), findsOneWidget);
    },
  );

  testWidgets(
    'app bar Suggestions action triggers onOpenSuggestions',
    (tester) async {
      final repo = _FakeShoppingRepository();
      addTearDown(repo.dispose);
      var openedSuggestions = false;

      await tester.pumpWidget(
        _buildScreen(
          repository: repo,
          onOpenSuggestions: () => openedSuggestions = true,
        ),
      );
      await tester.pumpAndSettle();

      final button = find.widgetWithText(TextButton, 'Suggestions');
      expect(button, findsOneWidget);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(openedSuggestions, isTrue);
    },
  );

  testWidgets(
    'shows open purchases above Templates and opens tapped template detail',
    (tester) async {
      final repo = _FakeShoppingRepository(
        initialLists: [
          _list(id: 'tpl-1', name: 'Butcher', isTemplate: true),
          _list(id: 'list-1', name: 'Weekly groceries'),
        ],
        initialItemsByList: {
          'tpl-1': [
            _item(id: 'i-1', listId: 'tpl-1', productId: 'p-1'),
            _item(id: 'i-2', listId: 'tpl-1', productId: 'p-2'),
          ],
          'list-1': [_item(id: 'i-3', listId: 'list-1', productId: 'p-3')],
        },
      );
      addTearDown(repo.dispose);
      ShoppingList? opened;

      await tester.pumpWidget(
        _buildScreen(repository: repo, onOpenList: (list) => opened = list),
      );
      await tester.pumpAndSettle();

      expect(find.text('Templates'), findsOneWidget);
      expect(find.text('Open purchases'), findsOneWidget);
      expect(find.text('Butcher'), findsOneWidget);
      expect(find.text('Weekly groceries'), findsOneWidget);

      final templatesY = tester.getTopLeft(find.text('Templates')).dy;
      final butcherY = tester.getTopLeft(find.text('Butcher')).dy;
      final openPurchasesY = tester.getTopLeft(find.text('Open purchases')).dy;
      final groceriesY = tester.getTopLeft(find.text('Weekly groceries')).dy;
      expect(openPurchasesY, lessThan(groceriesY));
      expect(groceriesY, lessThan(templatesY));
      expect(templatesY, lessThan(butcherY));

      await tester.tap(find.text('Butcher'));
      await tester.pumpAndSettle();
      expect(opened?.id, 'tpl-1');
    },
  );

  testWidgets(
    'create sheet defaults to Shopping list and lets user create a Store template',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final queue = SyncQueue(db);
      final repository = DriftShoppingRepository(
        database: db,
        syncQueue: queue,
        now: () => DateTime.utc(2026, 12, 8, 12),
      );
      addTearDown(db.close);
      ShoppingList? opened;

      try {
        await tester.pumpWidget(
          _buildScreen(
            repository: repository,
            onOpenList: (list) => opened = list,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Create list'));
        await tester.pumpAndSettle();

        expect(find.text('Shopping list'), findsOneWidget);
        expect(find.text('Store template'), findsOneWidget);

        await tester.tap(find.text('Store template'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(ListFormSheet.nameFieldKey),
          'Butcher',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(opened?.name, 'Butcher');
        expect(opened?.isTemplate, isTrue);

        final stored = await db.select(db.shoppingLists).getSingle();
        expect(stored.isTemplate, isTrue);

        final outbox = await db.select(db.syncOutbox).getSingle();
        expect(jsonDecode(outbox.payload), {
          'name': 'Butcher',
          'is_template': true,
        });
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    },
  );
}
