import 'dart:async';
import 'dart:convert';

import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_api.dart';
import 'package:ahorra_app/core/sync/sync_engine.dart';
import 'package:ahorra_app/core/sync/sync_entity_handler.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records requests and answers them from a script keyed by "METHOD path".
class FakeSyncApi implements SyncApi {
  final Map<String, Object> script = {};
  final List<String> calls = [];
  final List<(String, Map<String, dynamic>?)> requests = [];
  Map<String, dynamic> changes = _emptyChanges('2026-11-28T12:00:00Z');
  final List<String?> sinceCalls = [];

  @override
  Future<SyncResponse> put(String path, Map<String, dynamic> body) =>
      _answer('PUT $path', body);

  @override
  Future<SyncResponse> post(String path, Map<String, dynamic> body) =>
      _answer('POST $path', body);

  @override
  Future<SyncResponse> patch(String path, Map<String, dynamic> body) =>
      _answer('PATCH $path', body);

  @override
  Future<SyncResponse> delete(String path) => _answer('DELETE $path', null);

  @override
  Future<Map<String, dynamic>> changesSince(String? since) async {
    calls.add('GET /sync/changes');
    requests.add(('GET /sync/changes', null));
    sinceCalls.add(since);
    return changes;
  }

  Future<SyncResponse> _answer(String key, Map<String, dynamic>? body) async {
    calls.add(key);
    requests.add((key, body));
    final answer = script[key] ?? SyncResponse(200, body ?? const {});
    if (answer is Exception) throw answer;
    return answer as SyncResponse;
  }
}

Map<String, dynamic> _emptyChanges(String cursor) => {
  'next_cursor': cursor,
  'expense_categories': <dynamic>[],
  'expenses': <dynamic>[],
  'tombstones': <dynamic>[],
};

/// Handler that records what the engine asks it to apply.
class RecordingHandler implements SyncEntityHandler {
  RecordingHandler(this.entity, this.changesKey, this.basePath);

  @override
  final String entity;
  @override
  final String changesKey;
  final String basePath;
  final List<Map<String, dynamic>> applied = [];

  @override
  String resourcePath(String id) => '$basePath/$id';

  @override
  Future<void> applyServerRow(Map<String, dynamic> row) async =>
      applied.add(row);
}

class _NestedRecordingHandler implements OutboxPathSyncEntityHandler {
  _NestedRecordingHandler(this.entity, this.changesKey);

  @override
  final String entity;
  @override
  final String changesKey;

  @override
  String resourcePath(String id) => throw UnsupportedError('Use nested path');

  @override
  Future<String> resolveResourcePath(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final listId = payload['list_id'];
    if (listId is! String || listId.isEmpty) {
      throw StateError('Missing list_id for $entity $id in payload.');
    }
    return '/shopping/lists/$listId/items/$id';
  }

  @override
  Future<void> applyServerRow(Map<String, dynamic> row) async {}
}

class _CreateRecordingHandler extends RecordingHandler
    implements CreatePathSyncEntityHandler {
  _CreateRecordingHandler(super.entity, super.changesKey, super.basePath);

  @override
  Future<String> resolveCreatePath(
    String id,
    Map<String, dynamic> payload,
  ) async => basePath;
}

