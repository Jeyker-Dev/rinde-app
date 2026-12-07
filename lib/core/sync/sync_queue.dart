import 'dart:convert';

import 'package:ahorra_app/core/db/app_database.dart';
import 'package:drift/drift.dart';

/// Records local writes that must reach the API.
///
/// Call it inside the same Drift transaction as the local write, so a change
/// is never saved without its pending upload (or the other way around).
class SyncQueue {
  SyncQueue(this._database, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _database;
  final DateTime Function() _now;

  /// Queues a PUT of [payload]. A queued PUT for the same item is replaced, so
  /// only the latest version is sent and its place in the order is kept.
  Future<void> enqueueUpsert({
    required String entity,
    required String id,
    required Map<String, dynamic> payload,
  }) async {
    final encoded = jsonEncode(payload);
    final replaced =
        await (_database.update(_database.syncOutbox)..where(
              (t) =>
                  t.entity.equals(entity) &
                  t.entityId.equals(id) &
                  t.operation.equals(_upsert),
            ))
            .write(
              SyncOutboxCompanion(
                payload: Value(encoded),
                attempts: const Value(0),
                nextAttemptAt: const Value(null),
                lastError: const Value(null),
              ),
            );
    if (replaced > 0) return;
    await _insert(entity, id, _upsert, encoded);
  }

  /// Queues a DELETE, storing `'{}'` when [payload] is omitted.
  Future<void> enqueueDelete({
    required String entity,
    required String id,
    Map<String, dynamic>? payload,
  }) => _insert(
    entity,
    id,
    _delete,
    payload == null ? '{}' : jsonEncode(payload),
  );

  Future<void> _insert(
    String entity,
    String id,
    String operation,
    String payload,
  ) {
    return _database
        .into(_database.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            entity: entity,
            entityId: id,
            operation: operation,
            payload: payload,
            createdAt: _now(),
          ),
        );
  }
}

const _upsert = 'upsert';
const _delete = 'delete';
