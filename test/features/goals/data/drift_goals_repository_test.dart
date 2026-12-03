import 'dart:convert';

import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/goals/data/drift_goals_repository.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goal_errors.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SyncQueue queue;
  late DriftGoalsRepository repository;
  var now = DateTime.utc(2026, 12, 3, 12);

  setUp(() {
    now = DateTime.utc(2026, 12, 3, 12);
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db, now: () => now);
    repository = DriftGoalsRepository(
      database: db,
      syncQueue: queue,
      now: () => now,
    );
  });

  tearDown(() => db.close());

  Future<List<SyncOutboxRow>> outbox() => (db.select(
    db.syncOutbox,
  )..orderBy([(t) => OrderingTerm.asc(t.seq)])).get();

  Future<void> insertRate({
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

  group('createGoal and addContribution', () {
    test(
      'creates a goal and contribution in Drift, enqueues both sync items, and keeps contribution rates after later rate changes',
      () async {
        await insertRate(
          id: 'bcv-1',
          kind: 'bcv',
          value: '220.50',
          valueDate: '2026-12-03',
          fetchedAt: DateTime.utc(2026, 12, 3, 9),
        );
        await insertRate(
          id: 'usdt-1',
          kind: 'usdt',
          value: '305.25',
          valueDate: '2026-12-03',
          fetchedAt: DateTime.utc(2026, 12, 3, 9),
        );

        final goal = await repository.createGoal(
          name: '  Emergency fund  ',
          kind: GoalKind.savings,
          targetUsd: Decimal.parse('1500.005'),
          targetDate: DateTime.utc(2027, 6, 30, 18),
          note: '  Six months  ',
        );

        expect(goal.name, 'Emergency fund');
        expect(goal.kind, GoalKind.savings);
        expect(goal.targetUsd, Decimal.parse('1500.00'));
        expect(goal.targetDate, DateTime.utc(2027, 6, 30));
        expect(goal.note, 'Six months');

        final contribution = await repository.addContribution(
          goalId: goal.id,
          amount: Decimal.parse('100.00'),
          currency: GoalCurrency.usd,
          contributedOn: DateTime.utc(2026, 12, 3, 21),
          note: '  First deposit  ',
        );

        expect(contribution.goalId, goal.id);
        expect(contribution.kind, GoalContributionKind.deposit);
        expect(contribution.amount, Decimal.parse('100.00'));
        expect(contribution.currency, GoalCurrency.usd);
        expect(contribution.contributedOn, DateTime.utc(2026, 12, 3));
        expect(contribution.note, 'First deposit');
        expect(contribution.bcvRateValue, Decimal.parse('220.50'));
        expect(contribution.bcvRateDate, DateTime.utc(2026, 12, 3));
        expect(contribution.usdtRateValue, Decimal.parse('305.25'));
        expect(contribution.usdtRateDate, DateTime.utc(2026, 12, 3));

        // Later rate updates must not change the recorded contribution rates.
        await insertRate(
          id: 'bcv-2',
          kind: 'bcv',
          value: '260.00',
          valueDate: '2026-12-03',
          fetchedAt: DateTime.utc(2026, 12, 3, 18),
        );
        await insertRate(
          id: 'usdt-2',
          kind: 'usdt',
          value: '350.00',
          valueDate: '2026-12-04',
          fetchedAt: DateTime.utc(2026, 12, 4, 10),
        );

        final storedGoals = await repository.watchActiveGoals().first;
        expect(storedGoals, hasLength(1));
        expect(storedGoals.single.id, goal.id);
        expect(storedGoals.single.kind, GoalKind.savings);

        final storedContributions = await repository
            .watchContributions(goal.id)
            .first;
        expect(storedContributions, hasLength(1));
        expect(
          storedContributions.single.bcvRateValue,
          Decimal.parse('220.50'),
        );
        expect(
          storedContributions.single.usdtRateValue,
          Decimal.parse('305.25'),
        );

        final queued = await outbox();
        expect(queued, hasLength(2));
        expect(queued[0].entity, 'goal');
        expect(queued[0].entityId, goal.id);
        expect(queued[0].operation, 'upsert');
        expect(jsonDecode(queued[0].payload), {
          'name': 'Emergency fund',
          'kind': 'savings',
          'target_usd': '1500.00',
          'target_date': '2027-06-30',
          'note': 'Six months',
        });

        expect(queued[1].entity, 'goal_contribution');
        expect(queued[1].entityId, contribution.id);
        expect(queued[1].operation, 'upsert');
        expect(jsonDecode(queued[1].payload), {
          'kind': 'deposit',
          'amount': '100.00',
          'currency': 'usd',
          'contributed_on': '2026-12-03',
          'note': 'First deposit',
        });
      },
    );

    test(
      'supports investment kind and rejects invalid goal or contribution input without writing',
      () async {
        final investment = await repository.createGoal(
          name: 'Index ETF',
          kind: GoalKind.investment,
          targetUsd: Decimal.parse('5000.00'),
        );
        expect(investment.kind, GoalKind.investment);

        await expectLater(
          () => repository.createGoal(
            name: '   ',
            kind: GoalKind.savings,
            targetUsd: Decimal.parse('100'),
          ),
          throwsA(isA<InvalidGoalNameException>()),
        );
        await expectLater(
          () => repository.createGoal(
            name: 'Valid',
            kind: GoalKind.savings,
            targetUsd: Decimal.zero,
          ),
          throwsA(isA<InvalidGoalTargetException>()),
        );
        await expectLater(
          () => repository.addContribution(
            goalId: investment.id,
            amount: Decimal.parse('-5.00'),
            currency: GoalCurrency.ves,
            contributedOn: DateTime.utc(2026, 12, 3),
          ),
          throwsA(isA<InvalidContributionAmountException>()),
        );

        expect(await db.select(db.goals).get(), hasLength(1));
        expect(await db.select(db.goalContributions).get(), isEmpty);
        expect(await outbox(), hasLength(1));
      },
    );

    test('watchActiveGoals excludes archived and deleted goals', () async {
      final active = await repository.createGoal(
        name: 'Active goal',
        kind: GoalKind.savings,
        targetUsd: Decimal.parse('200'),
      );
      await db
          .into(db.goals)
          .insert(
            GoalsCompanion.insert(
              id: 'goal-archived',
              name: 'Archived',
              kind: 'savings',
              targetUsd: Decimal.parse('100'),
              archivedAt: Value(now),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.goals)
          .insert(
            GoalsCompanion.insert(
              id: 'goal-deleted',
              name: 'Deleted',
              kind: 'investment',
              targetUsd: Decimal.parse('100'),
              deletedAt: Value(now),
              createdAt: now,
              updatedAt: now,
            ),
          );

      final visible = await repository.watchActiveGoals().first;
      expect(visible.map((g) => g.id), [active.id]);
    });

    test(
      'watchActiveGoals orders by name then id and watchActiveContributions omits deleted rows',
      () async {
        await db
            .into(db.goals)
            .insert(
              GoalsCompanion.insert(
                id: 'goal-b',
                name: 'Alpha',
                kind: 'savings',
                targetUsd: Decimal.parse('100'),
                createdAt: now.subtract(const Duration(days: 2)),
                updatedAt: now,
              ),
            );
        await db
            .into(db.goals)
            .insert(
              GoalsCompanion.insert(
                id: 'goal-a',
                name: 'Alpha',
                kind: 'investment',
                targetUsd: Decimal.parse('200'),
                createdAt: now,
                updatedAt: now,
              ),
            );
        await db
            .into(db.goals)
            .insert(
              GoalsCompanion.insert(
                id: 'goal-c',
                name: 'Beta',
                kind: 'savings',
                targetUsd: Decimal.parse('300'),
                createdAt: now,
                updatedAt: now,
              ),
            );

        final ordered = await repository.watchActiveGoals().first;
        expect(ordered.map((g) => g.id), ['goal-a', 'goal-b', 'goal-c']);

        await db
            .into(db.goalContributions)
            .insert(
              GoalContributionsCompanion.insert(
                id: 'c-active',
                goalId: 'goal-a',
                kind: 'deposit',
                amount: Decimal.parse('50.00'),
                currency: 'usd',
                contributedOn: '2026-12-03',
                createdAt: now,
                updatedAt: now,
              ),
            );
        await db
            .into(db.goalContributions)
            .insert(
              GoalContributionsCompanion.insert(
                id: 'c-deleted',
                goalId: 'goal-a',
                kind: 'deposit',
                amount: Decimal.parse('25.00'),
                currency: 'usd',
                contributedOn: '2026-12-03',
                deletedAt: Value(now),
                createdAt: now,
                updatedAt: now,
              ),
            );

        final activeContributions = await repository
            .watchActiveContributions()
            .first;
        expect(activeContributions.map((c) => c.id), ['c-active']);
      },
    );
  });
}
