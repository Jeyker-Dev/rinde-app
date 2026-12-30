/// Connects one API resource to its local Drift table.
///
/// Features implement it and register it in the composition root, so
/// `core/sync` never imports a feature.
abstract interface class SyncEntityHandler {
  /// Name used in the outbox, for example `expense`.
  String get entity;

  /// Key of this resource in `GET /sync/changes`, for example `expenses`.
  String get changesKey;

  /// API path of one item, for example `/expenses/<id>`.
  String resourcePath(String id);

  /// Stores a row the server sent (a PUT answer or a pulled change).
  /// Runs inside the engine's Drift transaction.
  Future<void> applyServerRow(Map<String, dynamic> row);
}

/// Optional extension for handlers whose API URL depends on fields beyond
/// the item's own `id` (for example nested resources such as
/// `/goals/<goal_id>/contributions/<id>`).
abstract interface class OutboxPathSyncEntityHandler
    implements SyncEntityHandler {
  /// Resolves the API path for a queued write using [id] and its JSON [payload].
  Future<String> resolveResourcePath(String id, Map<String, dynamic> payload);
}

/// Optional extension for handlers that create resources with `POST` against a
/// collection path (for example `/accounts` or `/accounts/<id>/balances`).
abstract interface class CreatePathSyncEntityHandler
    implements SyncEntityHandler {
  /// Resolves the collection API path for a queued create write.
  Future<String> resolveCreatePath(String id, Map<String, dynamic> payload);
}
