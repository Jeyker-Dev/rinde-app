import 'package:ahorra_app/features/auth/domain/auth_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_tokens.dart';
import 'package:ahorra_app/features/auth/domain/biometric_authenticator.dart';
import 'package:ahorra_app/features/auth/domain/lock_rules.dart';
import 'package:ahorra_app/features/auth/domain/pin_store.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:ahorra_app/features/auth/presentation/lock_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<bool> hasTokens() async => true;

  @override
  Future<AuthTokens> login({required String email, required String password}) =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}
}

class _FakePinStore implements PinStore {
  _FakePinStore({required bool hasPin}) : _hasPin = hasPin;

  final bool _hasPin;

  @override
  Future<bool> hasPin() async => _hasPin;

  @override
  Future<void> setPin(String pin) async {}

  @override
  Future<bool> verifyPin(String pin) async => false;

  @override
  Future<void> clearPin() async {}
}

class _FakeBiometricAuthenticator implements BiometricAuthenticator {
  _FakeBiometricAuthenticator({
    this.available = true,
    this.authenticateResult = true,
  });

  bool available;
  bool authenticateResult;
  int authenticateCalls = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate() async {
    authenticateCalls++;
    return authenticateResult;
  }
}

void main() {
  test('defaultAutoLockTimeout is Duration.zero', () {
    expect(defaultAutoLockTimeout, Duration.zero);
  });

  test('locks on background past the timeout', () async {
    var now = DateTime.utc(2026, 11, 30, 12, 0, 0);
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        pinStoreProvider.overrideWithValue(_FakePinStore(hasPin: true)),
        authClockProvider.overrideWithValue(() => now),
        autoLockTimeoutProvider.overrideWithValue(const Duration(seconds: 30)),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authStateProvider.future);
    expect(await container.read(lockStateProvider.future), isTrue);

    container.read(lockStateProvider.notifier).unlock();
    expect(container.read(lockStateProvider).value, isFalse);

    container.read(lockStateProvider.notifier).onAppBackgrounded();
    now = now.add(const Duration(seconds: 30));
    await container.read(lockStateProvider.notifier).onAppResumed();

    expect(container.read(lockStateProvider).value, isTrue);
  });

  test('does not lock before the timeout elapses', () async {
    var now = DateTime.utc(2026, 11, 30, 12, 0, 0);
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        pinStoreProvider.overrideWithValue(_FakePinStore(hasPin: true)),
        authClockProvider.overrideWithValue(() => now),
        autoLockTimeoutProvider.overrideWithValue(const Duration(seconds: 30)),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authStateProvider.future);
    await container.read(lockStateProvider.future);
    container.read(lockStateProvider.notifier).unlock();

    container.read(lockStateProvider.notifier).onAppBackgrounded();
    now = now.add(const Duration(seconds: 29));
    await container.read(lockStateProvider.notifier).onAppResumed();

    expect(container.read(lockStateProvider).value, isFalse);
  });

  test('locks immediately when the timeout is zero', () async {
    final now = DateTime.utc(2026, 11, 30, 12, 0, 0);
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        pinStoreProvider.overrideWithValue(_FakePinStore(hasPin: true)),
        authClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authStateProvider.future);
    await container.read(lockStateProvider.future);
    container.read(lockStateProvider.notifier).unlock();

    container.read(lockStateProvider.notifier).onAppBackgrounded();
    await container.read(lockStateProvider.notifier).onAppResumed();

    expect(container.read(lockStateProvider).value, isTrue);
  });

  test('does not lock when no PIN exists', () async {
    var now = DateTime.utc(2026, 11, 30, 12, 0, 0);
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        pinStoreProvider.overrideWithValue(_FakePinStore(hasPin: false)),
        authClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authStateProvider.future);
    expect(await container.read(lockStateProvider.future), isFalse);

    container.read(lockStateProvider.notifier).onAppBackgrounded();
    now = now.add(const Duration(minutes: 5));
    await container.read(lockStateProvider.notifier).onAppResumed();

    expect(container.read(lockStateProvider).value, isFalse);
  });

  test(
    'biometricUnlockAvailableProvider reflects biometric availability',
    () async {
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          pinStoreProvider.overrideWithValue(_FakePinStore(hasPin: true)),
          biometricAuthenticatorProvider.overrideWithValue(
            _FakeBiometricAuthenticator(available: false),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(
        await container.read(biometricUnlockAvailableProvider.future),
        isFalse,
      );

      final availableContainer = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          pinStoreProvider.overrideWithValue(_FakePinStore(hasPin: true)),
          biometricAuthenticatorProvider.overrideWithValue(
            _FakeBiometricAuthenticator(available: true),
          ),
        ],
      );
      addTearDown(availableContainer.dispose);

      expect(
        await availableContainer.read(biometricUnlockAvailableProvider.future),
        isTrue,
      );
    },
  );

  test(
    'unlockWithBiometrics unlocks on success and stays locked on failure',
    () async {
      final bio = _FakeBiometricAuthenticator(
        available: true,
        authenticateResult: false,
      );
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          pinStoreProvider.overrideWithValue(_FakePinStore(hasPin: true)),
          biometricAuthenticatorProvider.overrideWithValue(bio),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authStateProvider.future);
      expect(await container.read(lockStateProvider.future), isTrue);

      expect(
        await container.read(lockStateProvider.notifier).unlockWithBiometrics(),
        isFalse,
      );
      expect(container.read(lockStateProvider).value, isTrue);

      bio.authenticateResult = true;
      expect(
        await container.read(lockStateProvider.notifier).unlockWithBiometrics(),
        isTrue,
      );
      expect(container.read(lockStateProvider).value, isFalse);
    },
  );

  test(
    'three consecutive biometric failures hide biometric unlock until PIN unlock',
    () async {
      final bio = _FakeBiometricAuthenticator(
        available: true,
        authenticateResult: false,
      );
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          pinStoreProvider.overrideWithValue(_FakePinStore(hasPin: true)),
          biometricAuthenticatorProvider.overrideWithValue(bio),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authStateProvider.future);
      await container.read(lockStateProvider.future);

      expect(
        await container.read(biometricUnlockAvailableProvider.future),
        isTrue,
      );

      await container.read(lockStateProvider.notifier).unlockWithBiometrics();
      expect(
        await container.read(biometricUnlockAvailableProvider.future),
        isTrue,
      );

      await container.read(lockStateProvider.notifier).unlockWithBiometrics();
      expect(
        await container.read(biometricUnlockAvailableProvider.future),
        isTrue,
      );

      await container.read(lockStateProvider.notifier).unlockWithBiometrics();
      expect(
        await container.read(biometricUnlockAvailableProvider.future),
        isFalse,
      );

      // Extra call while hidden does not invoke authenticator again.
      expect(
        await container.read(lockStateProvider.notifier).unlockWithBiometrics(),
        isFalse,
      );
      expect(bio.authenticateCalls, 3);

      // Unlocking with the PIN resets the failure counter for future locks.
      container.read(lockStateProvider.notifier).unlock();
      expect(
        await container.read(biometricUnlockAvailableProvider.future),
        isTrue,
      );
    },
  );

  test(
    'maxWrongPinAttempts is 5 and five wrong PINs lock out until password login',
    () async {
      expect(maxWrongPinAttempts, 5);
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          pinStoreProvider.overrideWithValue(_FakePinStore(hasPin: true)),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authStateProvider.future);
      expect(await container.read(lockStateProvider.future), isTrue);

      for (var i = 0; i < 5; i++) {
        expect(
          await container
              .read(lockStateProvider.notifier)
              .unlockWithPin('9999'),
          isFalse,
        );
        expect(container.read(wrongPinAttemptsProvider), i + 1);
      }

      expect(container.read(wrongPinAttemptsProvider), 5);
      expect(container.read(lockStateProvider).value, isTrue);

      container.read(authStateProvider.notifier).requestPasswordLogin();
      expect(container.read(wrongPinAttemptsProvider), 0);
    },
  );
}
