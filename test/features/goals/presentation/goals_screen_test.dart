import 'dart:async';

import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/currency_tag.dart';
import 'package:ahorra_app/core/ui/money_triple.dart';
import 'package:ahorra_app/core/ui/stale_rate_banner.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goals_repository.dart';
import 'package:ahorra_app/features/goals/presentation/goal_progress_card.dart';
import 'package:ahorra_app/features/goals/presentation/goals_providers.dart';
import 'package:ahorra_app/features/goals/presentation/goals_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _FakeGoalsRepository implements GoalsRepository {
  _FakeGoalsRepository({
    List<Goal>? initialGoals,
    List<GoalContribution>? initialContributions,
    this.deferGoals = false,
    this.deferContributions = false,
    this.goalsError,
  }) : _goals = initialGoals ?? const [],
       _contributions = initialContributions ?? const [];

  final List<Goal> _goals;
  final List<GoalContribution> _contributions;
  final bool deferGoals;
  final bool deferContributions;
  final Object? goalsError;

  final _goalsController = StreamController<List<Goal>>.broadcast();
  final _contributionsController =
      StreamController<List<GoalContribution>>.broadcast();

  @override
  Stream<List<Goal>> watchActiveGoals() async* {
    if (goalsError != null) {
      yield* Stream<List<Goal>>.error(goalsError!);
      return;
    }
    if (!deferGoals) {
      yield _goals;
    }
    yield* _goalsController.stream;
  }

  @override
  Stream<List<GoalContribution>> watchActiveContributions() async* {
    if (!deferContributions) {
      yield _contributions;
    }
    yield* _contributionsController.stream;
  }

  @override
  Stream<List<GoalContribution>> watchContributions(String goalId) async* {
    yield _contributions.where((c) => c.goalId == goalId).toList();
  }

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
  }) => throw UnimplementedError();

  void dispose() {
    _goalsController.close();
    _contributionsController.close();
  }
}

