import 'package:ahorra_app/core/errors/business_rule_exception.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/account_errors.dart';
import 'package:ahorra_app/features/accounts/domain/account_rules.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _unexpectedSaveAccountErrorMessage = 'Could not save account. Try again.';
const _unexpectedSaveBalanceErrorMessage = 'Could not save balance. Try again.';
const _invalidAmountFormatMessage = 'Enter a valid amount (up to 2 decimals).';
final RegExp _veGroupedInteger = RegExp(r'^\d{1,3}(\.\d{3})*$');
final RegExp _plainDigits = RegExp(r'^\d+$');

/// Current exchange-rate snapshot displayed in `RecordBalanceSheet` without
/// coupling `features/accounts` to `features/rates`.
class AccountsRatesSnapshot {
  const AccountsRatesSnapshot({
    this.bcvValue,
    this.usdtValue,
    required this.ageText,
    required this.isStale,
    this.isOfflineFallback = false,
  });

  final Decimal? bcvValue;
  final Decimal? usdtValue;
  final String ageText;
  final bool isStale;
  final bool isOfflineFallback;
}

/// Pairs an active [Account] with its latest recorded balance snapshot, if any.
@immutable
class AccountWithBalance {
  const AccountWithBalance({required this.account, this.latestBalance});

  final Account account;
  final AccountBalance? latestBalance;
}

/// Display label for an [AccountKind].
String accountKindLabel(AccountKind kind) {
  return switch (kind) {
    AccountKind.cash => 'Cash',
    AccountKind.bank => 'Bank',
    AccountKind.binance => 'Binance',
  };
}

/// Display label for an [AccountCurrency].
String accountCurrencyLabel(AccountCurrency currency) {
  return switch (currency) {
    AccountCurrency.usd => 'USD',
    AccountCurrency.ves => 'Bs',
  };
}

/// Currency prefix used when displaying or entering amounts.
String accountCurrencyPrefix(AccountCurrency currency) {
  return switch (currency) {
    AccountCurrency.usd => '\$ ',
    AccountCurrency.ves => 'Bs ',
  };
}

/// Normalizes a calendar date to UTC midnight, discarding any time component.
DateTime normalizeAccountCalendarDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

/// Parses user-entered `es-VE` (or dot-decimal) balance text into a non-negative
/// 2-decimal [Decimal].
///
/// Throws [InvalidAccountBalanceAmountException] when the value is negative and
/// [FormatException] when empty or malformed.
Decimal parseAccountBalanceAmount(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    throw const FormatException(_invalidAmountFormatMessage);
  }
  if (trimmed.startsWith('-')) {
    throw const InvalidAccountBalanceAmountException();
  }

  final normalized = _normalizeVeDecimalInput(trimmed);
  final parsed = Decimal.tryParse(normalized);
  if (parsed == null) {
    throw const FormatException(_invalidAmountFormatMessage);
  }
  return normalizeAccountBalanceAmount(parsed);
}

String _normalizeVeDecimalInput(String input) {
  final unsigned = input.startsWith('+') ? input.substring(1) : input;
  if (unsigned.isEmpty) {
    throw const FormatException(_invalidAmountFormatMessage);
  }

  final commaCount = ','.allMatches(unsigned).length;
  if (commaCount > 1) {
    throw const FormatException(_invalidAmountFormatMessage);
  }

  if (commaCount == 1) {
    final parts = unsigned.split(',');
    final integerPart = parts[0];
    final fractionPart = parts[1];
    if (fractionPart.isEmpty ||
        !_plainDigits.hasMatch(fractionPart) ||
        fractionPart.length > accountAmountScale) {
      throw const FormatException(_invalidAmountFormatMessage);
    }
    final cleanInt = _stripThousandsDots(integerPart);
    return '$cleanInt.$fractionPart';
  }

  final dotCount = '.'.allMatches(unsigned).length;
  if (dotCount == 0) {
    if (!_plainDigits.hasMatch(unsigned)) {
      throw const FormatException(_invalidAmountFormatMessage);
    }
    return unsigned;
  }

  if (dotCount > 1) {
    if (!_veGroupedInteger.hasMatch(unsigned)) {
      throw const FormatException(_invalidAmountFormatMessage);
    }
    return unsigned.replaceAll('.', '');
  }

  final parts = unsigned.split('.');
  final integerPart = parts[0];
  final fractionPart = parts[1];
  if (!_plainDigits.hasMatch(integerPart) ||
      fractionPart.isEmpty ||
      !_plainDigits.hasMatch(fractionPart) ||
      fractionPart.length > accountAmountScale) {
    throw const FormatException(_invalidAmountFormatMessage);
  }
  return '$integerPart.$fractionPart';
}

