import 'package:ahorra_app/app/app.dart';
import 'package:ahorra_app/app/app_providers.dart';
import 'package:ahorra_app/core/sync/sync_engine.dart';
import 'package:ahorra_app/features/auth/domain/auth_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_tokens.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:ahorra_app/features/rates/domain/exchange_rate.dart';
import 'package:ahorra_app/features/rates/domain/rates_repository.dart';
import 'package:ahorra_app/features/rates/presentation/rates_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _RouterFakeAuthRepository implements AuthRepository {
  _RouterFakeAuthRepository(this._hasTokens);

  bool _hasTokens;

  @override
  Future<bool> hasTokens() async => _hasTokens;

  @override
  Future<AuthTokens> login({
    required String email,
    required String password,
  }) async {
    _hasTokens = true;
    return const AuthTokens(
      accessToken: 'acc',
      refreshToken: 'ref',
      tokenType: 'bearer',
      expiresIn: 900,
    );
  }

  @override
  Future<void> logout() async {
    _hasTokens = false;
  }
}

class _RouterFakeRatesRepository implements RatesRepository {
  @override
  Stream<CurrentRatesSnapshot> watchCurrentRates({
    required DateTime todayCaracas,
  }) {
    final now = DateTime.utc(2026, 11, 25, 16, 0);
    return Stream.value(
      CurrentRatesSnapshot(
        bcv: ExchangeRate(
          id: 'bcv-1',
          kind: RateKind.bcv,
          value: Decimal.parse('220.00'),
          valueDate: DateTime.utc(2026, 11, 25),
          origin: RateOrigin.bcvHtml,
          status: RateStatus.confirmed,
          fetchedAt: now,
        ),
        usdt: ExchangeRate(
          id: 'usdt-1',
          kind: RateKind.usdt,
          value: Decimal.parse('300.00'),
          valueDate: DateTime.utc(2026, 11, 25),
          origin: RateOrigin.binanceP2p,
          status: RateStatus.confirmed,
          fetchedAt: now,
        ),
      ),
    );
  }

  @override
  Stream<List<ExchangeRate>> watchHistory({
    required RateKind kind,
    required DateTime fromDate,
    required DateTime toDate,
  }) => Stream.value(const []);

  @override
  Stream<List<ExchangeRate>> watchRecentUpdates({int limit = 20}) =>
      Stream.value(const []);

  @override
  Future<void> refresh({int days = 30}) async {}
}

class _RouterFakeExpensesRepository implements ExpensesRepository {
  _RouterFakeExpensesRepository([this._expenses = const []]);

  final List<Expense> _expenses;
  int ensureDefaultCategoriesCalls = 0;

  @override
  Stream<List<ExpenseCategory>> watchCategories() => Stream.value(const [
    ExpenseCategory(
      id: '519e1893-5cfc-52e3-b317-e34c63a22523',
      name: 'Groceries',
      isArchived: false,
    ),
  ]);

  @override
  Stream<List<Expense>> watchMonth(int year, int month, {String? categoryId}) =>
      Stream.value(_expenses);

  @override
  Future<Expense> addExpense({
    required String categoryId,
    required Decimal amount,
    required ExpenseCurrency currency,
    required DateTime spentOn,
    String? note,
  }) => throw UnimplementedError();

  @override
  Future<void> updateExpense(Expense expense) => throw UnimplementedError();

  @override
  Future<void> deleteExpense(String id) => throw UnimplementedError();

  @override
  Future<void> ensureDefaultCategories() async {
    ensureDefaultCategoriesCalls++;
  }
}

class _RouterFakeSyncEngine implements SyncEngine {
  int syncCalls = 0;

  @override
  Future<SyncRunResult> sync() async {
    syncCalls++;
    return const SyncRunResult(pushed: 0, blocked: 0, offline: false);
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  testWidgets('redirects to login when no tokens are stored', (tester) async {
    final expensesRepository = _RouterFakeExpensesRepository();
    final syncEngine = _RouterFakeSyncEngine();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            _RouterFakeAuthRepository(false),
          ),
          ratesRepositoryProvider.overrideWithValue(
            _RouterFakeRatesRepository(),
          ),
          expensesRepositoryProvider.overrideWithValue(expensesRepository),
          syncEngineProvider.overrideWithValue(syncEngine),
          clockProvider.overrideWithValue(
            () => DateTime.utc(2026, 11, 25, 17, 0),
          ),
        ],
        child: const AhorraApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Rinde'), findsOneWidget);
    expect(expensesRepository.ensureDefaultCategoriesCalls, 0);
    expect(syncEngine.syncCalls, 0);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.title, 'Rinde');
    expect(app.themeMode, ThemeMode.light);
  });

  testWidgets(
    'authenticated startup opens Home shell with 5 tabs and navigates to /rates full-screen',
    (tester) async {
      final expensesRepository = _RouterFakeExpensesRepository();
      final syncEngine = _RouterFakeSyncEngine();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _RouterFakeAuthRepository(true),
            ),
            ratesRepositoryProvider.overrideWithValue(
              _RouterFakeRatesRepository(),
            ),
            expensesRepositoryProvider.overrideWithValue(expensesRepository),
            syncEngineProvider.overrideWithValue(syncEngine),
            clockProvider.overrideWithValue(
              () => DateTime.utc(2026, 11, 25, 17, 0),
            ),
          ],
          child: const AhorraApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(expensesRepository.ensureDefaultCategoriesCalls, 1);
      expect(syncEngine.syncCalls, 1);
      expect(find.byType(NavigationBar), findsOneWidget);
      for (final label in ['Home', 'Income', 'Shopping', 'Expenses', 'Goals']) {
        expect(find.text(label), findsWidgets);
      }

      await tester.tap(
        find.bySemanticsLabel(RegExp('^Exchange rates: BCV 220,00')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rates'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(expensesRepository.ensureDefaultCategoriesCalls, 1);

      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();

      expect(find.text('Spent in November 2026'), findsNothing);
      expect(find.text('No expenses in November 2026'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Add expense'), findsOneWidget);
    },
  );

  testWidgets('FAB on /expenses navigates to Add expense route', (
    tester,
  ) async {
    final expensesRepository = _RouterFakeExpensesRepository([
      Expense(
        id: 'exp-1',
        categoryId: '519e1893-5cfc-52e3-b317-e34c63a22523',
        amount: Decimal.parse('10.00'),
        currency: ExpenseCurrency.usd,
        spentOn: DateTime.utc(2026, 11, 25),
        note: 'Coffee',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            _RouterFakeAuthRepository(true),
          ),
          ratesRepositoryProvider.overrideWithValue(
            _RouterFakeRatesRepository(),
          ),
          expensesRepositoryProvider.overrideWithValue(expensesRepository),
          syncEngineProvider.overrideWithValue(_RouterFakeSyncEngine()),
          clockProvider.overrideWithValue(
            () => DateTime.utc(2026, 11, 25, 17, 0),
          ),
        ],
        child: const AhorraApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Expenses'));
    await tester.pumpAndSettle();

    expect(find.byType(FloatingActionButton), findsOneWidget);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(find.text('Add expense'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Save expense'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });
}
