import 'package:ahorra_app/features/auth/data/secure_storage_pin_store.dart';
import 'package:ahorra_app/features/auth/domain/auth_errors.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class InMemoryFlutterSecureStorage extends FlutterSecureStorage {
  InMemoryFlutterSecureStorage();

  final Map<String, String> entries = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    return entries[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      entries.remove(key);
      return;
    }
    entries[key] = value;
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    entries.remove(key);
  }
}

void main() {
  test('hasPin is false initially and true after setPin', () async {
    final storage = InMemoryFlutterSecureStorage();
    final store = SecureStoragePinStore(storage);

    expect(await store.hasPin(), isFalse);

    await store.setPin('4829');

    expect(await store.hasPin(), isTrue);
  });

  test(
    'verifyPin returns true for matching PIN and false for wrong PIN',
    () async {
      final storage = InMemoryFlutterSecureStorage();
      final store = SecureStoragePinStore(storage);

      await store.setPin('0427');

      expect(await store.verifyPin('0427'), isTrue);
      expect(await store.verifyPin('0428'), isFalse);
      expect(await store.verifyPin('9999'), isFalse);
    },
  );

  test(
    'clearPin removes stored values and makes hasPin and verifyPin false',
    () async {
      final storage = InMemoryFlutterSecureStorage();
      final store = SecureStoragePinStore(storage);

      await store.setPin('1357');
      expect(await store.hasPin(), isTrue);

      await store.clearPin();

      expect(await store.hasPin(), isFalse);
      expect(await store.verifyPin('1357'), isFalse);
      expect(storage.entries, isEmpty);
    },
  );

  test('stored values do not contain the PIN in plain text', () async {
    final storage = InMemoryFlutterSecureStorage();
    final store = SecureStoragePinStore(storage);
    const pin = '7391';

    await store.setPin(pin);

    expect(storage.entries.length, 2);
    for (final value in storage.entries.values) {
      expect(value.contains(pin), isFalse);
    }
  });

  test(
    'setPin twice with the same PIN produces different stored hashes',
    () async {
      final storage = InMemoryFlutterSecureStorage();
      final store = SecureStoragePinStore(storage);
      const pin = '2468';

      await store.setPin(pin);
      final firstEntries = Map<String, String>.from(storage.entries);

      await store.setPin(pin);
      final secondEntries = Map<String, String>.from(storage.entries);

      expect(secondEntries.keys, equals(firstEntries.keys));
      for (final key in firstEntries.keys) {
        expect(secondEntries[key], isNot(equals(firstEntries[key])));
      }
      expect(await store.verifyPin(pin), isTrue);
    },
  );

  test('setPin and verifyPin reject invalid PIN formats', () async {
    final storage = InMemoryFlutterSecureStorage();
    final store = SecureStoragePinStore(storage);

    for (final invalid in ['', '123', '12345', 'abcd']) {
      await expectLater(
        store.setPin(invalid),
        throwsA(isA<InvalidPinFormatException>()),
      );
      await expectLater(
        store.verifyPin(invalid),
        throwsA(isA<InvalidPinFormatException>()),
      );
    }
  });
}
