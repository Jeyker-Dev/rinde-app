import 'package:ahorra_app/core/db/app_database.dart';
import 'package:ahorra_app/core/sync/sync_queue.dart';
import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/accounts/data/drift_accounts_repository.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/account_errors.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:ahorra_app/features/accounts/presentation/accounts_providers.dart';
import 'package:ahorra_app/features/accounts/presentation/record_balance_sheet.dart';
import 'package:decimal/decimal.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

typedef _RecordBalanceCall = ({
  String accountId,
  Decimal amount,
  AccountCurrency currency,
  DateTime recordedOn,
});

class _FakeAccountsRepository implements AccountsRepository {
  _FakeAccountsRepository({this.onRecordBalance});

  final Future<AccountBalance> Function(_RecordBalanceCall call)?
  onRecordBalance;
  final List<_RecordBalanceCall> recordCalls = [];

  @override
  Stream<List<Account>> watchActiveAccounts() => Stream.value(const []);

  @override
  Stream<Map<String, AccountBalance>> watchLatestBalances() =>
      Stream.value(const {});

  @override
  Future<Account> createAccount({
    required String name,
    required AccountKind kind,
    required AccountCurrency currency,
  }) => throw UnimplementedError();

  @override
  Future<Account> renameAccount({
    required String accountId,
    required String name,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteAccount(String accountId) => throw UnimplementedError();

  @override
  Future<AccountBalance> recordBalance({
    required String accountId,
    required Decimal amount,
    required AccountCurrency currency,
    required DateTime recordedOn,
  }) async {
    final call = (
      accountId: accountId,
      amount: amount,
      currency: currency,
      recordedOn: recordedOn,
    );
    recordCalls.add(call);
    if (onRecordBalance != null) {
      return onRecordBalance!(call);
    }
    return AccountBalance(
      id: 'bal-1',
      accountId: accountId,
      amount: amount,
      currency: currency,
      recordedOn: recordedOn,
      createdAt: DateTime.utc(2026, 12, 30, 12),
    );
  }
}

Account _account({
  String id = 'acc-1',
  String name = 'Cash USD',
  AccountKind kind = AccountKind.cash,
  AccountCurrency currency = AccountCurrency.usd,
}) {
  final now = DateTime.utc(2026, 12, 1);
  return Account(
    id: id,
    name: name,
    kind: kind,
    currency: currency,
    createdAt: now,
    updatedAt: now,
  );
}

AccountsRatesSnapshot _rates({
  String? bcv = '220.00',
  String? usdt = '300.00',
}) => AccountsRatesSnapshot(
  bcvValue: bcv == null ? null : Decimal.parse(bcv),
  usdtValue: usdt == null ? null : Decimal.parse(usdt),
  ageText: '1 h ago',
  isStale: false,
);

Widget _buildSheet({
  required Account account,
  required AccountsRepository repo,
  AccountsRatesSnapshot? rates,
  DateTime? today,
  VoidCallback? onSaved,
  VoidCallback? onCancel,
  double textScale = 1.0,
}) {
  return ProviderScope(
    child: MaterialApp(
      theme: AhorraTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: RecordBalanceSheet(
            account: account,
            repository: repo,
            rates: rates ?? _rates(),
            today: today ?? DateTime.utc(2026, 12, 30),
            onSaved: onSaved,
            onCancel: onCancel,
          ),
        ),
      ),
    ),
  );
}