String _stripThousandsDots(String integerPart) {
  if (_plainDigits.hasMatch(integerPart)) {
    return integerPart;
  }
  if (_veGroupedInteger.hasMatch(integerPart)) {
    return integerPart.replaceAll('.', '');
  }
  throw const FormatException(_invalidAmountFormatMessage);
}

/// Watches non-deleted accounts from Drift via [AccountsRepository].
final activeAccountsProvider = StreamProvider.autoDispose
    .family<List<Account>, AccountsRepository>(
      (ref, repository) => repository.watchActiveAccounts(),
    );

/// Watches latest balance snapshot per active account from Drift.
final latestAccountBalancesProvider = StreamProvider.autoDispose
    .family<Map<String, AccountBalance>, AccountsRepository>(
      (ref, repository) => repository.watchLatestBalances(),
    );

/// Joins [activeAccountsProvider] and [latestAccountBalancesProvider] into a
/// single async view sorted by account name then id.
final accountsWithBalancesProvider = Provider.autoDispose
    .family<AsyncValue<List<AccountWithBalance>>, AccountsRepository>((
      ref,
      repository,
    ) {
      final accountsAsync = ref.watch(activeAccountsProvider(repository));
      final balancesAsync = ref.watch(
        latestAccountBalancesProvider(repository),
      );

      if (accountsAsync.hasError) {
        return AsyncError(accountsAsync.error!, accountsAsync.stackTrace!);
      }
      if (balancesAsync.hasError) {
        return AsyncError(balancesAsync.error!, balancesAsync.stackTrace!);
      }
      if (!accountsAsync.hasValue || !balancesAsync.hasValue) {
        return const AsyncLoading();
      }

      final accounts = [...accountsAsync.value!]
        ..sort((a, b) {
          final nameCompare = a.name.compareTo(b.name);
          if (nameCompare != 0) return nameCompare;
          return a.id.compareTo(b.id);
        });
      final balances = balancesAsync.value!;

      return AsyncData([
        for (final account in accounts)
          AccountWithBalance(
            account: account,
            latestBalance: balances[account.id],
          ),
      ]);
    });

/// Submission status for creating an account.
enum CreateAccountStatus { idle, saving, error, success }

/// Immutable form state for creating a single-currency account.
@immutable
class CreateAccountState {
  const CreateAccountState({
    required this.nameText,
    required this.kind,
    required this.currency,
    required this.nameError,
    required this.status,
    required this.submitError,
  });

  final String nameText;
  final AccountKind kind;
  final AccountCurrency currency;
  final String? nameError;
  final CreateAccountStatus status;
  final String? submitError;

  bool get isSaving => status == CreateAccountStatus.saving;

  CreateAccountState copyWith({
    String? nameText,
    AccountKind? kind,
    AccountCurrency? currency,
    String? Function()? nameError,
    CreateAccountStatus? status,
    String? Function()? submitError,
  }) {
    return CreateAccountState(
      nameText: nameText ?? this.nameText,
      kind: kind ?? this.kind,
      currency: currency ?? this.currency,
      nameError: nameError != null ? nameError() : this.nameError,
      status: status ?? this.status,
      submitError: submitError != null ? submitError() : this.submitError,
    );
  }
}

/// Manages validation and persistence for creating an account in Drift.
class CreateAccountController extends Notifier<CreateAccountState> {
  @override
  CreateAccountState build() {
    return const CreateAccountState(
      nameText: '',
      kind: AccountKind.cash,
      currency: AccountCurrency.usd,
      nameError: null,
      status: CreateAccountStatus.idle,
      submitError: null,
    );
  }

  void setNameText(String raw) {
    state = state.copyWith(
      nameText: raw,
      nameError: () => null,
      status: CreateAccountStatus.idle,
      submitError: () => null,
    );
  }

  void selectKind(AccountKind kind) {
    state = state.copyWith(
      kind: kind,
      status: CreateAccountStatus.idle,
      submitError: () => null,
    );
  }

  void selectCurrency(AccountCurrency currency) {
    state = state.copyWith(
      currency: currency,
      status: CreateAccountStatus.idle,
      submitError: () => null,
    );
  }

  /// Validates the form using domain rules and persists through [repository].
  Future<bool> submit(AccountsRepository repository) async {
    if (state.isSaving) return false;

    String normalizedName;
    try {
      normalizedName = normalizeAccountName(state.nameText);
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        nameError: () => exception.message,
        status: CreateAccountStatus.idle,
        submitError: () => null,
      );
      return false;
    }

    state = state.copyWith(
      nameError: () => null,
      status: CreateAccountStatus.saving,
      submitError: () => null,
    );