void main() {
  late AppDatabase db;
  late FakeSyncApi api;
  late SyncQueue queue;
  late RecordingHandler categories;
  late RecordingHandler expenses;
  late SyncEngine engine;
  var now = DateTime.utc(2026, 11, 28, 12);

  setUp(() {
    now = DateTime.utc(2026, 11, 28, 12);
    db = AppDatabase(NativeDatabase.memory());
    api = FakeSyncApi();
    queue = SyncQueue(db, now: () => now);
    categories = RecordingHandler(
      'expense_category',
      'expense_categories',
      '/expenses/categories',
    );
    expenses = RecordingHandler('expense', 'expenses', '/expenses');
    engine = SyncEngine(
      database: db,
      api: api,
      handlers: [categories, expenses],
      now: () => now,
    );
  });
  tearDown(() => db.close());

  Future<List<SyncOutboxRow>> outbox() => (db.select(
    db.syncOutbox,
  )..orderBy([(t) => OrderingTerm.asc(t.seq)])).get();

  group('push', () {
    test(
      'sends queued writes in order, clears them and applies the server rows',
      () async {
        await queue.enqueueUpsert(
          entity: 'expense_category',
          id: 'c1',
          payload: {'name': 'Groceries'},
        );
        await queue.enqueueUpsert(
          entity: 'expense',
          id: 'e1',
          payload: {'amount': '10.00'},
        );
        await queue.enqueueDelete(entity: 'expense', id: 'e2');
        api.script['PUT /expenses/e1'] = SyncResponse(201, {
          'id': 'e1',
          'bcv_rate_value': '220.00',
        });

        final result = await engine.sync();

        expect(api.calls.take(3), [
          'PUT /expenses/categories/c1',
          'PUT /expenses/e1',
          'DELETE /expenses/e2',
        ]);
        expect(await outbox(), isEmpty);
        expect(expenses.applied.first, {
          'id': 'e1',
          'bcv_rate_value': '220.00',
        });
        expect(result.pushed, 3);
        expect(result.offline, isFalse);
      },
    );

    test(
      'a second upsert for the same id replaces the queued payload',
      () async {
        await queue.enqueueUpsert(
          entity: 'expense',
          id: 'e1',
          payload: {'amount': '10.00'},
        );
        await queue.enqueueUpsert(
          entity: 'expense',
          id: 'e1',
          payload: {'amount': '12.50'},
        );

        final rows = await outbox();
        expect(rows, hasLength(1));
        expect(jsonDecode(rows.single.payload), {'amount': '12.50'});
      },
    );

    test(
      'without network it stops, keeps every write and reports offline',
      () async {
        await queue.enqueueUpsert(entity: 'expense', id: 'e1', payload: {});
        await queue.enqueueUpsert(entity: 'expense', id: 'e2', payload: {});
        api.script['PUT /expenses/e1'] = const SyncNetworkException();

        final result = await engine.sync();

        expect(result.offline, isTrue);
        expect(api.calls, ['PUT /expenses/e1']);
        final rows = await outbox();
        expect(rows.map((r) => r.entityId), ['e1', 'e2']);
        expect(rows.first.attempts, 1);
        expect(rows.first.nextAttemptAt, isNull);
        expect(rows.first.lastError, isNull);
      },
    );

    test(
      'a rejected write is blocked for an hour without stopping the rest',
      () async {
        await queue.enqueueUpsert(entity: 'expense', id: 'e1', payload: {});
        await queue.enqueueUpsert(entity: 'expense', id: 'e2', payload: {});
        api.script['PUT /expenses/e1'] = SyncResponse(409, {
          'detail': 'No BCV rate in force for 2026-11-01',
        });

        final result = await engine.sync();

        final rows = await outbox();
        expect(rows.single.entityId, 'e1');
        expect(
          rows.single.lastError,
          '409: No BCV rate in force for 2026-11-01',
        );
        expect(
          rows.single.nextAttemptAt!.toUtc(),
          now.add(const Duration(hours: 1)),
        );
        expect(api.calls, contains('PUT /expenses/e2'));
        expect(result.blocked, 1);

        // Not retried before the hour passes.
        api.calls.clear();
        await engine.sync();
        expect(api.calls, isNot(contains('PUT /expenses/e1')));

        now = now.add(const Duration(hours: 1));
        api.script.remove('PUT /expenses/e1');
        await engine.sync();
        expect(await outbox(), isEmpty);
      },
    );

    test('deleting something the server never saw counts as done', () async {
      await queue.enqueueDelete(entity: 'expense', id: 'e1');
      api.script['DELETE /expenses/e1'] = SyncResponse(404, {
        'detail': 'Expense not found',
      });

      await engine.sync();

      expect(await outbox(), isEmpty);
    });

    test(
      'delete row decodes payload for nested OutboxPathSyncEntityHandler',
      () async {
        final itemHandler = _NestedRecordingHandler(
          'shopping_list_item',
          'shopping_list_items',
        );
        final nestedEngine = SyncEngine(
          database: db,
          api: api,
          handlers: [categories, expenses, itemHandler],
          now: () => now,
        );
        await queue.enqueueDelete(
          entity: 'shopping_list_item',
          id: 'item-1',
          payload: {'list_id': 'list-9'},
        );
        api.script['DELETE /shopping/lists/list-9/items/item-1'] =
            const SyncResponse(204, {});

        final result = await nestedEngine.sync();

        expect(result.pushed, 1);
        expect(api.calls, [
          'DELETE /shopping/lists/list-9/items/item-1',
          'GET /sync/changes',
        ]);
        expect(await outbox(), isEmpty);
      },
    );

    test(
      'top-level delete with empty payload still calls top-level path',
      () async {
        final listHandler = RecordingHandler(
          'shopping_list',
          'shopping_lists',
          '/shopping/lists',
        );
        final topLevelEngine = SyncEngine(
          database: db,
          api: api,
          handlers: [categories, expenses, listHandler],
          now: () => now,
        );
        await queue.enqueueDelete(entity: 'expense', id: 'e1');
        await queue.enqueueDelete(entity: 'shopping_list', id: 'list-1');

        final result = await topLevelEngine.sync();

        expect(result.pushed, 2);
        expect(api.calls.take(2), [
          'DELETE /expenses/e1',
          'DELETE /shopping/lists/list-1',
        ]);
        expect(await outbox(), isEmpty);
      },
    );

    test('overlapping sync calls share one run', () async {
      await queue.enqueueUpsert(entity: 'expense', id: 'e1', payload: {});

      await Future.wait([engine.sync(), engine.sync()]);

      expect(api.calls.where((c) => c == 'PUT /expenses/e1'), hasLength(1));
    });

    test(
      'two sync calls while one is in flight produce exactly one extra sequential run',
      () async {
        final firstPullStarted = Completer<void>();
        final releaseFirstPull = Completer<void>();
        final blockingApi = _BlockingPullSyncApi(
          onChanges: (callNumber) async {
            if (callNumber == 1) {
              firstPullStarted.complete();
              await releaseFirstPull.future;
            }
            return _emptyChanges('2026-11-28T12:00:00Z');
          },
        );
        final coalescingEngine = SyncEngine(
          database: db,
          api: blockingApi,
          handlers: [categories, expenses],
          now: () => now,
        );

        final firstRun = coalescingEngine.sync();
        await firstPullStarted.future;

        expect(blockingApi.activeCalls, 1);
        expect(blockingApi.maxConcurrentCalls, 1);

        final secondRun = coalescingEngine.sync();
        final thirdRun = coalescingEngine.sync();

        // Still only the first run in flight while held.
        await Future<void>.delayed(Duration.zero);
        expect(blockingApi.totalPullCalls, 1);
        expect(blockingApi.maxConcurrentCalls, 1);

        releaseFirstPull.complete();
        await Future.wait([firstRun, secondRun, thirdRun]);

        expect(blockingApi.totalPullCalls, 2);
        expect(blockingApi.maxConcurrentCalls, 1);
      },
    );

    test(
      'queued buy action sends POST .../buy with payload body and clears outbox',
      () async {
        final itemHandler = _NestedRecordingHandler(
          'shopping_list_item',
          'shopping_list_items',
        );
        final nestedEngine = SyncEngine(
          database: db,
          api: api,
          handlers: [categories, expenses, itemHandler],
          now: () => now,
        );
        await queue.enqueueAction(
          entity: 'shopping_list_item',
          id: 'item-1',
          action: 'buy',
          payload: {'list_id': 'list-7', 'price': '1.40', 'currency': 'usd'},
        );
        api.script['POST /shopping/lists/list-7/items/item-1/buy'] =
            const SyncResponse(200, {});

        final result = await nestedEngine.sync();

        expect(result.pushed, 1);
        expect(result.offline, isFalse);
        expect(
          api.requests.first.$1,
          'POST /shopping/lists/list-7/items/item-1/buy',
        );
        expect(api.requests.first.$2, {
          'list_id': 'list-7',
          'price': '1.40',
          'currency': 'usd',
        });
        expect(await outbox(), isEmpty);
      },
    );

    test(
      'queued unbuy action sends POST .../unbuy with an empty body',
      () async {
        final itemHandler = RecordingHandler(
          'shopping_list_item',
          'shopping_list_items',
          '/shopping/lists/list-7/items',
        );
        final actionEngine = SyncEngine(
          database: db,
          api: api,
          handlers: [categories, expenses, itemHandler],
          now: () => now,
        );
        await queue.enqueueAction(
          entity: 'shopping_list_item',
          id: 'item-1',
          action: 'unbuy',
        );
        api.script['POST /shopping/lists/list-7/items/item-1/unbuy'] =
            const SyncResponse(200, {'id': 'item-1', 'status': 'pending'});

        final result = await actionEngine.sync();

        expect(result.pushed, 1);
        expect(
          api.requests.first.$1,
          'POST /shopping/lists/list-7/items/item-1/unbuy',
        );
        expect(api.requests.first.$2, isEmpty);
        expect(itemHandler.applied.single, {
          'id': 'item-1',
          'status': 'pending',
        });
        expect(await outbox(), isEmpty);
      },
    );

    test(
      'action 4xx including 404 blocks for one hour using PUT retry rules while PUT and DELETE stay unchanged',
      () async {
        final itemHandler = RecordingHandler(
          'shopping_list_item',
          'shopping_list_items',
          '/shopping/lists/list-7/items',
        );
        final actionEngine = SyncEngine(
          database: db,
          api: api,
          handlers: [categories, expenses, itemHandler],
          now: () => now,
        );
        await queue.enqueueAction(
          entity: 'shopping_list_item',
          id: 'item-1',
          action: 'buy',
          payload: {'price': '1.40', 'currency': 'usd'},
        );
        await queue.enqueueUpsert(
          entity: 'expense',
          id: 'e1',
          payload: {'amount': '5.00'},
        );
        await queue.enqueueDelete(entity: 'expense', id: 'e2');
        api.script['POST /shopping/lists/list-7/items/item-1/buy'] =
            const SyncResponse(404, {'detail': 'Item not found'});

        final result = await actionEngine.sync();

        expect(result.blocked, 1);
        expect(result.pushed, 2);
        expect(api.calls.take(3), [
          'POST /shopping/lists/list-7/items/item-1/buy',
          'PUT /expenses/e1',
          'DELETE /expenses/e2',
        ]);
        final rows = await outbox();
        expect(rows, hasLength(1));
        expect(rows.single.entityId, 'item-1');
        expect(rows.single.lastError, '404: Item not found');
        expect(
          rows.single.nextAttemptAt!.toUtc(),
          now.add(const Duration(hours: 1)),
        );
      },
    );

    test(
      'a second patch for the same id replaces the queued payload',
      () async {
        await queue.enqueuePatch(
          entity: 'expense',
          id: 'e1',
          payload: {'name': 'First'},
        );
        await queue.enqueuePatch(
          entity: 'expense',
          id: 'e1',
          payload: {'name': 'Second'},
        );

        final rows = await outbox();
        expect(rows, hasLength(1));
        expect(rows.single.operation, 'patch');
        expect(jsonDecode(rows.single.payload), {'name': 'Second'});
      },
    );

    test(
      'push skips applyServerRow when another write for the same entity id is still pending',
      () async {
        final createHandler = _CreateRecordingHandler(
          'account',
          'accounts',
          '/accounts',
        );
        final createEngine = SyncEngine(
          database: db,
          api: api,
          handlers: [createHandler],
          now: () => now,
        );
        await queue.enqueueCreate(
          entity: 'account',
          id: 'a1',
          payload: {'id': 'a1', 'name': 'Old'},
        );
        await queue.enqueuePatch(
          entity: 'account',
          id: 'a1',
          payload: {'name': 'New'},
        );
        api.script['POST /accounts'] = const SyncResponse(201, {
          'id': 'a1',
          'name': 'Old',
        });
        api.script['PATCH /accounts/a1'] = const SyncNetworkException();

        final result = await createEngine.sync();

        expect(result.offline, isTrue);
        expect(result.pushed, 1);
        expect(createHandler.applied, isEmpty);
      },
    );
  });

  group('pull', () {
    test(
      'applies changes per handler in order and stores the next cursor',
      () async {
        api.changes = {
          ..._emptyChanges('2026-11-28T12:00:00Z'),
          'expense_categories': [
            {'id': 'c1', 'name': 'Groceries'},
          ],
          'expenses': [
            {'id': 'e1', 'category_id': 'c1'},
          ],
        };

        await engine.sync();
        api.changes = _emptyChanges('2026-11-28T13:00:00Z');
        await engine.sync();

        expect(categories.applied.single['id'], 'c1');
        expect(expenses.applied.single['id'], 'e1');
        expect(api.sinceCalls, [null, '2026-11-28T12:00:00Z']);
      },
    );

    test('a row with an unsent local change is not overwritten', () async {
      await queue.enqueueUpsert(entity: 'expense', id: 'e1', payload: {});
      api.script['PUT /expenses/e1'] = SyncResponse(409, {'detail': 'blocked'});
      api.changes = {
        ..._emptyChanges('2026-11-28T12:00:00Z'),
        'expenses': [
          {'id': 'e1', 'deleted_at': null},
        ],
      };

      await engine.sync();

      expect(expenses.applied, isEmpty);
    });

    test(
      'a server-side delete wins and drops queued writes for that id',
      () async {
        await queue.enqueueUpsert(entity: 'expense', id: 'e1', payload: {});
        api.script['PUT /expenses/e1'] = SyncResponse(409, {
          'detail': 'Expense was deleted',
        });
        api.changes = {
          ..._emptyChanges('2026-11-28T12:00:00Z'),
          'expenses': [
            {'id': 'e1', 'deleted_at': '2026-11-28T11:00:00Z'},
          ],
        };

        await engine.sync();

        expect(expenses.applied.single['deleted_at'], '2026-11-28T11:00:00Z');
        expect(await outbox(), isEmpty);
      },
    );

    test('keeps the old cursor when the pull fails', () async {
      api.changes = _emptyChanges('2026-11-28T12:00:00Z');
      await engine.sync();

      final failing = _ThrowingChangesApi(api);
      final offlineEngine = SyncEngine(
        database: db,
        api: failing,
        handlers: [categories, expenses],
        now: () => now,
      );
      final result = await offlineEngine.sync();

      expect(result.offline, isTrue);
      final cursor = await (db.select(db.syncState)).getSingle();
      expect(cursor.value, '2026-11-28T12:00:00Z');
    });
  });
}

class _ThrowingChangesApi extends FakeSyncApi {
  _ThrowingChangesApi(FakeSyncApi _);

  @override
  Future<Map<String, dynamic>> changesSince(String? since) async =>
      throw const SyncNetworkException();
}

class _BlockingPullSyncApi extends FakeSyncApi {
  _BlockingPullSyncApi({required this.onChanges});

  final Future<Map<String, dynamic>> Function(int callNumber) onChanges;
  int totalPullCalls = 0;
  int activeCalls = 0;
  int maxConcurrentCalls = 0;

  @override
  Future<Map<String, dynamic>> changesSince(String? since) async {
    totalPullCalls++;
    activeCalls++;
    if (activeCalls > maxConcurrentCalls) {
      maxConcurrentCalls = activeCalls;
    }
    try {
      return await onChanges(totalPullCalls);
    } finally {
      activeCalls--;
    }
  }
}
