import 'dart:async';

import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/price_tag.dart';
import 'package:ahorra_app/core/ui/rate_chip.dart';
import 'package:ahorra_app/core/ui/stale_rate_banner.dart';
import 'package:ahorra_app/core/ui/ticket_card.dart';
import 'package:ahorra_app/features/shopping/data/drift_shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_recommendations.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_repository.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_totals.dart';
import 'package:ahorra_app/features/shopping/presentation/sell_usdt_card.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_providers.dart';
import 'package:ahorra_app/features/shopping/presentation/shopping_recommendations_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _StubShoppingRepository implements ShoppingRepository {
  _StubShoppingRepository({this.defer = false, this.error});

  final bool defer;
  final Object? error;
  final _purchasesController =
      StreamController<List<PurchaseRecord>>.broadcast();
  final _productsController = StreamController<List<Product>>.broadcast();

  @override
  Stream<List<PurchaseRecord>> watchPurchaseRecords() async* {
    if (error != null) {
      yield* Stream<List<PurchaseRecord>>.error(error!);
      return;
    }
    if (!defer) yield const [];
    yield* _purchasesController.stream;
  }

  @override
  Stream<List<Product>> watchActiveProducts() async* {
    if (!defer) yield const [];
    yield* _productsController.stream;
  }

  @override
  Stream<List<ShoppingList>> watchOpenLists() => Stream.value(const []);

  @override
  Stream<List<ShoppingList>> watchTemplates() => Stream.value(const []);

  @override
  Stream<List<ShoppingList>> watchOpenPurchases() => Stream.value(const []);

  @override
  Stream<ShoppingList?> watchList(String listId) => Stream.value(null);

  @override
  Stream<List<ShoppingListItem>> watchListItems(String listId) =>
      Stream.value(const []);

  @override
  Stream<Map<String, PurchaseRates>> watchListPurchaseRates(String listId) =>
      Stream.value(const {});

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
    _purchasesController.close();
    _productsController.close();
  }
}

final _usableRates = ShoppingRatesSnapshot(
  bcvValue: Decimal.parse('220.00'),
  usdtValue: Decimal.parse('300.00'),
  ageText: '2 h ago',
  isStale: false,
);

