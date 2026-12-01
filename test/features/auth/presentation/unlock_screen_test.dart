import 'dart:async';

import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/auth/domain/auth_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_tokens.dart';
import 'package:ahorra_app/features/auth/domain/biometric_authenticator.dart';
import 'package:ahorra_app/features/auth/domain/pin_store.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:ahorra_app/features/auth/presentation/lock_providers.dart';
import 'package:ahorra_app/features/auth/presentation/unlock_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakePinStore implements PinStore {
  _FakePinStore({required this.expectedPin, this.verifyCompleter});

  String? expectedPin;
  Completer<bool>? verifyCompleter;
  int clearCalls = 0;

  @override
  Future<bool> hasPin() async => expectedPin != null;

  @override
  Future<void> setPin(String pin) async {
    expectedPin = pin;
  }

  @override
  Future<bool> verifyPin(String pin) async {
    if (verifyCompleter != null) {
      return verifyCompleter!.future;
    }
    return expectedPin != null && pin == expectedPin;
  }

  @override
  Future<void> clearPin() async {
    clearCalls++;
    expectedPin = null;
  }
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.pinStore);

  final _FakePinStore pinStore;
  int logoutCalls = 0;
  bool _hasTokens = true;

  @override
  Future<bool> hasTokens() async => _hasTokens;

  @override
  Future<AuthTokens> login({required String email, required String password}) =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {
    logoutCalls++;
    _hasTokens = false;
    await pinStore.clearPin();
  }
}

class _FakeBiometricAuthenticator implements BiometricAuthenticator {
  _FakeBiometricAuthenticator({
    this.available = false,
    this.authenticateResult = false,
  });

  bool available;
  bool authenticateResult;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate() async => authenticateResult;
}

class _TestUnlockApp extends ConsumerStatefulWidget {
  const _TestUnlockApp();

  @override
  ConsumerState<_TestUnlockApp> createState() => _TestUnlockAppState();
}

