import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/features/home/presentation/available_balance_card.dart';
import 'package:ahorra_app/features/home/presentation/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'HomeScreen displays RateChip, stale warning banner, triggers callbacks, and hides account menu',
    (tester) async {
      var openRatesCalled = false;
      var openSettingsCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AhorraTheme.dark(),
          home: HomeScreen(
            rates: const HomeRatesSummary(
              bcvText: '220,00',
              usdtText: '300,00',
              ageText: '14 h ago',
              isStale: true,
              isOfflineFallback: false,
            ),
            onOpenRates: () => openRatesCalled = true,
            onOpenSettings: () => openSettingsCalled = true,
            onRefreshRates: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel(
          'Exchange rates: BCV 220,00, USDT/Bs 300,00, 14 h ago. Open rate history.',
        ),
        findsOneWidget,
      );
      expect(find.text('Outdated rate · last: 14 h ago'), findsOneWidget);
      expect(find.byType(AvailableBalanceCard), findsNothing);
      expect(find.text('Disponible'), findsNothing);
      expect(find.byTooltip('Account menu'), findsNothing);
      expect(find.text('Sign out'), findsNothing);
      expect(
        find.byWidgetPredicate((widget) => widget is PopupMenuButton),
        findsNothing,
      );

      await tester.tap(
        find.bySemanticsLabel(
          'Exchange rates: BCV 220,00, USDT/Bs 300,00, 14 h ago. Open rate history.',
        ),
      );
      expect(openRatesCalled, isTrue);

      await tester.tap(find.byTooltip('Settings'));
      expect(openSettingsCalled, isTrue);
    },
  );

  testWidgets(
    'HomeScreen shows AvailableBalanceCard under RateChip and triggers onOpenAccounts',
    (tester) async {
      var openAccountsCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AhorraTheme.light(),
          home: HomeScreen(
            rates: const HomeRatesSummary(
              bcvText: '220,00',
              usdtText: '300,00',
              ageText: '1 h ago',
              isStale: false,
              isOfflineFallback: false,
            ),
            availableBalance: const HomeAvailableSummary(
              usdText: '110,00',
              bcvBsText: '24.200,00',
              usdtBsText: '32.200,00',
              accountsWithoutBalanceCount: 0,
              activeAccountsCount: 2,
              isEmpty: false,
            ),
            onOpenRates: () {},
            onOpenAccounts: () => openAccountsCalled = true,
            onOpenSettings: () {},
            onRefreshRates: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AvailableBalanceCard), findsOneWidget);
      expect(find.text('Disponible'), findsOneWidget);
      expect(find.text(keepTogether('\$ 110,00')), findsOneWidget);

      await tester.tap(find.byType(AvailableBalanceCard));
      expect(openAccountsCalled, isTrue);
    },
  );
}
