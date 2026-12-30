import 'dart:async';
import 'dart:convert';

import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_api.dart';
import 'package:ahorra_app/core/sync/sync_entity_handler.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:drift/drift.dart';

/// What one sync run did.
class SyncRunResult {
  const SyncRunResult({
    required this.pushed,
    required this.blocked,
    required this.offline,
  });

  /// Writes the API accepted (or a DELETE of something it never had).
  final int pushed;

  /// Writes the API rejected; they wait an hour before the next attempt.
  final int blocked;

  /// The run stopped because the API was unreachable.
  final bool offline;
}

/// Sends queued writes to the API, then pulls the changes made elsewhere.
///
/// Push rules:
/// - Writes go strictly in queue order, so a category reaches the API before
///   the expenses that use it.
/// - No network or a 5xx stops the run; nothing is marked and the next run
///   starts again from the first write.
/// - Any other rejection (4xx) blocks that write for [blockedRetryDelay] and
///   the run continues. The API answers with a free-text `detail`, so the
///   engine does not try to tell a missing rate from other conflicts.
/// - DELETE answered with 404 means the server never had the item: done.
/// - Actions (`POST <resourcePath>/<action>`) follow the same success, retry,
///   and error rules as PUT.
///
/// Pull rules:
/// - Rows are applied per handler, in the order the handlers are given
///   (categories before expenses), in one transaction with the new cursor.
/// - A row with an unsent local write is skipped, unless the server deleted
///   it: then the server wins and the queued writes for it are dropped.
class SyncEngine {
  SyncEngine({
    required AppDatabase database,
    required SyncApi api,
    required List<SyncEntityHandler> handlers,
    DateTime Function()? now,
  }) : _database = database,
       _api = api,
       _handlers = handlers,
       _now = now ?? DateTime.now;

  static const blockedRetryDelay = Duration(hours: 1);
  static const _cursorKey = 'changes_cursor';

  final AppDatabase _database;
  final SyncApi _api;
  final List<SyncEntityHandler> _handlers;
  final DateTime Function() _now;

  Future<SyncRunResult>? _activeRun;
  Future<SyncRunResult>? _followUpRun;

  /// Runs push and pull. Requests made while a run is in flight coalesce into
  /// at most one sequential follow-up run, never starting two concurrent runs.
  Future<SyncRunResult> sync() {
    if (_activeRun == null) {
      return _startRun();
    }
    return _followUpRun ??= _scheduleFollowUp();
  }

  Future<SyncRunResult> _startRun() {
    late final Future<SyncRunResult> wrapped;
    wrapped = _run().whenComplete(() {
      if (identical(_activeRun, wrapped)) {
        _activeRun = null;
      }
    });
    _activeRun = wrapped;
    return wrapped;
  }

  Future<SyncRunResult> _scheduleFollowUp() async {
    final current = _activeRun;
    if (current != null) {
      await current.then<void>((_) {}, onError: (_, _) {});
    }
    _followUpRun = null;
    return _startRun();
  }

  Future<SyncRunResult> _run() async {
    var pushed = 0;
    var blocked = 0;
    try {
      for (final row in await _dueWrites()) {
        if (await _push(row)) {
          pushed++;
        } else {
          blocked++;
        }
      }
      await _pull();
    } on SyncNetworkException {
      return SyncRunResult(pushed: pushed, blocked: blocked, offline: true);
    }
    return SyncRunResult(pushed: pushed, blocked: blocked, offline: false);
  }

