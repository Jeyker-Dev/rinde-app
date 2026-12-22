import 'dart:async';
import 'dart:convert';

import 'package:ahorra_app/app/shopping_expense_gateway.dart';
import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/ids/uuid_v5.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/money_triple.dart';
import 'package:ahorra_app/core/ui/rate_chip.dart';
import 'package:ahorra_app/core/ui/skeleton_box.dart';
import 'package:ahorra_app/core/ui/stale_rate_banner.dart';
import 'package:ahorra_app/features/expenses/data/drift_expenses_repository.dart';
import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:ahorra_app/features/shopping/data/drift_shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_expense_gateway.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/presentation/add_product_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/close_list_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/edit_quantity_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/list_form_sheet.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_list_detail_screen.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _usableRates = ShoppingRatesSnapshot(
  bcvValue: Decimal.parse('220.00'),
  usdtValue: Decimal.parse('300.00'),
  ageText: '2 h ago',
  isStale: false,
);

Widget _buildDetailScreen({
  required String listId,
  required ShoppingRepository repository,
  ShoppingExpenseGateway? expenseGateway,
  ShoppingRatesSnapshot? rates,
  DateTime? todayCaracas,
  ValueChanged<ShoppingList>? onOpenList,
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
      home: ShoppingListDetailScreen(
        listId: listId,
        repository: repository,
        expenseGateway: expenseGateway,
        rates: rates ?? _usableRates,
        todayCaracas: todayCaracas ?? DateTime.utc(2026, 12, 8),
        onOpenList: onOpenList,
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  late AppDatabase db;
  late SyncQueue queue;
  late DriftExpensesRepository expensesRepository;
  late AppShoppingExpenseGateway expenseGateway;
  late DriftShoppingRepository repository;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db);
    expensesRepository = DriftExpensesRepository(
      database: db,
      syncQueue: queue,
      now: () => DateTime.utc(2026, 12, 8, 12),
    );
    expenseGateway = AppShoppingExpenseGateway(expensesRepository);
    repository = DriftShoppingRepository(
      database: db,
      syncQueue: queue,
      expenseGateway: expenseGateway,
      now: () => DateTime.utc(2026, 12, 8, 12),
    );
  });

  tearDown(() => db.close());

  Future<List<SyncOutboxRow>> outbox() => (db.select(
    db.syncOutbox,
  )..orderBy([(t) => OrderingTerm.asc(t.seq)])).get();

  testWidgets(
    'empty list shows short hint and Add product action; renaming updates list name',
    (tester) async {
      final list = await repository.createList(name: 'Weekly');

      try {
        await tester.pumpWidget(
          _buildDetailScreen(listId: list.id, repository: repository),
        );
        await tester.pumpAndSettle();

        expect(find.text('Weekly'), findsOneWidget);
        expect(find.text('0 items'), findsOneWidget);
        expect(find.text('No products on this list yet.'), findsOneWidget);
        expect(
          find.widgetWithText(OutlinedButton, 'Add product'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(ShoppingListDetailScreen.renameButtonKey));
        await tester.pumpAndSettle();

        await tester.enterText(find.byKey(ListFormSheet.nameFieldKey), '   ');
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();
        expect(
          find.text('List name must be between 1 and 80 characters.'),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(ListFormSheet.nameFieldKey),
          'Supermarket Run',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.byType(ListFormSheet), findsNothing);
        expect(find.text('Supermarket Run'), findsOneWidget);
        final storedList = await (db.select(
          db.shoppingLists,
        )..where((t) => t.id.equals(list.id))).getSingle();
        expect(storedList.name, 'Supermarket Run');
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    },
  );

  testWidgets(
    'typing "arroz" when "Arroz" exists shows match and choosing it adds with quantity 1',
    (tester) async {
      final arroz = await repository.createProduct(
        name: 'Arroz',
        unit: ProductUnit.kg,
      );
      await repository.createProduct(name: 'Pasta', unit: ProductUnit.unit);
      final list = await repository.createList(name: 'Market');

      try {
        await tester.pumpWidget(
          _buildDetailScreen(listId: list.id, repository: repository),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(OutlinedButton, 'Add product'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(AddProductSheet.nameFieldKey),
          'arroz',
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(AddProductSheet.matchOptionKey(arroz.id)),
          findsOneWidget,
        );
        expect(find.text('Pasta'), findsNothing);

        await tester.tap(find.byKey(AddProductSheet.matchOptionKey(arroz.id)));
        await tester.pumpAndSettle();

        expect(find.byType(AddProductSheet), findsNothing);
        expect(find.text('Arroz'), findsOneWidget);
        expect(find.text('kg'), findsOneWidget);
        expect(find.text('1'), findsOneWidget);

        final items = await (db.select(
          db.shoppingListItems,
        )..where((t) => t.listId.equals(list.id))).get();
        expect(items, hasLength(1));
        expect(items.single.productId, arroz.id);
        expect(items.single.quantity, Decimal.parse('1.000'));
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    },
  );

  testWidgets(
    'creating a product with no match creates name and unit only (defaulting to unit) and adds it; duplicate case-insensitive name shows inline error',
    (tester) async {
      await repository.createProduct(name: 'Arroz', unit: ProductUnit.kg);
      final list = await repository.createList(name: 'Market');

      try {
        await tester.pumpWidget(
          _buildDetailScreen(listId: list.id, repository: repository),
        );
        await tester.pumpAndSettle();

        // Attempt to create "arroz" when "Arroz" exists -> inline error.
        await tester.tap(find.widgetWithText(OutlinedButton, 'Add product'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(AddProductSheet.nameFieldKey),
          'arroz',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Create'));
        await tester.pumpAndSettle();

        expect(
          find.text('A product with this name already exists.'),
          findsOneWidget,
        );
        expect(await db.select(db.products).get(), hasLength(1));
        expect(await db.select(db.shoppingListItems).get(), isEmpty);

        // Create a brand new product with default unit ("unit").
        await tester.enterText(
          find.byKey(AddProductSheet.nameFieldKey),
          'Panela',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Create'));
        await tester.pumpAndSettle();

        expect(find.byType(AddProductSheet), findsNothing);
        expect(find.text('Panela'), findsOneWidget);
        expect(find.text('unit'), findsOneWidget);

        final products = await db.select(db.products).get();
        final panela = products.firstWhere((p) => p.name == 'Panela');
        expect(panela.unit, ProductUnit.unit.wireValue);
        expect(panela.lastPrice, isNull);
        expect(panela.lastPriceCurrency, isNull);

        // Create another product choosing kg unit explicitly.
        await tester.tap(find.widgetWithText(OutlinedButton, 'Add product'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(AddProductSheet.nameFieldKey),
          'White Cheese',
        );
        await tester.tap(
          find.byKey(AddProductSheet.unitOptionKey(ProductUnit.kg)),
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Create'));
        await tester.pumpAndSettle();

        final updatedProducts = await db.select(db.products).get();
        final cheese = updatedProducts.firstWhere(
          (p) => p.name == 'White Cheese',
        );
        expect(cheese.unit, ProductUnit.kg.wireValue);
        expect(cheese.lastPrice, isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    },
  );

  testWidgets(
    'adding the same product twice shows a clear error and keeps one item',
    (tester) async {
      final milk = await repository.createProduct(
        name: 'Milk',
        unit: ProductUnit.l,
      );
      final list = await repository.createList(name: 'Market');
      await repository.addItem(
        listId: list.id,
        productId: milk.id,
        quantity: Decimal.one,
      );

      try {
        await tester.pumpWidget(
          _buildDetailScreen(listId: list.id, repository: repository),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(OutlinedButton, 'Add product'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(AddProductSheet.nameFieldKey),
          'Milk',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(AddProductSheet.matchOptionKey(milk.id)));
        await tester.pumpAndSettle();

        expect(
          find.text('This product is already on the list.'),
          findsOneWidget,
        );
        expect(
          await (db.select(
            db.shoppingListItems,
          )..where((t) => t.listId.equals(list.id))).get(),
          hasLength(1),
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    },
  );

  testWidgets(
    'changing quantity keeps value > 0 and 3 decimals and refuses zero or negative',
    (tester) async {
      final rice = await repository.createProduct(
        name: 'Rice',
        unit: ProductUnit.kg,
      );
      final list = await repository.createList(name: 'Market');
      final item = await repository.addItem(
        listId: list.id,
        productId: rice.id,
        quantity: Decimal.one,
      );

      try {
        await tester.pumpWidget(
          _buildDetailScreen(listId: list.id, repository: repository),
        );
        await tester.pumpAndSettle();

        // Increment with + stepper (48 dp target).
        final incrementFinder = find.byKey(
          ShoppingListDetailScreen.incrementButtonKey(item.id),
        );
        final incSize = tester.getSize(incrementFinder);
        expect(incSize.width, greaterThanOrEqualTo(48));
        expect(incSize.height, greaterThanOrEqualTo(48));

        await tester.tap(incrementFinder);
        await tester.pumpAndSettle();

        expect(find.text('2'), findsOneWidget);
        expect(
          (await (db.select(
            db.shoppingListItems,
          )..where((t) => t.listId.equals(list.id))).getSingle()).quantity,
          Decimal.parse('2.000'),
        );

        // Decrement with - stepper (48 dp target).
        final decrementFinder = find.byKey(
          ShoppingListDetailScreen.decrementButtonKey(item.id),
        );
        final decSize = tester.getSize(decrementFinder);
        expect(decSize.width, greaterThanOrEqualTo(48));
        expect(decSize.height, greaterThanOrEqualTo(48));

        await tester.tap(decrementFinder);
        await tester.pumpAndSettle();
        expect(find.text('1'), findsOneWidget);

        // Open Quantity editor sheet: refuse zero and negative, accept 3 decimals.
        await tester.tap(
          find.byKey(ShoppingListDetailScreen.quantityButtonKey(item.id)),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(EditQuantitySheet.quantityFieldKey),
          '0',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();
        expect(
          find.text('Quantity must be greater than zero.'),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(EditQuantitySheet.quantityFieldKey),
          '-2',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();
        expect(
          find.text('Quantity must be greater than zero.'),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(EditQuantitySheet.quantityFieldKey),
          '1,255',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.byType(EditQuantitySheet), findsNothing);
        expect(find.text('1,255'), findsOneWidget);
        expect(
          (await (db.select(
            db.shoppingListItems,
          )..where((t) => t.listId.equals(list.id))).getSingle()).quantity,
          Decimal.parse('1.255'),
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    },
  );

  testWidgets(
    'swiping removes pending item and shows undo snackbar; Undo restores same id and quantity without sync delete; closing snackbar commits delete',
    (tester) async {
      final rice = await repository.createProduct(
        name: 'Rice',
        unit: ProductUnit.kg,
      );
      final list = await repository.createList(name: 'Market');
      final item = await repository.addItem(
        listId: list.id,
        productId: rice.id,
        quantity: Decimal.parse('2.500'),
      );

      try {
        await tester.pumpWidget(
          _buildDetailScreen(listId: list.id, repository: repository),
        );
        await tester.pumpAndSettle();

        // Swipe left to remove.
        await tester.drag(
          find.byKey(ShoppingListDetailScreen.itemKey(item.id)),
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();

        expect(find.text('Rice'), findsNothing);
        expect(find.text('Product removed'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);

        // Tap Undo -> restores item with exact same id and quantity; no sync delete.
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        expect(find.text('Rice'), findsOneWidget);
        expect(find.text('2,500'), findsOneWidget);

        final restored = await (db.select(
          db.shoppingListItems,
        )..where((t) => t.listId.equals(list.id))).getSingle();
        expect(restored.id, item.id);
        expect(restored.quantity, Decimal.parse('2.500'));
        expect(
          (await outbox()).where((row) => row.operation == 'delete'),
          isEmpty,
        );

        // Swipe again and let snackbar time out -> commits physical delete + sync delete.
        await tester.drag(
          find.byKey(ShoppingListDetailScreen.itemKey(item.id)),
          const Offset(-500, 0),
        );
        await tester.pumpAndSettle();

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        expect(
          await (db.select(
            db.shoppingListItems,
          )..where((t) => t.listId.equals(list.id))).get(),
          isEmpty,
        );
        final deletes = (await outbox())
            .where((row) => row.operation == 'delete')
            .toList();
        expect(deletes, hasLength(1));
        expect(deletes.single.entity, 'shopping_list_item');
        expect(deletes.single.entityId, item.id);
        expect(jsonDecode(deletes.single.payload), {'list_id': list.id});
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    },
  );

  testWidgets(
    'renders list detail without overflow at 360 dp width and 2.0 text scale',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final product = await repository.createProduct(
        name: 'Extra Virgin Olive Oil Imported 1L Bottle',
        unit: ProductUnit.l,
      );
      final list = await repository.createList(
        name: 'Monthly Supermarket Big Restock List',
      );
      await repository.addItem(
        listId: list.id,
        productId: product.id,
        quantity: Decimal.parse('1.500'),
      );

      try {
        await tester.pumpWidget(
          _buildDetailScreen(
            listId: list.id,
            repository: repository,
            textScale: 2.0,
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('1,500'), findsOneWidget);
        final addProductButton = find.widgetWithText(
          OutlinedButton,
          'Add product',
        );
        await tester.scrollUntilVisible(
          addProductButton,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        expect(addProductButton, findsOneWidget);

        // Also check AddProductSheet with soft keyboard open at 360 dp & 2.0 text scale.
        await tester.tap(addProductButton);
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final createButton = find.widgetWithText(FilledButton, 'Create');
        expect(createButton, findsOneWidget);
        expect(
          tester.getRect(createButton).bottom,
          lessThanOrEqualTo(800 - 260),
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    },
  );

  group('buy mode, inline confirmation, totals, and rates', () {
    Future<void> seedTodayRates() async {
      final now = DateTime.utc(2026, 12, 8, 12);
      await db
          .into(db.exchangeRates)
          .insert(
            ExchangeRatesCompanion.insert(
              id: 'bcv-1',
              kind: 'bcv',
              value: Decimal.parse('220.00000000'),
              valueDate: '2026-12-08',
              origin: 'bcv_html',
              status: 'confirmed',
              fetchedAt: now,
            ),
          );
      await db
          .into(db.exchangeRates)
          .insert(
            ExchangeRatesCompanion.insert(
              id: 'usdt-1',
              kind: 'usdt',
              value: Decimal.parse('300.00000000'),
              valueDate: '2026-12-08',
              origin: 'binance_p2p',
              status: 'confirmed',
              fetchedAt: now,
            ),
          );
    }

    testWidgets(
      'changed price shows old price struck through in on-surface-muted during inline buy confirmation, then moves item to Bought section and updates SellUsdtCard and summary bar',
      (tester) async {
        await seedTodayRates();
        final flour = await repository.createProduct(
          name: 'Harina PAN',
          unit: ProductUnit.kg,
          lastPrice: Decimal.parse('1.25'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final list = await repository.createList(name: 'Supermarket');
        final item = await repository.addItem(
          listId: list.id,
          productId: flour.id,
          quantity: Decimal.parse('4.000'),
        );

        try {
          await tester.pumpWidget(
            _buildDetailScreen(listId: list.id, repository: repository),
          );
          await tester.pumpAndSettle();

          // List mode shows Go to store and SellUsdtCard totals ($5.00, Bs 1.100,00, 3,67 USDT).
          expect(
            find.byKey(ShoppingListDetailScreen.sellUsdtCardKey),
            findsOneWidget,
          );
          expect(
            find.byKey(ShoppingListDetailScreen.goToStoreButtonKey),
            findsOneWidget,
          );
          expect(find.textContaining('5,00'), findsWidgets);
          expect(find.textContaining('1.100,00'), findsWidgets);
          expect(find.textContaining('3,67\u00A0USDT'), findsWidgets);

          // Enter buy mode.
          await tester.tap(
            find.byKey(ShoppingListDetailScreen.goToStoreButtonKey),
          );
          await tester.pumpAndSettle();

          // Summary bar now shows disabled Finish shopping button with short note.
          final finishFinder = find.byKey(
            ShoppingListDetailScreen.finishShoppingButtonKey,
          );
          expect(finishFinder, findsOneWidget);
          final finishButton = tester.widget<FilledButton>(finishFinder);
          expect(finishButton.onPressed, isNull);

          // Checkbox is at least 48x48 dp.
          final checkboxFinder = find.byKey(
            ShoppingListDetailScreen.buyCheckboxKey(item.id),
          );
          expect(checkboxFinder, findsOneWidget);
          final checkboxSize = tester.getSize(checkboxFinder);
          expect(checkboxSize.width, greaterThanOrEqualTo(48));
          expect(checkboxSize.height, greaterThanOrEqualTo(48));

          // Tap checkbox -> opens inline price confirmation prefilled with last_price.
          await tester.tap(checkboxFinder);
          await tester.pumpAndSettle();

          final priceField = find.byKey(
            ShoppingListDetailScreen.priceFieldKey(item.id),
          );
          expect(priceField, findsOneWidget);
          expect(tester.widget<TextField>(priceField).controller?.text, '1,25');

          // Change price -> old price ($ 1,25) shown struck through in on-surface-muted.
          await tester.enterText(priceField, '1,40');
          await tester.pumpAndSettle();

          final oldPriceFinder = find.byKey(
            ShoppingListDetailScreen.oldPriceStrikeKey(item.id),
          );
          expect(oldPriceFinder, findsOneWidget);
          final oldPriceText = tester.widget<Text>(oldPriceFinder);
          expect(oldPriceText.data, '\$ 1,25');
          expect(oldPriceText.style?.decoration, TextDecoration.lineThrough);
          expect(
            oldPriceText.style?.color,
            AhorraTheme.light().colorScheme.onSurfaceVariant,
          );

          // Confirm price -> moves item to Bought section, updates totals ($5.60).
          await tester.tap(
            find.byKey(ShoppingListDetailScreen.confirmPriceButtonKey(item.id)),
          );
          await tester.pumpAndSettle();

          expect(find.text('Bought'), findsOneWidget);
          expect(find.textContaining('5,60'), findsWidgets);

          final storedItem = await (db.select(
            db.shoppingListItems,
          )..where((t) => t.id.equals(item.id))).getSingle();
          expect(storedItem.status, ShoppingItemStatus.bought.wireValue);
          expect(storedItem.boughtPrice, Decimal.parse('1.40'));

          // Correcting bought item opens the same inline confirmation and preserves bought_at.
          await tester.tap(
            find.byKey(
              ShoppingListDetailScreen.correctBoughtPriceButtonKey(item.id),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(
              ShoppingListDetailScreen.currencyOptionKey(
                item.id,
                ShoppingCurrency.ves,
              ),
            ),
          );
          await tester.enterText(
            find.byKey(ShoppingListDetailScreen.priceFieldKey(item.id)),
            '330,00',
          );
          final confirmCorrectFinder = find.byKey(
            ShoppingListDetailScreen.confirmPriceButtonKey(item.id),
          );
          await tester.ensureVisible(confirmCorrectFinder);
          await tester.tap(confirmCorrectFinder);
          await tester.pumpAndSettle();

          final correctedItem = await (db.select(
            db.shoppingListItems,
          )..where((t) => t.id.equals(item.id))).getSingle();
          expect(correctedItem.boughtPrice, Decimal.parse('330.00'));
          expect(correctedItem.boughtCurrency, 'ves');

          // Unbuying from the bought row returns it to pending.
          await tester.tap(
            find.byKey(ShoppingListDetailScreen.buyCheckboxKey(item.id)),
          );
          await tester.pumpAndSettle();

          final unboughtItem = await (db.select(
            db.shoppingListItems,
          )..where((t) => t.id.equals(item.id))).getSingle();
          expect(unboughtItem.status, ShoppingItemStatus.pending.wireValue);
          expect(find.text('Bought'), findsNothing);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );

    testWidgets(
      'missing rates shows StaleRateBanner, omits Bs and USDT values without zeros, and refuses buying with a clear message',
      (tester) async {
        final milk = await repository.createProduct(
          name: 'Milk',
          unit: ProductUnit.l,
          lastPrice: Decimal.parse('2.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: milk.id,
          quantity: Decimal.one,
        );

        const missingRates = ShoppingRatesSnapshot(
          bcvValue: null,
          usdtValue: null,
          ageText: 'No data',
          isStale: false,
        );

        try {
          await tester.pumpWidget(
            _buildDetailScreen(
              listId: list.id,
              repository: repository,
              rates: missingRates,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(StaleRateBanner), findsOneWidget);
          expect(
            find.textContaining(RegExp(r'(^|[\s\u00A0])Bs[\s\u00A0]\d')),
            findsNothing,
          );
          expect(
            find.textContaining(RegExp(r'(^|[\s\u00A0])0,00([\s\u00A0]|$)')),
            findsNothing,
          );
          expect(
            find.textContaining(RegExp(r'\d,\d{2}[\s\u00A0]USDT')),
            findsNothing,
          );
          expect(find.textContaining('Sell '), findsNothing);

          // Enter buy mode and tap checkbox -> refuses with clear message, writes nothing.
          await tester.tap(
            find.byKey(ShoppingListDetailScreen.goToStoreButtonKey),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(ShoppingListDetailScreen.buyCheckboxKey(item.id)),
          );
          await tester.pumpAndSettle();

          expect(
            find.text("Today's BCV and USDT rates are required before buying."),
            findsOneWidget,
          );
          final storedItem = await (db.select(
            db.shoppingListItems,
          )..where((t) => t.id.equals(item.id))).getSingle();
          expect(storedItem.status, ShoppingItemStatus.pending.wireValue);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );

    testWidgets(
      'stale rates shows StaleRateBanner and RateChip warning, still computes Bs and USDT totals, and allows buying',
      (tester) async {
        // Seed yesterday's rates in Drift so repository.buyItem uses them.
        await db
            .into(db.exchangeRates)
            .insert(
              ExchangeRatesCompanion.insert(
                id: 'bcv-yesterday',
                kind: 'bcv',
                value: Decimal.parse('220.00000000'),
                valueDate: '2026-12-07',
                origin: 'bcv_html',
                status: 'confirmed',
                fetchedAt: DateTime.utc(2026, 12, 7, 12),
              ),
            );
        await db
            .into(db.exchangeRates)
            .insert(
              ExchangeRatesCompanion.insert(
                id: 'usdt-yesterday',
                kind: 'usdt',
                value: Decimal.parse('300.00000000'),
                valueDate: '2026-12-07',
                origin: 'binance_p2p',
                status: 'confirmed',
                fetchedAt: DateTime.utc(2026, 12, 7, 12),
              ),
            );

        final milk = await repository.createProduct(
          name: 'Milk',
          unit: ProductUnit.l,
          lastPrice: Decimal.parse('2.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: milk.id,
          quantity: Decimal.one,
        );

        final staleRates = ShoppingRatesSnapshot(
          bcvValue: Decimal.parse('220.00'),
          usdtValue: Decimal.parse('300.00'),
          bcvValueDate: DateTime.utc(2026, 12, 7),
          usdtValueDate: DateTime.utc(2026, 12, 7),
          ageText: '14 h ago',
          isStale: true,
        );

        try {
          await tester.pumpWidget(
            _buildDetailScreen(
              listId: list.id,
              repository: repository,
              rates: staleRates,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(StaleRateBanner), findsOneWidget);
          expect(find.text('Outdated rate · last: 14 h ago'), findsOneWidget);
          expect(
            find.byWidgetPredicate((w) => w is RateChip && w.isStale),
            findsOneWidget,
          );
          expect(find.textContaining('440,00'), findsWidgets);
          expect(find.textContaining('1,47\u00A0USDT'), findsWidgets);
          expect(
            find.text(
              'Rates used: BCV 220,00 · USDT/Bs 300,00 · rate from 07/12 · paid in Bs at BCV rate',
            ),
            findsOneWidget,
          );

          await tester.tap(
            find.byKey(ShoppingListDetailScreen.goToStoreButtonKey),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(ShoppingListDetailScreen.buyCheckboxKey(item.id)),
          );
          await tester.pumpAndSettle();

          expect(
            find.text("Today's BCV and USDT rates are required before buying."),
            findsNothing,
          );
          expect(find.text('Using rate from 07/12'), findsOneWidget);
          expect(
            find.byKey(ShoppingListDetailScreen.confirmPriceButtonKey(item.id)),
            findsOneWidget,
          );

          await tester.tap(
            find.byKey(ShoppingListDetailScreen.confirmPriceButtonKey(item.id)),
          );
          await tester.pumpAndSettle();

          final storedItem = await (db.select(
            db.shoppingListItems,
          )..where((t) => t.id.equals(item.id))).getSingle();
          expect(storedItem.status, ShoppingItemStatus.bought.wireValue);
          final storedPrice = await (db.select(
            db.productPrices,
          )..where((t) => t.listItemId.equals(item.id))).getSingle();
          expect(storedPrice.bcvRateDate, '2026-12-07');
          expect(storedPrice.usdtRateDate, '2026-12-07');
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );

    testWidgets(
      'renders detail screen with summary bar and inline buy confirmation without overflow or keyboard overlap at 360 dp and 2.0 text scale',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await seedTodayRates();
        final product = await repository.createProduct(
          name: 'Extra Virgin Olive Oil Imported 1L Bottle',
          unit: ProductUnit.l,
          lastPrice: Decimal.parse('9.50'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final list = await repository.createList(
          name: 'Monthly Supermarket Big Restock List',
        );
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.parse('1.500'),
        );

        try {
          await tester.pumpWidget(
            _buildDetailScreen(
              listId: list.id,
              repository: repository,
              textScale: 2.0,
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(
            find.byKey(ShoppingListDetailScreen.summaryBarKey),
            findsOneWidget,
          );

          await tester.tap(
            find.byKey(ShoppingListDetailScreen.goToStoreButtonKey),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          await tester.tap(
            find.byKey(ShoppingListDetailScreen.buyCheckboxKey(item.id)),
          );
          await tester.pumpAndSettle();

          tester.view.viewInsets = const FakeViewPadding(bottom: 260);
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          final summaryRect = tester.getRect(
            find.byKey(ShoppingListDetailScreen.summaryBarKey),
          );
          expect(summaryRect.bottom, lessThanOrEqualTo(800 - 260));
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );

    testWidgets(
      'detail screen and summary bar show stored-rate value for a bought item after today rate changed',
      (tester) async {
        final day1Repo = DriftShoppingRepository(
          database: db,
          syncQueue: queue,
          expenseGateway: expenseGateway,
          now: () => DateTime.utc(2026, 12, 1, 12),
        );
        await db
            .into(db.exchangeRates)
            .insert(
              ExchangeRatesCompanion.insert(
                id: 'bcv-day1',
                kind: 'bcv',
                value: Decimal.parse('100.00000000'),
                valueDate: '2026-12-01',
                origin: 'bcv_html',
                status: 'confirmed',
                fetchedAt: DateTime.utc(2026, 12, 1, 12),
              ),
            );
        await db
            .into(db.exchangeRates)
            .insert(
              ExchangeRatesCompanion.insert(
                id: 'usdt-day1',
                kind: 'usdt',
                value: Decimal.parse('120.00000000'),
                valueDate: '2026-12-01',
                origin: 'binance_p2p',
                status: 'confirmed',
                fetchedAt: DateTime.utc(2026, 12, 1, 12),
              ),
            );

        final coffee = await day1Repo.createProduct(
          name: 'Coffee',
          unit: ProductUnit.kg,
          lastPrice: Decimal.parse('2.00'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final list = await day1Repo.createList(name: 'Market');
        final item = await day1Repo.addItem(
          listId: list.id,
          productId: coffee.id,
          quantity: Decimal.parse('1.500'),
        );
        await day1Repo.buyItem(itemId: item.id);

        final todaysRates = ShoppingRatesSnapshot(
          bcvValue: Decimal.parse('200.00'),
          usdtValue: Decimal.parse('240.00'),
          bcvValueDate: DateTime.utc(2026, 12, 8),
          usdtValueDate: DateTime.utc(2026, 12, 8),
          ageText: '1 h ago',
          isStale: false,
        );

        try {
          await tester.pumpWidget(
            _buildDetailScreen(
              listId: list.id,
              repository: repository,
              rates: todaysRates,
            ),
          );
          await tester.pumpAndSettle();

          final summaryBar = find.byKey(ShoppingListDetailScreen.summaryBarKey);
          final sellUsdtCard = find.byKey(
            ShoppingListDetailScreen.sellUsdtCardKey,
          );

          expect(
            find.descendant(
              of: summaryBar,
              matching: find.textContaining('3,00'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: summaryBar,
              matching: find.textContaining('300,00'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: summaryBar,
              matching: find.textContaining('2,50\u00A0USDT'),
            ),
            findsOneWidget,
          );

          expect(
            find.descendant(
              of: sellUsdtCard,
              matching: find.textContaining('3,00'),
            ),
            findsWidgets,
          );
          expect(
            find.descendant(
              of: sellUsdtCard,
              matching: find.textContaining('300,00'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: sellUsdtCard,
              matching: find.textContaining('2,50\u00A0USDT'),
            ),
            findsOneWidget,
          );
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );
  });

  group('close list sheet and read-only closed state', () {
    Future<void> seedTodayRatesAndCategories() async {
      final now = DateTime.utc(2026, 12, 8, 12);
      await db
          .into(db.exchangeRates)
          .insert(
            ExchangeRatesCompanion.insert(
              id: 'bcv-1',
              kind: 'bcv',
              value: Decimal.parse('220.00000000'),
              valueDate: '2026-12-08',
              origin: 'bcv_html',
              status: 'confirmed',
              fetchedAt: now,
            ),
          );
      await db
          .into(db.exchangeRates)
          .insert(
            ExchangeRatesCompanion.insert(
              id: 'usdt-1',
              kind: 'usdt',
              value: Decimal.parse('300.00000000'),
              valueDate: '2026-12-08',
              origin: 'binance_p2p',
              status: 'confirmed',
              fetchedAt: now,
            ),
          );
      await db
          .into(db.expenseCategories)
          .insert(
            ExpenseCategoriesCompanion.insert(
              id: DefaultCategories.groceriesId,
              name: 'Groceries',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.expenseCategories)
          .insert(
            ExpenseCategoriesCompanion.insert(
              id: DefaultCategories.servicesId,
              name: 'Services',
              createdAt: now,
              updatedAt: now,
            ),
          );
    }

    testWidgets(
      'Finish shopping is disabled with no bought items and shows the hint',
      (tester) async {
        final milk = await repository.createProduct(
          name: 'Milk',
          unit: ProductUnit.l,
        );
        final list = await repository.createList(name: 'Market');
        await repository.addItem(
          listId: list.id,
          productId: milk.id,
          quantity: Decimal.one,
        );

        try {
          await tester.pumpWidget(
            _buildDetailScreen(
              listId: list.id,
              repository: repository,
              expenseGateway: expenseGateway,
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(ShoppingListDetailScreen.goToStoreButtonKey),
          );
          await tester.pumpAndSettle();

          final finishFinder = find.byKey(
            ShoppingListDetailScreen.finishShoppingButtonKey,
          );
          expect(finishFinder, findsOneWidget);
          expect(tester.widget<FilledButton>(finishFinder).onPressed, isNull);
          expect(
            find.text('Buy at least one item to close the list'),
            findsOneWidget,
          );
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );

    testWidgets(
      'closing a list with bought USD items requires category, writes expense, updates list to read-only, and hides edit controls',
      (tester) async {
        await seedTodayRatesAndCategories();
        final rice = await repository.createProduct(
          name: 'Rice',
          unit: ProductUnit.kg,
        );
        final oil = await repository.createProduct(
          name: 'Oil',
          unit: ProductUnit.l,
        );
        final pendingExtra = await repository.createProduct(
          name: 'Cookies',
          unit: ProductUnit.unit,
        );
        final list = await repository.createList(name: 'Weekly Market');
        final item1 = await repository.addItem(
          listId: list.id,
          productId: rice.id,
          quantity: Decimal.parse('2.000'),
        );
        final item2 = await repository.addItem(
          listId: list.id,
          productId: oil.id,
          quantity: Decimal.one,
        );
        final pendingItem = await repository.addItem(
          listId: list.id,
          productId: pendingExtra.id,
          quantity: Decimal.one,
        );
        await repository.buyItem(
          itemId: item1.id,
          price: Decimal.parse('1.50'),
          currency: ShoppingCurrency.usd,
        );
        await repository.buyItem(
          itemId: item2.id,
          price: Decimal.parse('5.00'),
          currency: ShoppingCurrency.usd,
        );

        try {
          await tester.pumpWidget(
            _buildDetailScreen(
              listId: list.id,
              repository: repository,
              expenseGateway: expenseGateway,
            ),
          );
          await tester.pumpAndSettle();

          // Enter buy mode; boughtCount > 0 enables Finish shopping.
          await tester.tap(
            find.byKey(ShoppingListDetailScreen.goToStoreButtonKey),
          );
          await tester.pumpAndSettle();

          final finishFinder = find.byKey(
            ShoppingListDetailScreen.finishShoppingButtonKey,
          );
          expect(
            tester.widget<FilledButton>(finishFinder).onPressed,
            isNotNull,
          );

          await tester.tap(finishFinder);
          await tester.pumpAndSettle();

          expect(find.byType(CloseListSheet), findsOneWidget);
          expect(find.text('Close shopping list'), findsOneWidget);
          expect(find.text('Weekly Market'), findsWidgets);
          expect(find.text('2 bought items'), findsOneWidget);
          expect(find.byType(MoneyTriple), findsOneWidget);
          expect(find.text('Category'), findsOneWidget);
          expect(find.text('Date'), findsOneWidget);

          // Save expense is disabled before choosing a category.
          final saveButtonFinder = find.widgetWithText(
            FilledButton,
            'Save expense',
          );
          expect(saveButtonFinder, findsOneWidget);
          expect(
            tester.widget<FilledButton>(saveButtonFinder).onPressed,
            isNull,
          );

          // Choose Groceries category -> Save expense becomes enabled.
          await tester.tap(
            find.byKey(
              CloseListSheet.categoryOptionKey(DefaultCategories.groceriesId),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.widget<FilledButton>(saveButtonFinder).onPressed,
            isNotNull,
          );

          await tester.tap(saveButtonFinder);
          await tester.pumpAndSettle();

          expect(find.byType(CloseListSheet), findsNothing);

          // Expense created with deterministic uuid5 id and appears in expenses stream.
          final expectedExpenseId = uuidV5(
            '6f3e2c7d-9b5a-4e82-8f1c-3d4e5a6b7c8d',
            list.id,
          );
          final expenses = await tester.runAsync(
            () => expensesRepository.watchMonth(2026, 12).first,
          );
          expect(expenses, hasLength(1));
          expect(expenses!.single.id, expectedExpenseId);
          expect(expenses.single.amount, Decimal.parse('8.00'));
          expect(expenses.single.note, 'Shopping list: Weekly Market');

          // Detail screen is now read-only with Closed on <date> and edit controls hidden.
          expect(find.textContaining('Closed on '), findsOneWidget);
          expect(
            find.byKey(ShoppingListDetailScreen.renameButtonKey),
            findsNothing,
          );
          expect(
            find.byKey(ShoppingListDetailScreen.summaryBarKey),
            findsNothing,
          );
          expect(
            find.widgetWithText(OutlinedButton, 'Add product'),
            findsNothing,
          );
          expect(
            find.byKey(ShoppingListDetailScreen.buyCheckboxKey(item1.id)),
            findsNothing,
          );
          expect(
            find.byKey(
              ShoppingListDetailScreen.correctBoughtPriceButtonKey(item1.id),
            ),
            findsNothing,
          );
          expect(
            find.byKey(
              ShoppingListDetailScreen.incrementButtonKey(pendingItem.id),
            ),
            findsNothing,
          );
          expect(
            find.byKey(
              ShoppingListDetailScreen.decrementButtonKey(pendingItem.id),
            ),
            findsNothing,
          );
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );

    testWidgets(
      'missing rates in close sheet disables Save expense, shows clear message, and writes nothing',
      (tester) async {
        await seedTodayRatesAndCategories();
        final milk = await repository.createProduct(
          name: 'Milk',
          unit: ProductUnit.l,
        );
        final list = await repository.createList(name: 'Market');
        final item = await repository.addItem(
          listId: list.id,
          productId: milk.id,
          quantity: Decimal.one,
        );
        await repository.buyItem(
          itemId: item.id,
          price: Decimal.parse('2.50'),
          currency: ShoppingCurrency.usd,
        );

        const missingRates = ShoppingRatesSnapshot(
          bcvValue: null,
          usdtValue: null,
          ageText: 'No data',
          isStale: false,
        );

        try {
          await tester.pumpWidget(
            _buildDetailScreen(
              listId: list.id,
              repository: repository,
              expenseGateway: expenseGateway,
              rates: missingRates,
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(ShoppingListDetailScreen.goToStoreButtonKey),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(ShoppingListDetailScreen.finishShoppingButtonKey),
          );
          await tester.pumpAndSettle();

          expect(find.byType(CloseListSheet), findsOneWidget);
          expect(
            find.textContaining('BCV and USDT rates are required'),
            findsOneWidget,
          );

          await tester.tap(
            find.byKey(
              CloseListSheet.categoryOptionKey(DefaultCategories.groceriesId),
            ),
          );
          await tester.pumpAndSettle();

          final saveFinder = find.widgetWithText(FilledButton, 'Save expense');
          expect(tester.widget<FilledButton>(saveFinder).onPressed, isNull);
          expect(await db.select(db.expenses).get(), isEmpty);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );

    testWidgets(
      'renders close sheet and closed list without overflow at 360 dp and 2.0 text scale',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await seedTodayRatesAndCategories();
        final product = await repository.createProduct(
          name: 'Extra Virgin Olive Oil Imported 1L Bottle',
          unit: ProductUnit.l,
        );
        final list = await repository.createList(
          name: 'Monthly Supermarket Big Restock List',
        );
        final item = await repository.addItem(
          listId: list.id,
          productId: product.id,
          quantity: Decimal.parse('2.000'),
        );
        await repository.buyItem(
          itemId: item.id,
          price: Decimal.parse('9.50'),
          currency: ShoppingCurrency.usd,
        );

        try {
          await tester.pumpWidget(
            _buildDetailScreen(
              listId: list.id,
              repository: repository,
              expenseGateway: expenseGateway,
              textScale: 2.0,
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(ShoppingListDetailScreen.goToStoreButtonKey),
          );
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(ShoppingListDetailScreen.finishShoppingButtonKey),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Select category (scrolling within the sheet at 2.0 text scale) and
          // verify Save expense remains visible with simulated keyboard.
          final categoryFinder = find.byKey(
            CloseListSheet.categoryOptionKey(DefaultCategories.groceriesId),
          );
          await tester.ensureVisible(categoryFinder);
          await tester.pumpAndSettle();
          await tester.tap(categoryFinder);
          await tester.pumpAndSettle();

          tester.view.viewInsets = const FakeViewPadding(bottom: 240);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final saveFinder = find.widgetWithText(FilledButton, 'Save expense');
          expect(
            tester.getRect(saveFinder).bottom,
            lessThanOrEqualTo(800 - 240),
          );

          tester.view.viewInsets = FakeViewPadding.zero;
          await tester.pumpAndSettle();

          await tester.tap(saveFinder);
          await tester.pumpAndSettle();

          // Closed list view at 360 dp & 2.0 text scale has no overflow.
          expect(tester.takeException(), isNull);
          expect(find.textContaining('Closed on '), findsOneWidget);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );

    testWidgets(
      'close sheet handles loading, error, empty categories, and mixed currency Bs display',
      (tester) async {
        await seedTodayRatesAndCategories();
        final coffee = await repository.createProduct(
          name: 'Coffee',
          unit: ProductUnit.kg,
        );
        final bread = await repository.createProduct(
          name: 'Bread',
          unit: ProductUnit.unit,
        );
        final list = await repository.createList(name: 'Mixed');
        final item1 = await repository.addItem(
          listId: list.id,
          productId: coffee.id,
          quantity: Decimal.one,
        );
        final item2 = await repository.addItem(
          listId: list.id,
          productId: bread.id,
          quantity: Decimal.one,
        );
        await repository.buyItem(
          itemId: item1.id,
          price: Decimal.parse('2.00'),
          currency: ShoppingCurrency.usd,
        );
        await repository.buyItem(
          itemId: item2.id,
          price: Decimal.parse('160.00'),
          currency: ShoppingCurrency.ves,
        );

        final items = (await tester.runAsync(
          () => repository.watchListItems(list.id).first,
        ))!;
        final categoriesController =
            StreamController<List<ShoppingExpenseCategory>>();
        addTearDown(categoriesController.close);
        final controllableGateway = _FakeCloseGateway(
          categoriesController.stream,
        );

        try {
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: AhorraTheme.light(),
                home: Scaffold(
                  body: CloseListSheet(
                    listId: list.id,
                    listName: list.name,
                    items: items,
                    repository: repository,
                    expenseGateway: controllableGateway,
                    rates: _usableRates,
                    todayCaracas: DateTime.utc(2026, 12, 8),
                  ),
                ),
              ),
            ),
          );

          // Loading categories state shows skeleton and keeps Save disabled.
          expect(find.byType(SkeletonBox), findsOneWidget);
          expect(find.textContaining('Currency used: Bs'), findsOneWidget);
          expect(find.textContaining('600,00'), findsWidgets);
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Save expense'),
                )
                .onPressed,
            isNull,
          );

          // Empty categories state.
          categoriesController.add(const []);
          await tester.pumpAndSettle();
          expect(find.text('No active categories available.'), findsOneWidget);

          // Error categories state.
          categoriesController.addError(StateError('boom'));
          await tester.pumpAndSettle();
          expect(find.text('Could not load categories.'), findsOneWidget);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );

    testWidgets(
      'template detail hides buy mode and Finish shopping, keeps editing, and New purchase creates and opens an open copy',
      (tester) async {
        final beef = await repository.createProduct(
          name: 'Beef',
          unit: ProductUnit.kg,
        );
        final template = await repository.createTemplate(name: 'Butcher');
        await repository.addItem(
          listId: template.id,
          productId: beef.id,
          quantity: Decimal.parse('2.000'),
        );
        ShoppingList? openedPurchase;

        try {
          await tester.pumpWidget(
            _buildDetailScreen(
              listId: template.id,
              repository: repository,
              expenseGateway: expenseGateway,
              onOpenList: (created) => openedPurchase = created,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Butcher'), findsOneWidget);
          expect(find.text('Go to store'), findsNothing);
          expect(find.text('Finish shopping'), findsNothing);
          expect(
            find.byKey(ShoppingListDetailScreen.summaryBarKey),
            findsNothing,
          );
          expect(
            find.widgetWithText(OutlinedButton, 'Add product'),
            findsOneWidget,
          );
          expect(
            find.byKey(ShoppingListDetailScreen.renameButtonKey),
            findsOneWidget,
          );

          final newPurchaseButton = find.byKey(
            ShoppingListDetailScreen.newPurchaseButtonKey,
          );
          expect(newPurchaseButton, findsOneWidget);
          expect(find.text('New purchase'), findsOneWidget);
          await tester.tap(newPurchaseButton);
          await tester.pumpAndSettle();

          expect(openedPurchase, isNotNull);
          expect(openedPurchase!.id, isNot(template.id));
          expect(openedPurchase!.name, 'Butcher');
          expect(openedPurchase!.isTemplate, isFalse);
          expect(openedPurchase!.status.wireValue, 'open');

          final copiedItems = await (db.select(
            db.shoppingListItems,
          )..where((t) => t.listId.equals(openedPurchase!.id))).get();
          expect(copiedItems, hasLength(1));
          expect(copiedItems.single.productId, beef.id);
          expect(copiedItems.single.quantity, Decimal.parse('2.000'));
          expect(copiedItems.single.status, 'pending');

          final templateItems = await (db.select(
            db.shoppingListItems,
          )..where((t) => t.listId.equals(template.id))).get();
          expect(templateItems, hasLength(1));
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );
  });
}

class _FakeCloseGateway implements ShoppingExpenseGateway {
  _FakeCloseGateway(this._stream);

  final Stream<List<ShoppingExpenseCategory>> _stream;

  @override
  Stream<List<ShoppingExpenseCategory>> watchActiveCategories() => _stream;

  @override
  Future<void> createExpense({
    required String id,
    required String categoryId,
    required Decimal amount,
    required ShoppingCurrency currency,
    required DateTime spentOn,
    required String note,
  }) async {}
}
