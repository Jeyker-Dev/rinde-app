import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:decimal/decimal.dart';

/// Offline-first repository port for single-currency accounts and balance snapshots.
abstract interface class AccountsRepository {
  /// Watches non-deleted accounts sorted by name then id.
  Stream<List<Account>> watchActiveAccounts();

  /// Watches the latest balance snapshot per active account, ordered by
  /// `recordedOn` descending, then `createdAt` descending, then `id` ascending.
  Stream<Map<String, AccountBalance>> watchLatestBalances();

  /// Creates an account locally and queues its upload.
  Future<Account> createAccount({
    required String name,
    required AccountKind kind,
    required AccountCurrency currency,
  });

  /// Renames an active account locally and queues the update.
  Future<Account> renameAccount({
    required String accountId,
    required String name,
  });

  /// Soft-deletes an account locally, keeping its balances, and queues deletion.
  Future<void> deleteAccount(String accountId);

  /// Records a balance snapshot locally with the rates in force for
  /// [recordedOn] and queues its upload.
  Future<AccountBalance> recordBalance({
    required String accountId,
    required Decimal amount,
    required AccountCurrency currency,
    required DateTime recordedOn,
  });
}