class _TestUnlockAppState extends ConsumerState<_TestUnlockApp> {
  late final GoRouter _router;
  final _refresh = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _router = GoRouter(
      initialLocation: '/unlock',
      refreshListenable: _refresh,
      redirect: (context, state) {
        final auth = ref.read(authStateProvider);
        final locked = ref.read(lockStateProvider).value ?? false;
        final location = state.matchedLocation;

        if (auth.value == AuthStatus.unauthenticated) {
          return location == '/login' ? null : '/login';
        }
        if (locked) {
          return location == '/unlock' ? null : '/unlock';
        }
        return location == '/unlock' ? '/home' : null;
      },
      routes: [
        GoRoute(
          path: '/unlock',
          builder: (context, state) => const UnlockScreen(),
        ),
        GoRoute(
          path: '/home',
          builder: (context, state) =>
              const Scaffold(body: Text('Home target')),
        ),
        GoRoute(
          path: '/login',
          builder: (context, state) =>
              const Scaffold(body: Text('Login target')),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _router.dispose();
    _refresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AuthStatus>>(authStateProvider, (_, _) {
      _refresh.value++;
    });
    ref.listen<AsyncValue<bool>>(lockStateProvider, (_, _) {
      _refresh.value++;
    });

    return MaterialApp.router(
      theme: AhorraTheme.light(),
      routerConfig: _router,
    );
  }
}

Widget _buildRouterTestApp({
  required _FakePinStore pinStore,
  required _FakeAuthRepository authRepository,
  BiometricAuthenticator? biometricAuthenticator,
}) {
  return ProviderScope(
    overrides: [
      pinStoreProvider.overrideWithValue(pinStore),
      authRepositoryProvider.overrideWithValue(authRepository),
      biometricAuthenticatorProvider.overrideWithValue(
        biometricAuthenticator ?? _FakeBiometricAuthenticator(),
      ),
    ],
    child: const _TestUnlockApp(),
  );
}

void main() {
  testWidgets('entering the correct 4 digits leaves the unlock screen', (
    tester,
  ) async {
    final pinStore = _FakePinStore(expectedPin: '2580');
    final authRepo = _FakeAuthRepository(pinStore);

    await tester.pumpWidget(
      _buildRouterTestApp(pinStore: pinStore, authRepository: authRepo),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);

    await tester.tap(find.text('2'));
    await tester.tap(find.text('5'));
    await tester.tap(find.text('8'));
    await tester.tap(find.text('0'));
    await tester.pumpAndSettle();

    expect(find.text('Home target'), findsOneWidget);
    expect(find.text('Welcome back'), findsNothing);
  });

  testWidgets('wrong PIN shows Wrong PIN and clears the dots', (tester) async {
    final pinStore = _FakePinStore(expectedPin: '2580');
    final authRepo = _FakeAuthRepository(pinStore);

    await tester.pumpWidget(
      _buildRouterTestApp(pinStore: pinStore, authRepository: authRepo),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('1'));
    await tester.tap(find.text('2'));
    await tester.tap(find.text('3'));
    await tester.tap(find.text('4'));
    await tester.pumpAndSettle();

    expect(find.text('Wrong PIN'), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.bySemanticsLabel('0 of 4 digits entered'), findsOneWidget);
  });

  testWidgets('backspace removes the last entered digit', (tester) async {
    final pinStore = _FakePinStore(expectedPin: '1239');
    final authRepo = _FakeAuthRepository(pinStore);

    await tester.pumpWidget(
      _buildRouterTestApp(pinStore: pinStore, authRepository: authRepo),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('1'));
    await tester.tap(find.text('2'));
    await tester.tap(find.text('4'));
    await tester.pump();
    expect(find.bySemanticsLabel('3 of 4 digits entered'), findsOneWidget);

    await tester.tap(find.byKey(UnlockScreen.backspaceKey));
    await tester.pump();
    expect(find.bySemanticsLabel('2 of 4 digits entered'), findsOneWidget);

    await tester.tap(find.text('3'));
    await tester.tap(find.text('9'));
    await tester.pumpAndSettle();

    expect(find.text('Home target'), findsOneWidget);
  });

  testWidgets('slow verification shows neutral dots without a spinner', (
    tester,
  ) async {
    final completer = Completer<bool>();
    final pinStore = _FakePinStore(
      expectedPin: '1234',
      verifyCompleter: completer,
    );
    final authRepo = _FakeAuthRepository(pinStore);

    await tester.pumpWidget(
      _buildRouterTestApp(pinStore: pinStore, authRepository: authRepo),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('1'));
    await tester.tap(find.text('2'));
    await tester.tap(find.text('3'));
    await tester.tap(find.text('4'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.bySemanticsLabel('4 of 4 digits entered'), findsOneWidget);

    completer.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Home target'), findsOneWidget);
  });

  testWidgets(
    'Sign in with username and password goes to /login without calling logout or clearing PIN',
    (tester) async {
      final pinStore = _FakePinStore(expectedPin: '2580');
      final authRepo = _FakeAuthRepository(pinStore);

      await tester.pumpWidget(
        _buildRouterTestApp(pinStore: pinStore, authRepository: authRepo),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.widgetWithText(TextButton, 'Sign in with username and password'),
      );
      await tester.pumpAndSettle();

      expect(authRepo.logoutCalls, 0);
      expect(pinStore.clearCalls, 0);
      expect(await pinStore.hasPin(), isTrue);
      expect(find.text('Login target'), findsOneWidget);
    },
  );

  testWidgets(
    'five consecutive wrong PINs show limit message and hide keypad without clearing PIN',
    (tester) async {
      final pinStore = _FakePinStore(expectedPin: '2580');
      final authRepo = _FakeAuthRepository(pinStore);

      await tester.pumpWidget(
        _buildRouterTestApp(pinStore: pinStore, authRepository: authRepo),
      );
      await tester.pumpAndSettle();

      for (var attempt = 0; attempt < 5; attempt++) {
        await tester.tap(find.text('1'));
        await tester.tap(find.text('2'));
        await tester.tap(find.text('3'));
        await tester.tap(find.text('4'));
        await tester.pumpAndSettle();
      }

      expect(
        find.text(
          'Too many attempts. Sign in with your username and password.',
        ),
        findsOneWidget,
      );
      expect(find.text('1'), findsNothing);
      expect(find.byKey(UnlockScreen.backspaceKey), findsNothing);
      expect(find.bySemanticsLabel('0 of 4 digits entered'), findsNothing);
      expect(
        find.widgetWithText(TextButton, 'Sign in with username and password'),
        findsOneWidget,
      );
      expect(pinStore.clearCalls, 0);
      expect(await pinStore.hasPin(), isTrue);
    },
  );

  testWidgets(
    'renders at 360 dp with 2.0 text scale and >= 48 dp touch targets',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final pinStore = _FakePinStore(expectedPin: '2580');
      final authRepo = _FakeAuthRepository(pinStore);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(2.0),
          ),
          child: ProviderScope(
            overrides: [
              pinStoreProvider.overrideWithValue(pinStore),
              authRepositoryProvider.overrideWithValue(authRepo),
              biometricAuthenticatorProvider.overrideWithValue(
                _FakeBiometricAuthenticator(available: false),
              ),
            ],
            child: MaterialApp(
              theme: AhorraTheme.light(),
              home: const UnlockScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(UnlockScreen.fingerprintKey), findsNothing);
      for (final digit in ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9']) {
        final size = tester.getSize(find.widgetWithText(TextButton, digit));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      final backspaceSize = tester.getSize(
        find.byKey(UnlockScreen.backspaceKey),
      );
      expect(backspaceSize.width, greaterThanOrEqualTo(48));
      expect(backspaceSize.height, greaterThanOrEqualTo(48));
    },
  );

  testWidgets(
    'renders at 360 dp with 2.0 text scale and fingerprint key present without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final pinStore = _FakePinStore(expectedPin: '2580');
      final authRepo = _FakeAuthRepository(pinStore);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(2.0),
          ),
          child: ProviderScope(
            overrides: [
              pinStoreProvider.overrideWithValue(pinStore),
              authRepositoryProvider.overrideWithValue(authRepo),
              biometricAuthenticatorProvider.overrideWithValue(
                _FakeBiometricAuthenticator(available: true),
              ),
            ],
            child: MaterialApp(
              theme: AhorraTheme.light(),
              home: const UnlockScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final fingerprintFinder = find.byKey(UnlockScreen.fingerprintKey);
      expect(fingerprintFinder, findsOneWidget);
      final fingerprintSize = tester.getSize(fingerprintFinder);
      expect(fingerprintSize.width, greaterThanOrEqualTo(48));
      expect(fingerprintSize.height, greaterThanOrEqualTo(48));
    },
  );

  testWidgets('fingerprint unlock succeeds and leaves unlock screen', (
    tester,
  ) async {
    final pinStore = _FakePinStore(expectedPin: '2580');
    final authRepo = _FakeAuthRepository(pinStore);
    final bio = _FakeBiometricAuthenticator(
      available: true,
      authenticateResult: true,
    );

    await tester.pumpWidget(
      _buildRouterTestApp(
        pinStore: pinStore,
        authRepository: authRepo,
        biometricAuthenticator: bio,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(UnlockScreen.fingerprintKey));
    await tester.pumpAndSettle();

    expect(find.text('Home target'), findsOneWidget);
  });

  testWidgets(
    'failed biometric attempts show no error and hide fingerprint key after 3 failures',
    (tester) async {
      final pinStore = _FakePinStore(expectedPin: '2580');
      final authRepo = _FakeAuthRepository(pinStore);
      final bio = _FakeBiometricAuthenticator(
        available: true,
        authenticateResult: false,
      );

      await tester.pumpWidget(
        _buildRouterTestApp(
          pinStore: pinStore,
          authRepository: authRepo,
          biometricAuthenticator: bio,
        ),
      );
      await tester.pumpAndSettle();

      for (var i = 0; i < 3; i++) {
        expect(find.byKey(UnlockScreen.fingerprintKey), findsOneWidget);
        await tester.tap(find.byKey(UnlockScreen.fingerprintKey));
        await tester.pumpAndSettle();
        expect(find.text('Wrong PIN'), findsNothing);
        expect(find.text('Welcome back'), findsOneWidget);
      }

      expect(find.byKey(UnlockScreen.fingerprintKey), findsNothing);

      await tester.tap(find.text('2'));
      await tester.tap(find.text('5'));
      await tester.tap(find.text('8'));
      await tester.tap(find.text('0'));
      await tester.pumpAndSettle();

      expect(find.text('Home target'), findsOneWidget);
    },
  );

  testWidgets(
    'locked out state renders at 360 dp with 2.0 text scale without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final pinStore = _FakePinStore(expectedPin: '2580');
      final authRepo = _FakeAuthRepository(pinStore);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(2.0),
          ),
          child: ProviderScope(
            overrides: [
              pinStoreProvider.overrideWithValue(pinStore),
              authRepositoryProvider.overrideWithValue(authRepo),
              biometricAuthenticatorProvider.overrideWithValue(
                _FakeBiometricAuthenticator(available: false),
              ),
            ],
            child: MaterialApp(
              theme: AhorraTheme.light(),
              home: const UnlockScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (var attempt = 0; attempt < 5; attempt++) {
        await tester.tap(find.text('1'));
        await tester.tap(find.text('2'));
        await tester.tap(find.text('3'));
        await tester.tap(find.text('4'));
        await tester.pumpAndSettle();
      }

      expect(tester.takeException(), isNull);
      expect(
        find.text(
          'Too many attempts. Sign in with your username and password.',
        ),
        findsOneWidget,
      );
      final fallbackSize = tester.getSize(
        find.widgetWithText(TextButton, 'Sign in with username and password'),
      );
      expect(fallbackSize.height, greaterThanOrEqualTo(48));
    },
  );
}
