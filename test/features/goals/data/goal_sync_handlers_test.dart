import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_api.dart';
import 'package:ahorra_app/core/sync/sync_engine.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/features/goals/data/drift_goals_repository.dart';
import 'package:ahorra_app/features/goals/data/goal_sync_handlers.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSyncApi implements SyncApi {
  final List<String> calls = [];
  final Map<String, SyncResponse> responses = {};
  Map<String, dynamic> changes = {
    'next_cursor': '2026-12-03T13:00:00Z',
    'goals': <dynamic>[],
    'goal_contributions': <dynamic>[],
    'tombstones': <dynamic>[],
  };

  @override
  Future<SyncResponse> put(String path, Map<String, dynamic> body) async {
    calls.add('PUT $path');
    return responses['PUT $path'] ?? SyncResponse(200, body);
  }

  @override
  Future<SyncResponse> post(String path, Map<String, dynamic> body) async {
    calls.add('POST $path');
    return responses['POST $path'] ?? SyncResponse(200, body);
  }

  @override
  Future<SyncResponse> patch(String path, Map<String, dynamic> body) async {
    calls.add('PATCH $path');
    return responses['PATCH $path'] ?? SyncResponse(200, body);
  }

  @override
  Future<SyncResponse> delete(String path) async {
    calls.add('DELETE $path');
    return responses['DELETE $path'] ?? const SyncResponse(204, {});
  }

  @override
  Future<Map<String, dynamic>> changesSince(String? since) async {
    calls.add('GET /sync/changes');
    return changes;
  }
}

