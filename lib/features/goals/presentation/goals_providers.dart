import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goal_errors.dart';
import 'package:ahorra_app/features/goals/domain/goal_rules.dart';
import 'package:ahorra_app/features/goals/domain/goals_repository.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _unexpectedSaveGoalErrorMessage = 'Could not save goal. Try again.';
const _unexpectedSaveContributionErrorMessage =
    'Could not save contribution. Try again.';

/// Current exchange-rate snapshot needed by the Goals screen without coupling
/// `features/goals` to `features/rates`.
class GoalsRatesSnapshot {
  const GoalsRatesSnapshot({
    this.bcvValue,
    this.usdtValue,
    required this.ageText,
    required this.isStale,
    this.isOfflineFallback = false,
  });

  final Decimal? bcvValue;
  final Decimal? usdtValue;
  final String ageText;
  final bool isStale;
  final bool isOfflineFallback;
}

/// Watches non-deleted, non-archived goals from Drift via [GoalsRepository].
final activeGoalsProvider = StreamProvider.autoDispose
    .family<List<Goal>, GoalsRepository>(
      (ref, repository) => repository.watchActiveGoals(),
    );

/// Watches all non-deleted goal contributions from Drift via [GoalsRepository].
final activeGoalContributionsProvider = StreamProvider.autoDispose
    .family<List<GoalContribution>, GoalsRepository>(
      (ref, repository) => repository.watchActiveContributions(),
    );

/// Submission status for the create-goal form.
enum CreateGoalStatus { idle, saving, error, success }

/// Immutable form state for creating a new goal.
@immutable
class CreateGoalState {
  const CreateGoalState({
    required this.nameText,
    required this.kind,
    required this.targetText,
    required this.targetDate,
    required this.noteText,
    required this.nameError,
    required this.kindError,
    required this.targetError,
    required this.noteError,
    required this.status,
    required this.submitError,
  });

  final String nameText;
  final GoalKind? kind;
  final String targetText;
  final DateTime? targetDate;
  final String noteText;
  final String? nameError;
  final String? kindError;
  final String? targetError;
  final String? noteError;
  final CreateGoalStatus status;
  final String? submitError;

  bool get isSaving => status == CreateGoalStatus.saving;

  CreateGoalState copyWith({
    String? nameText,
    GoalKind? Function()? kind,
    String? targetText,
    DateTime? Function()? targetDate,
    String? noteText,
    String? Function()? nameError,
    String? Function()? kindError,
    String? Function()? targetError,
    String? Function()? noteError,
    CreateGoalStatus? status,
    String? Function()? submitError,
  }) {
    return CreateGoalState(
      nameText: nameText ?? this.nameText,
      kind: kind != null ? kind() : this.kind,
      targetText: targetText ?? this.targetText,
      targetDate: targetDate != null ? targetDate() : this.targetDate,
      noteText: noteText ?? this.noteText,
      nameError: nameError != null ? nameError() : this.nameError,
      kindError: kindError != null ? kindError() : this.kindError,
      targetError: targetError != null ? targetError() : this.targetError,
      noteError: noteError != null ? noteError() : this.noteError,
      status: status ?? this.status,
      submitError: submitError != null ? submitError() : this.submitError,
    );
  }
}

/// Maps domain validation exceptions in `goal_errors.dart` to short English UI copy.
String mapGoalValidationError(BusinessRuleException exception) {
  return switch (exception) {
    InvalidGoalNameException() => 'Name must be between 1 and 50 characters.',
    MissingGoalKindException() => 'Select a goal type.',
    InvalidGoalTargetException() => 'Target must be greater than zero.',
    InvalidGoalTargetFormatException() =>
      'Enter a valid USD amount (up to 2 decimals).',
    InvalidGoalNoteException() => 'Note must be at most 500 characters.',
    InvalidContributionAmountException() => 'Amount must be greater than zero.',
    InvalidContributionAmountFormatException() =>
      'Enter a valid amount (up to 2 decimals).',
    InvalidContributionNoteException() =>
      'Note must be at most 500 characters.',
    _ => exception.message,
  };
}

/// Manages validation and persistence for creating a goal in Drift.
class CreateGoalController extends Notifier<CreateGoalState> {
  @override
  CreateGoalState build() {
    return const CreateGoalState(
      nameText: '',
      kind: null,
      targetText: '',
      targetDate: null,
      noteText: '',
      nameError: null,
      kindError: null,
      targetError: null,
      noteError: null,
      status: CreateGoalStatus.idle,
      submitError: null,
    );
  }

  void setNameText(String raw) {
    state = state.copyWith(
      nameText: raw,
      nameError: () => null,
      status: CreateGoalStatus.idle,
      submitError: () => null,
    );
  }

