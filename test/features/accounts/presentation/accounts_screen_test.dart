import 'dart:async';

import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/account_rules.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:ahorra_app/features/accounts/presentation/accounts_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _FakeAccountsRepository implements AccountsRepository {
  _FakeAccountsRepository({
    List<Account>? initialAccounts,
    Map<String, AccountBalance>? initialBalances,
    this.deferAccounts = false,
    this.deferBalances = false,
    this.accountsError,
  }) : _accounts = List.of(initialAccounts ?? const []),
       _balances = Map.of(initialBalances ?? const {});

  final List<Account> _accounts;
  final Map<String, AccountBalance> _balances;
  final bool deferAccounts;
  final bool deferBalances;
  final Object? accountsError;

  final List<({String accountId, String name})> renameCalls = [];

  final _accountsController = StreamController<List<Account>>.broadcast();
  final _balancesController =
      StreamController<Map<String, AccountBalance>>.broadcast();

  @override
  Stream<List<Account>> watchActiveAccounts() async* {
    if (accountsError != null) {
      yield* Stream<List<Account>>.error(accountsError!);
      return;
    }
    if (!deferAccounts) {
      yield List.unmodifiable(_accounts);
    }
    yield* _accountsController.stream;
  }

  @override
  Stream<Map<String, AccountBalance>> watchLatestBalances() async* {
    if (!deferBalances) {
      yield Map.unmodifiable(_balances);
    }
    yield* _balancesController.stream;
  }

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
  }) async {
    final normalized = normalizeAccountName(name);
    renameCalls.add((accountId: accountId, name: normalized));
    final index = _accounts.indexWhere((a) => a.id == accountId);
    final existing = _accounts[index];
    final updated = Account(
      id: existing.id,
      name: normalized,
      kind: existing.kind,
      currency: existing.currency,
      createdAt: existing.createdAt,
      updatedAt: DateTime.utc(2026, 12, 30, 15),
    );
    _accounts[index] = updated;
    _accountsController.add(List.unmodifiable(_accounts));
    return updated;
  }

  @override
  Future<void> deleteAccount(String accountId) => throw UnimplementedError();

  @override
  Future<AccountBalance> recordBalance({
    required String accountId,
    required Decimal amount,
    required AccountCurrency currency,
    required DateTime recordedOn,
  }) => throw UnimplementedError();

  void dispose() {
    _accountsController.close();
    _balancesController.close();
  }
}

Account _account({
  required String id,
  required String name,
  required AccountKind kind,
  required AccountCurrency currency,
}) {
  final timestamp = DateTime.utc(2026, 12, 1);
  return Account(
    id: id,
    name: name,
    kind: kind,
    currency: currency,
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
}) {
  return AccountBalance(
    id: id,
    accountId: accountId,
    amount: Decimal.parse(amount),
    currency: currency,
    recordedOn: recordedOn,
    createdAt: recordedOn,
  );
}

