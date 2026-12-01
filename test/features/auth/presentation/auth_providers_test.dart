import 'dart:convert';
import 'dart:typed_data';

import 'package:ahorra_app/core/network/api_config.dart';
import 'package:ahorra_app/features/auth/data/secure_storage_pin_store.dart';
import 'package:ahorra_app/features/auth/domain/auth_tokens.dart';
import 'package:ahorra_app/features/auth/domain/pin_store.dart';
import 'package:ahorra_app/features/auth/domain/token_store.dart';
import 'package:ahorra_app/features/auth/presentation/auth_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemoryTokenStore implements TokenStore {
  _InMemoryTokenStore(this._tokens);

  AuthTokens? _tokens;

  @override
  Future<AuthTokens?> read() async => _tokens;

  @override
  Future<void> save(AuthTokens tokens) async {
    _tokens = tokens;
  }

  @override
  Future<void> clear() async {
    _tokens = null;
  }
}

class _SpyPinStore implements PinStore {
  bool _hasPin = true;
  int clearCalls = 0;

  @override
  Future<bool> hasPin() async => _hasPin;

  @override
  Future<void> setPin(String pin) async {
    _hasPin = true;
  }

  @override
  Future<bool> verifyPin(String pin) async => _hasPin;

  @override
  Future<void> clearPin() async {
    clearCalls++;
    _hasPin = false;
  }
}

class _OkHttpAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(<String, dynamic>{}),
      204,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('pinStoreProvider resolves to SecureStoragePinStore', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(pinStoreProvider), isA<SecureStoragePinStore>());
  });

  test(
    'authStateProvider signOut clears wired pinStoreProvider on logout',
    () async {
      final tokenStore = _InMemoryTokenStore(
        const AuthTokens(
          accessToken: 'acc',
          refreshToken: 'ref',
          tokenType: 'bearer',
          expiresIn: 900,
        ),
      );
      final pinStore = _SpyPinStore();
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
        ..httpClientAdapter = _OkHttpAdapter();

      final container = ProviderContainer(
        overrides: [
          apiBaseUrlProvider.overrideWithValue('https://api.example.com'),
          authDioProvider.overrideWithValue(dio),
          tokenStoreProvider.overrideWithValue(tokenStore),
          pinStoreProvider.overrideWithValue(pinStore),
        ],
      );
      addTearDown(container.dispose);

      final initialStatus = await container.read(authStateProvider.future);
      expect(initialStatus, AuthStatus.authenticated);

      await container.read(authStateProvider.notifier).signOut();

      expect(pinStore.clearCalls, 1);
      expect(await pinStore.hasPin(), isFalse);
      expect(await tokenStore.read(), isNull);
      expect(
        container.read(authStateProvider).value,
        AuthStatus.unauthenticated,
      );
    },
  );
}
