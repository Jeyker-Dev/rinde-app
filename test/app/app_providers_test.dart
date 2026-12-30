import 'dart:convert';
import 'dart:typed_data';

import 'package:ahorra_app/app/app_providers.dart';
import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/db/database_provider.dart';
import 'package:ahorra_app/core/money/money_format.dart';
import 'package:ahorra_app/core/network/api_dio_provider.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:ahorra_app/features/accounts/domain/available_balance.dart';
import 'package:ahorra_app/features/accounts/presentation/accounts_providers.dart';
import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/home/presentation/available_balance_card.dart';
import 'package:ahorra_app/features/rates/domain/exchange_rate.dart';
import 'package:ahorra_app/features/rates/presentation/rates_providers.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _FakeAccountsRepository implements AccountsRepository {
  _FakeAccountsRepository({
    required this.accounts,
    required this.latestBalances,
  });

  final List<Account> accounts;
  final Map<String, AccountBalance> latestBalances;

  @override
  Stream<List<Account>> watchActiveAccounts() => Stream.value(accounts);

  @override
  Stream<Map<String, AccountBalance>> watchLatestBalances() =>
      Stream.value(latestBalances);

  @override
  Future<Account> createAccount({
    required String name,
    required AccountKind kind,
    required AccountCurrency currency,
  }) => throw UnimplementedError();

  @override
  Future<Account> renameAccount({
    required String accountId,
    required String name,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteAccount(String accountId) => throw UnimplementedError();

  @override
  Future<AccountBalance> recordBalance({
    required String accountId,
    required Decimal amount,
    required AccountCurrency currency,
    required DateTime recordedOn,
  }) => throw UnimplementedError();
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.onFetch);

  final Future<ResponseBody> Function(RequestOptions) onFetch;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? _,
    Future<void>? _,
  ) => onFetch(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  test(
    'syncEngineProvider applies categories before expenses and wires expensesRepositoryProvider',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
        ..httpClientAdapter = _FakeAdapter((options) async {
          if (options.method == 'GET' && options.path == '/sync/changes') {
            return _jsonResponse(200, {
              'next_cursor': '2026-11-28T13:00:00Z',
              'expense_categories': [
                {
                  'id': 'cat-1',
                  'name': 'Dining',
                  'archived_at': null,
                  'created_at': '2026-11-28T10:00:00Z',
                  'updated_at': '2026-11-28T10:00:00Z',
                },
              ],
              'expenses': [
                {
                  'id': 'exp-1',
                  'category_id': 'cat-1',
                  'category_name': 'Dining',
                  'amount': '18.50',
                  'currency': 'usd',
                  'spent_on': '2026-11-28',
                  'note': 'Dinner',
                  'bcv_rate_value': '220.12345678',
                  'bcv_rate_date': '2026-11-28',
                  'usdt_rate_value': '300.50000000',
                  'usdt_rate_date': '2026-11-28',
                  'deleted_at': null,
                  'created_at': '2026-11-28T11:00:00Z',
                  'updated_at': '2026-11-28T11:00:00Z',
                },
              ],
              'goals': [
                {
                  'id': 'goal-1',
                  'name': 'Emergency fund',
                  'kind': 'savings',
                  'target_usd': '1000.00',
                  'target_date': null,
                  'note': null,
                  'archived_at': null,
                  'deleted_at': null,
                  'created_at': '2026-11-28T11:00:00Z',
                  'updated_at': '2026-11-28T11:00:00Z',
                },
              ],
              'goal_contributions': [
                {
                  'id': 'contrib-1',
                  'goal_id': 'goal-1',
                  'kind': 'deposit',
                  'amount': '100.00',
                  'currency': 'usd',
                  'contributed_on': '2026-11-28',
                  'note': null,
                  'bcv_rate_value': '220.12345678',
                  'bcv_rate_date': '2026-11-28',
                  'usdt_rate_value': '300.50000000',
                  'usdt_rate_date': '2026-11-28',
                  'deleted_at': null,
                  'created_at': '2026-11-28T11:05:00Z',
                  'updated_at': '2026-11-28T11:05:00Z',
                },
              ],
              'products': [
                {
                  'id': 'prod-1',
                  'name': 'Rice',
                  'unit': 'kg',
                  'last_price': '2.50',
                  'last_price_currency': 'usd',
                  'archived_at': null,
                  'created_at': '2026-11-28T11:10:00Z',
                  'updated_at': '2026-11-28T11:10:00Z',
                },
              ],
              'shopping_lists': [
                {
                  'id': 'list-1',
                  'name': 'Market',
                  'status': 'open',
                  'closed_at': null,
                  'expense_id': null,
                  'deleted_at': null,
                  'created_at': '2026-11-28T11:12:00Z',
                  'updated_at': '2026-11-28T11:12:00Z',
                },
              ],
              'shopping_list_items': [
                {
                  'id': 'item-1',
                  'list_id': 'list-1',
                  'product_id': 'prod-1',
                  'quantity': '2.000',
                  'status': 'pending',
                  'bought_price': null,
                  'bought_currency': null,
                  'bought_at': null,
                  'created_at': '2026-11-28T11:13:00Z',
                  'updated_at': '2026-11-28T11:13:00Z',
                },
              ],
              'product_prices': [
                {
                  'id': 'price-1',
                  'product_id': 'prod-1',
                  'price': '2.50',
                  'currency': 'usd',
                  'recorded_on': '2026-11-28',
                  'source': 'manual',
                  'list_item_id': null,
                  'bcv_rate_value': '220.12345678',
                  'bcv_rate_date': '2026-11-28',
                  'usdt_rate_value': '300.50000000',
                  'usdt_rate_date': '2026-11-28',
                  'created_at': '2026-11-28T11:10:00Z',
                  'updated_at': '2026-11-28T11:10:00Z',
                },
              ],
              'tombstones': <dynamic>[],
            });
          }
          return _jsonResponse(200, options.data ?? const <String, dynamic>{});
        });

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          apiDioProvider.overrideWithValue(dio),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
      });

      final result = await container.read(syncEngineProvider).sync();
      expect(result.offline, isFalse);

      final repo = container.read(expensesRepositoryProvider);
      final categories = await repo.watchCategories().first;
      final expenses = await repo.watchMonth(2026, 11).first;

      expect(categories.single.id, 'cat-1');
      expect(expenses.single.id, 'exp-1');
      expect(expenses.single.bcvRateValue, Decimal.parse('220.12345678'));

      final goalsRepo = container.read(goalsRepositoryProvider);
      final goals = await goalsRepo.watchActiveGoals().first;
      final contributions = await goalsRepo.watchContributions('goal-1').first;

      expect(goals.single.id, 'goal-1');
      expect(goals.single.kind, GoalKind.savings);
      expect(contributions.single.id, 'contrib-1');
      expect(contributions.single.bcvRateValue, Decimal.parse('220.12345678'));

      final shoppingRepo = container.read(shoppingRepositoryProvider);
      final products = await shoppingRepo.watchActiveProducts().first;
      final lists = await shoppingRepo.watchOpenLists().first;
      final items = await shoppingRepo.watchListItems('list-1').first;

      expect(products.single.id, 'prod-1');
      expect(products.single.unit, ProductUnit.kg);
      expect(lists.single.id, 'list-1');
      expect(lists.single.status, ShoppingListStatus.open);
      expect(items.single.id, 'item-1');
      expect(items.single.quantity, Decimal.parse('2.000'));
    },
  );

  test(
    'goalsRatesProvider bridges currentRatesProvider and flags stale rates',
    () async {
      final now = DateTime.utc(2026, 12, 3, 18, 0);
      final staleSnapshot = CurrentRatesSnapshot(
        bcv: ExchangeRate(
          id: 'bcv-1',
          kind: RateKind.bcv,
          value: Decimal.parse('220.00'),
          valueDate: DateTime.utc(2026, 12, 3),
          origin: RateOrigin.bcvHtml,
          status: RateStatus.confirmed,
          fetchedAt: DateTime.utc(2026, 12, 3, 4, 0),
        ),
        usdt: ExchangeRate(
          id: 'usdt-1',
          kind: RateKind.usdt,
          value: Decimal.parse('300.00'),
          valueDate: DateTime.utc(2026, 12, 3),
          origin: RateOrigin.binanceP2p,
          status: RateStatus.confirmed,
          fetchedAt: DateTime.utc(2026, 12, 3, 17, 0),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          currentRatesProvider.overrideWithValue(
            AsyncValue.data(staleSnapshot),
          ),
        ],
      );
      addTearDown(container.dispose);

      final snapshot = container.read(goalsRatesProvider);

      expect(snapshot.bcvValue, Decimal.parse('220.00'));
      expect(snapshot.usdtValue, Decimal.parse('300.00'));
      expect(snapshot.ageText, '14 h ago');
      expect(snapshot.isStale, isTrue);

      final shoppingSnapshot = container.read(shoppingRatesProvider);
      expect(shoppingSnapshot.bcvValue, Decimal.parse('220.00'));
      expect(shoppingSnapshot.usdtValue, Decimal.parse('300.00'));
      expect(shoppingSnapshot.bcvValueDate, DateTime.utc(2026, 12, 3));
      expect(shoppingSnapshot.usdtValueDate, DateTime.utc(2026, 12, 3));
      expect(shoppingSnapshot.ageText, '14 h ago');
      expect(shoppingSnapshot.isStale, isTrue);
      expect(shoppingSnapshot.hasUsableRates, isTrue);
    },
  );

  test(
    'shoppingExpenseGatewayProvider bridges active categories and closeList pushes expense before close action',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final now = DateTime.utc(2026, 12, 8, 12);
      final calls = <String>[];
      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
        ..httpClientAdapter = _FakeAdapter((options) async {
          calls.add('${options.method} ${options.path}');
          if (options.method == 'GET' && options.path == '/sync/changes') {
            return _jsonResponse(200, {
              'next_cursor': '2026-12-08T13:00:00Z',
              'expense_categories': <dynamic>[],
              'expenses': <dynamic>[],
              'goals': <dynamic>[],
              'goal_contributions': <dynamic>[],
              'products': <dynamic>[],
              'shopping_lists': <dynamic>[],
              'shopping_list_items': <dynamic>[],
              'product_prices': <dynamic>[],
              'tombstones': <dynamic>[],
            });
          }
          return _jsonResponse(200, const <String, dynamic>{});
        });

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

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          apiDioProvider.overrideWithValue(dio),
          clockProvider.overrideWithValue(() => now),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
      });

      final gateway = container.read(shoppingExpenseGatewayProvider);
      final categories = await gateway.watchActiveCategories().first;
      expect(categories.map((c) => c.id), [DefaultCategories.groceriesId]);

      final shoppingRepo = container.read(shoppingRepositoryProvider);
      final product = await shoppingRepo.createProduct(
        name: 'Coffee',
        unit: ProductUnit.kg,
      );
      final list = await shoppingRepo.createList(name: 'Market');
      final item = await shoppingRepo.addItem(
        listId: list.id,
        productId: product.id,
        quantity: Decimal.one,
      );
      await shoppingRepo.buyItem(
        itemId: item.id,
        price: Decimal.parse('5.00'),
        currency: ShoppingCurrency.usd,
      );

      final closed = await shoppingRepo.closeList(
        listId: list.id,
        categoryId: DefaultCategories.groceriesId,
      );
      await container.read(syncEngineProvider).sync();

      final expensePutIdx = calls.indexOf('PUT /expenses/${closed.expenseId}');
      final closePostIdx = calls.indexOf(
        'POST /shopping/lists/${list.id}/close',
      );
      expect(expensePutIdx, greaterThanOrEqualTo(0));
      expect(closePostIdx, greaterThan(expensePutIdx));
    },
  );

  group('homeAvailableSummaryProvider', () {
    setUpAll(() async {
      await initializeDateFormatting('es_VE');
    });

    final now = DateTime.utc(2026, 12, 30, 12);
    final usdAccount = Account(
      id: 'acc-usd',
      name: 'Cash USD',
      kind: AccountKind.cash,
      currency: AccountCurrency.usd,
      createdAt: now,
      updatedAt: now,
    );
    final vesAccount = Account(
      id: 'acc-ves',
      name: 'Bank Bs',
      kind: AccountKind.bank,
      currency: AccountCurrency.ves,
      createdAt: now,
      updatedAt: now,
    );
    final emptyAccount = Account(
      id: 'acc-empty',
      name: 'Reserve',
      kind: AccountKind.cash,
      currency: AccountCurrency.usd,
      createdAt: now,
      updatedAt: now,
    );
    final usdBalance = AccountBalance(
      id: 'bal-usd',
      accountId: usdAccount.id,
      amount: Decimal.parse('100.00'),
      currency: AccountCurrency.usd,
      recordedOn: DateTime.utc(2026, 12, 29),
      bcvRateValue: Decimal.parse('200.00'),
      usdtRateValue: Decimal.parse('250.00'),
      createdAt: now,
    );
    final vesBalance = AccountBalance(
      id: 'bal-ves',
      accountId: vesAccount.id,
      amount: Decimal.parse('2200.00'),
      currency: AccountCurrency.ves,
      recordedOn: DateTime.utc(2026, 12, 29),
      bcvRateValue: Decimal.parse('200.00'),
      usdtRateValue: Decimal.parse('250.00'),
      createdAt: now,
    );

    Future<HomeAvailableSummary> readSummary(
      ProviderContainer container,
    ) async {
      final sub = container.listen(homeAvailableSummaryProvider, (_, _) {});
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      return sub.read().requireValue;
    }

    test(
      'matches computeAvailableBalance with current rates and tracks accounts sin registro',
      () async {
        final bcv = Decimal.parse('220.00');
        final usdt = Decimal.parse('300.00');
        final accounts = [usdAccount, vesAccount, emptyAccount];
        final balances = {usdAccount.id: usdBalance, vesAccount.id: vesBalance};
        final expected = computeAvailableBalance(
          accounts,
          balances.values.toList(),
          bcvRate: bcv,
          usdtRate: usdt,
        );

        final container = ProviderContainer(
          overrides: [
            accountsRepositoryProvider.overrideWithValue(
              _FakeAccountsRepository(
                accounts: accounts,
                latestBalances: balances,
              ),
            ),
            accountsRatesProvider.overrideWithValue(
              AccountsRatesSnapshot(
                bcvValue: bcv,
                usdtValue: usdt,
                ageText: '1 h ago',
                isStale: false,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        final summary = await readSummary(container);

        expect(summary.isEmpty, isFalse);
        expect(summary.activeAccountsCount, 3);
        expect(
          summary.accountsWithoutBalanceCount,
          expected.accountsWithoutBalance.length,
        );
        expect(summary.usdText, formatVeDecimal(expected.totalUsd!));
        expect(summary.bcvBsText, formatVeDecimal(expected.totalVes!));
        expect(summary.usdtBsText, formatVeDecimal(expected.totalVesUsdt!));
      },
    );

    test('returns dash for USDT Bs line when USDT rate is missing', () async {
      final bcv = Decimal.parse('220.00');
      final accounts = [usdAccount, vesAccount];
      final balances = {usdAccount.id: usdBalance, vesAccount.id: vesBalance};
      final expected = computeAvailableBalance(
        accounts,
        balances.values.toList(),
        bcvRate: bcv,
        usdtRate: null,
      );

      final container = ProviderContainer(
        overrides: [
          accountsRepositoryProvider.overrideWithValue(
            _FakeAccountsRepository(
              accounts: accounts,
              latestBalances: balances,
            ),
          ),
          accountsRatesProvider.overrideWithValue(
            AccountsRatesSnapshot(
              bcvValue: bcv,
              usdtValue: null,
              ageText: '1 h ago',
              isStale: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final summary = await readSummary(container);

      expect(summary.usdText, formatVeDecimal(expected.totalUsd!));
      expect(summary.bcvBsText, formatVeDecimal(expected.totalVes!));
      expect(expected.totalVesUsdt, isNull);
      expect(summary.usdtBsText, '—');
    });

    test('returns empty summary when there are no active accounts', () async {
      final container = ProviderContainer(
        overrides: [
          accountsRepositoryProvider.overrideWithValue(
            _FakeAccountsRepository(
              accounts: const [],
              latestBalances: const {},
            ),
          ),
          accountsRatesProvider.overrideWithValue(
            AccountsRatesSnapshot(
              bcvValue: Decimal.parse('220.00'),
              usdtValue: Decimal.parse('300.00'),
              ageText: '1 h ago',
              isStale: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final summary = await readSummary(container);

      expect(summary.isEmpty, isTrue);
      expect(summary.activeAccountsCount, 0);
      expect(summary.accountsWithoutBalanceCount, 0);
      expect(summary.usdText, '—');
      expect(summary.bcvBsText, '—');
      expect(summary.usdtBsText, '—');
    });
  });
}
