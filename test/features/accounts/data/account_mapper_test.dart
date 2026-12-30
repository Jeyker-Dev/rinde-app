import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/features/accounts/data/account_mapper.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  test('account mapper round-trips every field through Drift', () async {
    final createdAt = DateTime.utc(2026, 12, 20, 10, 30);
    final updatedAt = DateTime.utc(2026, 12, 25, 14, 15);
    final deletedAt = DateTime.utc(2026, 12, 29, 8, 0);

    final activeAccount = Account(
      id: 'acc-active',
      name: 'Banesco',
      kind: AccountKind.bank,
      currency: AccountCurrency.ves,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
    final deletedAccount = Account(
      id: 'acc-deleted',
      name: 'Old Cash',
      kind: AccountKind.cash,
      currency: AccountCurrency.usd,
      deletedAt: deletedAt,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );

    await db.into(db.accounts).insert(accountToCompanion(activeAccount));
    await db.into(db.accounts).insert(accountToCompanion(deletedAccount));

    final rows = await db.select(db.accounts).get();
    final mappedById = {for (final row in rows) row.id: accountFromRow(row)};

    expect(mappedById['acc-active'], activeAccount);
    expect(mappedById['acc-deleted'], deletedAccount);
  });

  test(
    'account balance mapper round-trips nullable and populated rates preserving Decimal scale',
    () async {
      final createdAt = DateTime.utc(2026, 12, 30, 12, 0);
      final account = Account(
        id: 'acc-1',
        name: 'Binance',
        kind: AccountKind.binance,
        currency: AccountCurrency.usd,
        createdAt: createdAt,
        updatedAt: createdAt,
      );
      await db.into(db.accounts).insert(accountToCompanion(account));

      final withRates = AccountBalance(
        id: 'bal-rates',
        accountId: 'acc-1',
        amount: Decimal.parse('1234.56'),
        currency: AccountCurrency.usd,
        recordedOn: DateTime.utc(2026, 12, 30),
        bcvRateValue: Decimal.parse('220.12345678'),
        bcvRateDate: DateTime.utc(2026, 12, 29),
        usdtRateValue: Decimal.parse('305.87654321'),
        usdtRateDate: DateTime.utc(2026, 12, 30),
        createdAt: createdAt,
      );
      final withoutRates = AccountBalance(
        id: 'bal-null-rates',
        accountId: 'acc-1',
        amount: Decimal.parse('0.00'),
        currency: AccountCurrency.usd,
        recordedOn: DateTime.utc(2026, 12, 28),
        createdAt: createdAt,
      );

      await db
          .into(db.accountBalances)
          .insert(accountBalanceToCompanion(withRates));
      await db
          .into(db.accountBalances)
          .insert(accountBalanceToCompanion(withoutRates));

      final rows = await db.select(db.accountBalances).get();
      final mappedById = {
        for (final row in rows) row.id: accountBalanceFromRow(row),
      };

      expect(mappedById['bal-rates'], withRates);
      expect(mappedById['bal-rates']!.amount.toStringAsFixed(2), '1234.56');
      expect(mappedById['bal-rates']!.amount.scale, 2);
      expect(
        mappedById['bal-rates']!.bcvRateValue!.toStringAsFixed(8),
        '220.12345678',
      );
      expect(mappedById['bal-rates']!.bcvRateValue!.scale, 8);
      expect(
        mappedById['bal-rates']!.usdtRateValue!.toStringAsFixed(8),
        '305.87654321',
      );
      expect(mappedById['bal-rates']!.usdtRateValue!.scale, 8);

      expect(mappedById['bal-null-rates'], withoutRates);
      expect(mappedById['bal-null-rates']!.bcvRateValue, isNull);
      expect(mappedById['bal-null-rates']!.bcvRateDate, isNull);
      expect(mappedById['bal-null-rates']!.usdtRateValue, isNull);
      expect(mappedById['bal-null-rates']!.usdtRateDate, isNull);
      expect(mappedById['bal-null-rates']!.amount.toStringAsFixed(2), '0.00');
    },
  );

  test('wire payloads use domain enum wire values and fixed amount scale', () {
    expect(
      accountCreatePayload(
        id: 'acc-1',
        name: 'Cash USD',
        kind: AccountKind.cash,
        currency: AccountCurrency.usd,
      ),
      {'id': 'acc-1', 'name': 'Cash USD', 'kind': 'cash', 'currency': 'usd'},
    );

    expect(accountRenamePayload(name: 'Pocket Cash'), {'name': 'Pocket Cash'});

    expect(
      accountBalanceCreatePayload(
        id: 'bal-1',
        accountId: 'acc-1',
        amount: Decimal.parse('50'),
        currency: AccountCurrency.ves,
        recordedOnIso: '2026-12-30',
      ),
      {
        'id': 'bal-1',
        'account_id': 'acc-1',
        'amount': '50.00',
        'currency': 'ves',
        'recorded_on': '2026-12-30',
      },
    );
  });
}