Goal _goal({
  required String id,
  required String name,
  required GoalKind kind,
  required String targetUsd,
}) {
  final timestamp = DateTime.utc(2026, 12, 1);
  return Goal(
    id: id,
    name: name,
    kind: kind,
    targetUsd: Decimal.parse(targetUsd),
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}

GoalContribution _contribution({
  required String id,
  required String goalId,
  required String amount,
  GoalCurrency currency = GoalCurrency.usd,
  String? bcvRateValue,
}) {
  final timestamp = DateTime.utc(2026, 12, 2);
  return GoalContribution(
    id: id,
    goalId: goalId,
    kind: GoalContributionKind.deposit,
    amount: Decimal.parse(amount),
    currency: currency,
    contributedOn: timestamp,
    bcvRateValue: bcvRateValue == null ? null : Decimal.parse(bcvRateValue),
    bcvRateDate: bcvRateValue == null ? null : timestamp,
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}

GoalsRatesSnapshot _presentRates() => GoalsRatesSnapshot(
  bcvValue: Decimal.parse('220.00'),
  usdtValue: Decimal.parse('300.00'),
  ageText: '2 h ago',
  isStale: false,
);

Widget _buildScreen({
  required _FakeGoalsRepository repo,
  GoalsRatesSnapshot? rates,
  VoidCallback? onOpenRates,
  Future<void> Function()? onRefresh,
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
      home: GoalsScreen(
        repository: repo,
        rates: rates ?? _presentRates(),
        onOpenRates: onOpenRates ?? () {},
        onRefresh: onRefresh,
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  testWidgets(
    'empty state shows message and disabled Create goal button when there are no goals',
    (tester) async {
      final repo = _FakeGoalsRepository();
      addTearDown(repo.dispose);

      await tester.pumpWidget(_buildScreen(repo: repo));
      await tester.pumpAndSettle();

      expect(find.text("You don't have any goals yet"), findsOneWidget);
      final createButtonFinder = find.widgetWithText(
        FilledButton,
        'Create goal',
      );
      expect(createButtonFinder, findsOneWidget);
      final createButton = tester.widget<FilledButton>(createButtonFinder);
      expect(createButton.onPressed, isNull);
    },
  );

  testWidgets(
    'groups savings and investment goals under their own headers and orders by name then id',
    (tester) async {
      final repo = _FakeGoalsRepository(
        initialGoals: [
          _goal(
            id: 'inv-1',
            name: 'Index ETF',
            kind: GoalKind.investment,
            targetUsd: '1000.00',
          ),
          _goal(
            id: 'sav-b',
            name: 'Vacation',
            kind: GoalKind.savings,
            targetUsd: '500.00',
          ),
          _goal(
            id: 'sav-a2',
            name: 'Emergency',
            kind: GoalKind.savings,
            targetUsd: '450.00',
          ),
          _goal(
            id: 'sav-a1',
            name: 'Emergency',
            kind: GoalKind.savings,
            targetUsd: '350.00',
          ),
        ],
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(_buildScreen(repo: repo));
      await tester.pumpAndSettle();

      expect(find.text('Savings'), findsOneWidget);
      final verticalScroll = find.byType(Scrollable).first;

      final savingsHeaderY = tester.getTopLeft(find.text('Savings')).dy;
      final firstEmergencyY = tester
          .getTopLeft(find.text('\$ 0,00 of \$ 350,00'))
          .dy;
      final secondEmergencyY = tester
          .getTopLeft(find.text('\$ 0,00 of \$ 450,00'))
          .dy;
      expect(savingsHeaderY, lessThan(firstEmergencyY));
      expect(firstEmergencyY, lessThan(secondEmergencyY));

      await tester.scrollUntilVisible(
        find.text('Vacation'),
        200,
        scrollable: verticalScroll,
      );
      expect(find.text('Vacation'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Index ETF'),
        200,
        scrollable: verticalScroll,
      );
      expect(find.text('Investment'), findsOneWidget);
      expect(find.text('Index ETF'), findsOneWidget);

      final investmentHeaderY = tester.getTopLeft(find.text('Investment')).dy;
      final indexEtfY = tester.getTopLeft(find.text('Index ETF')).dy;
      expect(investmentHeaderY, lessThan(indexEtfY));
      expect(find.text('Vacation'), findsOneWidget);
    },
  );

  testWidgets('hides empty section when only one goal kind is present', (
    tester,
  ) async {
    final repo = _FakeGoalsRepository(
      initialGoals: [
        _goal(
          id: 'g1',
          name: 'Emergency fund',
          kind: GoalKind.savings,
          targetUsd: '400.00',
        ),
      ],
    );
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildScreen(repo: repo));
    await tester.pumpAndSettle();

    expect(find.text('Savings'), findsOneWidget);
    expect(find.text('Investment'), findsNothing);
    expect(find.text("You don't have any goals yet"), findsNothing);
  });

  testWidgets(
    'progress card shows 25%, 100 saved, 300 remaining, Bs equivalents, and disabled buttons',
    (tester) async {
      final repo = _FakeGoalsRepository(
        initialGoals: [
          _goal(
            id: 'g1',
            name: 'Emergency fund',
            kind: GoalKind.savings,
            targetUsd: '400.00',
          ),
        ],
        initialContributions: [
          _contribution(id: 'c1', goalId: 'g1', amount: '100.00'),
        ],
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(_buildScreen(repo: repo));
      await tester.pumpAndSettle();

      expect(find.text('Emergency fund'), findsOneWidget);
      expect(find.text('\$ 100,00 of \$ 400,00'), findsOneWidget);
      expect(find.text('25,0\u00A0%'), findsOneWidget);
      expect(find.text('\$ 300,00 remaining'), findsOneWidget);

      // 100 * 220 = 22.000,00 and 100 * 300 = 30.000,00 (header + card)
      expect(find.text('Bs\u00A022.000,00'), findsNWidgets(2));
      expect(find.text('Bs\u00A030.000,00'), findsNWidgets(2));

      final newGoalFinder = find.widgetWithText(OutlinedButton, 'New goal');
      expect(newGoalFinder, findsOneWidget);
      expect(tester.widget<OutlinedButton>(newGoalFinder).onPressed, isNull);

      final addContributionFinder = find.widgetWithText(
        TextButton,
        'Add contribution',
      );
      expect(addContributionFinder, findsOneWidget);
      final addContributionButton = tester.widget<TextButton>(
        addContributionFinder,
      );
      expect(addContributionButton.onPressed, isNull);
    },
  );

  testWidgets(
    'missing rates show StaleRateBanner and omit Bs equivalents without zero values',
    (tester) async {
      final repo = _FakeGoalsRepository(
        initialGoals: [
          _goal(
            id: 'g1',
            name: 'Emergency fund',
            kind: GoalKind.savings,
            targetUsd: '400.00',
          ),
        ],
        initialContributions: [
          _contribution(id: 'c1', goalId: 'g1', amount: '100.00'),
        ],
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        _buildScreen(
          repo: repo,
          rates: const GoalsRatesSnapshot(
            bcvValue: null,
            usdtValue: null,
            ageText: 'No data',
            isStale: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(StaleRateBanner), findsOneWidget);
      expect(find.byType(CurrencyTag), findsNothing);
      expect(
        find.descendant(
          of: find.byType(MoneyTriple),
          matching: find.textContaining('Bs'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(GoalProgressCard),
          matching: find.textContaining('Bs'),
        ),
        findsNothing,
      );
      expect(find.textContaining('Bs 0,00'), findsNothing);
      expect(find.textContaining('Bs\u00A00,00'), findsNothing);
      expect(find.text('\$ 0,00'), findsNothing);
    },
  );

  testWidgets(
    'stale rates show StaleRateBanner and omit Bs equivalents even when cached values exist',
    (tester) async {
      final repo = _FakeGoalsRepository(
        initialGoals: [
          _goal(
            id: 'g1',
            name: 'Emergency fund',
            kind: GoalKind.savings,
            targetUsd: '400.00',
          ),
        ],
        initialContributions: [
          _contribution(id: 'c1', goalId: 'g1', amount: '100.00'),
        ],
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        _buildScreen(
          repo: repo,
          rates: GoalsRatesSnapshot(
            bcvValue: Decimal.parse('220.00'),
            usdtValue: Decimal.parse('300.00'),
            ageText: '14 h ago',
            isStale: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(StaleRateBanner), findsOneWidget);
      expect(find.text('Outdated rate · last: 14 h ago'), findsOneWidget);
      expect(find.byType(CurrencyTag), findsNothing);
      expect(
        find.descendant(
          of: find.byType(GoalProgressCard),
          matching: find.textContaining('Bs'),
        ),
        findsNothing,
      );
    },
  );

  testWidgets('reached goal displays Reached', (tester) async {
    final repo = _FakeGoalsRepository(
      initialGoals: [
        _goal(
          id: 'g1',
          name: 'Laptop',
          kind: GoalKind.savings,
          targetUsd: '500.00',
        ),
      ],
      initialContributions: [
        _contribution(id: 'c1', goalId: 'g1', amount: '500.00'),
      ],
    );
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildScreen(repo: repo));
    await tester.pumpAndSettle();

    expect(find.text('Reached'), findsOneWidget);
    expect(find.textContaining('remaining'), findsNothing);
  });

  testWidgets(
    'totals header sums saved amounts across goals using MoneyTriple',
    (tester) async {
      final repo = _FakeGoalsRepository(
        initialGoals: [
          _goal(
            id: 'g1',
            name: 'Emergency fund',
            kind: GoalKind.savings,
            targetUsd: '1000.00',
          ),
          _goal(
            id: 'g2',
            name: 'Brokerage',
            kind: GoalKind.investment,
            targetUsd: '500.00',
          ),
        ],
        initialContributions: [
          _contribution(id: 'c1', goalId: 'g1', amount: '300.00'),
          _contribution(id: 'c2', goalId: 'g2', amount: '150.00'),
        ],
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(_buildScreen(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byType(MoneyTriple), findsOneWidget);
      expect(find.text('Saved in goals'), findsOneWidget);
      // 300 + 150 = 450.00; 450 * 220 = 99.000,00; 450 * 300 = 135.000,00
      expect(find.text('\$ 450,00'), findsOneWidget);
      expect(find.text('Bs\u00A099.000,00'), findsOneWidget);
      expect(find.text('Bs\u00A0135.000,00'), findsOneWidget);
    },
  );

  testWidgets('renders without overflow at 360 dp width and 2.0 text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final emptyRepo = _FakeGoalsRepository();
    addTearDown(emptyRepo.dispose);
    await tester.pumpWidget(_buildScreen(repo: emptyRepo, textScale: 2.0));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final repo = _FakeGoalsRepository(
      initialGoals: [
        _goal(
          id: 'g1',
          name: 'Long emergency reserve for household expenses',
          kind: GoalKind.savings,
          targetUsd: '1000.00',
        ),
        _goal(
          id: 'g2',
          name: 'Long term index fund investment',
          kind: GoalKind.investment,
          targetUsd: '500.00',
        ),
      ],
      initialContributions: [
        _contribution(id: 'c1', goalId: 'g1', amount: '1000.00'),
        _contribution(id: 'c2', goalId: 'g2', amount: '150.00'),
      ],
    );
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildScreen(repo: repo, textScale: 2.0));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Long term index fund investment'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows loading skeleton and short error message', (tester) async {
    final loadingRepo = _FakeGoalsRepository(
      deferGoals: true,
      deferContributions: true,
    );
    addTearDown(loadingRepo.dispose);

    await tester.pumpWidget(_buildScreen(repo: loadingRepo));
    await tester.pump();

    expect(find.byKey(GoalsScreen.skeletonKey), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    final errorRepo = _FakeGoalsRepository(goalsError: StateError('db failed'));
    addTearDown(errorRepo.dispose);

    await tester.pumpWidget(_buildScreen(repo: errorRepo));
    await tester.pumpAndSettle();

    expect(find.text('Could not load goals.'), findsOneWidget);
    expect(find.textContaining('db failed'), findsNothing);
  });
}
