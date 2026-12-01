import 'package:ahorra_app/features/auth/data/auth_session_delegate.dart';
import 'package:ahorra_app/features/auth/data/remote_auth_repository.dart';
import 'package:ahorra_app/features/auth/domain/auth_tokens.dart';
import 'package:ahorra_app/features/auth/domain/pin_store.dart';
import 'package:ahorra_app/features/auth/domain/token_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemoryTokenStore implements TokenStore {
  _InMemoryTokenStore(this._tokens);

  AuthTokens? _tokens;
  int clearCalls = 0;

  @override
  Future<AuthTokens?> read() async => _tokens;

  @override
  Future<void> save(AuthTokens tokens) async {
    _tokens = tokens;
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    _tokens = null;
  }
}

class _SpyPinStore implements PinStore {
  _SpyPinStore(this._hasPin);

  bool _hasPin;
  int clearCalls = 0;

  @override
  Future<bool> hasPin() async => _hasPin;

  @override
  Future<void> setPin(String pin) async {
    _hasPin = true;
  }

  @override
  Future<bool> verifyPin(String pin) async => _hasPin && pin == '2580';

  @override
  Future<void> clearPin() async {
    clearCalls++;
    _hasPin = false;
  }
}

void main() {
  test('onSessionExpired clears tokens but leaves stored PIN intact', () async {
    final tokenStore = _InMemoryTokenStore(
      const AuthTokens(
        accessToken: 'acc',
        refreshToken: 'ref',
        tokenType: 'bearer',
        expiresIn: 900,
      ),
    );
    final pinStore = _SpyPinStore(true);
    final authRepository = RemoteAuthRepository(
      dio: Dio(BaseOptions(baseUrl: 'https://api.example.com')),
      tokenStore: tokenStore,
      pinStore: pinStore,
    );
    var expiredCallbackCalls = 0;
    final delegate = AuthSessionDelegate(
      tokenStore: tokenStore,
      authRepository: authRepository,
      onExpired: () async {
        expiredCallbackCalls++;
      },
    );

    await delegate.onSessionExpired();

    expect(tokenStore.clearCalls, 1);
    expect(await tokenStore.read(), isNull);
    expect(expiredCallbackCalls, 1);
    expect(pinStore.clearCalls, 0);
    expect(await pinStore.hasPin(), isTrue);
  });
}