Widget _buildScreen({
  required ShoppingRepository repository,
  DateTime? todayCaracas,
  ShoppingRatesSnapshot? rates,
  VoidCallback? onAddPurchase,
  VoidCallback? onOpenRates,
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
      home: ShoppingRecommendationsScreen(
        repository: repository,
        todayCaracas: todayCaracas ?? DateTime.utc(2026, 12, 8),
        rates: rates,
        onAddPurchase: onAddPurchase,
        onOpenRates: onOpenRates,
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  group('ShoppingRecommendationsScreen', () {
    testWidgets(
      'empty state shows "No purchases recorded yet" and "Add purchase" button that navigates back',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        final queue = SyncQueue(db);
        final repository = DriftShoppingRepository(
          database: db,
          syncQueue: queue,
          now: () => DateTime.utc(2026, 12, 8, 12),
        );
        addTearDown(db.close);

        var addPurchaseTapped = false;
        try {
          await tester.pumpWidget(
            _buildScreen(
              repository: repository,
              rates: _usableRates,
              onAddPurchase: () => addPurchaseTapped = true,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('No purchases recorded yet'), findsOneWidget);
          final addPurchaseButton = find.widgetWithText(
            FilledButton,
            'Add purchase',
          );
          expect(addPurchaseButton, findsOneWidget);

          await tester.tap(addPurchaseButton);
          await tester.pumpAndSettle();
          expect(addPurchaseTapped, isTrue);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );

    testWidgets(
      'list with two items shows RateChip, TicketCard, PriceTag, and SellUsdtCard totals',
      (tester) async {
        var now = DateTime.utc(2026, 12, 1, 12);
        final db = AppDatabase(NativeDatabase.memory());
        final queue = SyncQueue(db, now: () => now);
        final repository = DriftShoppingRepository(
          database: db,
          syncQueue: queue,
          now: () => now,
        );
        addTearDown(db.close);

        Future<void> seedRates(String dateIso) async {
          await db
              .into(db.exchangeRates)
              .insert(
                ExchangeRatesCompanion.insert(
                  id: 'bcv-$dateIso',
                  kind: 'bcv',
                  value: Decimal.parse('220.00000000'),
                  valueDate: dateIso,
                  origin: 'bcv_html',
                  status: 'confirmed',
                  fetchedAt: now,
                ),
              );
          await db
              .into(db.exchangeRates)
              .insert(
                ExchangeRatesCompanion.insert(
                  id: 'usdt-$dateIso',
                  kind: 'usdt',
                  value: Decimal.parse('300.00000000'),
                  valueDate: dateIso,
                  origin: 'binance_p2p',
                  status: 'confirmed',
                  fetchedAt: now,
                ),
              );
        }

        final flour = await repository.createProduct(
          name: 'Harina PAN',
          unit: ProductUnit.kg,
          lastPrice: Decimal.parse('1.25'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );
        final cheese = await repository.createProduct(
          name: 'White Cheese',
          unit: ProductUnit.kg,
          lastPrice: Decimal.parse('8.50'),
          lastPriceCurrency: ShoppingCurrency.usd,
        );

        final list1 = await repository.createList(name: 'Week 1');
        final list2 = await repository.createList(name: 'Week 2');

        await seedRates('2026-12-01');
        final f1 = await repository.addItem(
          listId: list1.id,
          productId: flour.id,
          quantity: Decimal.parse('4.000'),
        );
        final c1 = await repository.addItem(
          listId: list1.id,
          productId: cheese.id,
          quantity: Decimal.parse('1.000'),
        );
        await repository.buyItem(itemId: f1.id);
        await repository.buyItem(itemId: c1.id);

        now = DateTime.utc(2026, 12, 8, 12);
        await seedRates('2026-12-08');
        final f2 = await repository.addItem(
          listId: list2.id,
          productId: flour.id,
          quantity: Decimal.parse('4.000'),
        );
        final c2 = await repository.addItem(
          listId: list2.id,
          productId: cheese.id,
          quantity: Decimal.parse('1.000'),
        );
        await repository.buyItem(itemId: f2.id);
        await repository.buyItem(itemId: c2.id);

        try {
          await tester.pumpWidget(
            _buildScreen(
              repository: repository,
              todayCaracas: DateTime.utc(2026, 12, 8),
              rates: _usableRates,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(RateChip), findsOneWidget);
          expect(find.byType(TicketCard), findsNWidgets(2));
          expect(find.byType(PriceTag), findsNWidgets(2));
          expect(find.byType(SellUsdtCard), findsOneWidget);

          expect(find.text('Harina PAN'), findsOneWidget);
          expect(find.text('White Cheese'), findsOneWidget);
          expect(find.textContaining('every 7 days'), findsNWidgets(2));
          expect(find.text('\$ 1,25 / unit'), findsOneWidget);
          expect(find.text('\$ 8,50 / unit'), findsOneWidget);

          // 4 * 1.25 + 1 * 8.50 = 13.50 USD; * 220 = Bs 2.970,00; / 300 = 9,90 USDT.
          expect(find.text('\$ 13,50'), findsOneWidget);
          expect(find.text('Bs\u00A02.970,00'), findsOneWidget);
          expect(find.text('Sell\u00A09,90\u00A0USDT'), findsOneWidget);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );

    testWidgets('total shows — (not 0) when no rate exists', (tester) async {
      var now = DateTime.utc(2026, 12, 1, 12);
      final db = AppDatabase(NativeDatabase.memory());
      final queue = SyncQueue(db, now: () => now);
      final repository = DriftShoppingRepository(
        database: db,
        syncQueue: queue,
        now: () => now,
      );
      addTearDown(db.close);

      Future<void> seedRates(String dateIso) async {
        await db
            .into(db.exchangeRates)
            .insert(
              ExchangeRatesCompanion.insert(
                id: 'bcv-$dateIso',
                kind: 'bcv',
                value: Decimal.parse('220.00000000'),
                valueDate: dateIso,
                origin: 'bcv_html',
                status: 'confirmed',
                fetchedAt: now,
              ),
            );
        await db
            .into(db.exchangeRates)
            .insert(
              ExchangeRatesCompanion.insert(
                id: 'usdt-$dateIso',
                kind: 'usdt',
                value: Decimal.parse('300.00000000'),
                valueDate: dateIso,
                origin: 'binance_p2p',
                status: 'confirmed',
                fetchedAt: now,
              ),
            );
      }

      final bread = await repository.createProduct(
        name: 'Bread',
        unit: ProductUnit.unit,
        lastPrice: Decimal.parse('150.00'),
        lastPriceCurrency: ShoppingCurrency.ves,
      );

      final list1 = await repository.createList(name: 'Week 1');
      final list2 = await repository.createList(name: 'Week 2');

      await seedRates('2026-12-01');
      final b1 = await repository.addItem(
        listId: list1.id,
        productId: bread.id,
        quantity: Decimal.parse('2.000'),
      );
      await repository.buyItem(itemId: b1.id);

      now = DateTime.utc(2026, 12, 8, 12);
      await seedRates('2026-12-08');
      final b2 = await repository.addItem(
        listId: list2.id,
        productId: bread.id,
        quantity: Decimal.parse('2.000'),
      );
      await repository.buyItem(itemId: b2.id);

      const missingRates = ShoppingRatesSnapshot(
        bcvValue: null,
        usdtValue: null,
        ageText: 'No data',
        isStale: false,
      );

      try {
        await tester.pumpWidget(
          _buildScreen(
            repository: repository,
            todayCaracas: DateTime.utc(2026, 12, 8),
            rates: missingRates,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(StaleRateBanner), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(ShoppingRecommendationsScreen.sellUsdtCardKey),
            matching: find.text('—'),
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(RegExp(r'(^|[\s\u00A0])0,00([\s\u00A0]|$)')),
          findsNothing,
        );
        expect(find.textContaining('Sell '), findsNothing);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    });

    testWidgets(
      'stale rates from yesterday shows outdated RateChip, StaleRateBanner, rate date, and still computes Bs and USDT totals',
      (tester) async {
        var now = DateTime.utc(2026, 12, 1, 12);
        final db = AppDatabase(NativeDatabase.memory());
        final queue = SyncQueue(db, now: () => now);
        final repository = DriftShoppingRepository(
          database: db,
          syncQueue: queue,
          now: () => now,
        );
        addTearDown(db.close);

        Future<void> seedRates(String dateIso) async {
          await db
              .into(db.exchangeRates)
              .insert(
                ExchangeRatesCompanion.insert(
                  id: 'bcv-$dateIso',
                  kind: 'bcv',
                  value: Decimal.parse('220.00000000'),
                  valueDate: dateIso,
                  origin: 'bcv_html',
                  status: 'confirmed',
                  fetchedAt: now,
                ),
              );
          await db
              .into(db.exchangeRates)
              .insert(
                ExchangeRatesCompanion.insert(
                  id: 'usdt-$dateIso',
                  kind: 'usdt',
                  value: Decimal.parse('300.00000000'),
                  valueDate: dateIso,
                  origin: 'binance_p2p',
                  status: 'confirmed',
                  fetchedAt: now,
                ),
              );
        }

        final bread = await repository.createProduct(
          name: 'Bread',
          unit: ProductUnit.unit,
          lastPrice: Decimal.parse('150.00'),
          lastPriceCurrency: ShoppingCurrency.ves,
        );

        final list1 = await repository.createList(name: 'Week 1');
        final list2 = await repository.createList(name: 'Week 2');

        await seedRates('2026-12-01');
        final b1 = await repository.addItem(
          listId: list1.id,
          productId: bread.id,
          quantity: Decimal.parse('2.000'),
        );
        await repository.buyItem(itemId: b1.id);

        now = DateTime.utc(2026, 12, 7, 12);
        await seedRates('2026-12-07');
        final b2 = await repository.addItem(
          listId: list2.id,
          productId: bread.id,
          quantity: Decimal.parse('2.000'),
        );
        await repository.buyItem(itemId: b2.id);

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
            _buildScreen(
              repository: repository,
              todayCaracas: DateTime.utc(2026, 12, 8),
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
          // 2 * 150.00 = 300.00 VES -> $1.36 at 220, 1.00 USDT at 300.
          expect(find.text('Bs\u00A0300,00'), findsOneWidget);
          expect(find.text('Sell\u00A01,00\u00A0USDT'), findsOneWidget);
          expect(
            find.text(
              'Rates used: BCV 220,00 · USDT/Bs 300,00 · rate from 07/12 · paid in Bs at BCV rate',
            ),
            findsOneWidget,
          );
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 10));
        }
      },
    );

    testWidgets(
      'loading shows skeleton without spinner; error shows short copy',
      (tester) async {
        final loadingRepo = _StubShoppingRepository(defer: true);
        addTearDown(loadingRepo.dispose);

        await tester.pumpWidget(
          _buildScreen(repository: loadingRepo, rates: _usableRates),
        );
        await tester.pump();

        expect(
          find.byKey(ShoppingRecommendationsScreen.skeletonKey),
          findsOneWidget,
        );
        expect(find.byType(CircularProgressIndicator), findsNothing);

        final errorRepo = _StubShoppingRepository(error: StateError('db fail'));
        addTearDown(errorRepo.dispose);

        await tester.pumpWidget(
          _buildScreen(repository: errorRepo, rates: _usableRates),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Could not load purchase suggestions.'),
          findsOneWidget,
        );
        expect(find.textContaining('db fail'), findsNothing);
      },
    );

    testWidgets('renders without overflow at 360 dp width and 2.0 text scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var now = DateTime.utc(2026, 12, 1, 12);
      final db = AppDatabase(NativeDatabase.memory());
      final queue = SyncQueue(db, now: () => now);
      final repository = DriftShoppingRepository(
        database: db,
        syncQueue: queue,
        now: () => now,
      );
      addTearDown(db.close);

      Future<void> seedRates(String dateIso) async {
        await db
            .into(db.exchangeRates)
            .insert(
              ExchangeRatesCompanion.insert(
                id: 'bcv-$dateIso',
                kind: 'bcv',
                value: Decimal.parse('220.00000000'),
                valueDate: dateIso,
                origin: 'bcv_html',
                status: 'confirmed',
                fetchedAt: now,
              ),
            );
        await db
            .into(db.exchangeRates)
            .insert(
              ExchangeRatesCompanion.insert(
                id: 'usdt-$dateIso',
                kind: 'usdt',
                value: Decimal.parse('300.00000000'),
                valueDate: dateIso,
                origin: 'binance_p2p',
                status: 'confirmed',
                fetchedAt: now,
              ),
            );
      }

      final prod = await repository.createProduct(
        name: 'Extra Virgin Olive Oil Bottle 1L',
        unit: ProductUnit.l,
        lastPrice: Decimal.parse('12.50'),
        lastPriceCurrency: ShoppingCurrency.usd,
      );
      final list1 = await repository.createList(name: 'W1');
      final list2 = await repository.createList(name: 'W2');

      await seedRates('2026-12-01');
      final i1 = await repository.addItem(
        listId: list1.id,
        productId: prod.id,
        quantity: Decimal.parse('1.500'),
      );
      await repository.buyItem(itemId: i1.id);

      now = DateTime.utc(2026, 12, 8, 12);
      await seedRates('2026-12-08');
      final i2 = await repository.addItem(
        listId: list2.id,
        productId: prod.id,
        quantity: Decimal.parse('2.000'),
      );
      await repository.buyItem(itemId: i2.id);

      try {
        await tester.pumpWidget(
          _buildScreen(
            repository: repository,
            todayCaracas: DateTime.utc(2026, 12, 8),
            rates: _usableRates,
            textScale: 2.0,
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Extra Virgin Olive Oil Bottle 1L'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    });
  });
}
