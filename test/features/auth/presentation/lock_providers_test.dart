import 'package:ahorra_app/features/auth/domain/auth_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_tokens.dart';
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
}
