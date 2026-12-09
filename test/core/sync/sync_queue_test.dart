import 'dart:convert';

import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SyncQueue queue;
  final now = DateTime.utc(2026, 12, 7, 16);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db, now: () => now);
  });

  tearDown(() => db.close());

  Future<List<SyncOutboxRow>> outbox() => (db.select(
    db.syncOutbox,
  )..orderBy([(t) => OrderingTerm.asc(t.seq)])).get();

  test('enqueueDelete without payload stores empty JSON object', () async {
    await queue.enqueueDelete(entity: 'expense', id: 'exp-1');

    final rows = await outbox();
    expect(rows, hasLength(1));
    expect(rows.single.entity, 'expense');
    expect(rows.single.entityId, 'exp-1');
    expect(rows.single.operation, 'delete');
    expect(rows.single.payload, '{}');
    expect(jsonDecode(rows.single.payload), isEmpty);
  });

  test('enqueueDelete with payload stores and returns that payload', () async {
    await queue.enqueueDelete(
      entity: 'shopping_list_item',
      id: 'item-1',
      payload: {'list_id': 'x'},
    );

    final rows = await outbox();
    expect(rows, hasLength(1));
    expect(rows.single.entity, 'shopping_list_item');
    expect(rows.single.entityId, 'item-1');
    expect(rows.single.operation, 'delete');
    expect(jsonDecode(rows.single.payload), {'list_id': 'x'});
  });

  test(
    'enqueueAction stores action without clashing with upsert or delete',
    () async {
      await queue.enqueueUpsert(
        entity: 'shopping_list_item',
        id: 'item-1',
        payload: {'list_id': 'list-1', 'quantity': '2.000'},
      );
      await queue.enqueueAction(
        entity: 'shopping_list_item',
        id: 'item-1',
        action: 'buy',
        payload: {'list_id': 'list-1', 'price': '1.40', 'currency': 'usd'},
      );
      await queue.enqueueAction(
        entity: 'shopping_list_item',
        id: 'item-1',
        action: 'unbuy',
      );
      await queue.enqueueDelete(
        entity: 'shopping_list_item',
        id: 'item-2',
        payload: {'list_id': 'list-1'},
      );

      final rows = await outbox();
      expect(rows, hasLength(4));

      expect(rows[0].operation, SyncQueue.upsertOperation);
      expect(SyncQueue.actionFromOperation(rows[0].operation), isNull);
      expect(jsonDecode(rows[0].payload), {
        'list_id': 'list-1',
        'quantity': '2.000',
      });

      expect(rows[1].operation, isNot(SyncQueue.upsertOperation));
      expect(rows[1].operation, isNot(SyncQueue.deleteOperation));
      expect(SyncQueue.actionFromOperation(rows[1].operation), 'buy');
      expect(jsonDecode(rows[1].payload), {
        'list_id': 'list-1',
        'price': '1.40',
        'currency': 'usd',
      });

      expect(SyncQueue.actionFromOperation(rows[2].operation), 'unbuy');
      expect(jsonDecode(rows[2].payload), isEmpty);

      expect(rows[3].operation, SyncQueue.deleteOperation);
      expect(SyncQueue.actionFromOperation(rows[3].operation), isNull);
      expect(jsonDecode(rows[3].payload), {'list_id': 'list-1'});
    },
  );

  test('enqueueAction rejects empty or slash-containing action names', () {
    expect(
      () => queue.enqueueAction(
        entity: 'shopping_list_item',
        id: 'item-1',
        action: '',
      ),
      throwsArgumentError,
    );
    expect(
      () => queue.enqueueAction(
        entity: 'shopping_list_item',
        id: 'item-1',
        action: 'buy/extra',
      ),
      throwsArgumentError,
    );
  });
}
