import 'dart:async';

import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/goals/data/drift_goals_repository.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goals_repository.dart';
import 'package:ahorra_app/features/goals/presentation/add_contribution_sheet.dart';
import 'package:ahorra_app/features/goals/presentation/goals_providers.dart';
import 'package:ahorra_app/features/goals/presentation/goals_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

typedef _AddContributionCall = ({
  String goalId,
  Decimal amount,
  GoalCurrency currency,
  DateTime contributedOn,
  String? note,
});

class _FakeGoalsRepository implements GoalsRepository {
  _FakeGoalsRepository({this.onAddContribution});

  final Future<GoalContribution> Function(_AddContributionCall call)?
  onAddContribution;
  final List<_AddContributionCall> contributionCalls = [];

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
  }) => throw UnimplementedError();

  @override
  Future<GoalContribution> addContribution({
    required String goalId,
    required Decimal amount,
    required GoalCurrency currency,
    required DateTime contributedOn,
    String? note,
  }) async {
    final call = (
      goalId: goalId,
      amount: amount,
      currency: currency,
      contributedOn: contributedOn,
      note: note,
    );
    contributionCalls.add(call);
    if (onAddContribution != null) {
      return onAddContribution!(call);
    }
    final now = DateTime.utc(2026, 12, 3);
    return GoalContribution(
      id: 'contrib-1',
      goalId: goalId,
      kind: GoalContributionKind.deposit,
      amount: amount,
      currency: currency,
      contributedOn: contributedOn,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
  }
}

GoalsRatesSnapshot _rates({String? bcv = '50.00', String? usdt = '60.00'}) =>
    GoalsRatesSnapshot(
      bcvValue: bcv == null ? null : Decimal.parse(bcv),
      usdtValue: usdt == null ? null : Decimal.parse(usdt),
      ageText: '1 h ago',
      isStale: false,
    );

Widget _buildSheet({
  required GoalsRepository repo,
  String goalId = 'goal-1',
  String goalName = 'Emergency fund',
  GoalsRatesSnapshot? rates,
  DateTime? today,
  VoidCallback? onSaved,
  VoidCallback? onCancel,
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
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: AddContributionSheet(
            goalId: goalId,
            goalName: goalName,
            repository: repo,
            rates: rates ?? _rates(),
            today: today ?? DateTime.utc(2026, 12, 3),
            onSaved: onSaved,
            onCancel: onCancel,
          ),
        ),
      ),
    ),
  );
}