  void selectKind(GoalKind kind) {
    state = state.copyWith(
      kind: () => kind,
      kindError: () => null,
      status: CreateGoalStatus.idle,
      submitError: () => null,
    );
  }

  void setTargetText(String raw) {
    state = state.copyWith(
      targetText: raw,
      targetError: () => null,
      status: CreateGoalStatus.idle,
      submitError: () => null,
    );
  }

  void setTargetDate(DateTime? picked) {
    state = state.copyWith(
      targetDate: () =>
          picked == null ? null : normalizeGoalCalendarDate(picked),
      status: CreateGoalStatus.idle,
      submitError: () => null,
    );
  }

  void setNoteText(String raw) {
    state = state.copyWith(
      noteText: raw,
      noteError: () => null,
      status: CreateGoalStatus.idle,
      submitError: () => null,
    );
  }

  /// Validates all fields and persists the goal through [repository].
  Future<bool> submit(GoalsRepository repository) async {
    if (state.isSaving) return false;

    String? normalizedName;
    String? nameError;
    try {
      normalizedName = normalizeGoalName(state.nameText);
    } on BusinessRuleException catch (exception) {
      nameError = mapGoalValidationError(exception);
    }

    String? kindError;
    final selectedKind = state.kind;
    if (selectedKind == null) {
      kindError = mapGoalValidationError(const MissingGoalKindException());
    }

    Decimal? parsedTarget;
    String? targetError;
    try {
      parsedTarget = parseGoalTargetUsd(state.targetText);
    } on BusinessRuleException catch (exception) {
      targetError = mapGoalValidationError(exception);
    }

    String? normalizedNote;
    String? noteError;
    try {
      normalizedNote = normalizeGoalNote(state.noteText);
    } on BusinessRuleException catch (exception) {
      noteError = mapGoalValidationError(exception);
    }

    if (nameError != null ||
        kindError != null ||
        targetError != null ||
        noteError != null ||
        normalizedName == null ||
        selectedKind == null ||
        parsedTarget == null) {
      state = state.copyWith(
        nameError: () => nameError,
        kindError: () => kindError,
        targetError: () => targetError,
        noteError: () => noteError,
        status: CreateGoalStatus.idle,
        submitError: () => null,
      );
      return false;
    }

    state = state.copyWith(
      nameError: () => null,
      kindError: () => null,
      targetError: () => null,
      noteError: () => null,
      status: CreateGoalStatus.saving,
      submitError: () => null,
    );

    try {
      await repository.createGoal(
        name: normalizedName,
        kind: selectedKind,
        targetUsd: parsedTarget,
        targetDate: state.targetDate,
        note: normalizedNote,
      );
      state = state.copyWith(status: CreateGoalStatus.success);
      return true;
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        status: CreateGoalStatus.error,
        submitError: () => mapGoalValidationError(exception),
      );
      return false;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'create goal controller',
        ),
      );
      state = state.copyWith(
        status: CreateGoalStatus.error,
        submitError: () => _unexpectedSaveGoalErrorMessage,
      );
      return false;
    }
  }
}

/// Provides form state and validation for creating a goal.
final createGoalControllerProvider =
    NotifierProvider.autoDispose<CreateGoalController, CreateGoalState>(
      CreateGoalController.new,
    );

/// Submission status for adding a goal contribution.
enum AddContributionStatus { idle, saving, error, success }

/// Initialization arguments for [addContributionControllerProvider].
typedef AddContributionInitArgs = ({
  String goalId,
  Decimal? bcvRate,
  DateTime today,
});

/// Immutable form state for adding a deposit contribution to a goal.
@immutable
class AddContributionState {
  const AddContributionState({
    required this.goalId,
    required this.amountText,
    required this.currency,
    required this.contributedOn,
    required this.noteText,
    required this.bcvRate,
    required this.amountError,
    required this.noteError,
    required this.status,
    required this.submitError,
  });

  final String goalId;
  final String amountText;
  final GoalCurrency currency;
  final DateTime contributedOn;
  final String noteText;
  final Decimal? bcvRate;
  final String? amountError;
  final String? noteError;
  final AddContributionStatus status;
  final String? submitError;

  bool get isSaving => status == AddContributionStatus.saving;

  bool get hasBcvRate => bcvRate != null && bcvRate! > Decimal.zero;

  bool get isMissingRequiredRate => currency == GoalCurrency.ves && !hasBcvRate;

  bool get canSave => !isSaving && !isMissingRequiredRate;