Future<void> _insertRate(
  AppDatabase db, {
  required String id,
  required String kind,
  required String value,
  required String valueDate,
  required DateTime fetchedAt,
}) {
  return db
      .into(db.exchangeRates)
      .insert(
        ExchangeRatesCompanion.insert(
          id: id,
          kind: kind,
          value: Decimal.parse(value),
          valueDate: valueDate,
          origin: 'manual',
          status: 'confirmed',
          fetchedAt: fetchedAt,
        ),
      );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  testWidgets(
    'recording a balance calls repository.recordBalance once with id, amount, currency, and date',
    (tester) async {
      final repo = _FakeAccountsRepository();
      var savedCount = 0;

      await tester.pumpWidget(
        _buildSheet(
          account: _account(id: 'acc-9', name: 'Wallet'),
          repo: repo,
          rates: _rates(bcv: '220.50', usdt: '305.25'),
          today: DateTime.utc(2026, 12, 30),
          onSaved: () => savedCount++,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('220,50'), findsOneWidget);
      expect(find.text('305,25'), findsOneWidget);

      await tester.enterText(
        find.byKey(RecordBalanceSheet.amountFieldKey),
        '1.250,50',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save balance'));
      await tester.pumpAndSettle();

      expect(savedCount, 1);
      expect(repo.recordCalls, hasLength(1));
      final call = repo.recordCalls.single;
      expect(call.accountId, 'acc-9');
      expect(call.amount, Decimal.parse('1250.50'));
      expect(call.currency, AccountCurrency.usd);
      expect(call.recordedOn, DateTime.utc(2026, 12, 30));
    },
  );

  testWidgets(
    'Drift-backed recording snapshots rates in force for recordedOn and saves null when none exist',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final queue = SyncQueue(db, now: () => DateTime.utc(2026, 12, 30, 12));
      final repo = DriftAccountsRepository(
        database: db,
        syncQueue: queue,
        now: () => DateTime.utc(2026, 12, 30, 12),
      );
      final account = await repo.createAccount(
        name: 'Bank VES',
        kind: AccountKind.bank,
        currency: AccountCurrency.ves,
      );

      await _insertRate(
        db,
        id: 'bcv-29',
        kind: 'bcv',
        value: '215.00',
        valueDate: '2026-12-29',
        fetchedAt: DateTime.utc(2026, 12, 29, 9),
      );
      await _insertRate(
        db,
        id: 'usdt-29',
        kind: 'usdt',
        value: '295.00',
        valueDate: '2026-12-29',
        fetchedAt: DateTime.utc(2026, 12, 29, 9),
      );
      await _insertRate(
        db,
        id: 'bcv-30',
        kind: 'bcv',
        value: '230.00',
        valueDate: '2026-12-30',
        fetchedAt: DateTime.utc(2026, 12, 30, 9),
      );

      // Record on Dec 29 via the sheet: must store Dec 29 rates, NOT Dec 30.
      await tester.pumpWidget(
        _buildSheet(
          account: account,
          repo: repo,
          rates: _rates(bcv: '230.00', usdt: '295.00'),
          today: DateTime.utc(2026, 12, 30),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(RecordBalanceSheet.dateFieldKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('29'));
      await tester.pump();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(RecordBalanceSheet.amountFieldKey),
        '500,00',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save balance'));
      await tester.pumpAndSettle();

      var rows = await db.select(db.accountBalances).get();
      expect(rows, hasLength(1));
      expect(rows.single.bcvRateValue, Decimal.parse('215.00'));
      expect(rows.single.usdtRateValue, Decimal.parse('295.00'));

      // Record on Dec 20 (no rates exist on or before Dec 20): rates must be null.
      await tester.pumpWidget(
        _buildSheet(
          account: account,
          repo: repo,
          rates: _rates(bcv: null, usdt: null),
          today: DateTime.utc(2026, 12, 30),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('missing'), findsOneWidget);

      await tester.tap(find.byKey(RecordBalanceSheet.dateFieldKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20'));
      await tester.pump();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(RecordBalanceSheet.amountFieldKey),
        '100,00',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save balance'));
      await tester.pumpAndSettle();

      rows = await db.select(db.accountBalances).get();
      expect(rows, hasLength(2));
      final dec20 = rows.firstWhere((row) => row.recordedOn == '2026-12-20');
      expect(dec20.bcvRateValue, isNull);
      expect(dec20.usdtRateValue, isNull);
    },
  );

  testWidgets('negative amount is rejected in the sheet and nothing is saved', (
    tester,
  ) async {
    final repo = _FakeAccountsRepository();

    await tester.pumpWidget(_buildSheet(account: _account(), repo: repo));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(RecordBalanceSheet.amountFieldKey),
      '-10',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save balance'));
    await tester.pumpAndSettle();

    expect(find.text('Account balance cannot be negative.'), findsOneWidget);
    expect(repo.recordCalls, isEmpty);
  });

  testWidgets(
    'recording a balance for a ves account keeps ves currency and does not offer usd',
    (tester) async {
      final repo = _FakeAccountsRepository();

      await tester.pumpWidget(
        _buildSheet(
          account: _account(
            id: 'acc-ves',
            name: 'Banesco',
            kind: AccountKind.bank,
            currency: AccountCurrency.ves,
          ),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('USD'), findsNothing);
      expect(find.text('Bs'), findsOneWidget);

      await tester.enterText(
        find.byKey(RecordBalanceSheet.amountFieldKey),
        '250,00',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save balance'));
      await tester.pumpAndSettle();

      expect(repo.recordCalls, hasLength(1));
      expect(repo.recordCalls.single.currency, AccountCurrency.ves);
      expect(repo.recordCalls.single.amount, Decimal.parse('250.00'));
    },
  );

  testWidgets(
    'wrong currency error from repository is shown using domain message',
    (tester) async {
      final repo = _FakeAccountsRepository(
        onRecordBalance: (_) async =>
            throw const AccountCurrencyMismatchException(),
      );

      await tester.pumpWidget(_buildSheet(account: _account(), repo: repo));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(RecordBalanceSheet.amountFieldKey),
        '50,00',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save balance'));
      await tester.pumpAndSettle();

      expect(
        find.text('Account balance currency must match the account currency.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('renders without overflow at 360 dp width and 2.0 text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = _FakeAccountsRepository();
    await tester.pumpWidget(
      _buildSheet(
        account: _account(
          name: 'Long household bank account name',
          kind: AccountKind.bank,
          currency: AccountCurrency.ves,
        ),
        repo: repo,
        rates: _rates(bcv: '220.00', usdt: null),
        textScale: 2.0,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
