import 'dart:convert';
import 'dart:typed_data';

import 'package:ahorra_app/app/app_providers.dart';
import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/db/database_provider.dart';
import 'package:ahorra_app/core/network/api_dio_provider.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/rates/domain/exchange_rate.dart';
import 'package:ahorra_app/features/rates/presentation/rates_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.onFetch);

  final Future<ResponseBody> Function(RequestOptions) onFetch;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? _,
    Future<void>? _,
  ) => onFetch(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  test(
    'syncEngineProvider applies categories before expenses and wires expensesRepositoryProvider',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
        ..httpClientAdapter = _FakeAdapter((options) async {
          if (options.method == 'GET' && options.path == '/sync/changes') {
            return _jsonResponse(200, {
              'next_cursor': '2026-11-28T13:00:00Z',
              'expense_categories': [
                {
                  'id': 'cat-1',
                  'name': 'Dining',
                  'archived_at': null,
                  'created_at': '2026-11-28T10:00:00Z',
                  'updated_at': '2026-11-28T10:00:00Z',
                },
              ],
              'expenses': [
                {
                  'id': 'exp-1',
                  'category_id': 'cat-1',
                  'category_name': 'Dining',
                  'amount': '18.50',
                  'currency': 'usd',
                  'spent_on': '2026-11-28',
                  'note': 'Dinner',
                  'bcv_rate_value': '220.12345678',
                  'bcv_rate_date': '2026-11-28',
                  'usdt_rate_value': '300.50000000',
                  'usdt_rate_date': '2026-11-28',
                  'deleted_at': null,
                  'created_at': '2026-11-28T11:00:00Z',
                  'updated_at': '2026-11-28T11:00:00Z',
                },
              ],
              'goals': [
                {
                  'id': 'goal-1',
                  'name': 'Emergency fund',
                  'kind': 'savings',
                  'target_usd': '1000.00',
                  'target_date': null,
                  'note': null,
                  'archived_at': null,
                  'deleted_at': null,
                  'created_at': '2026-11-28T11:00:00Z',
                  'updated_at': '2026-11-28T11:00:00Z',
                },
              ],
              'goal_contributions': [
                {
                  'id': 'contrib-1',
                  'goal_id': 'goal-1',
                  'kind': 'deposit',
                  'amount': '100.00',
                  'currency': 'usd',
                  'contributed_on': '2026-11-28',
                  'note': null,
                  'bcv_rate_value': '220.12345678',
                  'bcv_rate_date': '2026-11-28',
                  'usdt_rate_value': '300.50000000',
                  'usdt_rate_date': '2026-11-28',
                  'deleted_at': null,
                  'created_at': '2026-11-28T11:05:00Z',
                  'updated_at': '2026-11-28T11:05:00Z',
                },
              ],
              'tombstones': <dynamic>[],
            });
          }
          return _jsonResponse(200, options.data ?? const <String, dynamic>{});
        });

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          apiDioProvider.overrideWithValue(dio),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
      });

      final result = await container.read(syncEngineProvider).sync();
      expect(result.offline, isFalse);

      final repo = container.read(expensesRepositoryProvider);
      final categories = await repo.watchCategories().first;
      final expenses = await repo.watchMonth(2026, 11).first;

      expect(categories.single.id, 'cat-1');
      expect(expenses.single.id, 'exp-1');
      expect(expenses.single.bcvRateValue, Decimal.parse('220.12345678'));

      final goalsRepo = container.read(goalsRepositoryProvider);
      final goals = await goalsRepo.watchActiveGoals().first;
      final contributions = await goalsRepo.watchContributions('goal-1').first;

      expect(goals.single.id, 'goal-1');
      expect(goals.single.kind, GoalKind.savings);
      expect(contributions.single.id, 'contrib-1');
      expect(contributions.single.bcvRateValue, Decimal.parse('220.12345678'));
    },
  );

  test(
    'goalsRatesProvider bridges currentRatesProvider and flags stale rates',
    () async {
      final now = DateTime.utc(2026, 12, 3, 18, 0);
      final staleSnapshot = CurrentRatesSnapshot(
        bcv: ExchangeRate(
          id: 'bcv-1',
          kind: RateKind.bcv,
          value: Decimal.parse('220.00'),
          valueDate: DateTime.utc(2026, 12, 3),
          origin: RateOrigin.bcvHtml,
          status: RateStatus.confirmed,
          fetchedAt: DateTime.utc(2026, 12, 3, 4, 0),
        ),
        usdt: ExchangeRate(
          id: 'usdt-1',
          kind: RateKind.usdt,
          value: Decimal.parse('300.00'),
          valueDate: DateTime.utc(2026, 12, 3),
          origin: RateOrigin.binanceP2p,
          status: RateStatus.confirmed,
          fetchedAt: DateTime.utc(2026, 12, 3, 17, 0),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          currentRatesProvider.overrideWithValue(
            AsyncValue.data(staleSnapshot),
          ),
        ],
      );
      addTearDown(container.dispose);

      final snapshot = container.read(goalsRatesProvider);

      expect(snapshot.bcvValue, Decimal.parse('220.00'));
      expect(snapshot.usdtValue, Decimal.parse('300.00'));
      expect(snapshot.ageText, '14 h ago');
      expect(snapshot.isStale, isTrue);
    },
  );
}
