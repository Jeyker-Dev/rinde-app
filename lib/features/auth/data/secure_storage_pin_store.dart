import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:ahorra_app/features/auth/domain/pin_rules.dart';
import 'package:ahorra_app/features/auth/domain/pin_store.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _pinSaltKey = 'ahorra_pin_salt';
const _pinHashKey = 'ahorra_pin_hash';
const _saltByteLength = 16;
const _hashBitLength = 256;
const _pbkdf2Iterations = 100000;

/// Persists a salted PBKDF2-HMAC-SHA256 hash of the unlock PIN in [FlutterSecureStorage].
class SecureStoragePinStore implements PinStore {
  SecureStoragePinStore([FlutterSecureStorage? storage, Random? random])
    : _storage = storage ?? const FlutterSecureStorage(),
      _random = random ?? Random.secure(),
      _pbkdf2 = Pbkdf2.hmacSha256(
        iterations: _pbkdf2Iterations,
        bits: _hashBitLength,
      );

  final FlutterSecureStorage _storage;
  final Random _random;
  final Pbkdf2 _pbkdf2;

  @override
  Future<bool> hasPin() async {
    final values = await Future.wait([
      _storage.read(key: _pinSaltKey),
      _storage.read(key: _pinHashKey),
    ]);
    final salt = values[0];
    final hash = values[1];
    return salt != null && salt.isNotEmpty && hash != null && hash.isNotEmpty;
  }

  @override
  Future<void> setPin(String pin) async {
    validatePin(pin);
    final salt = _generateSalt();
    final hash = await _deriveHash(pin: pin, salt: salt);
    await Future.wait([
      _storage.write(key: _pinSaltKey, value: base64Encode(salt)),
      _storage.write(key: _pinHashKey, value: base64Encode(hash)),
    ]);
  }

  @override
  Future<bool> verifyPin(String pin) async {
    validatePin(pin);
    final values = await Future.wait([
      _storage.read(key: _pinSaltKey),
      _storage.read(key: _pinHashKey),
    ]);
    final encodedSalt = values[0];
    final encodedHash = values[1];
    if (encodedSalt == null ||
        encodedSalt.isEmpty ||
        encodedHash == null ||
        encodedHash.isEmpty) {
      return false;
    }

    final salt = base64Decode(encodedSalt);
    final expectedHash = base64Decode(encodedHash);
    final candidateHash = await _deriveHash(pin: pin, salt: salt);
    return _constantTimeEquals(expectedHash, candidateHash);
  }

  @override
  Future<void> clearPin() async {
    await Future.wait([
      _storage.delete(key: _pinSaltKey),
      _storage.delete(key: _pinHashKey),
    ]);
  }

  List<int> _generateSalt() {
    return Uint8List.fromList(
      List<int>.generate(_saltByteLength, (_) => _random.nextInt(256)),
    );
  }

  Future<List<int>> _deriveHash({
    required String pin,
    required List<int> salt,
  }) async {
    final secretKey = await _pbkdf2.deriveKeyFromPassword(
      password: pin,
      nonce: salt,
    );
    return secretKey.extractBytes();
  }

  bool _constantTimeEquals(List<int> expected, List<int> actual) {
    if (expected.length != actual.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < expected.length; i++) {
      diff |= expected[i] ^ actual[i];
    }
    return diff == 0;
  }
}
