import 'dart:async';

import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/auth/domain/auth_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_tokens.dart';
import 'package:ahorra_app/features/auth/domain/pin_store.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:ahorra_app/features/auth/presentation/create_pin_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakePinStore implements PinStore {
  _FakePinStore({this.setPinCompleter});

  final Completer<void>? setPinCompleter;
  final List<String> savedPins = [];
  String? _pin;

  @override
  Future<bool> hasPin() async => _pin != null;

  @override
  Future<void> setPin(String pin) async {
    savedPins.add(pin);
    if (setPinCompleter != null) {
      await setPinCompleter!.future;
    }
    _pin = pin;
  }

  @override
  Future<bool> verifyPin(String pin) async => _pin != null && pin == _pin;

  @override
  Future<void> clearPin() async {
    _pin = null;
  }
}

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<bool> hasTokens() async => true;

  @override
  Future<AuthTokens> login({required String email, required String password}) =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}
}

Widget _buildCreatePinRouterApp({required _FakePinStore pinStore}) {
  final router = GoRouter(
    initialLocation: '/create-pin',
    routes: [
      GoRoute(
        path: '/create-pin',
        builder: (context, state) => CreatePinScreen(
          onFinished: () => context.go('/home'),
          onSkip: () => context.go('/home'),
        ),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const Scaffold(body: Text('Home target')),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      pinStoreProvider.overrideWithValue(pinStore),
      authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
    ],
    child: MaterialApp.router(theme: AhorraTheme.light(), routerConfig: router),
  );
}

Future<void> _enterDigits(WidgetTester tester, String digits) async {
  for (final digit in digits.split('')) {
    await tester.tap(find.text(digit));
    await tester.pump();
  }
}

void main() {
  testWidgets(
    'mismatched repeat shows PINs do not match and returns to step 1',
    (tester) async {
      final pinStore = _FakePinStore();
      await tester.pumpWidget(_buildCreatePinRouterApp(pinStore: pinStore));
      await tester.pumpAndSettle();

      expect(find.text('Create a 4-digit PIN'), findsOneWidget);

      await _enterDigits(tester, '1234');
      await tester.pumpAndSettle();

      expect(find.text('Repeat the PIN'), findsOneWidget);

      await _enterDigits(tester, '5678');
      await tester.pumpAndSettle();

      expect(find.text("PINs don't match"), findsOneWidget);
      expect(find.text('Create a 4-digit PIN'), findsOneWidget);
      expect(find.bySemanticsLabel('0 of 4 digits entered'), findsOneWidget);
      expect(pinStore.savedPins, isEmpty);
    },
  );

  testWidgets(
    'matching PIN calls setPin once with exact 4 digits and goes to Home',
    (tester) async {
      final pinStore = _FakePinStore();
      await tester.pumpWidget(_buildCreatePinRouterApp(pinStore: pinStore));
      await tester.pumpAndSettle();

      await _enterDigits(tester, '2580');
      await tester.pumpAndSettle();
      expect(find.text('Repeat the PIN'), findsOneWidget);

      await _enterDigits(tester, '2580');
      await tester.pumpAndSettle();

      expect(pinStore.savedPins, ['2580']);
      expect(find.text('Home target'), findsOneWidget);
    },
  );

  testWidgets('Skip for now does not call setPin and goes to Home', (
    tester,
  ) async {
    final pinStore = _FakePinStore();
    await tester.pumpWidget(_buildCreatePinRouterApp(pinStore: pinStore));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Skip for now'));
    await tester.pumpAndSettle();

    expect(pinStore.savedPins, isEmpty);
    expect(await pinStore.hasPin(), isFalse);
    expect(find.text('Home target'), findsOneWidget);
  });

  testWidgets('slow setPin shows neutral dots with no spinner', (tester) async {
    final completer = Completer<void>();
    final pinStore = _FakePinStore(setPinCompleter: completer);

    await tester.pumpWidget(_buildCreatePinRouterApp(pinStore: pinStore));
    await tester.pumpAndSettle();

    await _enterDigits(tester, '1357');
    await tester.pumpAndSettle();
    await _enterDigits(tester, '1357');

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.bySemanticsLabel('4 of 4 digits entered'), findsOneWidget);

    completer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Home target'), findsOneWidget);
  });

  testWidgets('renders at 360 dp with 2.0 text scale without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final pinStore = _FakePinStore();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(2.0),
        ),
        child: ProviderScope(
          overrides: [
            pinStoreProvider.overrideWithValue(pinStore),
            authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          ],
          child: MaterialApp(
            theme: AhorraTheme.light(),
            home: CreatePinScreen(onFinished: () {}, onSkip: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    for (final digit in ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9']) {
      final size = tester.getSize(find.widgetWithText(TextButton, digit));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
    final skipSize = tester.getSize(
      find.widgetWithText(TextButton, 'Skip for now'),
    );
    expect(skipSize.height, greaterThanOrEqualTo(48));
  });

  testWidgets('without onSkip hides Skip for now and shows 48 dp back button', (
    tester,
  ) async {
    final pinStore = _FakePinStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pinStoreProvider.overrideWithValue(pinStore),
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        ],
        child: MaterialApp(
          theme: AhorraTheme.light(),
          home: CreatePinScreen(onFinished: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Skip for now'), findsNothing);
    final backButton = find.byTooltip('Back');
    expect(backButton, findsOneWidget);
    final backSize = tester.getSize(backButton);
    expect(backSize.width, greaterThanOrEqualTo(48));
    expect(backSize.height, greaterThanOrEqualTo(48));
  });

  testWidgets(
    'with onSkip shows Skip for now and calls onSkip without saving',
    (tester) async {
      final pinStore = _FakePinStore();
      var skipCalls = 0;
      var finishedCalls = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            pinStoreProvider.overrideWithValue(pinStore),
            authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          ],
          child: MaterialApp(
            theme: AhorraTheme.light(),
            home: CreatePinScreen(
              onFinished: () => finishedCalls++,
              onSkip: () => skipCalls++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Back'), findsNothing);
      final skipButton = find.widgetWithText(TextButton, 'Skip for now');
      expect(skipButton, findsOneWidget);

      await tester.tap(skipButton);
      await tester.pumpAndSettle();

      expect(skipCalls, 1);
      expect(finishedCalls, 0);
      expect(pinStore.savedPins, isEmpty);
    },
  );

  testWidgets(
    'without onSkip renders at 360 dp with 2.0 text scale without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final pinStore = _FakePinStore();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(2.0),
          ),
          child: ProviderScope(
            overrides: [
              pinStoreProvider.overrideWithValue(pinStore),
              authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
            ],
            child: MaterialApp(
              theme: AhorraTheme.light(),
              home: CreatePinScreen(onFinished: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final backSize = tester.getSize(find.byTooltip('Back'));
      expect(backSize.width, greaterThanOrEqualTo(48));
      expect(backSize.height, greaterThanOrEqualTo(48));
    },
  );
}
