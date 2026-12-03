import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goal_errors.dart';
import 'package:ahorra_app/features/goals/domain/goal_progress.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

Goal _goal({
  String id = 'goal-1',
  String name = 'Emergency fund',
  GoalKind kind = GoalKind.savings,
  String targetUsd = '400.00',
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
  String goalId = 'goal-1',
  required String amount,
  required GoalCurrency currency,
  String? bcvRateValue,
  String? usdtRateValue,
  DateTime? deletedAt,
}) {
  final date = DateTime.utc(2026, 12, 2);
  return GoalContribution(
    id: id,
    goalId: goalId,
    kind: GoalContributionKind.deposit,
    amount: Decimal.parse(amount),
    currency: currency,
    contributedOn: date,
    bcvRateValue: bcvRateValue == null ? null : Decimal.parse(bcvRateValue),
    bcvRateDate: bcvRateValue == null ? null : date,
    usdtRateValue: usdtRateValue == null ? null : Decimal.parse(usdtRateValue),
    usdtRateDate: usdtRateValue == null ? null : date,
    deletedAt: deletedAt,
    createdAt: date,
    updatedAt: date,
  );
}

void main() {
  group('computeGoalProgress', () {
    test('computes progress for a USD deposit', () {
      final goal = _goal(targetUsd: '400.00');
      final contributions = [
        _contribution(id: 'c1', amount: '100.00', currency: GoalCurrency.usd),
      ];

      final progress = computeGoalProgress(goal, contributions);

      expect(progress.savedUsd, Decimal.parse('100.00'));
      expect(progress.remainingUsd, Decimal.parse('300.00'));
      expect(progress.percent, Decimal.parse('25.00'));
      expect(progress.reached, isFalse);
      expect(progress.savedVesBcv, isNull);
      expect(progress.savedVesUsdt, isNull);
      expect(progress.remainingVesBcv, isNull);
      expect(progress.remainingVesUsdt, isNull);
    });

    test('converts Bs deposit using its stored BCV rate, not today rate', () {
      final goal = _goal(targetUsd: '100.00');
      final contributions = [
        _contribution(
          id: 'c1',
          amount: '1000.00',
          currency: GoalCurrency.ves,
          bcvRateValue: '50.00',
        ),
      ];

      final progress = computeGoalProgress(
        goal,
        contributions,
        bcvRate: Decimal.parse('200.00'),
        usdtRate: Decimal.parse('250.00'),
      );

      expect(progress.savedUsd, Decimal.parse('20.00'));
      expect(progress.remainingUsd, Decimal.parse('80.00'));
      expect(progress.percent, Decimal.parse('20.00'));
      expect(progress.savedVesBcv, Decimal.parse('4000.00'));
      expect(progress.savedVesUsdt, Decimal.parse('5000.00'));
      expect(progress.remainingVesBcv, Decimal.parse('16000.00'));
      expect(progress.remainingVesUsdt, Decimal.parse('20000.00'));
    });

    test(
      'preserves each contribution stored BCV rate across multiple Bs deposits',
      () {
        final goal = _goal(targetUsd: '100.00');
        final contributions = [
          _contribution(
            id: 'c1',
            amount: '1000.00',
            currency: GoalCurrency.ves,
            bcvRateValue: '50.00',
          ),
          _contribution(
            id: 'c2',
            amount: '1000.00',
            currency: GoalCurrency.ves,
            bcvRateValue: '100.00',
          ),
        ];

        final progress = computeGoalProgress(goal, contributions);

        expect(progress.savedUsd, Decimal.parse('30.00'));
        expect(progress.remainingUsd, Decimal.parse('70.00'));
        expect(progress.percent, Decimal.parse('30.00'));
      },
    );

    test(
      'sums unrounded Bs USD values before rounding saved_usd to 2 decimals',
      () {
        final goal = _goal(targetUsd: '10.00');
        final contributions = [
          _contribution(
            id: 'c1',
            amount: '100.00',
            currency: GoalCurrency.ves,
            bcvRateValue: '300.00',
          ),
          _contribution(
            id: 'c2',
            amount: '100.00',
            currency: GoalCurrency.ves,
            bcvRateValue: '300.00',
          ),
          _contribution(
            id: 'c3',
            amount: '100.00',
            currency: GoalCurrency.ves,
            bcvRateValue: '300.00',
          ),
        ];

        final progress = computeGoalProgress(goal, contributions);

        expect(progress.savedUsd, Decimal.parse('1.00'));
        expect(progress.remainingUsd, Decimal.parse('9.00'));
      },
    );

    test(
      'excludes deleted contributions and contributions for other goals',
      () {
        final goal = _goal(id: 'goal-1', targetUsd: '400.00');
        final contributions = [
          _contribution(
            id: 'c1',
            goalId: 'goal-1',
            amount: '100.00',
            currency: GoalCurrency.usd,
          ),
          _contribution(
            id: 'c2',
            goalId: 'goal-1',
            amount: '200.00',
            currency: GoalCurrency.usd,
            deletedAt: DateTime.utc(2026, 12, 3),
          ),
          _contribution(
            id: 'c3',
            goalId: 'goal-2',
            amount: '50.00',
            currency: GoalCurrency.usd,
          ),
        ];

        final progress = computeGoalProgress(goal, contributions);

        expect(progress.savedUsd, Decimal.parse('100.00'));
        expect(progress.remainingUsd, Decimal.parse('300.00'));
        expect(progress.percent, Decimal.parse('25.00'));
        expect(progress.reached, isFalse);
      },
    );

    test('handles reaching and exceeding the goal target', () {
      final goal = _goal(targetUsd: '400.00');

      final exact = computeGoalProgress(goal, [
        _contribution(id: 'c1', amount: '400.00', currency: GoalCurrency.usd),
      ]);
      expect(exact.savedUsd, Decimal.parse('400.00'));
      expect(exact.remainingUsd, Decimal.parse('0.00'));
      expect(exact.percent, Decimal.parse('100.00'));
      expect(exact.reached, isTrue);

      final over = computeGoalProgress(goal, [
        _contribution(id: 'c1', amount: '450.00', currency: GoalCurrency.usd),
      ]);
      expect(over.savedUsd, Decimal.parse('450.00'));
      expect(over.remainingUsd, Decimal.parse('0.00'));
      expect(over.percent, Decimal.parse('112.50'));
      expect(over.reached, isTrue);
    });

    test('rounds percent to 2 decimals using half-even rounding', () {
      final goalThree = _goal(targetUsd: '3.00');

      final oneOfThree = computeGoalProgress(goalThree, [
        _contribution(id: 'c1', amount: '1.00', currency: GoalCurrency.usd),
      ]);
      expect(oneOfThree.percent, Decimal.parse('33.33'));

      final twoOfThree = computeGoalProgress(goalThree, [
        _contribution(id: 'c1', amount: '2.00', currency: GoalCurrency.usd),
      ]);
      expect(twoOfThree.percent, Decimal.parse('66.67'));

      final goalThousand = _goal(targetUsd: '1000.00');
      final halfToEvenDown = computeGoalProgress(goalThousand, [
        _contribution(id: 'c1', amount: '0.05', currency: GoalCurrency.usd),
      ]);
      expect(halfToEvenDown.percent, Decimal.parse('0.00'));

      final halfToEvenUp = computeGoalProgress(goalThousand, [
        _contribution(id: 'c1', amount: '0.15', currency: GoalCurrency.usd),
      ]);
      expect(halfToEvenUp.percent, Decimal.parse('0.02'));
    });

    test(
      'computes Bs equivalents when rates are passed and null when missing',
      () {
        final goal = _goal(targetUsd: '100.00');
        final contributions = [
          _contribution(id: 'c1', amount: '25.50', currency: GoalCurrency.usd),
        ];

        final withBoth = computeGoalProgress(
          goal,
          contributions,
          bcvRate: Decimal.parse('220.15'),
          usdtRate: Decimal.parse('305.50'),
        );
        expect(withBoth.savedVesBcv, Decimal.parse('5613.82'));
        expect(withBoth.savedVesUsdt, Decimal.parse('7790.25'));
        expect(withBoth.remainingVesBcv, Decimal.parse('16401.18'));
        expect(withBoth.remainingVesUsdt, Decimal.parse('22759.75'));

        final withBcvOnly = computeGoalProgress(
          goal,
          contributions,
          bcvRate: Decimal.parse('220.15'),
        );
        expect(withBcvOnly.savedVesBcv, Decimal.parse('5613.82'));
        expect(withBcvOnly.remainingVesBcv, Decimal.parse('16401.18'));
        expect(withBcvOnly.savedVesUsdt, isNull);
        expect(withBcvOnly.remainingVesUsdt, isNull);

        final withNone = computeGoalProgress(goal, contributions);
        expect(withNone.savedVesBcv, isNull);
        expect(withNone.savedVesUsdt, isNull);
        expect(withNone.remainingVesBcv, isNull);
        expect(withNone.remainingVesUsdt, isNull);
      },
    );

    test('computes identical progress for savings and investment goals', () {
      final contributions = [
        _contribution(id: 'c1', amount: '150.00', currency: GoalCurrency.usd),
      ];
      final savings = computeGoalProgress(
        _goal(kind: GoalKind.savings, targetUsd: '300.00'),
        contributions,
        bcvRate: Decimal.parse('50.00'),
        usdtRate: Decimal.parse('60.00'),
      );
      final investment = computeGoalProgress(
        _goal(kind: GoalKind.investment, targetUsd: '300.00'),
        contributions,
        bcvRate: Decimal.parse('50.00'),
        usdtRate: Decimal.parse('60.00'),
      );

      expect(investment, savings);
    });

    test('rejects non-positive targetUsd', () {
      expect(
        () => computeGoalProgress(_goal(targetUsd: '0.00'), const []),
        throwsA(isA<InvalidGoalTargetException>()),
      );
      expect(
        () => computeGoalProgress(_goal(targetUsd: '-10.00'), const []),
        throwsA(isA<InvalidGoalTargetException>()),
      );
    });

    test(
      'GoalWithProgress pairs a goal and its progress with value equality',
      () {
        final goal = _goal(targetUsd: '400.00');
        final progress = computeGoalProgress(goal, [
          _contribution(id: 'c1', amount: '100.00', currency: GoalCurrency.usd),
        ]);

        final first = GoalWithProgress(goal: goal, progress: progress);
        final second = GoalWithProgress(goal: goal, progress: progress);

        expect(first, second);
        expect(first.hashCode, second.hashCode);
      },
    );

    test(
      'summarizeGoalsProgress sums saved and target USD and converts at today rates',
      () {
        final goalA = _goal(id: 'g1', targetUsd: '400.00');
        final goalB = _goal(
          id: 'g2',
          kind: GoalKind.investment,
          targetUsd: '600.00',
        );
        final items = [
          GoalWithProgress(
            goal: goalA,
            progress: computeGoalProgress(goalA, [
              _contribution(
                id: 'c1',
                goalId: 'g1',
                amount: '100.00',
                currency: GoalCurrency.usd,
              ),
            ]),
          ),
          GoalWithProgress(
            goal: goalB,
            progress: computeGoalProgress(goalB, [
              _contribution(
                id: 'c2',
                goalId: 'g2',
                amount: '150.00',
                currency: GoalCurrency.usd,
              ),
            ]),
          ),
        ];

        final summary = summarizeGoalsProgress(
          items,
          bcvRate: Decimal.parse('220.00'),
          usdtRate: Decimal.parse('300.00'),
        );

        expect(summary.totalSavedUsd, Decimal.parse('250.00'));
        expect(summary.totalTargetUsd, Decimal.parse('1000.00'));
        expect(summary.totalPercent, Decimal.parse('25.00'));
        expect(summary.totalSavedVesBcv, Decimal.parse('55000.00'));
        expect(summary.totalSavedVesUsdt, Decimal.parse('75000.00'));

        final withoutRates = summarizeGoalsProgress(items);
        expect(withoutRates.totalSavedVesBcv, isNull);
        expect(withoutRates.totalSavedVesUsdt, isNull);
      },
    );
  });
}
