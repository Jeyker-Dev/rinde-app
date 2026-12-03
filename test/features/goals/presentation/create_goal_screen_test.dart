import 'dart:async';

import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/goals/data/drift_goals_repository.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goals_repository.dart';
import 'package:ahorra_app/features/goals/presentation/create_goal_screen.dart';
import 'package:ahorra_app/features/goals/presentation/goals_providers.dart';
import 'package:ahorra_app/features/goals/presentation/goals_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

typedef _CreateGoalCall = ({
  String name,
  GoalKind kind,
  Decimal targetUsd,
  DateTime? targetDate,
  String? note,
});

class _FakeGoalsRepository implements GoalsRepository {
  _FakeGoalsRepository({this.onCreateGoal});

  final Future<Goal> Function(_CreateGoalCall call)? onCreateGoal;
  final List<_CreateGoalCall> createCalls = [];

  @override
  Stream<List<Goal>> watchActiveGoals() => Stream.value(const []);

  @override
  Stream<List<GoalContribution>> watchActiveContributions() =>
      Stream.value(const []);

  @override
  Stream<List<GoalContribution>> watchContributions(String goalId) =>
      Stream.value(const []);

  @override
  Future<Goal> createGoal({
    required String name,
    required GoalKind kind,
    required Decimal targetUsd,
    DateTime? targetDate,
    String? note,
  }) async {
    final call = (
      name: name,
      kind: kind,
      targetUsd: targetUsd,
      targetDate: targetDate,
      note: note,
    );
    createCalls.add(call);
    if (onCreateGoal != null) {
      return onCreateGoal!(call);
    }
    final now = DateTime.utc(2026, 12, 3);
    return Goal(
      id: 'goal-1',
      name: name,
      kind: kind,
      targetUsd: targetUsd,
      targetDate: targetDate,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<GoalContribution> addContribution({
    required String goalId,
    required Decimal amount,
    required GoalCurrency currency,
    required DateTime contributedOn,
    String? note,
  }) => throw UnimplementedError();
}

Widget _buildScreen({
  required GoalsRepository repo,
  DateTime? today,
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
      home: CreateGoalScreen(
        repository: repo,
        today: today ?? DateTime.utc(2026, 12, 3),
        onSaved: onSaved ?? () {},
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  testWidgets(
    'saving with empty name, no type selected, or non-positive target shows inline errors and writes nothing',
    (tester) async {
      final repo = _FakeGoalsRepository();

      await tester.pumpWidget(_buildScreen(repo: repo));
      await tester.pumpAndSettle();

      expect(find.text('New goal'), findsOneWidget);
      expect(find.text('Name'), findsOneWidget);
      expect(find.text('Type'), findsOneWidget);
      expect(find.text('Savings'), findsOneWidget);
      expect(find.text('Investment'), findsOneWidget);
      expect(find.text('Target (USD)'), findsOneWidget);
      expect(find.text('Target date (optional)'), findsOneWidget);
      expect(find.text('Note (optional)'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Cancel'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Save goal'), findsOneWidget);

      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save goal'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save goal'));
      await tester.pumpAndSettle();

      expect(
        find.text('Name must be between 1 and 50 characters.'),
        findsOneWidget,
      );
      expect(find.text('Select a goal type.'), findsOneWidget);
      expect(find.text('Target must be greater than zero.'), findsOneWidget);
      expect(repo.createCalls, isEmpty);

      // Non-positive target shows target error and writes nothing.
      await tester.ensureVisible(find.byKey(CreateGoalScreen.nameFieldKey));
      await tester.enterText(
        find.byKey(CreateGoalScreen.nameFieldKey),
        'Emergency fund',
      );
      await tester.ensureVisible(find.text('Savings'));
      await tester.tap(find.text('Savings'));
      await tester.ensureVisible(find.byKey(CreateGoalScreen.targetFieldKey));
      await tester.enterText(find.byKey(CreateGoalScreen.targetFieldKey), '0');
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save goal'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save goal'));
      await tester.pumpAndSettle();

      expect(
        find.text('Name must be between 1 and 50 characters.'),
        findsNothing,
      );
      expect(find.text('Select a goal type.'), findsNothing);
      expect(find.text('Target must be greater than zero.'), findsOneWidget);
      expect(repo.createCalls, isEmpty);

      // Negative target also shows target error and writes nothing.
      await tester.ensureVisible(find.byKey(CreateGoalScreen.targetFieldKey));
      await tester.enterText(
        find.byKey(CreateGoalScreen.targetFieldKey),
        '-25',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save goal'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save goal'));
      await tester.pumpAndSettle();

      expect(find.text('Target must be greater than zero.'), findsOneWidget);
      expect(repo.createCalls, isEmpty);

      // Malformed target, >50 name, and >500 note show matching inline errors.
      await tester.ensureVisible(find.byKey(CreateGoalScreen.nameFieldKey));
      await tester.enterText(
        find.byKey(CreateGoalScreen.nameFieldKey),
        'n' * 51,
      );
      await tester.ensureVisible(find.byKey(CreateGoalScreen.targetFieldKey));
      await tester.enterText(
        find.byKey(CreateGoalScreen.targetFieldKey),
        'abc',
      );
      await tester.ensureVisible(find.byKey(CreateGoalScreen.noteFieldKey));
      await tester.enterText(
        find.byKey(CreateGoalScreen.noteFieldKey),
        'x' * 501,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save goal'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save goal'));
      await tester.pumpAndSettle();

