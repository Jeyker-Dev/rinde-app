import 'package:ahorra_app/core/money/decimal_rounding.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/account_errors.dart';
import 'package:ahorra_app/features/accounts/domain/account_rules.dart';
import 'package:decimal/decimal.dart';

const _divisionScale = 20;

/// Latest balance snapshot for an active account with equivalents at given rates.
class AccountAvailableBalance {
  const AccountAvailableBalance({
    required this.account,
    required this.latestBalance,
    required this.usdAmount,
    required this.vesAmount,
    required this.usdUsdtAmount,
    required this.vesUsdtAmount,
  });

  final Account account;
  final AccountBalance latestBalance;
  final Decimal? usdAmount;
  final Decimal? vesAmount;
  final Decimal? usdUsdtAmount;
  final Decimal? vesUsdtAmount;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AccountAvailableBalance &&
            account == other.account &&
            latestBalance == other.latestBalance &&
            usdAmount == other.usdAmount &&
            vesAmount == other.vesAmount &&
            usdUsdtAmount == other.usdUsdtAmount &&
            vesUsdtAmount == other.vesUsdtAmount;
  }

  @override
  int get hashCode => Object.hash(
    account,
    latestBalance,
    usdAmount,
    vesAmount,
    usdUsdtAmount,
    vesUsdtAmount,
  );
}

/// Available balance summary across active accounts.
class AvailableBalance {
  const AvailableBalance({
    required this.accountBalances,
    required this.accountsWithoutBalance,
    required this.totalUsd,
    required this.totalVes,
    required this.totalUsdUsdt,
    required this.totalVesUsdt,
  });

  final List<AccountAvailableBalance> accountBalances;
  final List<Account> accountsWithoutBalance;
  final Decimal? totalUsd;
  final Decimal? totalVes;
  final Decimal? totalUsdUsdt;
  final Decimal? totalVesUsdt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AvailableBalance &&
            _listsEqual(accountBalances, other.accountBalances) &&
            _listsEqual(accountsWithoutBalance, other.accountsWithoutBalance) &&
            totalUsd == other.totalUsd &&
            totalVes == other.totalVes &&
            totalUsdUsdt == other.totalUsdUsdt &&
            totalVesUsdt == other.totalVesUsdt;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAll(accountBalances),
    Object.hashAll(accountsWithoutBalance),
    totalUsd,
    totalVes,
    totalUsdUsdt,
    totalVesUsdt,
  );
}

/// Computes available totals across active accounts using each account's latest
/// balance snapshot converted at [bcvRate] and [usdtRate].
///
/// The latest balance is the one with the most recent `recordedOn` calendar
/// date, breaking ties by `createdAt`. Deleted accounts are excluded. Active
/// accounts with no balance appear in [AvailableBalance.accountsWithoutBalance]
/// and never contribute zero. Missing or non-positive rates produce `null` for
/// any equivalent that requires them.
AvailableBalance computeAvailableBalance(
  List<Account> accounts,
  List<AccountBalance> balances, {
  required Decimal? bcvRate,
  required Decimal? usdtRate,
}) {
  final activeAccountsById = <String, Account>{
    for (final account in accounts)
      if (account.deletedAt == null) account.id: account,
  };

  final latestByAccountId = <String, AccountBalance>{};
  for (final balance in balances) {
    final account = activeAccountsById[balance.accountId];
    if (account == null) continue;
    validateAccountBalanceCurrency(
      account: account,
      currency: balance.currency,
    );
    if (balance.amount < Decimal.zero) {
      throw const InvalidAccountBalanceAmountException();
    }
    final current = latestByAccountId[account.id];
    if (current == null || _isMoreRecent(balance, current)) {
      latestByAccountId[account.id] = balance;
    }
  }

  final validBcv = _positiveOrNull(bcvRate);
  final validUsdt = _positiveOrNull(usdtRate);

  final accountBalances = <AccountAvailableBalance>[];
  final accountsWithoutBalance = <Account>[];

  var rawUsd = Decimal.zero;
  var rawVes = Decimal.zero;
  var hasUsd = false;
  var hasVes = false;

  for (final account in activeAccountsById.values) {
    final latest = latestByAccountId[account.id];
    if (latest == null) {
      accountsWithoutBalance.add(account);
      continue;
    }

    switch (latest.currency) {
      case AccountCurrency.usd:
        rawUsd += latest.amount;
        hasUsd = true;
      case AccountCurrency.ves:
        rawVes += latest.amount;
        hasVes = true;
    }

    accountBalances.add(
      _toAccountAvailableBalance(
        account: account,
        latestBalance: latest,
        bcvRate: validBcv,
        usdtRate: validUsdt,
      ),
    );
  }

  return AvailableBalance(
    accountBalances: accountBalances,
    accountsWithoutBalance: accountsWithoutBalance,
    totalUsd: _totalInUsd(
      rawUsd: rawUsd,
      rawVes: rawVes,
      hasVes: hasVes,
      rate: validBcv,
    ),
    totalVes: _totalInVes(
      rawUsd: rawUsd,
      rawVes: rawVes,
      hasUsd: hasUsd,
      rate: validBcv,
    ),
    totalUsdUsdt: _totalInUsd(
      rawUsd: rawUsd,
      rawVes: rawVes,
      hasVes: hasVes,
      rate: validUsdt,
    ),
    totalVesUsdt: _totalInVes(
      rawUsd: rawUsd,
      rawVes: rawVes,
      hasUsd: hasUsd,
      rate: validUsdt,
    ),
  );
}

