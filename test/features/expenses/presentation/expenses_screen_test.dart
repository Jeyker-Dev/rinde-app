import 'dart:async';

import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:ahorra_app/features/expenses/presentation/expenses_providers.dart';
import 'package:ahorra_app/features/expenses/presentation/expenses_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class FakeExpensesRepository implements ExpensesRepository {
  FakeExpensesRepository({
    List<ExpenseCategory>? initialCategories,
    Map<(int year, int month), List<Expense>>? expensesByMonth,
    this.deferCategories = false,
    this.deferExpenses = false,
  }) : _categories = initialCategories ?? _defaultCategories,
       _expensesByMonth = expensesByMonth ?? const {};

  static const _defaultCategories = [
    ExpenseCategory(
      id: DefaultCategories.groceriesId,
      name: 'Groceries',
      isArchived: false,
    ),
    ExpenseCategory(
      id: DefaultCategories.healthId,
      name: 'Health',
      isArchived: false,
    ),
    ExpenseCategory(
      id: DefaultCategories.servicesId,
      name: 'Services',
      isArchived: false,
    ),
    ExpenseCategory(
      id: DefaultCategories.transportId,
      name: 'Transport',
      isArchived: false,
    ),
  ];

  final List<ExpenseCategory> _categories;
  final Map<(int year, int month), List<Expense>> _expensesByMonth;
  final bool deferCategories;
  final bool deferExpenses;

  final List<({int year, int month, String? categoryId})> watchMonthCalls = [];

  final _categoriesController =
      StreamController<List<ExpenseCategory>>.broadcast();
  final _expensesController = StreamController<List<Expense>>.broadcast();

  @override
  Stream<List<ExpenseCategory>> watchCategories() async* {
    if (!deferCategories) {
      yield _categories;
    }
    yield* _categoriesController.stream;
  }

  @override
  Stream<List<Expense>> watchMonth(
    int year,
    int month, {
    String? categoryId,
  }) async* {
    watchMonthCalls.add((year: year, month: month, categoryId: categoryId));
    if (!deferExpenses) {
      yield _filter(year, month, categoryId);
    }
    yield* _expensesController.stream;
  }

  List<Expense> _filter(int year, int month, String? categoryId) {
    final list = _expensesByMonth[(year, month)] ?? const <Expense>[];
    if (categoryId == null) return list;
    return list.where((e) => e.categoryId == categoryId).toList();
  }

  @override
  Future<Expense> addExpense({
    String? id,
    required String categoryId,
    required Decimal amount,
    required ExpenseCurrency currency,
    required DateTime spentOn,
    String? note,
  }) => throw UnimplementedError();

  @override
  Future<void> updateExpense(Expense expense) => throw UnimplementedError();

  final List<String> deletedIds = [];

  @override
  Future<void> deleteExpense(String id) async {
    deletedIds.add(id);
  }

  @override
  Future<void> ensureDefaultCategories() async {}

  void dispose() {
    _categoriesController.close();
    _expensesController.close();
  }
}

Expense _expense({
  required String id,
  required String categoryId,
  required String amount,
  required ExpenseCurrency currency,
  required DateTime spentOn,
  String? bcvRateValue,
  String? note,
}) {
  return Expense(
    id: id,
    categoryId: categoryId,
    amount: Decimal.parse(amount),
    currency: currency,
    spentOn: spentOn,
    note: note,
    bcvRateValue: bcvRateValue == null ? null : Decimal.parse(bcvRateValue),
    bcvRateDate: bcvRateValue == null ? null : spentOn,
  );
}

ExpensesRatesSnapshot _sampleRates() => ExpensesRatesSnapshot(
  bcvValue: Decimal.parse('220.00'),
  usdtValue: Decimal.parse('300.00'),
  ageText: '2 h ago',
  isStale: false,
);

