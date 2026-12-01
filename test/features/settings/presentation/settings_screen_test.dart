import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/features/auth/domain/auth_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_tokens.dart';
import 'package:ahorra_app/features/auth/domain/pin_store.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:ahorra_app/features/auth/presentation/create_pin_screen.dart';
import 'package:ahorra_app/features/auth/presentation/lock_providers.dart';
import 'package:ahorra_app/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakePinStore implements PinStore {
  _FakePinStore([this._pin]);

  String? _pin;

  @override
  Future<bool> hasPin() async => _pin != null;

  @override
  Future<void> setPin(String pin) async {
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

Widget _buildSettingsRouterApp(_FakePinStore pinStore) {
  final router = GoRouter(
    initialLocation: '/settings',
    routes: [
      GoRoute(
        path: '/home',
        builder: (context, state) => const Scaffold(body: Text('Home target')),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => Consumer(
          builder: (context, ref, _) {
            final hasPin = ref.watch(hasPinProvider).value ?? false;
            return SettingsScreen(
              hasPin: hasPin,
              onConfigurePin: () => context.push('/create-pin'),
            );
          },
        ),
      ),
      GoRoute(
        path: '/create-pin',
        builder: (context, state) =>
            CreatePinScreen(onFinished: () => context.go('/home')),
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
  testWidgets('row reads Create PIN without a PIN', (tester) async {
    final pinStore = _FakePinStore();
    await tester.pumpWidget(_buildSettingsRouterApp(pinStore));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Create PIN'), findsOneWidget);
    expect(find.text('Change PIN'), findsNothing);
  });

  testWidgets(
    'row reads Change PIN with a PIN and replaces stored PIN after matching repeat',
    (tester) async {
      final pinStore = _FakePinStore('1111');
      await tester.pumpWidget(_buildSettingsRouterApp(pinStore));
      await tester.pumpAndSettle();

      expect(find.text('Change PIN'), findsOneWidget);
      await tester.tap(find.text('Change PIN'));
      await tester.pumpAndSettle();

      expect(find.text('Create a 4-digit PIN'), findsOneWidget);

      // Mismatch leaves existing PIN intact and returns to step 1.
      await _enterDigits(tester, '2222');
      await tester.pumpAndSettle();
      await _enterDigits(tester, '3333');
      await tester.pumpAndSettle();

      expect(find.text("PINs don't match"), findsOneWidget);
      expect(await pinStore.verifyPin('1111'), isTrue);

      // Matching repeat replaces the stored PIN and goes to Home.
      await _enterDigits(tester, '4321');
      await tester.pumpAndSettle();
      await _enterDigits(tester, '4321');
      await tester.pumpAndSettle();

      expect(await pinStore.verifyPin('1111'), isFalse);
      expect(await pinStore.verifyPin('4321'), isTrue);
      expect(find.text('Home target'), findsOneWidget);
    },
  );

  testWidgets('renders at 360 dp with 2.0 text scale without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(2.0),
        ),
        child: MaterialApp(
          theme: AhorraTheme.light(),
          home: SettingsScreen(hasPin: true, onConfigurePin: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Change PIN'), findsOneWidget);
    final tileSize = tester.getSize(find.byType(ListTile));
    expect(tileSize.height, greaterThanOrEqualTo(48));
  });
}
