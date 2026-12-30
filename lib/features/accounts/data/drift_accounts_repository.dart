import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/ids/uuid_v4.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/core/sync/sync_row_reader.dart';
import 'package:ahorra_app/features/accounts/data/account_mapper.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/account_errors.dart';
import 'package:ahorra_app/features/accounts/domain/account_rules.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

const _bcvRateKind = 'bcv';
const _usdtRateKind = 'usdt';

/// Offline-first Drift implementation of [AccountsRepository].
///
/// Every write commits the local table change and its [SyncQueue] entry inside
/// a single Drift transaction so no local edit is persisted without its upload.
class DriftAccountsRepository implements AccountsRepository {
  DriftAccountsRepository({
    required AppDatabase database,
    required SyncQueue syncQueue,
    DateTime Function()? now,
  }) : _database = database,
       _syncQueue = syncQueue,
       _now = now ?? DateTime.now;

  final AppDatabase _database;
  final SyncQueue _syncQueue;
  final DateTime Function() _now;

  @override
  Stream<List<Account>> watchActiveAccounts() {
    final query = _database.select(_database.accounts)
      ..where((table) => table.deletedAt.isNull())
      ..orderBy([
        (table) => OrderingTerm.asc(table.name),
        (table) => OrderingTerm.asc(table.id),
      ]);

    return query.watch().map((rows) => rows.map(accountFromRow).toList());
  }

  @override
  Stream<Map<String, AccountBalance>> watchLatestBalances() {
    final query =
        _database.select(_database.accountBalances).join([
            innerJoin(
              _database.accounts,
              _database.accounts.id.equalsExp(
                _database.accountBalances.accountId,
              ),
            ),
          ])
          ..where(_database.accounts.deletedAt.isNull())
          ..orderBy([
            OrderingTerm.desc(_database.accountBalances.recordedOn),
            OrderingTerm.desc(_database.accountBalances.createdAt),
            OrderingTerm.asc(_database.accountBalances.id),
          ]);

    return query.watch().map((rows) {
      final latestByAccountId = <String, AccountBalance>{};
      for (final row in rows) {
        final balanceRow = row.readTable(_database.accountBalances);
        latestByAccountId.putIfAbsent(
          balanceRow.accountId,
          () => accountBalanceFromRow(balanceRow),
        );
      }
      return latestByAccountId;
    });
  }

  @override
  Future<Account> createAccount({
    required String name,
    required AccountKind kind,
    required AccountCurrency currency,
  }) async {
    final normalizedName = normalizeAccountName(name);

    return _database.transaction(() async {
      final id = newUuidV4();
      final timestamp = _now().toUtc();
      final account = Account(
        id: id,
        name: normalizedName,
        kind: kind,
        currency: currency,
        createdAt: timestamp,
        updatedAt: timestamp,
      );

      await _database
          .into(_database.accounts)
          .insert(accountToCompanion(account));

      await _syncQueue.enqueueCreate(
        entity: accountSyncEntity,
        id: id,
        payload: accountCreatePayload(
          id: id,
          name: normalizedName,
          kind: kind,
          currency: currency,
        ),
      );

      return account;
    });
  }

  @override
  Future<Account> renameAccount({
    required String accountId,
    required String name,
  }) async {
    final normalizedName = normalizeAccountName(name);

    return _database.transaction(() async {
      final existing = await _requireActiveAccount(accountId);
      if (existing.name == normalizedName) {
        return existing;
      }
      final timestamp = _now().toUtc();

      await (_database.update(
        _database.accounts,
      )..where((table) => table.id.equals(accountId))).write(
        AccountsCompanion(
          name: Value(normalizedName),
          updatedAt: Value(timestamp),
        ),
      );

      await _syncQueue.enqueuePatch(
        entity: accountSyncEntity,
        id: accountId,
        payload: accountRenamePayload(name: normalizedName),
      );

      return Account(
        id: existing.id,
        name: normalizedName,
        kind: existing.kind,
        currency: existing.currency,
        createdAt: existing.createdAt,
        updatedAt: timestamp,
      );
    });
  }

  @override
  Future<void> deleteAccount(String accountId) async {
    await _database.transaction(() async {
      final existing = await (_database.select(
        _database.accounts,
      )..where((table) => table.id.equals(accountId))).getSingleOrNull();
      if (existing == null) {
        throw const AccountNotFoundException();
      }
      if (existing.deletedAt != null) {
        return;
      }

      final timestamp = _now().toUtc();
      await (_database.update(
        _database.accounts,
      )..where((table) => table.id.equals(accountId))).write(
        AccountsCompanion(
          deletedAt: Value(timestamp),
          updatedAt: Value(timestamp),
        ),
      );

      await _syncQueue.enqueueDelete(entity: accountSyncEntity, id: accountId);
    });
  }

  @override
  Future<AccountBalance> recordBalance({
    required String accountId,
    required Decimal amount,
    required AccountCurrency currency,
    required DateTime recordedOn,
  }) async {
    final normalizedAmount = normalizeAccountBalanceAmount(amount);
    final recordedOnDate = DateTime.utc(
      recordedOn.year,
      recordedOn.month,
      recordedOn.day,
    );
    final recordedOnIso = formatCalendarDate(recordedOnDate);

    return _database.transaction(() async {
      final account = await _requireActiveAccount(accountId);
      validateAccountBalanceCurrency(account: account, currency: currency);

      final id = newUuidV4();
      final timestamp = _now().toUtc();
      final bcvRate = await _findRateInForce(_bcvRateKind, recordedOnIso);
      final usdtRate = await _findRateInForce(_usdtRateKind, recordedOnIso);
      final balance = AccountBalance(
        id: id,
        accountId: account.id,
        amount: normalizedAmount,
        currency: currency,
        recordedOn: recordedOnDate,
        bcvRateValue: bcvRate?.value,
        bcvRateDate: bcvRate == null
            ? null
            : parseCalendarDate(bcvRate.valueDate),
        usdtRateValue: usdtRate?.value,
        usdtRateDate: usdtRate == null
            ? null
            : parseCalendarDate(usdtRate.valueDate),
        createdAt: timestamp,
      );

      await _database
          .into(_database.accountBalances)
          .insert(accountBalanceToCompanion(balance));

      await _syncQueue.enqueueCreate(
        entity: accountBalanceSyncEntity,
        id: id,
        payload: accountBalanceCreatePayload(
          id: id,
          accountId: account.id,
          amount: normalizedAmount,
          currency: currency,
          recordedOnIso: recordedOnIso,
        ),
      );

      return balance;
    });
  }

  Future<Account> _requireActiveAccount(String accountId) async {
    final row = await (_database.select(
      _database.accounts,
    )..where((table) => table.id.equals(accountId))).getSingleOrNull();
    if (row == null || row.deletedAt != null) {
      throw const AccountNotFoundException();
    }
    return accountFromRow(row);
  }

  Future<ExchangeRateRow?> _findRateInForce(String kind, String dateIso) {
    return (_database.select(_database.exchangeRates)
          ..where(
            (table) =>
                table.kind.equals(kind) &
                table.valueDate.isSmallerOrEqualValue(dateIso),
          )
          ..orderBy([
            (table) => OrderingTerm.desc(table.valueDate),
            (table) => OrderingTerm.desc(table.fetchedAt),
          ])
          ..limit(1))
        .getSingleOrNull();
  }
}
