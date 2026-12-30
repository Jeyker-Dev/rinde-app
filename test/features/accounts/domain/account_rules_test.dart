import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/account_errors.dart';
import 'package:ahorra_app/features/accounts/domain/account_rules.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

Account _account({
  String id = 'acc-1',
  String name = 'Cash USD',
  AccountKind kind = AccountKind.cash,
  AccountCurrency currency = AccountCurrency.usd,
  DateTime? deletedAt,
}) {
  final timestamp = DateTime.utc(2026, 12, 1);
  return Account(
    id: id,
    name: name,
    kind: kind,
    currency: currency,
    deletedAt: deletedAt,
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}

void main() {
  group('AccountKind', () {
    test('parses cash, bank, and binance wire values', () {
      expect(AccountKind.fromWire('cash'), AccountKind.cash);
      expect(AccountKind.fromWire('bank'), AccountKind.bank);
      expect(AccountKind.fromWire('binance'), AccountKind.binance);
      expect(AccountKind.cash.wireValue, 'cash');
      expect(AccountKind.bank.wireValue, 'bank');
      expect(AccountKind.binance.wireValue, 'binance');
    });

    test('rejects unknown account kind values', () {
      expect(() => AccountKind.fromWire('wallet'), throwsFormatException);
      expect(() => AccountKind.fromWire(''), throwsFormatException);
    });
  });

  group('AccountCurrency', () {
    test('parses usd and ves wire values and rejects unknown values', () {
      expect(AccountCurrency.fromWire('usd'), AccountCurrency.usd);
      expect(AccountCurrency.fromWire('ves'), AccountCurrency.ves);
      expect(AccountCurrency.usd.wireValue, 'usd');
      expect(AccountCurrency.ves.wireValue, 'ves');
      expect(() => AccountCurrency.fromWire('eur'), throwsFormatException);
      expect(() => AccountCurrency.fromWire(''), throwsFormatException);
    });
  });

  group('account name validation', () {
    test('trims valid names and accepts 1 and 50 characters', () {
      expect(normalizeAccountName('  Banesco  '), 'Banesco');
      expect(normalizeAccountName('A'), 'A');
      expect(normalizeAccountName('x' * 50), 'x' * 50);
    });

    test('rejects empty, whitespace-only, and 51-character names', () {
      expect(
        () => normalizeAccountName(''),
        throwsA(isA<InvalidAccountNameException>()),
      );
      expect(
        () => normalizeAccountName('   \t\n  '),
        throwsA(isA<InvalidAccountNameException>()),
      );
      expect(
        () => normalizeAccountName('x' * 51),
        throwsA(isA<InvalidAccountNameException>()),
      );
    });
  });

  group('account balance amount validation', () {
    test(
      'accepts zero and positive amounts rounded half-even to 2 decimals',
      () {
        expect(
          normalizeAccountBalanceAmount(Decimal.zero),
          Decimal.parse('0.00'),
        );
        expect(
          normalizeAccountBalanceAmount(Decimal.parse('100.005')),
          Decimal.parse('100.00'),
        );
        expect(
          normalizeAccountBalanceAmount(Decimal.parse('100.015')),
          Decimal.parse('100.02'),
        );
      },
    );

    test('rejects negative amounts', () {
      expect(
        () => normalizeAccountBalanceAmount(Decimal.parse('-0.01')),
        throwsA(isA<InvalidAccountBalanceAmountException>()),
      );
      expect(
        () => normalizeAccountBalanceAmount(Decimal.parse('-0.001')),
        throwsA(isA<InvalidAccountBalanceAmountException>()),
      );
      expect(
        () => normalizeAccountBalanceAmount(Decimal.parse('-150.00')),
        throwsA(isA<InvalidAccountBalanceAmountException>()),
      );
    });
  });

  group('account currency matching validation', () {
    test('accepts balance currency matching account currency', () {
      expect(
        () => validateAccountBalanceCurrency(
          account: _account(currency: AccountCurrency.usd),
          currency: AccountCurrency.usd,
        ),
        returnsNormally,
      );
      expect(
        () => validateAccountBalanceCurrency(
          account: _account(currency: AccountCurrency.ves),
          currency: AccountCurrency.ves,
        ),
        returnsNormally,
      );
    });

    test('rejects balance currency differing from account currency', () {
      expect(
        () => validateAccountBalanceCurrency(
          account: _account(currency: AccountCurrency.usd),
          currency: AccountCurrency.ves,
        ),
        throwsA(isA<AccountCurrencyMismatchException>()),
      );
      expect(
        () => validateAccountBalanceCurrency(
          account: _account(currency: AccountCurrency.ves),
          currency: AccountCurrency.usd,
        ),
        throwsA(isA<AccountCurrencyMismatchException>()),
      );
    });
  });

  group('entity value equality', () {
    test('Account and AccountBalance compare by value', () {
      final firstAccount = _account(id: 'a1', name: 'Wallet');
      final secondAccount = _account(id: 'a1', name: 'Wallet');
      expect(firstAccount, secondAccount);
      expect(firstAccount.hashCode, secondAccount.hashCode);

      final recordedOn = DateTime.utc(2026, 12, 10);
      final createdAt = DateTime.utc(2026, 12, 10, 14, 30);
      final firstBalance = AccountBalance(
        id: 'b1',
        accountId: 'a1',
        amount: Decimal.parse('50.00'),
        currency: AccountCurrency.usd,
        recordedOn: recordedOn,
        bcvRateValue: Decimal.parse('55.25'),
        bcvRateDate: recordedOn,
        createdAt: createdAt,
      );
      final secondBalance = AccountBalance(
        id: 'b1',
        accountId: 'a1',
        amount: Decimal.parse('50.00'),
        currency: AccountCurrency.usd,
        recordedOn: recordedOn,
        bcvRateValue: Decimal.parse('55.25'),
        bcvRateDate: recordedOn,
        createdAt: createdAt,
      );
      expect(firstBalance, secondBalance);
      expect(firstBalance.hashCode, secondBalance.hashCode);
    });
  });
}
