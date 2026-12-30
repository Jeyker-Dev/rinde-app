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

  /// Operation value stored for POST create requests on a collection path.
  static const createOperation = 'create';

  /// Operation value stored for PUT upserts.
  static const upsertOperation = 'upsert';

  /// Operation value stored for PATCH updates on a resource path.
  static const patchOperation = 'patch';

  /// Operation value stored for DELETE requests.
  static const deleteOperation = 'delete';

  /// Prefix stored in `operation` for POST action rows (`action:<name>`).
  static const actionOperationPrefix = 'action:';

  /// Returns the outbox `operation` value for a POST [action] segment.
  static String operationForAction(String action) {
    final trimmed = action.trim();
    if (trimmed.isEmpty || trimmed != action || trimmed.contains('/')) {
      throw ArgumentError.value(
        action,
        'action',
        'Action name must be a non-empty single path segment.',
      );
    }
    return '$actionOperationPrefix$action';
  }

  /// Extracts the action name when [operation] is an encoded action, or `null`.
  static String? actionFromOperation(String operation) {
    if (!operation.startsWith(actionOperationPrefix)) return null;
    final action = operation.substring(actionOperationPrefix.length);
    return action.isEmpty ? null : action;
  }

  /// Queues a POST create request on a collection path in strict `seq` order.
  Future<void> enqueueCreate({
    required String entity,
    required String id,
    required Map<String, dynamic> payload,
  }) => _insert(entity, id, createOperation, jsonEncode(payload));

  /// Queues a PUT of [payload]. A queued PUT for the same item is replaced, so
  /// only the latest version is sent and its place in the order is kept.
  Future<void> enqueueUpsert({
    required String entity,
    required String id,
    required Map<String, dynamic> payload,
  }) => _replaceOrInsert(
    entity: entity,
    id: id,
    operation: upsertOperation,
    payload: payload,
  );

  /// Queues a PATCH of [payload]. A queued PATCH for the same item is replaced,
  /// so only the latest version is sent and its place in the order is kept.
  Future<void> enqueuePatch({
    required String entity,
    required String id,
    required Map<String, dynamic> payload,
  }) => _replaceOrInsert(
    entity: entity,
    id: id,
    operation: patchOperation,
    payload: payload,
  );

  Future<void> _replaceOrInsert({
    required String entity,
    required String id,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    final encoded = jsonEncode(payload);
    final replaced =
        await (_database.update(_database.syncOutbox)..where(
              (t) =>
                  t.entity.equals(entity) &
                  t.entityId.equals(id) &
                  t.operation.equals(operation),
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
    await _insert(entity, id, operation, encoded);
  }

  /// Queues a DELETE, storing `'{}'` when [payload] is omitted.
  Future<void> enqueueDelete({
    required String entity,
    required String id,
    Map<String, dynamic>? payload,
  }) => _insert(
    entity,
    id,
    deleteOperation,
    payload == null ? '{}' : jsonEncode(payload),
  );

  /// Queues a POST action (`<resourcePath>/<action>`) with [payload], storing
  /// `'{}'` when [payload] is omitted. Actions stay in strict `seq` order.
  Future<void> enqueueAction({
    required String entity,
    required String id,
    required String action,
    Map<String, dynamic>? payload,
  }) => _insert(
    entity,
    id,
    operationForAction(action),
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
