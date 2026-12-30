import 'dart:async';

import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/accounts/domain/account.dart';
import 'package:ahorra_app/features/accounts/domain/account_balance.dart';
import 'package:ahorra_app/features/accounts/domain/account_rules.dart';
import 'package:ahorra_app/features/accounts/domain/accounts_repository.dart';
import 'package:ahorra_app/features/accounts/presentation/accounts_screen.dart';
import 'package:ahorra_app/features/accounts/presentation/create_account_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

typedef _CreateAccountCall = ({
  String name,
  AccountKind kind,
  AccountCurrency currency,
});

class _FakeAccountsRepository implements AccountsRepository {
  final List<_CreateAccountCall> createCalls = [];
  final List<Account> _accounts = [];
  final _accountsController = StreamController<List<Account>>.broadcast();

  @override
  Stream<List<Account>> watchActiveAccounts() async* {
    yield List.unmodifiable(_accounts);
    yield* _accountsController.stream;
  }

  @override
  Stream<Map<String, AccountBalance>> watchLatestBalances() =>
      Stream.value(const {});

  @override
  Future<Account> createAccount({
    required String name,
    required AccountKind kind,
    required AccountCurrency currency,
  }) async {
    final normalized = normalizeAccountName(name);
    final call = (name: normalized, kind: kind, currency: currency);
    createCalls.add(call);
    final now = DateTime.utc(2026, 12, 30);
    final created = Account(
      id: 'acc-${_accounts.length + 1}',
      name: normalized,
      kind: kind,
      currency: currency,
      createdAt: now,
      updatedAt: now,
    );
    _accounts.add(created);
    _accountsController.add(List.unmodifiable(_accounts));
    return created;
  }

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
  }) => throw UnimplementedError();

  void dispose() {
    _accountsController.close();
  }
}

Widget _buildScreen({
  required AccountsRepository repo,
  VoidCallback? onSaved,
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
      home: CreateAccountScreen(repository: repo, onSaved: onSaved ?? () {}),
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_VE');
  });

  testWidgets(
    'creating an account with an empty name or 51 characters shows error and writes nothing',
    (tester) async {
      final repo = _FakeAccountsRepository();
      addTearDown(repo.dispose);

      await tester.pumpWidget(_buildScreen(repo: repo));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save account'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save account'));
      await tester.pumpAndSettle();

      expect(
        find.text('Account name must be between 1 and 50 characters.'),
        findsOneWidget,
      );
      expect(repo.createCalls, isEmpty);

      await tester.ensureVisible(find.byKey(CreateAccountScreen.nameFieldKey));
      await tester.enterText(
        find.byKey(CreateAccountScreen.nameFieldKey),
        'n' * 51,
      );
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save account'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save account'));
      await tester.pumpAndSettle();

      expect(
        find.text('Account name must be between 1 and 50 characters.'),
        findsOneWidget,
      );
      expect(repo.createCalls, isEmpty);
    },
  );

  testWidgets(
    'creating an account with valid name, kind, and currency closes the screen and shows it in the list',
    (tester) async {
      final repo = _FakeAccountsRepository();
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AhorraTheme.light(),
            home: Builder(
              builder: (context) => AccountsScreen(
                repository: repo,
                onCreateAccount: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (routeContext) => CreateAccountScreen(
                        repository: repo,
                        onSaved: () => Navigator.of(routeContext).pop(),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(CreateAccountScreen.nameFieldKey),
        '  Binance Main  ',
      );
      await tester.tap(find.byKey(CreateAccountScreen.binanceOptionKey));
      await tester.tap(find.byKey(CreateAccountScreen.vesOptionKey));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save account'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save account'));
      await tester.pumpAndSettle();

      expect(repo.createCalls, hasLength(1));
      expect(repo.createCalls.single.name, 'Binance Main');
      expect(repo.createCalls.single.kind, AccountKind.binance);
      expect(repo.createCalls.single.currency, AccountCurrency.ves);

      expect(find.byType(CreateAccountScreen), findsNothing);
      expect(find.text('Binance Main'), findsOneWidget);
      expect(find.text('Binance'), findsOneWidget);
      expect(find.text('sin registro'), findsOneWidget);
    },
  );

  testWidgets('renders without overflow at 360 dp width and 2.0 text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = _FakeAccountsRepository();
    addTearDown(repo.dispose);

    await tester.pumpWidget(_buildScreen(repo: repo, textScale: 2.0));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
