import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:ahorra_app/features/expenses/domain/expense_rules.dart';
import 'package:ahorra_app/features/expenses/domain/expenses_repository.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _unexpectedSaveErrorMessage = 'Could not save expense. Try again.';

/// Form state for adding a new expense.
@immutable
class AddExpenseState {
  const AddExpenseState({
    required this.currency,
    required this.amountText,
    required this.parsedAmount,
    required this.amountError,
    required this.categoryId,
    required this.noteText,
    required this.noteError,
    required this.spentOn,
    required this.bcvRate,
    required this.isSaving,
    required this.submitError,
  });

  final ExpenseCurrency currency;
  final String amountText;
  final Decimal? parsedAmount;
  final String? amountError;
  final String? categoryId;
  final String noteText;
  final String? noteError;
  final DateTime spentOn;
  final Decimal? bcvRate;
  final bool isSaving;
  final String? submitError;

  bool get hasValidRate => bcvRate != null && bcvRate! > Decimal.zero;

  bool get canSave =>
      !isSaving &&
      parsedAmount != null &&
      amountError == null &&
      categoryId != null &&
      noteError == null &&
      hasValidRate;

  /// Informational preview using today's BCV rate (`null` if no valid rate).
  Decimal? get convertedPreviewAmount {
    if (!hasValidRate) return null;
    final amount = parsedAmount ?? Decimal.zero;
    if (currency == ExpenseCurrency.ves) {
      return divideHalfEven(amount, bcvRate!, scale: expenseAmountScale);
    }
    return roundHalfEven(amount * bcvRate!, scale: expenseAmountScale);
  }

  AddExpenseState copyWith({
    ExpenseCurrency? currency,
    String? amountText,
    Decimal? Function()? parsedAmount,
    String? Function()? amountError,
    String? Function()? categoryId,
    String? noteText,
    String? Function()? noteError,
    DateTime? spentOn,
    Decimal? Function()? bcvRate,
    bool? isSaving,
    String? Function()? submitError,
  }) {
    return AddExpenseState(
      currency: currency ?? this.currency,
      amountText: amountText ?? this.amountText,
      parsedAmount: parsedAmount != null ? parsedAmount() : this.parsedAmount,
      amountError: amountError != null ? amountError() : this.amountError,
      categoryId: categoryId != null ? categoryId() : this.categoryId,
      noteText: noteText ?? this.noteText,
      noteError: noteError != null ? noteError() : this.noteError,
      spentOn: spentOn ?? this.spentOn,
      bcvRate: bcvRate != null ? bcvRate() : this.bcvRate,
      isSaving: isSaving ?? this.isSaving,
      submitError: submitError != null ? submitError() : this.submitError,
    );
  }
}

typedef AddExpenseInitArgs = ({Decimal? initialBcvRate, DateTime todayCaracas});

/// Manages validation, live conversion state, and persistence for [AddExpenseScreen].
class AddExpenseController extends Notifier<AddExpenseState> {
  AddExpenseController(this._args);

  final AddExpenseInitArgs _args;

  @override
  AddExpenseState build() {
    return AddExpenseState(
      currency: ExpenseCurrency.ves,
      amountText: '',
      parsedAmount: null,
      amountError: null,
      categoryId: null,
      noteText: '',
      noteError: null,
      spentOn: normalizeCalendarDate(_args.todayCaracas),
      bcvRate: _args.initialBcvRate,
      isSaving: false,
      submitError: null,
    );
  }

  void setCurrency(ExpenseCurrency currency) {
    state = state.copyWith(currency: currency, submitError: () => null);
  }

  void setAmountText(String raw) {
    Decimal? parsed;
    String? error;
    try {
      parsed = parseVeAmount(raw);
    } on BusinessRuleException catch (exception) {
      error = exception.message;
    }

    state = state.copyWith(
      amountText: raw,
      parsedAmount: () => parsed,
      amountError: () => error,
      submitError: () => null,
    );
  }

  void selectCategory(String categoryId) {
    state = state.copyWith(
      categoryId: () => categoryId,
      submitError: () => null,
    );
  }

  void setNoteText(String raw) {
    String? error;
    try {
      normalizeExpenseNote(raw);
    } on BusinessRuleException catch (exception) {
      error = exception.message;
    }

    state = state.copyWith(
      noteText: raw,
      noteError: () => error,
      submitError: () => null,
    );
  }

  void setDate(DateTime picked, {required DateTime maxDate}) {
    final normalizedPicked = normalizeCalendarDate(picked);
    final normalizedMax = normalizeCalendarDate(maxDate);
    if (normalizedPicked.isAfter(normalizedMax)) return;
    state = state.copyWith(spentOn: normalizedPicked, submitError: () => null);
  }

  void setBcvRate(Decimal? rate) {
    state = state.copyWith(bcvRate: () => rate);
  }

  /// Validates and persists the expense via [repository], returning `true` on success.
  Future<bool> submit(ExpensesRepository repository) async {
    if (!state.canSave) return false;

    state = state.copyWith(isSaving: true, submitError: () => null);

    try {
      final normalizedAmount = normalizeExpenseAmount(state.parsedAmount!);
      final normalizedNote = normalizeExpenseNote(state.noteText);
      await repository.addExpense(
        categoryId: state.categoryId!,
        amount: normalizedAmount,
        currency: state.currency,
        spentOn: state.spentOn,
        note: normalizedNote,
      );
      state = state.copyWith(isSaving: false);
      return true;
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        isSaving: false,
        submitError: () => exception.message,
      );
      return false;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'add expense controller',
        ),
      );
      state = state.copyWith(
        isSaving: false,
        submitError: () => _unexpectedSaveErrorMessage,
      );
      return false;
    }
  }
}

final addExpenseControllerProvider = NotifierProvider.autoDispose
    .family<AddExpenseController, AddExpenseState, AddExpenseInitArgs>(
      AddExpenseController.new,
    );
