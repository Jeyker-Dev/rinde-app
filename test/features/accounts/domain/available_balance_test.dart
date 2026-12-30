import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/account_errors.dart';
import 'package:ahorra_app/features/accounts/domain/available_balance.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

Account _account({
  required String id,
  String name = 'Account',
  AccountKind kind = AccountKind.bank,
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

AccountBalance _balance({
  required String id,
  required String accountId,
  required String amount,
  required AccountCurrency currency,
  required DateTime recordedOn,
  required DateTime createdAt,
  String? bcvRateValue,
  DateTime? bcvRateDate,
  String? usdtRateValue,
  DateTime? usdtRateDate,
}) {
  return AccountBalance(
    id: id,
    accountId: accountId,
    amount: Decimal.parse(amount),
    currency: currency,
    recordedOn: recordedOn,
    bcvRateValue: bcvRateValue == null ? null : Decimal.parse(bcvRateValue),
    bcvRateDate: bcvRateDate,
    usdtRateValue: usdtRateValue == null ? null : Decimal.parse(usdtRateValue),
    usdtRateDate: usdtRateDate,
    createdAt: createdAt,
  );
}

void main() {
  group('computeAvailableBalance', () {
    test(
      'uses the balance with the latest recordedOn even if an older one was created later',
      () {
        final account = _account(id: 'acc-1', currency: AccountCurrency.usd);
        final newerDate = _balance(
          id: 'b-newer-date',
          accountId: 'acc-1',
          amount: '250.00',
          currency: AccountCurrency.usd,
          recordedOn: DateTime.utc(2026, 12, 10),
          createdAt: DateTime.utc(2026, 12, 10, 9),
        );
        final olderDateCreatedLater = _balance(
          id: 'b-older-date',
          accountId: 'acc-1',
          amount: '999.00',
          currency: AccountCurrency.usd,
          recordedOn: DateTime.utc(2026, 12, 5),
          createdAt: DateTime.utc(2026, 12, 12, 18),
        );

        final result = computeAvailableBalance(
          [account],
          [newerDate, olderDateCreatedLater],
          bcvRate: Decimal.parse('50.00'),
          usdtRate: Decimal.parse('60.00'),
        );

        expect(result.accountBalances.single.latestBalance, newerDate);
        expect(result.totalUsd, Decimal.parse('250.00'));
        expect(result.totalVes, Decimal.parse('12500.00'));
      },
    );

    test('breaks recordedOn calendar-date ties by latest createdAt', () {
      final account = _account(id: 'acc-1', currency: AccountCurrency.usd);
      final earlierEntry = _balance(
        id: 'b-1',
        accountId: 'acc-1',
        amount: '100.00',
        currency: AccountCurrency.usd,
        recordedOn: DateTime.utc(2026, 12, 10, 22),
        createdAt: DateTime.utc(2026, 12, 10, 8),
      );
      final laterEntry = _balance(
        id: 'b-2',
        accountId: 'acc-1',
        amount: '175.50',
        currency: AccountCurrency.usd,
        recordedOn: DateTime.utc(2026, 12, 10, 9),
        createdAt: DateTime.utc(2026, 12, 10, 15),
      );

      final result = computeAvailableBalance(
        [account],
        [earlierEntry, laterEntry],
        bcvRate: Decimal.parse('50.00'),
        usdtRate: Decimal.parse('60.00'),
      );

      expect(result.accountBalances.single.latestBalance, laterEntry);
      expect(result.totalUsd, Decimal.parse('175.50'));
    });

    test(
      'does not mutate stored rates of an old balance when today rates change',
      () {
        final account = _account(id: 'acc-1', currency: AccountCurrency.ves);
        final oldBalance = _balance(
          id: 'b-1',
          accountId: 'acc-1',
          amount: '5000.00',
          currency: AccountCurrency.ves,
          recordedOn: DateTime.utc(2026, 12, 1),
          createdAt: DateTime.utc(2026, 12, 1, 10),
          bcvRateValue: '50.00',
          bcvRateDate: DateTime.utc(2026, 12, 1),
          usdtRateValue: '60.00',
          usdtRateDate: DateTime.utc(2026, 12, 1),
        );

        final result = computeAvailableBalance(
          [account],
          [oldBalance],
          bcvRate: Decimal.parse('100.00'),
          usdtRate: Decimal.parse('120.00'),
        );

        final snapshot = result.accountBalances.single.latestBalance;
        expect(snapshot.bcvRateValue, Decimal.parse('50.00'));
        expect(snapshot.bcvRateDate, DateTime.utc(2026, 12, 1));
        expect(snapshot.usdtRateValue, Decimal.parse('60.00'));
        expect(snapshot.usdtRateDate, DateTime.utc(2026, 12, 1));
        expect(result.totalUsd, Decimal.parse('50.00'));
        expect(result.totalVes, Decimal.parse('5000.00'));
      },
    );

    test('rejects a balance whose currency differs from its account', () {
      final account = _account(id: 'acc-1', currency: AccountCurrency.usd);
      final mismatched = _balance(
        id: 'b-1',
        accountId: 'acc-1',
        amount: '500.00',
        currency: AccountCurrency.ves,
        recordedOn: DateTime.utc(2026, 12, 10),
        createdAt: DateTime.utc(2026, 12, 10, 12),
      );

      expect(
        () => computeAvailableBalance(
          [account],
          [mismatched],
          bcvRate: Decimal.parse('50.00'),
          usdtRate: Decimal.parse('60.00'),
        ),
        throwsA(isA<AccountCurrencyMismatchException>()),
      );
    });

    test('rejects a negative balance and accepts a zero balance', () {
      final account = _account(id: 'acc-1', currency: AccountCurrency.usd);
      final negative = _balance(
        id: 'b-neg',
        accountId: 'acc-1',
        amount: '-1.00',
        currency: AccountCurrency.usd,
        recordedOn: DateTime.utc(2026, 12, 10),
        createdAt: DateTime.utc(2026, 12, 10, 12),
      );
      expect(
        () => computeAvailableBalance(
          [account],
          [negative],
          bcvRate: Decimal.parse('50.00'),
          usdtRate: Decimal.parse('60.00'),
        ),
        throwsA(isA<InvalidAccountBalanceAmountException>()),
      );

      final zero = _balance(
        id: 'b-zero',
        accountId: 'acc-1',
        amount: '0.00',
        currency: AccountCurrency.usd,
        recordedOn: DateTime.utc(2026, 12, 10),
        createdAt: DateTime.utc(2026, 12, 10, 12),
      );
      final result = computeAvailableBalance(
        [account],
        [zero],
        bcvRate: Decimal.parse('50.00'),
        usdtRate: Decimal.parse('60.00'),
      );
      expect(result.accountBalances.length, 1);
      expect(result.accountsWithoutBalance, isEmpty);
      expect(result.totalUsd, Decimal.parse('0.00'));
      expect(result.totalVes, Decimal.parse('0.00'));
    });

    test('excludes deleted accounts from totals and missing-balance list', () {
      final active = _account(id: 'acc-active', currency: AccountCurrency.usd);
      final deletedWithBalance = _account(
        id: 'acc-del-1',
        currency: AccountCurrency.usd,
        deletedAt: DateTime.utc(2026, 12, 11),
      );
      final deletedWithoutBalance = _account(
        id: 'acc-del-2',
        currency: AccountCurrency.ves,
        deletedAt: DateTime.utc(2026, 12, 11),
      );

      final result = computeAvailableBalance(
        [active, deletedWithBalance, deletedWithoutBalance],
        [
          _balance(
            id: 'b-active',
            accountId: 'acc-active',
            amount: '80.00',
            currency: AccountCurrency.usd,
            recordedOn: DateTime.utc(2026, 12, 10),
            createdAt: DateTime.utc(2026, 12, 10),
          ),
          _balance(
            id: 'b-del',
            accountId: 'acc-del-1',
            amount: '500.00',
            currency: AccountCurrency.usd,
            recordedOn: DateTime.utc(2026, 12, 10),
            createdAt: DateTime.utc(2026, 12, 10),
          ),
        ],
        bcvRate: Decimal.parse('50.00'),
        usdtRate: Decimal.parse('60.00'),
      );

      expect(result.accountBalances.map((e) => e.account.id), ['acc-active']);
      expect(result.accountsWithoutBalance, isEmpty);
      expect(result.totalUsd, Decimal.parse('80.00'));
      expect(result.totalVes, Decimal.parse('4000.00'));
    });

    test(
      'lists active accounts without balances as no record without adding zero',
      () {
        final funded = _account(
          id: 'acc-funded',
          name: 'Cash',
          kind: AccountKind.cash,
          currency: AccountCurrency.usd,
        );
        final empty = _account(
          id: 'acc-empty',
          name: 'Binance',
          kind: AccountKind.binance,
          currency: AccountCurrency.usd,
        );

        final result = computeAvailableBalance(
          [funded, empty],
          [
            _balance(
              id: 'b-1',
              accountId: 'acc-funded',
              amount: '120.00',
              currency: AccountCurrency.usd,
              recordedOn: DateTime.utc(2026, 12, 10),
              createdAt: DateTime.utc(2026, 12, 10),
            ),
          ],
          bcvRate: Decimal.parse('50.00'),
          usdtRate: Decimal.parse('60.00'),
        );

        expect(result.accountBalances.map((e) => e.account.id), ['acc-funded']);
        expect(result.accountsWithoutBalance, [empty]);
        expect(result.totalUsd, Decimal.parse('120.00'));
        expect(result.totalVes, Decimal.parse('6000.00'));
      },
    );

    test(
      'converts VES to USD and USD to VES at passed rates and returns null when rate is missing',
      () {
        final usdAccount = _account(
          id: 'acc-usd',
          currency: AccountCurrency.usd,
        );
        final vesAccount = _account(
          id: 'acc-ves',
          currency: AccountCurrency.ves,
        );
        final usdBalance = _balance(
          id: 'b-usd',
          accountId: 'acc-usd',
          amount: '100.00',
          currency: AccountCurrency.usd,
          recordedOn: DateTime.utc(2026, 12, 10),
          createdAt: DateTime.utc(2026, 12, 10),
        );
        final vesBalance = _balance(
          id: 'b-ves',
          accountId: 'acc-ves',
          amount: '5000.00',
          currency: AccountCurrency.ves,
          recordedOn: DateTime.utc(2026, 12, 10),
          createdAt: DateTime.utc(2026, 12, 10),
        );

        final withBothRates = computeAvailableBalance(
          [usdAccount, vesAccount],
          [usdBalance, vesBalance],
          bcvRate: Decimal.parse('50.00'),
          usdtRate: Decimal.parse('60.00'),
        );
        expect(withBothRates.totalUsd, Decimal.parse('200.00'));
        expect(withBothRates.totalVes, Decimal.parse('10000.00'));
        expect(withBothRates.totalUsdUsdt, Decimal.parse('183.33'));
        expect(withBothRates.totalVesUsdt, Decimal.parse('11000.00'));

        final vesOnlyMissingBcv = computeAvailableBalance(
          [vesAccount],
          [vesBalance],
          bcvRate: null,
          usdtRate: Decimal.parse('60.00'),
        );
        expect(vesOnlyMissingBcv.totalUsd, isNull);
        expect(vesOnlyMissingBcv.totalVes, Decimal.parse('5000.00'));
        expect(vesOnlyMissingBcv.totalUsdUsdt, Decimal.parse('83.33'));
        expect(vesOnlyMissingBcv.totalVesUsdt, Decimal.parse('5000.00'));
        expect(vesOnlyMissingBcv.accountBalances.single.usdAmount, isNull);
        expect(
          vesOnlyMissingBcv.accountBalances.single.vesAmount,
          Decimal.parse('5000.00'),
        );

        final usdOnlyMissingBcv = computeAvailableBalance(
          [usdAccount],
          [usdBalance],
          bcvRate: null,
          usdtRate: Decimal.parse('60.00'),
        );
        expect(usdOnlyMissingBcv.totalUsd, Decimal.parse('100.00'));
        expect(usdOnlyMissingBcv.totalVes, isNull);
        expect(usdOnlyMissingBcv.totalUsdUsdt, Decimal.parse('100.00'));
        expect(usdOnlyMissingBcv.totalVesUsdt, Decimal.parse('6000.00'));
        expect(usdOnlyMissingBcv.accountBalances.single.vesAmount, isNull);
        expect(
          usdOnlyMissingBcv.accountBalances.single.usdAmount,
          Decimal.parse('100.00'),
        );

        final mixedMissingBcv = computeAvailableBalance(
          [usdAccount, vesAccount],
          [usdBalance, vesBalance],
          bcvRate: null,
          usdtRate: null,
        );
        expect(mixedMissingBcv.totalUsd, isNull);
        expect(mixedMissingBcv.totalVes, isNull);
        expect(mixedMissingBcv.totalUsdUsdt, isNull);
        expect(mixedMissingBcv.totalVesUsdt, isNull);
      },
    );

    test('sums rational conversions before rounding half-even once', () {
      final accounts = [
        _account(id: 'a1', currency: AccountCurrency.ves),
        _account(id: 'a2', currency: AccountCurrency.ves),
        _account(id: 'a3', currency: AccountCurrency.ves),
      ];
      final date = DateTime.utc(2026, 12, 10);
      final balances = [
        _balance(
          id: 'b1',
          accountId: 'a1',
          amount: '100.00',
          currency: AccountCurrency.ves,
          recordedOn: date,
          createdAt: date,
        ),
        _balance(
          id: 'b2',
          accountId: 'a2',
          amount: '100.00',
          currency: AccountCurrency.ves,
          recordedOn: date,
          createdAt: date,
        ),
        _balance(
          id: 'b3',
          accountId: 'a3',
          amount: '100.00',
          currency: AccountCurrency.ves,
          recordedOn: date,
          createdAt: date,
        ),
      ];

      final result = computeAvailableBalance(
        accounts,
        balances,
        bcvRate: Decimal.parse('300.00'),
        usdtRate: Decimal.parse('300.00'),
      );

      expect(result.totalUsd, Decimal.parse('1.00'));
      expect(result.totalVes, Decimal.parse('300.00'));
    });

    test('treats non-positive rates as missing', () {
      final vesAccount = _account(id: 'acc-ves', currency: AccountCurrency.ves);
      final vesBalance = _balance(
        id: 'b-ves',
        accountId: 'acc-ves',
        amount: '1000.00',
        currency: AccountCurrency.ves,
        recordedOn: DateTime.utc(2026, 12, 10),
        createdAt: DateTime.utc(2026, 12, 10),
      );

      final result = computeAvailableBalance(
        [vesAccount],
        [vesBalance],
        bcvRate: Decimal.zero,
        usdtRate: Decimal.parse('-10.00'),
      );

      expect(result.totalUsd, isNull);
      expect(result.totalUsdUsdt, isNull);
      expect(result.totalVes, Decimal.parse('1000.00'));
    });
  });
}