  /// USD equivalent calculated solely from the stored BCV rate when valid.
  Decimal? get convertedUsdPreview {
    if (currency != GoalCurrency.ves || !hasBcvRate) return null;
    try {
      final parsed = parseContributionAmount(amountText);
      return divideHalfEven(parsed, bcvRate!, scale: goalAmountScale);
    } on BusinessRuleException {
      return null;
    }
  }

  AddContributionState copyWith({
    String? amountText,
    GoalCurrency? currency,
    DateTime? contributedOn,
    String? noteText,
    Decimal? Function()? bcvRate,
    String? Function()? amountError,
    String? Function()? noteError,
    AddContributionStatus? status,
    String? Function()? submitError,
  }) {
    return AddContributionState(
      goalId: goalId,
      amountText: amountText ?? this.amountText,
      currency: currency ?? this.currency,
      contributedOn: contributedOn ?? this.contributedOn,
      noteText: noteText ?? this.noteText,
      bcvRate: bcvRate != null ? bcvRate() : this.bcvRate,
      amountError: amountError != null ? amountError() : this.amountError,
      noteError: noteError != null ? noteError() : this.noteError,
      status: status ?? this.status,
      submitError: submitError != null ? submitError() : this.submitError,
    );
  }
}

/// Manages validation and persistence for recording a goal contribution in Drift.
class AddContributionController extends Notifier<AddContributionState> {
  AddContributionController(this._args);

  final AddContributionInitArgs _args;

  @override
  AddContributionState build() {
    return AddContributionState(
      goalId: _args.goalId,
      amountText: '',
      currency: GoalCurrency.usd,
      contributedOn: normalizeGoalCalendarDate(_args.today),
      noteText: '',
      bcvRate: _args.bcvRate,
      amountError: null,
      noteError: null,
      status: AddContributionStatus.idle,
      submitError: null,
    );
  }

  void setAmountText(String raw) {
    state = state.copyWith(
      amountText: raw,
      amountError: () => null,
      status: AddContributionStatus.idle,
      submitError: () => null,
    );
  }

  void setCurrency(GoalCurrency currency) {
    state = state.copyWith(
      currency: currency,
      status: AddContributionStatus.idle,
      submitError: () => null,
    );
  }

  void setDate(DateTime picked, {required DateTime maxDate}) {
    final normalizedPicked = normalizeGoalCalendarDate(picked);
    final normalizedMax = normalizeGoalCalendarDate(maxDate);
    if (normalizedPicked.isAfter(normalizedMax)) return;
    state = state.copyWith(
      contributedOn: normalizedPicked,
      status: AddContributionStatus.idle,
      submitError: () => null,
    );
  }

  void setNoteText(String raw) {
    state = state.copyWith(
      noteText: raw,
      noteError: () => null,
      status: AddContributionStatus.idle,
      submitError: () => null,
    );
  }

  void setBcvRate(Decimal? rate) {
    state = state.copyWith(bcvRate: () => rate);
  }

  /// Validates fields and records the deposit contribution through [repository].
  Future<bool> submit(GoalsRepository repository) async {
    if (!state.canSave) return false;

    Decimal? parsedAmount;
    String? amountError;
    try {
      parsedAmount = parseContributionAmount(state.amountText);
    } on BusinessRuleException catch (exception) {
      amountError = mapGoalValidationError(exception);
    }

    String? normalizedNote;
    String? noteError;
    try {
      normalizedNote = normalizeContributionNote(state.noteText);
    } on BusinessRuleException catch (exception) {
      noteError = mapGoalValidationError(exception);
    }

    if (amountError != null || noteError != null || parsedAmount == null) {
      state = state.copyWith(
        amountError: () => amountError,
        noteError: () => noteError,
        status: AddContributionStatus.idle,
        submitError: () => null,
      );
      return false;
    }

    state = state.copyWith(
      amountError: () => null,
      noteError: () => null,
      status: AddContributionStatus.saving,
      submitError: () => null,
    );

    try {
      await repository.addContribution(
        goalId: state.goalId,
        amount: parsedAmount,
        currency: state.currency,
        contributedOn: state.contributedOn,
        note: normalizedNote,
      );
      state = state.copyWith(status: AddContributionStatus.success);
      return true;
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        status: AddContributionStatus.error,
        submitError: () => mapGoalValidationError(exception),
      );
      return false;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'add contribution controller',
        ),
      );
      state = state.copyWith(
        status: AddContributionStatus.error,
        submitError: () => _unexpectedSaveContributionErrorMessage,
      );
      return false;
    }
  }
}

/// Provides form state and validation for adding a goal contribution.
final addContributionControllerProvider = NotifierProvider.autoDispose
    .family<
      AddContributionController,
      AddContributionState,
      AddContributionInitArgs
    >(AddContributionController.new);
