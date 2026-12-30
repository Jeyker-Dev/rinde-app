import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_entity_handler.dart';
import 'package:ahorra_app/core/sync/sync_row_reader.dart';
import 'package:ahorra_app/features/accounts/data/account_mapper.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:drift/drift.dart';

const _accountsChangesKey = 'accounts';
const _accountsPath = '/accounts';
const _accountBalancesChangesKey = 'account_balances';

/// Sync handler for `accounts` rows returned by `ahorra-api`.
///
/// Extra presentation fields such as `latest_balance` are ignored.
class AccountSyncHandler implements CreatePathSyncEntityHandler {
  AccountSyncHandler(this._database);

  final AppDatabase _database;

  @override
  String get entity => accountSyncEntity;

  @override
  String get changesKey => _accountsChangesKey;

  @override
  String resourcePath(String id) => '$_accountsPath/$id';

  @override
  Future<String> resolveCreatePath(
    String id,
    Map<String, dynamic> payload,
  ) async => _accountsPath;

  @override
  Future<void> applyServerRow(Map<String, dynamic> row) {
    final kind = AccountKind.fromWire(readRequiredString(row, 'kind'));
    final currency = AccountCurrency.fromWire(
      readRequiredString(row, 'currency'),
    );

    return _database
        .into(_database.accounts)
        .insertOnConflictUpdate(
          AccountsCompanion.insert(
            id: readRequiredString(row, 'id'),
            name: readRequiredString(row, 'name'),
            kind: kind.wireValue,
            currency: currency.wireValue,
            deletedAt: Value(readOptionalTimestamp(row, 'deleted_at')),
            createdAt: readRequiredTimestamp(row, 'created_at'),
            updatedAt: readRequiredTimestamp(row, 'updated_at'),
          ),
        );
  }
}

/// Sync handler for `account_balances` snapshot rows returned by `ahorra-api`.
///
/// Server rate snapshots are stored verbatim and never recalculated.
class AccountBalanceSyncHandler implements CreatePathSyncEntityHandler {
  AccountBalanceSyncHandler(this._database);

  final AppDatabase _database;

  @override
  String get entity => accountBalanceSyncEntity;

  @override
  String get changesKey => _accountBalancesChangesKey;

  @override
  String resourcePath(String id) {
    throw UnsupportedError(
      'AccountBalanceSyncHandler is append-only; use resolveCreatePath.',
    );
  }

  /// Builds the nested API path `/accounts/<accountId>/balances`.
  static String createPathFor(String accountId) =>
      '$_accountsPath/$accountId/balances';

  @override
  Future<String> resolveCreatePath(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final existing = await (_database.select(
      _database.accountBalances,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    final payloadAccountId = payload['account_id'];
    final accountId =
        existing?.accountId ??
        (payloadAccountId is String ? payloadAccountId : null);
    if (accountId == null || accountId.isEmpty) {
      throw StateError('Missing account_id for account balance $id.');
    }
    return createPathFor(accountId);
  }

  @override
  Future<void> applyServerRow(Map<String, dynamic> row) {
    final currency = AccountCurrency.fromWire(
      readRequiredString(row, 'currency'),
    );
    final bcvRateValue = readOptionalDecimal(row, 'bcv_rate_value');
    final bcvRateDate = readOptionalIsoDate(row, 'bcv_rate_date');
    if ((bcvRateValue == null) != (bcvRateDate == null)) {
      throw const FormatException(
        'Account balance bcv_rate_value and bcv_rate_date must be set together.',
      );
    }
    final usdtRateValue = readOptionalDecimal(row, 'usdt_rate_value');
    final usdtRateDate = readOptionalIsoDate(row, 'usdt_rate_date');
    if ((usdtRateValue == null) != (usdtRateDate == null)) {
      throw const FormatException(
        'Account balance usdt_rate_value and usdt_rate_date must be set together.',
      );
    }

    return _database
        .into(_database.accountBalances)
        .insertOnConflictUpdate(
          AccountBalancesCompanion.insert(
            id: readRequiredString(row, 'id'),
            accountId: readRequiredString(row, 'account_id'),
            amount: readRequiredDecimal(row, 'amount'),
            currency: currency.wireValue,
            recordedOn: readRequiredIsoDate(row, 'recorded_on'),
            bcvRateValue: Value(bcvRateValue),
            bcvRateDate: Value(bcvRateDate),
            usdtRateValue: Value(usdtRateValue),
            usdtRateDate: Value(usdtRateDate),
            createdAt: readRequiredTimestamp(row, 'created_at'),
          ),
        );
  }
}
