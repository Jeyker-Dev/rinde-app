import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_entity_handler.dart';
import 'package:ahorra_app/features/expenses/data/expense_mapper.dart';
import 'package:ahorra_app/features/expenses/domain/expense.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

const _categoriesChangesKey = 'expense_categories';
const _categoriesPathPrefix = '/expenses/categories';
const _expensesChangesKey = 'expenses';
const _expensesPathPrefix = '/expenses';

/// Sync handler for `expense_categories` rows returned by `ahorra-api`.
class ExpenseCategorySyncHandler implements SyncEntityHandler {
  ExpenseCategorySyncHandler(this._database);

  final AppDatabase _database;

  @override
  String get entity => expenseCategorySyncEntity;

  @override
  String get changesKey => _categoriesChangesKey;

  @override
  String resourcePath(String id) => '$_categoriesPathPrefix/$id';

  @override
  Future<void> applyServerRow(Map<String, dynamic> row) {
    return _database
        .into(_database.expenseCategories)
        .insertOnConflictUpdate(
          ExpenseCategoriesCompanion.insert(
            id: _readRequiredString(row, 'id'),
            name: _readRequiredString(row, 'name'),
            archivedAt: Value(_readOptionalTimestamp(row, 'archived_at')),
            createdAt: _readRequiredTimestamp(row, 'created_at'),
            updatedAt: _readRequiredTimestamp(row, 'updated_at'),
          ),
        );
  }
}

/// Sync handler for `expenses` rows returned by `ahorra-api`.
///
/// Server rate snapshots replace any local preview; extra fields such as
/// `category_name` are ignored.
class ExpenseSyncHandler implements SyncEntityHandler {
  ExpenseSyncHandler(this._database);

  final AppDatabase _database;

  @override
  String get entity => expenseSyncEntity;

  @override
  String get changesKey => _expensesChangesKey;

  @override
  String resourcePath(String id) => '$_expensesPathPrefix/$id';

  @override
  Future<void> applyServerRow(Map<String, dynamic> row) {
    final currency = ExpenseCurrency.fromWire(
      _readRequiredString(row, 'currency'),
    );
    final spentOn = formatExpenseDate(
      parseExpenseDate(_readRequiredString(row, 'spent_on')),
    );

    return _database
        .into(_database.expenses)
        .insertOnConflictUpdate(
          ExpensesCompanion.insert(
            id: _readRequiredString(row, 'id'),
            categoryId: _readRequiredString(row, 'category_id'),
            amount: _readRequiredDecimal(row, 'amount'),
            currency: currency.wireValue,
            spentOn: spentOn,
            note: Value(_readOptionalString(row, 'note')),
            bcvRateValue: Value(_readOptionalDecimal(row, 'bcv_rate_value')),
            bcvRateDate: Value(_readOptionalIsoDate(row, 'bcv_rate_date')),
            usdtRateValue: Value(_readOptionalDecimal(row, 'usdt_rate_value')),
            usdtRateDate: Value(_readOptionalIsoDate(row, 'usdt_rate_date')),
            deletedAt: Value(_readOptionalTimestamp(row, 'deleted_at')),
            createdAt: _readRequiredTimestamp(row, 'created_at'),
            updatedAt: _readRequiredTimestamp(row, 'updated_at'),
          ),
        );
  }
}

String _readRequiredString(Map<String, dynamic> row, String key) {
  final raw = row[key];
  if (raw is! String) {
    throw FormatException('Expected string for $key.');
  }
  return raw;
}

String? _readOptionalString(Map<String, dynamic> row, String key) {
  final raw = row[key];
  if (raw == null) return null;
  if (raw is! String) {
    throw FormatException('Expected string or null for $key.');
  }
  return raw;
}

Decimal _readRequiredDecimal(Map<String, dynamic> row, String key) {
  return Decimal.parse(_readRequiredString(row, key));
}

Decimal? _readOptionalDecimal(Map<String, dynamic> row, String key) {
  final raw = _readOptionalString(row, key);
  return raw == null ? null : Decimal.parse(raw);
}

String? _readOptionalIsoDate(Map<String, dynamic> row, String key) {
  final raw = _readOptionalString(row, key);
  return raw == null ? null : formatExpenseDate(parseExpenseDate(raw));
}

DateTime _readRequiredTimestamp(Map<String, dynamic> row, String key) {
  return DateTime.parse(_readRequiredString(row, key)).toUtc();
}

DateTime? _readOptionalTimestamp(Map<String, dynamic> row, String key) {
  final raw = _readOptionalString(row, key);
  return raw == null ? null : DateTime.parse(raw).toUtc();
}