    try {
      await repository.createAccount(
        name: normalizedName,
        kind: state.kind,
        currency: state.currency,
      );
      state = state.copyWith(status: CreateAccountStatus.success);
      return true;
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        status: CreateAccountStatus.error,
        submitError: () => exception.message,
      );
      return false;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'create account controller',
        ),
      );
      state = state.copyWith(
        status: CreateAccountStatus.error,
        submitError: () => _unexpectedSaveAccountErrorMessage,
      );
      return false;
    }
  }
}

/// Provides form state and validation for creating an account.
final createAccountControllerProvider =
    NotifierProvider.autoDispose<CreateAccountController, CreateAccountState>(
      CreateAccountController.new,
    );

/// Submission status for recording a balance snapshot.
enum RecordBalanceStatus { idle, saving, error, success }

/// Initialization arguments for [recordBalanceControllerProvider].
typedef RecordBalanceInitArgs = ({String accountId, DateTime today});

/// Immutable form state for recording a balance snapshot for an account.
@immutable
class RecordBalanceState {
  const RecordBalanceState({
    required this.accountId,
    required this.amountText,
    required this.recordedOn,
    required this.amountError,
    required this.status,
    required this.submitError,
  });

  final String accountId;
  final String amountText;
  final DateTime recordedOn;
  final String? amountError;
  final RecordBalanceStatus status;
  final String? submitError;

  bool get isSaving => status == RecordBalanceStatus.saving;

  RecordBalanceState copyWith({
    String? amountText,
    DateTime? recordedOn,
    String? Function()? amountError,
    RecordBalanceStatus? status,
    String? Function()? submitError,
  }) {
    return RecordBalanceState(
      accountId: accountId,
      amountText: amountText ?? this.amountText,
      recordedOn: recordedOn ?? this.recordedOn,
      amountError: amountError != null ? amountError() : this.amountError,
      status: status ?? this.status,
      submitError: submitError != null ? submitError() : this.submitError,
    );
  }
}

/// Manages validation and persistence for recording an account balance snapshot.
class RecordBalanceController extends Notifier<RecordBalanceState> {
  RecordBalanceController(this._args);

  final RecordBalanceInitArgs _args;

  @override
  RecordBalanceState build() {
    return RecordBalanceState(
      accountId: _args.accountId,
      amountText: '',
      recordedOn: normalizeAccountCalendarDate(_args.today),
      amountError: null,
      status: RecordBalanceStatus.idle,
      submitError: null,
    );
  }

  void setAmountText(String raw) {
    state = state.copyWith(
      amountText: raw,
      amountError: () => null,
      status: RecordBalanceStatus.idle,
      submitError: () => null,
    );
  }

  void setDate(DateTime picked, {required DateTime maxDate}) {
    final normalizedPicked = normalizeAccountCalendarDate(picked);
    final normalizedMax = normalizeAccountCalendarDate(maxDate);
    if (normalizedPicked.isAfter(normalizedMax)) return;
    state = state.copyWith(
      recordedOn: normalizedPicked,
      status: RecordBalanceStatus.idle,
      submitError: () => null,
    );
  }

  /// Validates the amount and records a balance snapshot for [account] using
  /// [repository]. Rates are resolved by the repository for `recordedOn`.
  Future<bool> submit({
    required Account account,
    required AccountsRepository repository,
  }) async {
    if (state.isSaving) return false;

    Decimal parsedAmount;
    try {
      parsedAmount = parseAccountBalanceAmount(state.amountText);
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        amountError: () => exception.message,
        status: RecordBalanceStatus.idle,
        submitError: () => null,
      );
      return false;
    } on FormatException catch (exception) {
      state = state.copyWith(
        amountError: () => exception.message,
        status: RecordBalanceStatus.idle,
        submitError: () => null,
      );
      return false;
    }

    state = state.copyWith(
      amountError: () => null,
      status: RecordBalanceStatus.saving,
      submitError: () => null,
    );

    try {
      await repository.recordBalance(
        accountId: account.id,
        amount: parsedAmount,
        currency: account.currency,
        recordedOn: state.recordedOn,
      );
      state = state.copyWith(status: RecordBalanceStatus.success);
      return true;
    } on BusinessRuleException catch (exception) {
      state = state.copyWith(
        status: RecordBalanceStatus.error,
        submitError: () => exception.message,
      );
      return false;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'record balance controller',
        ),
      );
      state = state.copyWith(
        status: RecordBalanceStatus.error,
        submitError: () => _unexpectedSaveBalanceErrorMessage,
      );
      return false;
    }
  }
}

/// Provides form state and validation for recording a balance snapshot.
final recordBalanceControllerProvider = NotifierProvider.autoDispose
    .family<RecordBalanceController, RecordBalanceState, RecordBalanceInitArgs>(
      RecordBalanceController.new,
    );