Widget _buildScreen({
  required _FakeAccountsRepository repo,
  VoidCallback? onCreateAccount,
  ValueChanged<Account>? onRecordBalance,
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
      home: AccountsScreen(
        repository: repo,
        onCreateAccount: onCreateAccount,
        onRecordBalance: onRecordBalance,
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  testWidgets('account with no balance shows sin registro and not zero', (
    tester,
  ) async {
    final repo = _FakeAccountsRepository(
      initialAccounts: [
        _account(
          id: 'acc-1',
          name: 'Cash USD',
          kind: AccountKind.cash,
          currency: AccountCurrency.usd,
        ),
        _account(
          id: 'acc-2',
          name: 'Banesco',
          kind: AccountKind.bank,
          currency: AccountCurrency.ves,
        ),
      ],
      initialBalances: {
        'acc-2': _balance(
          id: 'bal-1',
          accountId: 'acc-2',
          amount: '4500.50',
          currency: AccountCurrency.ves,
          recordedOn: DateTime.utc(2026, 12, 29),
        ),
      },
    );
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildScreen(repo: repo));
    await tester.pumpAndSettle();

    expect(find.text('Cash USD'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('sin registro'), findsOneWidget);
    expect(find.text('\$ 0,00'), findsNothing);
    expect(find.text('Bs 0,00'), findsNothing);
    expect(find.text('Bs\u00A00,00'), findsNothing);

    expect(find.text('Banesco'), findsOneWidget);
    expect(find.text('Bank'), findsOneWidget);
    expect(find.text('Bs\u00A04.500,50'), findsOneWidget);
    expect(find.text('29 Dec 2026'), findsOneWidget);
  });

  testWidgets(
    'tapping an account row opens rename dialog; 51 chars is rejected; valid name updates row',
    (tester) async {
      final repo = _FakeAccountsRepository(
        initialAccounts: [
          _account(
            id: 'acc-1',
            name: 'Old Wallet',
            kind: AccountKind.cash,
            currency: AccountCurrency.usd,
          ),
        ],
      );
      addTearDown(repo.dispose);

      await tester.pumpWidget(_buildScreen(repo: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Old Wallet'));
      await tester.pumpAndSettle();

      expect(find.text('Rename account'), findsOneWidget);

      await tester.enterText(
        find.byKey(AccountsScreen.renameFieldKey),
        'a' * 51,
      );
      await tester.tap(find.widgetWithText(TextButton, 'Save'));
      await tester.pumpAndSettle();

      expect(
        find.text('Account name must be between 1 and 50 characters.'),
        findsOneWidget,
      );
      expect(repo.renameCalls, isEmpty);
      expect(find.text('Rename account'), findsOneWidget);

      await tester.enterText(
        find.byKey(AccountsScreen.renameFieldKey),
        '  New Wallet  ',
      );
      await tester.tap(find.widgetWithText(TextButton, 'Save'));
      await tester.pumpAndSettle();

      expect(repo.renameCalls, hasLength(1));
      expect(repo.renameCalls.single.accountId, 'acc-1');
      expect(repo.renameCalls.single.name, 'New Wallet');
      expect(find.text('Rename account'), findsNothing);
      expect(find.text('New Wallet'), findsOneWidget);
      expect(find.text('Old Wallet'), findsNothing);
    },
  );

  testWidgets('shows loading skeleton, empty state, and short error message', (
    tester,
  ) async {
    final loadingRepo = _FakeAccountsRepository(
      deferAccounts: true,
      deferBalances: true,
    );
    addTearDown(loadingRepo.dispose);

    await tester.pumpWidget(_buildScreen(repo: loadingRepo));
    await tester.pump();

    expect(find.byKey(AccountsScreen.skeletonKey), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    final emptyRepo = _FakeAccountsRepository();
    addTearDown(emptyRepo.dispose);

    await tester.pumpWidget(_buildScreen(repo: emptyRepo));
    await tester.pumpAndSettle();

    expect(find.text("You don't have any accounts yet"), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Create account'), findsOneWidget);

    final errorRepo = _FakeAccountsRepository(
      accountsError: StateError('db failed'),
    );
    addTearDown(errorRepo.dispose);

    await tester.pumpWidget(_buildScreen(repo: errorRepo));
    await tester.pumpAndSettle();

    expect(find.text('Could not load accounts.'), findsOneWidget);
    expect(find.textContaining('db failed'), findsNothing);
  });

  testWidgets('renders without overflow at 360 dp width and 2.0 text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = _FakeAccountsRepository(
      initialAccounts: [
        _account(
          id: 'acc-1',
          name: 'Primary household checking account in bolivars',
          kind: AccountKind.bank,
          currency: AccountCurrency.ves,
        ),
        _account(
          id: 'acc-2',
          name: 'Binance USDT spot reserve',
          kind: AccountKind.binance,
          currency: AccountCurrency.usd,
        ),
      ],
      initialBalances: {
        'acc-1': _balance(
          id: 'bal-1',
          accountId: 'acc-1',
          amount: '123456.78',
          currency: AccountCurrency.ves,
          recordedOn: DateTime.utc(2026, 12, 30),
        ),
      },
    );
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildScreen(repo: repo, textScale: 2.0));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
