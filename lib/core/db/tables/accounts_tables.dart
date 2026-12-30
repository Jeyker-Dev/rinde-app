import 'package:ahorra_app/core/db/converters/decimal_text_converter.dart';
import 'package:drift/drift.dart';

/// Local copy of the API `accounts` resource.
@DataClassName('AccountRow')
@TableIndex(name: 'ix_accounts_updated_at', columns: {#updatedAt})
class Accounts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  /// `cash`, `bank`, or `binance`, as the API spells it.
  TextColumn get kind => text()();

  /// `usd` or `ves`, as the API spells it.
  TextColumn get currency => text()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local copy of the API `account_balances` snapshot resource.
///
/// Each balance stores its own currency and the BCV and USDT exchange rates in
/// effect when it was recorded; saved balances are never recalculated.
@DataClassName('AccountBalanceRow')
@TableIndex(
  name: 'ix_account_balances_account_id_recorded_on_created_at',
  columns: {#accountId, #recordedOn, #createdAt},
)
@TableIndex(name: 'ix_account_balances_created_at', columns: {#createdAt})
class AccountBalances extends Table {
  TextColumn get id => text()();
  TextColumn get accountId => text().references(Accounts, #id)();
  TextColumn get amount => text().map(const DecimalTextConverter())();

  /// `usd` or `ves`, as the API spells it.
  TextColumn get currency => text()();

  /// Calendar date `YYYY-MM-DD`, without time.
  TextColumn get recordedOn => text()();
  TextColumn get bcvRateValue =>
      text().map(const DecimalTextConverter()).nullable()();
  TextColumn get bcvRateDate => text().nullable()();
  TextColumn get usdtRateValue =>
      text().map(const DecimalTextConverter()).nullable()();
  TextColumn get usdtRateDate => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
