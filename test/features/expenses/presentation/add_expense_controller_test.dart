import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/features/expenses/domain/default_categories.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_category.dart';
import 'package:ahorra_app/features/expenses/domain/expense_errors.dart';
import 'package:ahorra_app/features/expenses/domain/expense_rules.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:ahorra_app/features/expenses/presentation/add_expense_controller.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAddExpenseRepository implements ExpensesRepository {
  _FakeAddExpenseRepository({this.errorToThrow});

  final Object? errorToThrow;
  final List<
    ({
      String categoryId,
      Decimal amount,
      ExpenseCurrency currency,
      DateTime spentOn,
      String? note,
    })
  >
  addCalls = [];

  @override
  Future<Expense> addExpense({
    String? id,
    required String categoryId,
    required Decimal amount,
    required ExpenseCurrency currency,
    required DateTime spentOn,
    String? note,
  }) async {
    addCalls.add((
      categoryId: categoryId,
      amount: amount,
      currency: currency,
      spentOn: spentOn,
      note: note,
    ));
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    return Expense(
      id: id ?? 'exp-1',
      categoryId: categoryId,
      amount: amount,
      currency: currency,
      spentOn: spentOn,
      note: note,
    );
  }

  @override
  Stream<List<ExpenseCategory>> watchCategories() => Stream.value(const []);

  @override
  Stream<List<Expense>> watchMonth(int year, int month, {String? categoryId}) =>
      Stream.value(const []);

  @override
  Future<void> updateExpense(Expense expense) => throw UnimplementedError();

  @override
  Future<void> deleteExpense(String id) => throw UnimplementedError();

  @override
  Future<void> ensureDefaultCategories() async {}
}

class _DomainRuleViolation extends BusinessRuleException {
  const _DomainRuleViolation() : super('Category is archived.');
}

void main() {
  // 2026-11-26 02:30 UTC == 2026-11-25 22:30 Caracas (UTC-4)
  final utcClock = DateTime.utc(2026, 11, 26, 2, 30);

  group('parseVeAmount', () {
    test(
      'parses es-VE amounts with comma decimal and optional thousands dots',
      () {
        expect(parseVeAmount('50,5'), Decimal.parse('50.50'));
        expect(parseVeAmount('11.110,00'), Decimal.parse('11110.00'));
        expect(parseVeAmount('25'), Decimal.parse('25.00'));
        expect(parseVeAmount('10.50'), Decimal.parse('10.50'));
        expect(parseVeAmount('  '), isNull);
      },
    );

    test('rejects zero, negative, and 3-decimal input', () {
      expect(
        () => parseVeAmount('0'),
        throwsA(isA<InvalidExpenseAmountException>()),
      );
      expect(
        () => parseVeAmount('0,00'),
        throwsA(isA<InvalidExpenseAmountException>()),
      );
      expect(
        () => parseVeAmount('-12,50'),
        throwsA(isA<InvalidExpenseAmountException>()),
      );
      expect(
        () => parseVeAmount('10,123'),
        throwsA(isA<TooManyExpenseDecimalsException>()),
      );
      expect(
        () => parseVeAmount('10.123'),
        throwsA(isA<TooManyExpenseDecimalsException>()),
      );
    });
  });

  group('AddExpenseController', () {
    test(
      'save stays disabled until amount, currency, category, and valid rate are set',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final controller = container.read(
          addExpenseControllerProvider((
            initialBcvRate: null,
            todayCaracas: caracasToday(utcClock),
          )).notifier,
        );
        final provider = addExpenseControllerProvider((
          initialBcvRate: null,
          todayCaracas: caracasToday(utcClock),
        ));

        expect(container.read(provider).currency, ExpenseCurrency.ves);
        expect(container.read(provider).canSave, isFalse);

        controller.setAmountText('11110,00');
        expect(container.read(provider).canSave, isFalse);

        controller.selectCategory(DefaultCategories.groceriesId);
        expect(container.read(provider).canSave, isFalse);

        controller.setBcvRate(Decimal.parse('220.00'));
        expect(container.read(provider).canSave, isTrue);

        controller.setAmountText('10,123');
        expect(container.read(provider).canSave, isFalse);
        expect(container.read(provider).amountError, isNotNull);
      },
    );

    test(
      'saving calls addExpense with normalized amount, currency, Caracas date, and trimmed note',
      () async {
        final repo = _FakeAddExpenseRepository();
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final provider = addExpenseControllerProvider((
          initialBcvRate: Decimal.parse('220.00'),
          todayCaracas: caracasToday(utcClock),
        ));
        final controller = container.read(provider.notifier);

        controller.setCurrency(ExpenseCurrency.usd);
        controller.setAmountText('25,5');
        controller.selectCategory(DefaultCategories.servicesId);
        controller.setNoteText('  Fiber internet  ');

        expect(container.read(provider).canSave, isTrue);

        final saved = await controller.submit(repo);
        expect(saved, isTrue);
        expect(repo.addCalls, hasLength(1));
        expect(repo.addCalls.single.categoryId, DefaultCategories.servicesId);
        expect(repo.addCalls.single.amount, Decimal.parse('25.50'));
        expect(repo.addCalls.single.currency, ExpenseCurrency.usd);
        expect(repo.addCalls.single.spentOn, DateTime.utc(2026, 11, 25));
        expect(repo.addCalls.single.note, 'Fiber internet');
      },
    );

    test(
      'repository BusinessRuleException surfaces inline and keeps typed values',
      () async {
        final repo = _FakeAddExpenseRepository(
          errorToThrow: const _DomainRuleViolation(),
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final provider = addExpenseControllerProvider((
          initialBcvRate: Decimal.parse('220.00'),
          todayCaracas: caracasToday(utcClock),
        ));
        final controller = container.read(provider.notifier);

        controller.setAmountText('11110,00');
        controller.selectCategory(DefaultCategories.groceriesId);
        controller.setNoteText('Weekly shop');

        final saved = await controller.submit(repo);
        final state = container.read(provider);

        expect(saved, isFalse);
        expect(state.submitError, 'Category is archived.');
        expect(state.amountText, '11110,00');
        expect(state.categoryId, DefaultCategories.groceriesId);
        expect(state.noteText, 'Weekly shop');
        expect(state.isSaving, isFalse);
      },
    );
  });
}