  Future<List<SyncOutboxRow>> _dueWrites() {
    final now = _now();
    return (_database.select(_database.syncOutbox)
          ..where(
            (t) =>
                t.nextAttemptAt.isNull() |
                t.nextAttemptAt.isSmallerOrEqualValue(now),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.seq)]))
        .get();
  }

  /// Returns true when the write is done, false when it was blocked.
  Future<bool> _push(SyncOutboxRow row) async {
    final handler = _handlerFor(row.entity);
    final isDelete = row.operation == SyncQueue.deleteOperation;
    final decodedPayload = jsonDecode(row.payload) as Map<String, dynamic>;
    final path = switch (row.operation) {
      SyncQueue.createOperation =>
        handler is CreatePathSyncEntityHandler
            ? await handler.resolveCreatePath(row.entityId, decodedPayload)
            : throw StateError(
                'Handler ${handler.entity} does not support create.',
              ),
      _ =>
        handler is OutboxPathSyncEntityHandler
            ? await handler.resolveResourcePath(row.entityId, decodedPayload)
            : handler.resourcePath(row.entityId),
    };

    final SyncResponse response;
    try {
      response = await _send(row, path, decodedPayload);
    } on SyncNetworkException {
      await _markAttempt(row);
      rethrow;
    }

    if (response.isSuccess || (isDelete && response.statusCode == 404)) {
      await _database.transaction(() async {
        await _removeWrite(row.seq);
        if (response.isSuccess &&
            response.body.isNotEmpty &&
            !await _hasPendingWrite(handler.entity, row.entityId)) {
          await handler.applyServerRow(response.body);
        }
      });
      return true;
    }

    await _block(row, response);
    return false;
  }

  Future<SyncResponse> _send(
    SyncOutboxRow row,
    String resourcePath,
    Map<String, dynamic> payload,
  ) {
    final action = SyncQueue.actionFromOperation(row.operation);
    if (action != null) {
      return _api.post('$resourcePath/$action', payload);
    }
    return switch (row.operation) {
      SyncQueue.createOperation => _api.post(resourcePath, payload),
      SyncQueue.upsertOperation => _api.put(resourcePath, payload),
      SyncQueue.patchOperation => _api.patch(resourcePath, payload),
      SyncQueue.deleteOperation => _api.delete(resourcePath),
      _ => throw StateError('Unsupported sync operation: ${row.operation}'),
    };
  }

  Future<void> _pull() async {
    final cursor = await (_database.select(
      _database.syncState,
    )..where((t) => t.key.equals(_cursorKey))).getSingleOrNull();
    final changes = await _api.changesSince(cursor?.value);

    await _database.transaction(() async {
      for (final handler in _handlers) {
        final rows = changes[handler.changesKey];
        if (rows is! List) continue;
        for (final row in rows.cast<Map<String, dynamic>>()) {
          await _applyPulled(handler, row);
        }
      }
      await _database
          .into(_database.syncState)
          .insertOnConflictUpdate(
            SyncStateCompanion.insert(
              key: _cursorKey,
              value: changes['next_cursor'] as String,
            ),
          );
    });
  }

  Future<void> _applyPulled(
    SyncEntityHandler handler,
    Map<String, dynamic> row,
  ) async {
    final id = row['id'] as String;
    final pending =
        _database.syncOutbox.entity.equals(handler.entity) &
        _database.syncOutbox.entityId.equals(id);

    if (row['deleted_at'] != null) {
      await (_database.delete(
        _database.syncOutbox,
      )..where((_) => pending)).go();
      await handler.applyServerRow(row);
      return;
    }

    final hasPendingWrite =
        await (_database.select(_database.syncOutbox)
              ..where((_) => pending)
              ..limit(1))
            .getSingleOrNull();
    if (hasPendingWrite == null) {
      await handler.applyServerRow(row);
    }
  }

  SyncEntityHandler _handlerFor(String entity) =>
      _handlers.firstWhere((h) => h.entity == entity);

  Future<bool> _hasPendingWrite(String entity, String id) async {
    final pending =
        await (_database.select(_database.syncOutbox)
              ..where((t) => t.entity.equals(entity) & t.entityId.equals(id))
              ..limit(1))
            .getSingleOrNull();
    return pending != null;
  }

  Future<void> _removeWrite(int seq) => (_database.delete(
    _database.syncOutbox,
  )..where((t) => t.seq.equals(seq))).go();

  Future<void> _markAttempt(SyncOutboxRow row) =>
      (_database.update(_database.syncOutbox)
            ..where((t) => t.seq.equals(row.seq)))
          .write(SyncOutboxCompanion(attempts: Value(row.attempts + 1)));

  Future<void> _block(SyncOutboxRow row, SyncResponse response) {
    final detail = response.body['detail'];
    return (_database.update(
      _database.syncOutbox,
    )..where((t) => t.seq.equals(row.seq))).write(
      SyncOutboxCompanion(
        attempts: Value(row.attempts + 1),
        nextAttemptAt: Value(_now().add(blockedRetryDelay)),
        lastError: Value(
          '${response.statusCode}: ${detail is String ? detail : 'rejected'}',
        ),
      ),
    );
  }
}
