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
