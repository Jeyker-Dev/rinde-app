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