Future<void> _insertRate(
  AppDatabase db, {
  required String id,
  required String kind,
  required String value,
  required String valueDate,
  required DateTime fetchedAt,
}) {
  return db
      .into(db.exchangeRates)
      .insert(
        ExchangeRatesCompanion.insert(
          id: id,
          kind: kind,
          value: Decimal.parse(value),
          valueDate: valueDate,
          origin: 'manual',
          status: 'confirmed',
          fetchedAt: fetchedAt,
        ),
      );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  testWidgets('Add contribution button opens sheet with the goal name', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final queue = SyncQueue(db, now: () => DateTime.utc(2026, 12, 3, 12));
    final repo = DriftGoalsRepository(
      database: db,
      syncQueue: queue,
      now: () => DateTime.utc(2026, 12, 3, 12),
    );
    await repo.createGoal(
      name: 'Emergency fund',
      kind: GoalKind.savings,
      targetUsd: Decimal.parse('400.00'),
    );

    try {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AhorraTheme.light(),
            home: Builder(
              builder: (context) => GoalsScreen(
                repository: repo,
                rates: _rates(),
                onOpenRates: () {},
                onAddContribution: (goal) => showAddContributionSheet(
                  context: context,
                  goal: goal,
                  repository: repo,
                  rates: _rates(),
                  today: DateTime.utc(2026, 12, 3),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'Add contribution'));
      await tester.pumpAndSettle();

      expect(find.byType(AddContributionSheet), findsOneWidget);
      expect(find.text('Add contribution'), findsNWidgets(2));
      expect(find.text('Emergency fund'), findsNWidgets(2));
      expect(find.text('Amount'), findsOneWidget);
      expect(find.text('Currency'), findsOneWidget);
      expect(find.text('USD'), findsOneWidget);
      expect(find.text('Bs'), findsOneWidget);
      expect(find.text('Date'), findsOneWidget);
      expect(find.text('Note (optional)'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Save contribution'),
        findsOneWidget,
      );
      expect(find.widgetWithText(OutlinedButton, 'Cancel'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    }
  });

  testWidgets(
    'empty, zero, negative, and malformed amount shows inline error and writes nothing',
    (tester) async {
      final repo = _FakeGoalsRepository();
      await tester.pumpWidget(_buildSheet(repo: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Save contribution'));
      await tester.pumpAndSettle();

      expect(find.text('Amount must be greater than zero.'), findsOneWidget);
      expect(repo.contributionCalls, isEmpty);

      await tester.enterText(
        find.byKey(AddContributionSheet.amountFieldKey),
        '0',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save contribution'));
      await tester.pumpAndSettle();

      expect(find.text('Amount must be greater than zero.'), findsOneWidget);
      expect(repo.contributionCalls, isEmpty);

      await tester.enterText(
        find.byKey(AddContributionSheet.amountFieldKey),
        '-15',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save contribution'));
      await tester.pumpAndSettle();

      expect(find.text('Amount must be greater than zero.'), findsOneWidget);
      expect(repo.contributionCalls, isEmpty);

      await tester.enterText(
        find.byKey(AddContributionSheet.amountFieldKey),
        'abc',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save contribution'));
      await tester.pumpAndSettle();

      expect(
        find.text('Enter a valid amount (up to 2 decimals).'),
        findsOneWidget,
      );
      expect(repo.contributionCalls, isEmpty);
    },
  );

  testWidgets(
    'USD contribution of 100 saves with currency usd, closes sheet, and shows 100 saved and 25% on target 400',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final queue = SyncQueue(db, now: () => DateTime.utc(2026, 12, 3, 12));
      final repo = DriftGoalsRepository(
        database: db,
        syncQueue: queue,
        now: () => DateTime.utc(2026, 12, 3, 12),
      );
      final goal = await repo.createGoal(
        name: 'Emergency fund',
        kind: GoalKind.savings,
        targetUsd: Decimal.parse('400.00'),
      );

      try {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AhorraTheme.light(),
              home: Builder(
                builder: (context) => GoalsScreen(
                  repository: repo,
                  rates: _rates(),
                  onOpenRates: () {},
                  onAddContribution: (selectedGoal) => showAddContributionSheet(
                    context: context,
                    goal: selectedGoal,
                    repository: repo,
                    rates: _rates(),
                    today: DateTime.utc(2026, 12, 3),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(TextButton, 'Add contribution'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(AddContributionSheet.amountFieldKey),
          '100',
        );
        await tester.enterText(
          find.byKey(AddContributionSheet.noteFieldKey),
          '  Monthly transfer  ',
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.widgetWithText(FilledButton, 'Save contribution'),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AddContributionSheet), findsNothing);
        expect(find.text('\$ 100,00 of \$ 400,00'), findsOneWidget);
        expect(find.text('25,0\u00A0%'), findsOneWidget);

        final stored = await (db.select(
          db.goalContributions,
        )..where((t) => t.goalId.equals(goal.id))).get();
        expect(stored, hasLength(1));
        expect(stored.single.currency, GoalCurrency.usd.wireValue);
        expect(stored.single.amount, Decimal.parse('100.00'));
        expect(stored.single.kind, GoalContributionKind.deposit.wireValue);
        expect(stored.single.note, 'Monthly transfer');
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    },
  );

  testWidgets(
    'Bs contribution of 1,000 with stored BCV rate 50 shows BCV rate used and counts as 20.00 USD; later rate changes do not recalculate history',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final queue = SyncQueue(db, now: () => DateTime.utc(2026, 12, 3, 12));
      final repo = DriftGoalsRepository(
        database: db,
        syncQueue: queue,
        now: () => DateTime.utc(2026, 12, 3, 12),
      );
      await _insertRate(
        db,
        id: 'bcv-50',
        kind: 'bcv',
        value: '50.00',
        valueDate: '2026-12-03',
        fetchedAt: DateTime.utc(2026, 12, 3, 9),
      );
      await _insertRate(
        db,
        id: 'usdt-60',
        kind: 'usdt',
        value: '60.00',
        valueDate: '2026-12-03',
        fetchedAt: DateTime.utc(2026, 12, 3, 9),
      );
      final goal = await repo.createGoal(
        name: 'Travel fund',
        kind: GoalKind.savings,
        targetUsd: Decimal.parse('100.00'),
      );

      final initialRates = _rates(bcv: '50.00', usdt: '60.00');
      var activeRates = initialRates;
      late StateSetter setHostState;

      try {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AhorraTheme.light(),
              home: StatefulBuilder(
                builder: (context, setState) {
                  setHostState = setState;
                  return GoalsScreen(
                    repository: repo,
                    rates: activeRates,
                    onOpenRates: () {},
                    onAddContribution: (selectedGoal) =>
                        showAddContributionSheet(
                          context: context,
                          goal: selectedGoal,
                          repository: repo,
                          rates: activeRates,
                          today: DateTime.utc(2026, 12, 3),
                        ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(TextButton, 'Add contribution'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(AddContributionSheet.vesOptionKey));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(AddContributionSheet),
            matching: find.text('BCV rate used'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(AddContributionSheet),
            matching: find.text('50,00'),
          ),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(AddContributionSheet.amountFieldKey),
          '1.000,00',
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.widgetWithText(FilledButton, 'Save contribution'),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AddContributionSheet), findsNothing);
        expect(find.text('\$ 20,00 of \$ 100,00'), findsOneWidget);
        expect(find.text('20,0\u00A0%'), findsOneWidget);

        final stored = await (db.select(
          db.goalContributions,
        )..where((t) => t.goalId.equals(goal.id))).get();
        expect(stored, hasLength(1));
        expect(stored.single.currency, GoalCurrency.ves.wireValue);
        expect(stored.single.amount, Decimal.parse('1000.00'));
        expect(stored.single.bcvRateValue, Decimal.parse('50.00'));

        // Change BCV rate in Drift after saving: saved USD progress must stay 20.00.
        await _insertRate(
          db,
          id: 'bcv-100',
          kind: 'bcv',
          value: '100.00',
          valueDate: '2026-12-04',
          fetchedAt: DateTime.utc(2026, 12, 4, 9),
        );
        setHostState(() {
          activeRates = _rates(bcv: '100.00', usdt: '120.00');
        });
        await tester.pumpAndSettle();

        expect(find.text('\$ 20,00 of \$ 100,00'), findsOneWidget);
        expect(find.text('20,0\u00A0%'), findsOneWidget);
        expect(find.text('\$ 10,00 of \$ 100,00'), findsNothing);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 10));
      }
    },
  );

  testWidgets(
    'Bs with no rate available disables Save, shows message, and writes nothing',
    (tester) async {
      final repo = _FakeGoalsRepository();
      await tester.pumpWidget(
        _buildSheet(repo: repo, rates: _rates(bcv: null, usdt: null)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(AddContributionSheet.vesOptionKey));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(AddContributionSheet.amountFieldKey),
        '500',
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'No BCV rate available. Connect to sync rates or switch to USD.',
        ),
        findsOneWidget,
      );
      final saveButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save contribution'),
      );
      expect(saveButton.onPressed, isNull);
      expect(repo.contributionCalls, isEmpty);

      // Switching back to USD re-enables Save.
      await tester.tap(find.byKey(AddContributionSheet.usdOptionKey));
      await tester.pumpAndSettle();

      final enabledButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save contribution'),
      );
      expect(enabledButton.onPressed, isNotNull);
    },
  );

  testWidgets(
    'disables Save while saving, shows error on failure, keeps typed values, and logs no user input',
    (tester) async {
      final completer = Completer<GoalContribution>();
      final repo = _FakeGoalsRepository(
        onAddContribution: (_) => completer.future,
      );
      final reportedErrors = <FlutterErrorDetails>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = reportedErrors.add;
      addTearDown(() => FlutterError.onError = previousOnError);

      await tester.pumpWidget(_buildSheet(repo: repo));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(AddContributionSheet.amountFieldKey),
        '150,25',
      );
      await tester.enterText(
        find.byKey(AddContributionSheet.noteFieldKey),
        'Secret Contribution Note',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Save contribution'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save contribution'),
            )
            .onPressed,
        isNull,
      );

      completer.completeError(StateError('sqlite write failed'));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not save contribution. Try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('sqlite write failed'), findsNothing);
      expect(find.text('150,25'), findsOneWidget);
      expect(find.text('Secret Contribution Note'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save contribution'),
            )
            .onPressed,
        isNotNull,
      );

      expect(reportedErrors, hasLength(1));
      final logged = reportedErrors.single.toString();
      expect(logged, isNot(contains('150,25')));
      expect(logged, isNot(contains('Secret Contribution Note')));

      // BusinessRuleException maps its message directly without logging.
      final domainErrorRepo = _FakeGoalsRepository(
        onAddContribution: (_) async =>
            throw const _TestContributionRuleException(),
      );
      await tester.pumpWidget(_buildSheet(repo: domainErrorRepo));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(AddContributionSheet.amountFieldKey),
        '75,00',
      );
      await tester.enterText(
        find.byKey(AddContributionSheet.noteFieldKey),
        'Emergency deposit',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Save contribution'));
      await tester.pumpAndSettle();

      expect(find.text('Contribution rejected by server.'), findsOneWidget);
      expect(find.text('75,00'), findsOneWidget);
      expect(find.text('Emergency deposit'), findsOneWidget);
      expect(reportedErrors, hasLength(1));
    },
  );

  testWidgets(
    'renders at 360 dp with 2.0 text scale without overflow and keeps Save above keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = _FakeGoalsRepository();
      await tester.pumpWidget(
        _buildSheet(
          repo: repo,
          goalName: 'Long term emergency reserve for household expenses',
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final saveButton = find.widgetWithText(FilledButton, 'Save contribution');
      expect(saveButton, findsOneWidget);
      expect(tester.getRect(saveButton).bottom, lessThanOrEqualTo(800));

      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.getRect(saveButton).bottom, lessThanOrEqualTo(800 - 260));
    },
  );

  testWidgets(
    'date picker selects past date, note > 500 shows inline error, and Cancel closes without saving',
    (tester) async {
      final repo = _FakeGoalsRepository();
      var cancelCount = 0;

      await tester.pumpWidget(
        _buildSheet(
          repo: repo,
          today: DateTime.utc(2026, 12, 3),
          onCancel: () => cancelCount++,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(AddContributionSheet.dateFieldKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1'));
      await tester.pump();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(AddContributionSheet.amountFieldKey),
        '50,00',
      );
      await tester.enterText(
        find.byKey(AddContributionSheet.noteFieldKey),
        'n' * 501,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Save contribution'));
      await tester.pumpAndSettle();

      expect(find.text('Note must be at most 500 characters.'), findsOneWidget);
      expect(repo.contributionCalls, isEmpty);

      await tester.enterText(
        find.byKey(AddContributionSheet.noteFieldKey),
        'Bonus',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Save contribution'));
      await tester.pumpAndSettle();

      expect(repo.contributionCalls, hasLength(1));
      expect(
        repo.contributionCalls.single.contributedOn,
        DateTime.utc(2026, 12, 1),
      );
      expect(repo.contributionCalls.single.note, 'Bonus');

      await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(cancelCount, 1);
    },
  );
}

class _TestContributionRuleException extends BusinessRuleException {
  const _TestContributionRuleException()
    : super('Contribution rejected by server.');
}
