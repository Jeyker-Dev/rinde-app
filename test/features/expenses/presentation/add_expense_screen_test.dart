import 'dart:async';

import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:ahorra_app/features/expenses/presentation/add_expense_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _FakeExpensesRepository implements ExpensesRepository {
  _FakeExpensesRepository({this.onAddExpense});

  final Future<Expense> Function()? onAddExpense;
  final List<Expense> added = [];

  @override
  Stream<List<ExpenseCategory>> watchCategories() => Stream.value(const [
    ExpenseCategory(
      id: DefaultCategories.groceriesId,
      name: 'Groceries',
      isArchived: false,
    ),
    ExpenseCategory(
      id: DefaultCategories.servicesId,
      name: 'Services',
      isArchived: false,
    ),
    ExpenseCategory(
      id: DefaultCategories.healthId,
      name: 'Health',
      isArchived: false,
    ),
    ExpenseCategory(
      id: DefaultCategories.transportId,
      name: 'Transport',
      isArchived: false,
    ),
    ExpenseCategory(id: 'archived-1', name: 'ArchivedCat', isArchived: true),
  ]);

  @override
  Stream<List<Expense>> watchMonth(int year, int month, {String? categoryId}) =>
      Stream.value(const []);

  @override
  Future<Expense> addExpense({
    String? id,
    required String categoryId,
    required Decimal amount,
    required ExpenseCurrency currency,
    required DateTime spentOn,
    String? note,
  }) async {
    if (onAddExpense != null) {
      return onAddExpense!();
    }
    final created = Expense(
      id: 'exp-1',
      categoryId: categoryId,
      amount: amount,
      currency: currency,
      spentOn: spentOn,
      note: note,
    );
    added.add(created);
    return created;
  }

  @override
  Future<void> updateExpense(Expense expense) => throw UnimplementedError();

  @override
  Future<void> deleteExpense(String id) => throw UnimplementedError();

  @override
  Future<void> ensureDefaultCategories() async {}
}

