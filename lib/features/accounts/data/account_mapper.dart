import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_row_reader.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/account_rules.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';

const accountSyncEntity = 'account';
const accountBalanceSyncEntity = 'account_balance';

/// Maps a Drift [AccountRow] to a domain [Account].
Account accountFromRow(AccountRow row) {
  return Account(
    id: row.id,
    name: row.name,
    kind: AccountKind.fromWire(row.kind),
    currency: AccountCurrency.fromWire(row.currency),
    deletedAt: row.deletedAt?.toUtc(),
    createdAt: row.createdAt.toUtc(),
    updatedAt: row.updatedAt.toUtc(),
  );
}

/// Maps a domain [Account] to a Drift [AccountsCompanion].
AccountsCompanion accountToCompanion(Account account) {
  return AccountsCompanion.insert(
    id: account.id,
    name: account.name,
    kind: account.kind.wireValue,
    currency: account.currency.wireValue,
    deletedAt: Value(account.deletedAt?.toUtc()),
    createdAt: account.createdAt.toUtc(),
    updatedAt: account.updatedAt.toUtc(),
  );
}

/// Maps a Drift [AccountBalanceRow] to a domain [AccountBalance].
AccountBalance accountBalanceFromRow(AccountBalanceRow row) {
  return AccountBalance(
    id: row.id,
    accountId: row.accountId,
    amount: row.amount,
    currency: AccountCurrency.fromWire(row.currency),
    recordedOn: parseCalendarDate(row.recordedOn),
    bcvRateValue: row.bcvRateValue,
    bcvRateDate: row.bcvRateDate == null
        ? null
        : parseCalendarDate(row.bcvRateDate!),
    usdtRateValue: row.usdtRateValue,
    usdtRateDate: row.usdtRateDate == null
        ? null
        : parseCalendarDate(row.usdtRateDate!),
    createdAt: row.createdAt.toUtc(),
  );
}

/// Maps a domain [AccountBalance] to a Drift [AccountBalancesCompanion].
AccountBalancesCompanion accountBalanceToCompanion(AccountBalance balance) {
  return AccountBalancesCompanion.insert(
    id: balance.id,
    accountId: balance.accountId,
    amount: balance.amount,
    currency: balance.currency.wireValue,
    recordedOn: formatCalendarDate(balance.recordedOn),
    bcvRateValue: Value(balance.bcvRateValue),
    bcvRateDate: Value(
      balance.bcvRateDate == null
          ? null
          : formatCalendarDate(balance.bcvRateDate!),
    ),
    usdtRateValue: Value(balance.usdtRateValue),
    usdtRateDate: Value(
      balance.usdtRateDate == null
          ? null
          : formatCalendarDate(balance.usdtRateDate!),
    ),
    createdAt: balance.createdAt.toUtc(),
  );
}

/// Builds the JSON payload expected by `POST /accounts`.
Map<String, dynamic> accountCreatePayload({
  required String id,
  required String name,
  required AccountKind kind,
  required AccountCurrency currency,
}) {
  return {
    'id': id,
    'name': name,
    'kind': kind.wireValue,
    'currency': currency.wireValue,
  };
}

/// Builds the JSON payload expected by `PATCH /accounts/{account_id}`.
Map<String, dynamic> accountRenamePayload({required String name}) {
  return {'name': name};
}

/// Builds the JSON payload expected by `POST /accounts/{account_id}/balances`.
///
/// Includes `account_id` so the sync handler can resolve the nested path while
/// the server ignores extra request fields.
Map<String, dynamic> accountBalanceCreatePayload({
  required String id,
  required String accountId,
  required Decimal amount,
  required AccountCurrency currency,
  required String recordedOnIso,
}) {
  return {
    'id': id,
    'account_id': accountId,
    'amount': amount.toStringAsFixed(accountAmountScale),
    'currency': currency.wireValue,
    'recorded_on': recordedOnIso,
  };
}