void main() {
  late AppDatabase db;
  late GoalSyncHandler goalHandler;
  late GoalContributionSyncHandler contributionHandler;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    goalHandler = GoalSyncHandler(db);
    contributionHandler = GoalContributionSyncHandler(db);
  });

  tearDown(() => db.close());

  test(
    'GoalSyncHandler applies SyncGoal with kind and ignores extra keys',
    () async {
      expect(goalHandler.entity, 'goal');
      expect(goalHandler.changesKey, 'goals');
      expect(goalHandler.resourcePath('goal-1'), '/goals/goal-1');

      await goalHandler.applyServerRow({
        'id': 'goal-1',
        'name': 'Emergency fund',
        'kind': 'savings',
        'target_usd': '1000.00',
        'target_date': '2027-01-15',
        'note': 'Reserve',
        'archived_at': null,
        'deleted_at': null,
        'created_at': '2026-12-03T10:00:00Z',
        'updated_at': '2026-12-03T10:00:00Z',
        'progress': {'saved_usd': '0.00'},
      });

      final stored = await db.select(db.goals).getSingle();
      expect(stored.id, 'goal-1');
      expect(stored.kind, 'savings');
      expect(stored.targetUsd, Decimal.parse('1000.00'));
      expect(stored.targetDate, '2027-01-15');
      expect(stored.note, 'Reserve');
    },
  );

  test(
    'GoalSyncHandler fails clearly when kind is missing, null, or unknown without defaulting',
    () async {
      await expectLater(
        () => goalHandler.applyServerRow({
          'id': 'goal-missing-kind',
          'name': 'No kind',
          'target_usd': '500.00',
          'target_date': null,
          'note': null,
          'archived_at': null,
          'deleted_at': null,
          'created_at': '2026-12-03T10:00:00Z',
          'updated_at': '2026-12-03T10:00:00Z',
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('kind'),
          ),
        ),
      );

      await expectLater(
        () => goalHandler.applyServerRow({
          'id': 'goal-null-kind',
          'name': 'Null kind',
          'kind': null,
          'target_usd': '500.00',
          'target_date': null,
          'note': null,
          'archived_at': null,
          'deleted_at': null,
          'created_at': '2026-12-03T10:00:00Z',
          'updated_at': '2026-12-03T10:00:00Z',
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('kind'),
          ),
        ),
      );

      await expectLater(
        () => goalHandler.applyServerRow({
          'id': 'goal-unknown-kind',
          'name': 'Bad kind',
          'kind': 'crypto',
          'target_usd': '500.00',
          'target_date': null,
          'note': null,
          'archived_at': null,
          'deleted_at': null,
          'created_at': '2026-12-03T10:00:00Z',
          'updated_at': '2026-12-03T10:00:00Z',
        }),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('kind'),
          ),
        ),
      );

      expect(await db.select(db.goals).get(), isEmpty);
    },
  );

  test(
    'SyncEngine pushes goal and nested contribution path and pulls goals before contributions',
    () async {
      final now = DateTime.utc(2026, 12, 3, 12);
      final queue = SyncQueue(db, now: () => now);
      final repository = DriftGoalsRepository(
        database: db,
        syncQueue: queue,
        now: () => now,
      );

      final goal = await repository.createGoal(
        name: 'Portfolio',
        kind: GoalKind.investment,
        targetUsd: Decimal.parse('2000.00'),
      );
      final contribution = await repository.addContribution(
        goalId: goal.id,
        amount: Decimal.parse('5000.00'),
        currency: GoalCurrency.ves,
        contributedOn: DateTime.utc(2026, 12, 3),
      );

      final api = _FakeSyncApi()
        ..responses['PUT /goals/${goal.id}'] = SyncResponse(201, {
          'id': goal.id,
          'name': 'Portfolio',
          'kind': 'investment',
          'target_usd': '2000.00',
          'target_date': null,
          'note': null,
          'archived_at': null,
          'deleted_at': null,
          'created_at': '2026-12-03T12:00:00Z',
          'updated_at': '2026-12-03T12:00:00Z',
        })
        ..responses['PUT /goals/${goal.id}/contributions/${contribution.id}'] =
            SyncResponse(201, {
              'id': contribution.id,
              'goal_id': goal.id,
              'kind': 'deposit',
              'amount': '5000.00',
              'currency': 'ves',
              'contributed_on': '2026-12-03',
              'note': null,
              'bcv_rate_value': '220.12345678',
              'bcv_rate_date': '2026-12-03',
              'usdt_rate_value': '305.87654321',
              'usdt_rate_date': '2026-12-03',
              'deleted_at': null,
              'created_at': '2026-12-03T12:00:00Z',
              'updated_at': '2026-12-03T12:00:00Z',
            })
        ..changes = {
          'next_cursor': '2026-12-03T13:00:00Z',
          'goals': [
            {
              'id': 'goal-pulled',
              'name': 'Vacation',
              'kind': 'savings',
              'target_usd': '800.00',
              'target_date': null,
              'note': null,
              'archived_at': null,
              'deleted_at': null,
              'created_at': '2026-12-03T11:00:00Z',
              'updated_at': '2026-12-03T11:00:00Z',
            },
          ],
          'goal_contributions': [
            {
              'id': 'contrib-pulled',
              'goal_id': 'goal-pulled',
              'kind': 'deposit',
              'amount': '150.00',
              'currency': 'usd',
              'contributed_on': '2026-12-03',
              'note': null,
              'bcv_rate_value': '221.00000000',
              'bcv_rate_date': '2026-12-03',
              'usdt_rate_value': '306.00000000',
              'usdt_rate_date': '2026-12-03',
              'deleted_at': null,
              'created_at': '2026-12-03T11:05:00Z',
              'updated_at': '2026-12-03T11:05:00Z',
            },
          ],
          'tombstones': <dynamic>[],
        };

      final engine = SyncEngine(
        database: db,
        api: api,
        handlers: [goalHandler, contributionHandler],
        now: () => now,
      );

      final result = await engine.sync();

      expect(result.offline, isFalse);
      expect(result.pushed, 2);
      expect(api.calls, [
        'PUT /goals/${goal.id}',
        'PUT /goals/${goal.id}/contributions/${contribution.id}',
        'GET /sync/changes',
      ]);

      final storedContrib = (await db.select(db.goalContributions).get())
          .firstWhere((r) => r.id == contribution.id);
      expect(storedContrib.bcvRateValue, Decimal.parse('220.12345678'));
      expect(storedContrib.usdtRateValue, Decimal.parse('305.87654321'));

      final pulledGoal = (await db.select(db.goals).get()).firstWhere(
        (r) => r.id == 'goal-pulled',
      );
      expect(pulledGoal.kind, 'savings');
      final pulledContrib = (await db.select(db.goalContributions).get())
          .firstWhere((r) => r.id == 'contrib-pulled');
      expect(pulledContrib.amount, Decimal.parse('150.00'));
    },
  );
}