Widget _buildScreen({
  required _FakeExpensesRepository repo,
  Decimal? bcvRate,
  DateTime? todayCaracas,
  VoidCallback? onSaved,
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
      home: AddExpenseScreen(
        repository: repo,
        bcvRate: bcvRate,
        todayCaracas: todayCaracas ?? DateTime.utc(2026, 11, 13),
        onSaved: onSaved ?? () {},
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  testWidgets('switching Bs and USD updates the live conversion line', (
    tester,
  ) async {
    final repo = _FakeExpensesRepository();

    await tester.pumpWidget(
      _buildScreen(repo: repo, bcvRate: Decimal.parse('220.00')),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(AddExpenseScreen.amountFieldKey),
      '11110,00',
    );
    await tester.pump();

    expect(find.text('≈ \$ 50,50 at BCV 220,00'), findsOneWidget);

    await tester.tap(find.text('USD'));
    await tester.pump();

    await tester.enterText(
      find.byKey(AddExpenseScreen.amountFieldKey),
      '50,50',
    );
    await tester.pump();

    expect(find.text('≈ Bs 11.110,00 at BCV 220,00'), findsOneWidget);
  });

  testWidgets(
    'shows missing-rate message and disables Save when rate is null',
    (tester) async {
      final repo = _FakeExpensesRepository();

      await tester.pumpWidget(_buildScreen(repo: repo, bcvRate: null));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(AddExpenseScreen.amountFieldKey),
        '50,00',
      );
      await tester.tap(find.text('Groceries'));
      await tester.pump();

      expect(find.text('Rate not available for this date'), findsOneWidget);
      final saveButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save expense'),
      );
      expect(saveButton.onPressed, isNull);
    },
  );

  testWidgets(
    'selecting a category enables Save and hides archived categories',
    (tester) async {
      final repo = _FakeExpensesRepository();
      var savedCalled = false;

      await tester.pumpWidget(
        _buildScreen(
          repo: repo,
          bcvRate: Decimal.parse('220.00'),
          onSaved: () => savedCalled = true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ArchivedCat'), findsNothing);

      await tester.enterText(
        find.byKey(AddExpenseScreen.amountFieldKey),
        '2200,00',
      );
      await tester.pump();

      // Still disabled without category
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save expense'),
            )
            .onPressed,
        isNull,
      );

      await tester.tap(find.text('Transport'));
      await tester.pump();

      final enabledButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save expense'),
      );
      expect(enabledButton.onPressed, isNotNull);

      await tester.tap(find.widgetWithText(FilledButton, 'Save expense'));
      await tester.pumpAndSettle();

      expect(savedCalled, isTrue);
      expect(repo.added, hasLength(1));
      expect(repo.added.single.categoryId, DefaultCategories.transportId);
      expect(repo.added.single.amount, Decimal.parse('2200.00'));
      expect(repo.added.single.currency, ExpenseCurrency.ves);
    },
  );

  testWidgets(
    'renders without overflow at 360 dp width and 2.0 text scale with Save visible',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = _FakeExpensesRepository();

      await tester.pumpWidget(
        _buildScreen(
          repo: repo,
          bcvRate: Decimal.parse('220.00'),
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(FilledButton, 'Save expense'), findsOneWidget);
      final saveRect = tester.getRect(
        find.widgetWithText(FilledButton, 'Save expense'),
      );
      expect(saveRect.bottom, lessThanOrEqualTo(800));
    },
  );

  testWidgets('date picker disallows future dates and saves picked past date', (
    tester,
  ) async {
    final repo = _FakeExpensesRepository();

    await tester.pumpWidget(
      _buildScreen(
        repo: repo,
        bcvRate: Decimal.parse('220.00'),
        todayCaracas: DateTime.utc(2026, 11, 13),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(AddExpenseScreen.dateFieldKey),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.textContaining('Today,\u00A0Fri\u00A013\u00A0Nov\u00A02026'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(AddExpenseScreen.dateFieldKey));
    await tester.pumpAndSettle();

    // Future date (14th) is disabled in the picker; tapping it does not select it.
    await tester.tap(find.text('14'));
    await tester.pump();
    await tester.tap(find.text('10'));
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Tue\u00A010\u00A0Nov\u00A02026'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(AddExpenseScreen.amountFieldKey),
      '220,00',
    );
    await tester.tap(find.text('Groceries'));
    await tester.pump();

    await tester.tap(find.widgetWithText(FilledButton, 'Save expense'));
    await tester.pumpAndSettle();

    expect(repo.added.single.spentOn, DateTime.utc(2026, 11, 10));
  });

  testWidgets(
    'disables Save without spinner while saving and preserves values on BusinessRuleException',
    (tester) async {
      final completer = Completer<Expense>();
      final repo = _FakeExpensesRepository(
        onAddExpense: () => completer.future,
      );

      await tester.pumpWidget(
        _buildScreen(repo: repo, bcvRate: Decimal.parse('220.00')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(AddExpenseScreen.amountFieldKey),
        '220,00',
      );
      await tester.tap(find.text('Groceries'));
      await tester.enterText(
        find.byKey(AddExpenseScreen.noteFieldKey),
        'Lunch',
      );
      await tester.pump();

      await tester.tap(find.widgetWithText(FilledButton, 'Save expense'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save expense'),
            )
            .onPressed,
        isNull,
      );

      completer.completeError(const _TestRuleException());
      await tester.pumpAndSettle();

      expect(
        find.text('Rate not available for date on server.'),
        findsOneWidget,
      );
      expect(find.text('220,00'), findsOneWidget);
      expect(find.text('Lunch'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save expense'),
            )
            .onPressed,
        isNotNull,
      );
    },
  );
}

class _TestRuleException extends BusinessRuleException {
  const _TestRuleException() : super('Rate not available for date on server.');
}
