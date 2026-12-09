import 'package:drift/drift.dart';

/// Writes waiting to be sent to the API, processed in [seq] order.
@DataClassName('SyncOutboxRow')
class SyncOutbox extends Table {
  IntColumn get seq => integer().autoIncrement()();

  /// API resource: `expense_category` or `expense`.
  TextColumn get entity => text()();
  TextColumn get entityId => text()();

  /// `upsert` (PUT), `delete` (DELETE), or `action:<name>` (POST).
  TextColumn get operation => text()();

  /// JSON request body for `upsert` and actions; `{}` or path context for `delete`.
  TextColumn get payload => text()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();

  /// When the next attempt may run; `null` means now.
  DateTimeColumn get nextAttemptAt => dateTime().nullable()();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

/// Small key/value store for sync bookkeeping, such as the pull cursor.
@DataClassName('SyncStateRow')
class SyncState extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