      expect(
        find.text('Name must be between 1 and 50 characters.'),
        findsOneWidget,
      );
      expect(
        find.text('Enter a valid USD amount (up to 2 decimals).'),
        findsOneWidget,
      );
      expect(find.text('Note must be at most 500 characters.'), findsOneWidget);
      expect(repo.createCalls, isEmpty);
    },
  );

  testWidgets(
    'valid form calls createGoal once with exact name, kind, Decimal target, date, and note, then calls onSaved',
    (tester) async {
      final repo = _FakeGoalsRepository();
      var savedCount = 0;

      await tester.pumpWidget(
        _buildScreen(
          repo: repo,
          today: DateTime.utc(2026, 12, 3),
          onSaved: () => savedCount++,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(CreateGoalScreen.nameFieldKey),
        '  Index ETF  ',
      );
      await tester.tap(find.text('Investment'));
      await tester.enterText(
        find.byKey(CreateGoalScreen.targetFieldKey),
        '1.500,50',
      );

      await tester.scrollUntilVisible(
        find.byKey(CreateGoalScreen.targetDateFieldKey),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(CreateGoalScreen.targetDateFieldKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20'));
      await tester.pump();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(CreateGoalScreen.noteFieldKey),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.byKey(CreateGoalScreen.noteFieldKey),
        '  Monthly brokerage contribution  ',
      );
      await tester.pump();

      await tester.tap(find.widgetWithText(FilledButton, 'Save goal'));
      await tester.pumpAndSettle();

      expect(savedCount, 1);
      expect(repo.createCalls, hasLength(1));
      final call = repo.createCalls.single;
      expect(call.name, 'Index ETF');
      expect(call.kind, GoalKind.investment);
      expect(call.targetUsd, Decimal.parse('1500.50'));
      expect(call.targetDate, DateTime.utc(2026, 12, 20));
      expect(call.note, 'Monthly brokerage contribution');
    },
  );

  testWidgets(
    'saved savings and investment goals appear under their respective sections in Drift-backed GoalsScreen',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final queue = SyncQueue(db, now: () => DateTime.utc(2026, 12, 3, 12));
      final repo = DriftGoalsRepository(
        database: db,
        syncQueue: queue,
        now: () => DateTime.utc(2026, 12, 3, 12),
      );

      try {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AhorraTheme.light(),
              home: Builder(
                builder: (context) => GoalsScreen(
                  repository: repo,
                  rates: GoalsRatesSnapshot(
                    bcvValue: Decimal.parse('220.00'),
                    usdtValue: Decimal.parse('300.00'),
                    ageText: '1 h ago',
                    isStale: false,
                  ),
                  onOpenRates: () {},
                  onCreateGoal: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (routeContext) => CreateGoalScreen(
                          repository: repo,
                          today: DateTime.utc(2026, 12, 3),
                          onSaved: () => Navigator.of(routeContext).pop(),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Create a Savings goal from the empty-state "Create goal" button.
        await tester.tap(find.widgetWithText(FilledButton, 'Create goal'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(CreateGoalScreen.nameFieldKey),
          'Emergency fund',
        );
        await tester.tap(find.text('Savings'));
        await tester.enterText(
          find.byKey(CreateGoalScreen.targetFieldKey),
          '500,00',
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Save goal'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save goal'));
        await tester.pumpAndSettle();

        expect(find.text('Savings'), findsOneWidget);
        expect(find.text('Emergency fund'), findsOneWidget);
        expect(find.text('Investment'), findsNothing);

        // Create an Investment goal from the "New goal" button.
        await tester.tap(find.widgetWithText(OutlinedButton, 'New goal'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(CreateGoalScreen.nameFieldKey),
          'Index ETF',
        );
        await tester.tap(find.text('Investment'));
        await tester.enterText(
          find.byKey(CreateGoalScreen.targetFieldKey),
          '1200,00',
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Save goal'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save goal'));
        await tester.pumpAndSettle();

        expect(find.text('Savings'), findsOneWidget);
        expect(find.text('Emergency fund'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Index ETF'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Investment'), findsOneWidget);
        expect(find.text('Index ETF'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Savings')).dy,
          lessThan(tester.getTopLeft(find.text('Emergency fund')).dy),
        );
        expect(
          tester.getTopLeft(find.text('Investment')).dy,
          lessThan(tester.getTopLeft(find.text('Index ETF')).dy),
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    },
  );

  testWidgets(
    'disables Save while saving, shows error on failure, and keeps typed values',
    (tester) async {
      final completer = Completer<Goal>();
      final repo = _FakeGoalsRepository(onCreateGoal: (_) => completer.future);

      await tester.pumpWidget(_buildScreen(repo: repo));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(CreateGoalScreen.nameFieldKey),
        'House reserve',
      );
      await tester.tap(find.text('Savings'));
      await tester.enterText(
        find.byKey(CreateGoalScreen.targetFieldKey),
        '2500,00',
      );
      await tester.ensureVisible(find.byKey(CreateGoalScreen.noteFieldKey));
      await tester.enterText(
        find.byKey(CreateGoalScreen.noteFieldKey),
        'Down payment',
      );
      await tester.pump();

      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save goal'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save goal'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save goal'),
            )
            .onPressed,
        isNull,
      );

      completer.completeError(const _TestGoalRuleException());
      await tester.pumpAndSettle();

      expect(find.text('Goal limit reached.'), findsOneWidget);
      expect(find.text('House reserve'), findsOneWidget);
      expect(find.text('2500,00'), findsOneWidget);
      expect(find.text('Down payment'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save goal'),
            )
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets(
    'renders without overflow at 360 dp width and 2.0 text scale with Save visible above keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = _FakeGoalsRepository();
      await tester.pumpWidget(_buildScreen(repo: repo, textScale: 2.0));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final saveButton = find.widgetWithText(FilledButton, 'Save goal');
      await tester.scrollUntilVisible(
        saveButton,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(saveButton, findsOneWidget);
      expect(tester.getRect(saveButton).bottom, lessThanOrEqualTo(800));

      // Simulate soft keyboard open: scrolling reaches Save goal above keyboard without overflow.
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        saveButton,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.getRect(saveButton).bottom, lessThanOrEqualTo(800 - 260));
    },
  );

  testWidgets(
    'clearing target date omits it on save and Cancel pops without saving',
    (tester) async {
      final repo = _FakeGoalsRepository();
      var popped = false;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AhorraTheme.light(),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (routeContext) => CreateGoalScreen(
                        repository: repo,
                        today: DateTime.utc(2026, 12, 3),
                        onSaved: () => Navigator.of(routeContext).pop(),
                      ),
                    ),
                  );
                  popped = true;
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(CreateGoalScreen.targetDateFieldKey),
      );
      await tester.tap(find.byKey(CreateGoalScreen.targetDateFieldKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20'));
      await tester.pump();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(CreateGoalScreen.clearTargetDateButtonKey),
        findsOneWidget,
      );
      await tester.tap(find.byKey(CreateGoalScreen.clearTargetDateButtonKey));
      await tester.pumpAndSettle();
      expect(find.text('No target date'), findsOneWidget);

      await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
      await tester.pumpAndSettle();

      expect(popped, isTrue);
      expect(repo.createCalls, isEmpty);
    },
  );

  testWidgets(
    'unexpected save failure shows short message, keeps typed values, and logs no user input',
    (tester) async {
      final repo = _FakeGoalsRepository(
        onCreateGoal: (_) async => throw StateError('sqlite write failed'),
      );
      final reportedErrors = <FlutterErrorDetails>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = reportedErrors.add;
      addTearDown(() => FlutterError.onError = previousOnError);

      await tester.pumpWidget(_buildScreen(repo: repo));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(CreateGoalScreen.nameFieldKey),
        'Secret Goal Name',
      );
      await tester.tap(find.text('Investment'));
      await tester.enterText(
        find.byKey(CreateGoalScreen.targetFieldKey),
        '900,00',
      );
      await tester.ensureVisible(find.byKey(CreateGoalScreen.noteFieldKey));
      await tester.enterText(
        find.byKey(CreateGoalScreen.noteFieldKey),
        'Private Note Text',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save goal'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save goal'));
      await tester.pumpAndSettle();

      expect(find.text('Could not save goal. Try again.'), findsOneWidget);
      expect(find.textContaining('sqlite write failed'), findsNothing);
      expect(find.text('Secret Goal Name'), findsOneWidget);
      expect(find.text('900,00'), findsOneWidget);
      expect(find.text('Private Note Text'), findsOneWidget);

      expect(reportedErrors, hasLength(1));
      final loggedText = reportedErrors.single.toString();
      expect(loggedText, isNot(contains('Secret Goal Name')));
      expect(loggedText, isNot(contains('900,00')));
      expect(loggedText, isNot(contains('Private Note Text')));
    },
  );
}

class _TestGoalRuleException extends BusinessRuleException {
  const _TestGoalRuleException() : super('Goal limit reached.');
}