bool _isMoreRecent(AccountBalance candidate, AccountBalance current) {
  final dateComparison = _calendarDate(
    candidate.recordedOn,
  ).compareTo(_calendarDate(current.recordedOn));
  if (dateComparison != 0) return dateComparison > 0;
  return candidate.createdAt.compareTo(current.createdAt) > 0;
}

DateTime _calendarDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

Decimal? _positiveOrNull(Decimal? rate) {
  if (rate == null || rate <= Decimal.zero) return null;
  return rate;
}

AccountAvailableBalance _toAccountAvailableBalance({
  required Account account,
  required AccountBalance latestBalance,
  required Decimal? bcvRate,
  required Decimal? usdtRate,
}) {
  final amount = latestBalance.amount;
  return switch (latestBalance.currency) {
    AccountCurrency.usd => AccountAvailableBalance(
      account: account,
      latestBalance: latestBalance,
      usdAmount: roundHalfEven(amount, scale: accountAmountScale),
      vesAmount: bcvRate == null
          ? null
          : roundHalfEven(amount * bcvRate, scale: accountAmountScale),
      usdUsdtAmount: roundHalfEven(amount, scale: accountAmountScale),
      vesUsdtAmount: usdtRate == null
          ? null
          : roundHalfEven(amount * usdtRate, scale: accountAmountScale),
    ),
    AccountCurrency.ves => AccountAvailableBalance(
      account: account,
      latestBalance: latestBalance,
      usdAmount: bcvRate == null
          ? null
          : divideHalfEven(amount, bcvRate, scale: accountAmountScale),
      vesAmount: roundHalfEven(amount, scale: accountAmountScale),
      usdUsdtAmount: usdtRate == null
          ? null
          : divideHalfEven(amount, usdtRate, scale: accountAmountScale),
      vesUsdtAmount: roundHalfEven(amount, scale: accountAmountScale),
    ),
  };
}

Decimal? _totalInUsd({
  required Decimal rawUsd,
  required Decimal rawVes,
  required bool hasVes,
  required Decimal? rate,
}) {
  if (!hasVes) {
    return roundHalfEven(rawUsd, scale: accountAmountScale);
  }
  if (rate == null) return null;
  final total = rawUsd.toRational() + (rawVes / rate);
  return roundHalfEven(
    total.toDecimal(scaleOnInfinitePrecision: _divisionScale),
    scale: accountAmountScale,
  );
}

Decimal? _totalInVes({
  required Decimal rawUsd,
  required Decimal rawVes,
  required bool hasUsd,
  required Decimal? rate,
}) {
  if (!hasUsd) {
    return roundHalfEven(rawVes, scale: accountAmountScale);
  }
  if (rate == null) return null;
  return roundHalfEven((rawUsd * rate) + rawVes, scale: accountAmountScale);
}

bool _listsEqual<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
