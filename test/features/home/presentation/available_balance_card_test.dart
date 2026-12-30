import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/features/home/presentation/available_balance_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {ThemeData? theme}) {
  return MaterialApp(
    theme: theme ?? AhorraTheme.light(),
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  );
}

void main() {
  testWidgets(
    'shows empty state with a button that opens accounts when there are no active accounts',
    (tester) async {
      var opened = 0;

      await tester.pumpWidget(
        _wrap(
          AvailableBalanceCard(
            summary: const HomeAvailableSummary(
              usdText: '—',
              bcvBsText: '—',
              usdtBsText: '—',
              accountsWithoutBalanceCount: 0,
              activeAccountsCount: 0,
              isEmpty: true,
            ),
            onTap: () => opened++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Disponible'), findsOneWidget);
      expect(find.text("You don't have any accounts yet."), findsOneWidget);

      final button = find.widgetWithText(FilledButton, 'Go to accounts');
      expect(button, findsOneWidget);

      await tester.tap(button);
      expect(opened, 1);
    },
  );

  testWidgets(
    'shows USD total and both BCV and USDT Bs lines when summary has totals',
    (tester) async {
      var opened = 0;

      await tester.pumpWidget(
        _wrap(
          AvailableBalanceCard(
            summary: const HomeAvailableSummary(
              usdText: '110,00',
              bcvBsText: '24.200,00',
              usdtBsText: '32.200,00',
              accountsWithoutBalanceCount: 0,
              activeAccountsCount: 2,
              isEmpty: false,
            ),
            onTap: () => opened++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Disponible'), findsOneWidget);
      expect(find.text(keepTogether('\$ 110,00')), findsOneWidget);
      expect(find.text('BCV'), findsOneWidget);
      expect(find.text(keepTogether('Bs 24.200,00')), findsOneWidget);
      expect(find.text('USDT'), findsOneWidget);
      expect(find.text(keepTogether('Bs 32.200,00')), findsOneWidget);
      expect(find.textContaining('sin registro'), findsNothing);

      await tester.tap(find.byType(AvailableBalanceCard));
      expect(opened, 1);
    },
  );

  testWidgets(
    'shows sin registro count note when one or more accounts have no balance',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          AvailableBalanceCard(
            summary: const HomeAvailableSummary(
              usdText: '100,00',
              bcvBsText: '22.000,00',
              usdtBsText: '30.000,00',
              accountsWithoutBalanceCount: 1,
              activeAccountsCount: 2,
              isEmpty: false,
            ),
            onTap: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 account sin registro'), findsOneWidget);
      expect(find.text(keepTogether('\$ 100,00')), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          AvailableBalanceCard(
            summary: const HomeAvailableSummary(
              usdText: '100,00',
              bcvBsText: '22.000,00',
              usdtBsText: '30.000,00',
              accountsWithoutBalanceCount: 2,
              activeAccountsCount: 3,
              isEmpty: false,
            ),
            onTap: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 accounts sin registro'), findsOneWidget);
    },
  );

  testWidgets(
    'shows dash for missing USDT Bs line while keeping BCV line visible',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          AvailableBalanceCard(
            summary: const HomeAvailableSummary(
              usdText: '110,00',
              bcvBsText: '24.200,00',
              usdtBsText: '—',
              accountsWithoutBalanceCount: 0,
              activeAccountsCount: 2,
              isEmpty: false,
            ),
            onTap: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(keepTogether('\$ 110,00')), findsOneWidget);
      expect(find.text(keepTogether('Bs 24.200,00')), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('Bs 0,00'), findsNothing);
    },
  );

  testWidgets(
    'renders without overflow at 200 percent text scale in dark mode',
    (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 800),
            textScaler: TextScaler.linear(2.0),
          ),
          child: _wrap(
            AvailableBalanceCard(
              summary: const HomeAvailableSummary(
                usdText: '12.345,67',
                bcvBsText: '2.716.047,40',
                usdtBsText: '3.703.701,00',
                accountsWithoutBalanceCount: 2,
                activeAccountsCount: 4,
                isEmpty: false,
              ),
              onTap: () {},
            ),
            theme: AhorraTheme.dark(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Disponible'), findsOneWidget);
    },
  );
}