Widget _buildScreen({
  required FakeExpensesRepository repo,
  required DateTime now,
  ExpensesRatesSnapshot? rates,
  VoidCallback? onOpenRates,
  VoidCallback? onAddExpense,
  Future<void> Function()? onRefresh,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [expensesClockProvider.overrideWithValue(() => now)],
    child: MaterialApp(
      theme: AhorraTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: ExpensesScreen(
        repository: repo,
        rates: rates ?? _sampleRates(),
        onOpenRates: onOpenRates ?? () {},
        onAddExpense: onAddExpense ?? () {},
        onRefresh: onRefresh,
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  final novClock = DateTime.utc(2026, 11, 20, 16);

  testWidgets(
    'shows month total, category rows, day-grouped list with original amounts and saved-rate lines',
    (tester) async {
      final repo = FakeExpensesRepository(
        expensesByMonth: {
          (2026, 11): [
            _expense(
              id: 'e1',
              categoryId: DefaultCategories.groceriesId,
              amount: '11110.00',
              currency: ExpenseCurrency.ves,
              spentOn: DateTime.utc(2026, 11, 12),
              bcvRateValue: '220.00',
              note: 'Weekly groceries',
            ),
            _expense(
              id: 'e2',
              categoryId: DefaultCategories.servicesId,
              amount: '25.00',
              currency: ExpenseCurrency.usd,
              spentOn: DateTime.utc(2026, 11, 9),
              note: 'Internet',
            ),
            _expense(
              id: 'e3',
              categoryId: DefaultCategories.transportId,
              amount: '1100.00',
              currency: ExpenseCurrency.ves,
              spentOn: DateTime.utc(2026, 11, 6),
              bcvRateValue: '220.00',
            ),
            _expense(
              id: 'e4',
              categoryId: DefaultCategories.healthId,
              amount: '440.00',
              currency: ExpenseCurrency.ves,
              spentOn: DateTime.utc(2026, 11, 4),
              bcvRateValue: null,
              note: 'Medicine',
            ),
          ],
        },
      );
      addTearDown(repo.dispose);

      var openedRates = false;
      var tappedAdd = false;

      await tester.pumpWidget(
        _buildScreen(
          repo: repo,
          now: novClock,
          onOpenRates: () => openedRates = true,
          onAddExpense: () => tappedAdd = true,
        ),
      );
      await tester.pumpAndSettle();

      // AppBar and RateChip
      expect(find.text('Expenses'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('^Exchange rates: BCV 220,00')),
        findsOneWidget,
      );
      await tester.tap(
        find.bySemanticsLabel(RegExp('^Exchange rates: BCV 220,00')),
      );
      expect(openedRates, isTrue);

      // Month selector + MoneyTriple card
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('Spent in November 2026'), findsOneWidget);
      // 50.50 + 25.00 + 5.00 = 80.50 (e4 excluded as rate pending)
      expect(find.text('\$ 80,50'), findsOneWidget);
      // 80.50 * 220 = 17.710,00 | 80.50 * 300 = 24.150,00
      expect(find.text('Bs\u00A017.710,00'), findsOneWidget);
      expect(find.text('@\u00A0220,00'), findsOneWidget);
      expect(find.text('Bs\u00A024.150,00'), findsOneWidget);
      expect(find.text('@\u00A0300,00'), findsOneWidget);
      expect(find.text("Converted at today's rate"), findsOneWidget);
      expect(find.text('1 expense without a rate excluded'), findsOneWidget);

      // By category breakdown
      expect(find.text('By category'), findsOneWidget);
      expect(
        find.textContaining('\$\u00A050,50 · 62,7\u00A0%'),
        findsOneWidget,
      );
      expect(
        find.textContaining('\$\u00A025,00 · 31,1\u00A0%'),
        findsOneWidget,
      );
      expect(find.textContaining('\$\u00A05,00 · 6,2\u00A0%'), findsOneWidget);

      final verticalScroll = find.byType(Scrollable).first;

      // Day-grouped expense rows
      await tester.scrollUntilVisible(
        find.text('Weekly groceries'),
        200,
        scrollable: verticalScroll,
      );
      expect(find.text('Thu 12 Nov'), findsOneWidget);
      expect(find.text('Weekly groceries'), findsOneWidget);
      expect(find.text('Bs 11.110,00'), findsOneWidget);
      expect(find.text('\$ 50,50 · BCV @ 220,00'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Internet'),
        200,
        scrollable: verticalScroll,
      );
      expect(find.text('Mon 9 Nov'), findsOneWidget);
      expect(find.text('Internet'), findsOneWidget);
      expect(find.text('\$ 25,00'), findsOneWidget);
      expect(find.text('Paid in USD'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Medicine'),
        200,
        scrollable: verticalScroll,
      );
      // e3 without note falls back to category name "Transport"
      expect(find.text('Fri 6 Nov'), findsOneWidget);
      expect(find.text('Bs 1.100,00'), findsOneWidget);
      expect(find.text('Wed 4 Nov'), findsOneWidget);
      expect(find.text('Bs 440,00'), findsOneWidget);
      expect(find.text('Rate pending'), findsOneWidget);

      // Extended FAB
      await tester.tap(find.text('Add expense'));
      expect(tappedAdd, isTrue);
    },
  );

  testWidgets(
    'switching month changes the label and requests that month from repository',
    (tester) async {
      final repo = FakeExpensesRepository(
        expensesByMonth: {
          (2026, 11): [
            _expense(
              id: 'nov-1',
              categoryId: DefaultCategories.groceriesId,
              amount: '10.00',
              currency: ExpenseCurrency.usd,
              spentOn: DateTime.utc(2026, 11, 15),
              note: 'Nov item',
            ),
          ],
          (2026, 10): [
            _expense(
              id: 'oct-1',
              categoryId: DefaultCategories.servicesId,
              amount: '30.00',
              currency: ExpenseCurrency.usd,
              spentOn: DateTime.utc(2026, 10, 8),
              note: 'Oct item',
            ),
          ],
        },
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(_buildScreen(repo: repo, now: novClock));
      await tester.pumpAndSettle();

      expect(find.text('November 2026'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Nov item'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Nov item'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byTooltip('Previous month'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();

      expect(find.text('October 2026'), findsOneWidget);
      expect(find.text('Spent in October 2026'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Oct item'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Oct item'), findsOneWidget);
      expect(find.text('Nov item'), findsNothing);
      expect(
        repo.watchMonthCalls.any((c) => c.year == 2026 && c.month == 10),
        isTrue,
      );

      await tester.scrollUntilVisible(
        find.byTooltip('Next month'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();

      expect(find.text('November 2026'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Nov item'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Nov item'), findsOneWidget);
    },
  );

  testWidgets('selecting a category chip filters the list and the totals', (
    tester,
  ) async {
    final repo = FakeExpensesRepository(
      expensesByMonth: {
        (2026, 11): [
          _expense(
            id: 'e1',
            categoryId: DefaultCategories.groceriesId,
            amount: '50.00',
            currency: ExpenseCurrency.usd,
            spentOn: DateTime.utc(2026, 11, 12),
            note: 'Supermarket',
          ),
          _expense(
            id: 'e2',
            categoryId: DefaultCategories.servicesId,
            amount: '25.00',
            currency: ExpenseCurrency.usd,
            spentOn: DateTime.utc(2026, 11, 9),
            note: 'Fiber',
          ),
        ],
      },
    );
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildScreen(repo: repo, now: novClock));
    await tester.pumpAndSettle();

    expect(find.text('\$ 75,00'), findsOneWidget);
    final verticalScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Supermarket'),
      200,
      scrollable: verticalScroll,
    );
    expect(find.text('Supermarket'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Fiber'),
      200,
      scrollable: verticalScroll,
    );
    expect(find.text('Fiber'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.widgetWithText(ChoiceChip, 'Services').first,
      -200,
      scrollable: verticalScroll,
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Services').first);
    await tester.pumpAndSettle();

    expect(repo.watchMonthCalls.last.categoryId, DefaultCategories.servicesId);
    expect(find.text('\$ 75,00'), findsNothing);
    expect(find.text('\$ 25,00'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Fiber'),
      200,
      scrollable: verticalScroll,
    );
    expect(find.text('Fiber'), findsOneWidget);
    expect(find.text('Supermarket'), findsNothing);
  });

  testWidgets(
    'shows loading skeletons without spinner and empty month state with Add expense action',
    (tester) async {
      final loadingRepo = FakeExpensesRepository(
        deferCategories: true,
        deferExpenses: true,
      );
      addTearDown(loadingRepo.dispose);

      await tester.pumpWidget(_buildScreen(repo: loadingRepo, now: novClock));
      await tester.pump();

      expect(find.byKey(ExpensesScreen.skeletonKey), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      final emptyRepo = FakeExpensesRepository();
      addTearDown(emptyRepo.dispose);

      var tappedAdd = false;
      await tester.pumpWidget(
        _buildScreen(
          repo: emptyRepo,
          now: novClock,
          onAddExpense: () => tappedAdd = true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No expenses in November 2026'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      expect(tappedAdd, isTrue);
    },
  );

  testWidgets('renders without overflow at 360 dp width and 2.0 text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeExpensesRepository(
      expensesByMonth: {
        (2026, 11): [
          _expense(
            id: 'e1',
            categoryId: DefaultCategories.groceriesId,
            amount: '11110.00',
            currency: ExpenseCurrency.ves,
            spentOn: DateTime.utc(2026, 11, 12),
            bcvRateValue: '220.00',
            note: 'Big weekly grocery shopping run at market',
          ),
          _expense(
            id: 'e2',
            categoryId: DefaultCategories.servicesId,
            amount: '25.00',
            currency: ExpenseCurrency.usd,
            spentOn: DateTime.utc(2026, 11, 9),
            note: 'Internet service',
          ),
        ],
      },
    );
    addTearDown(repo.dispose);

    await tester.pumpWidget(
      _buildScreen(repo: repo, now: novClock, textScale: 2.0),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Internet service'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'filter chips and month buttons meet 48 dp minimum touch target',
    (tester) async {
      final repo = FakeExpensesRepository(
        expensesByMonth: {
          (2026, 11): [
            _expense(
              id: 'e1',
              categoryId: DefaultCategories.groceriesId,
              amount: '10.00',
              currency: ExpenseCurrency.usd,
              spentOn: DateTime.utc(2026, 11, 12),
              note: 'Groceries',
            ),
          ],
        },
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(_buildScreen(repo: repo, now: novClock));
      await tester.pumpAndSettle();

      expect(
        tester.getSize(find.byTooltip('Previous month')).height,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getSize(find.byTooltip('Next month')).height,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getSize(find.widgetWithText(ChoiceChip, 'All')).height,
        greaterThanOrEqualTo(48),
      );
    },
  );

  testWidgets(
    'pull to refresh calls onRefresh and ends spinner when future completes',
    (tester) async {
      final repo = FakeExpensesRepository(
        expensesByMonth: {
          (2026, 11): [
            _expense(
              id: 'e1',
              categoryId: DefaultCategories.groceriesId,
              amount: '10.00',
              currency: ExpenseCurrency.usd,
              spentOn: DateTime.utc(2026, 11, 12),
              note: 'Coffee',
            ),
          ],
        },
      );
      addTearDown(repo.dispose);

      var refreshCompleter = Completer<void>();
      var refreshCalls = 0;

      await tester.pumpWidget(
        _buildScreen(
          repo: repo,
          now: novClock,
          onRefresh: () {
            refreshCalls++;
            return refreshCompleter.future;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(refreshCalls, 1);
      expect(find.byType(RefreshProgressIndicator), findsOneWidget);

      refreshCompleter.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RefreshProgressIndicator), findsNothing);

      // Also completes cleanly when a subsequent refresh completes after failure.
      refreshCompleter = Completer<void>();
      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(refreshCalls, 2);

      refreshCompleter.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RefreshProgressIndicator), findsNothing);
    },
  );

  testWidgets('deleting an expense asks first and removes only that expense', (
    tester,
  ) async {
    final repo = FakeExpensesRepository(
      expensesByMonth: {
        (2026, 11): [
          _expense(
            id: 'e1',
            categoryId: DefaultCategories.groceriesId,
            amount: '50.00',
            currency: ExpenseCurrency.usd,
            spentOn: DateTime.utc(2026, 11, 12),
            note: 'Weekly groceries',
          ),
          _expense(
            id: 'e2',
            categoryId: DefaultCategories.servicesId,
            amount: '25.00',
            currency: ExpenseCurrency.usd,
            spentOn: DateTime.utc(2026, 11, 9),
            note: 'Internet',
          ),
        ],
      },
    );
    addTearDown(repo.dispose);
    final novClock = DateTime.utc(2026, 11, 20, 16);

    await tester.pumpWidget(_buildScreen(repo: repo, now: novClock));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Weekly groceries'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    expect(find.text('Delete expense?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.deletedIds, isEmpty);

    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(repo.deletedIds, ['e1']);
  });
}
