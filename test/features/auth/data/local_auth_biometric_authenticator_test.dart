import 'package:ahorra_app/features/auth/data/local_auth_biometric_authenticator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';

class _FakeLocalAuthentication extends LocalAuthentication {
  _FakeLocalAuthentication({
    this.supportsBiometrics = true,
    this.enrolled = const [BiometricType.fingerprint],
    this.authenticateResult = true,
    this.onCanCheckBiometrics,
    this.onAuthenticate,
  });

  final bool supportsBiometrics;
  final List<BiometricType> enrolled;
  final bool authenticateResult;
  final Future<bool> Function()? onCanCheckBiometrics;
  final Future<bool> Function()? onAuthenticate;

  @override
  Future<bool> get canCheckBiometrics async {
    if (onCanCheckBiometrics != null) {
      return onCanCheckBiometrics!();
    }
    return supportsBiometrics;
  }

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => enrolled;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<Object?> authMessages = const <Never>[],
    bool biometricOnly = false,
    bool sensitiveTransaction = true,
    bool persistAcrossBackgrounding = false,
  }) async {
    if (onAuthenticate != null) {
      return onAuthenticate!();
    }
    return authenticateResult;
  }
}

void main() {
  test(
    'isAvailable returns true when biometrics are supported and enrolled',
    () async {
      final authenticator = LocalAuthBiometricAuthenticator(
        _FakeLocalAuthentication(
          supportsBiometrics: true,
          enrolled: const [BiometricType.strong],
        ),
      );

      expect(await authenticator.isAvailable(), isTrue);
    },
  );

  test('isAvailable returns false when no biometrics are enrolled', () async {
    final authenticator = LocalAuthBiometricAuthenticator(
      _FakeLocalAuthentication(supportsBiometrics: true, enrolled: const []),
    );

    expect(await authenticator.isAvailable(), isFalse);
    expect(await authenticator.authenticate(), isFalse);
  });

  test(
    'isAvailable and authenticate return false on PlatformException without reporting error',
    () async {
      final reported = <FlutterErrorDetails>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previousOnError);

      final authenticator = LocalAuthBiometricAuthenticator(
        _FakeLocalAuthentication(
          onCanCheckBiometrics: () async =>
              throw PlatformException(code: 'NotAvailable'),
          onAuthenticate: () async =>
              throw PlatformException(code: 'LockedOut'),
        ),
      );

      expect(await authenticator.isAvailable(), isFalse);
      expect(await authenticator.authenticate(), isFalse);
      expect(reported, isEmpty);
    },
  );

  test(
    'authenticate returns false on LocalAuthException without reporting error',
    () async {
      final reported = <FlutterErrorDetails>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previousOnError);

      final authenticator = LocalAuthBiometricAuthenticator(
        _FakeLocalAuthentication(
          onAuthenticate: () async => throw const LocalAuthException(
            code: LocalAuthExceptionCode.userCanceled,
          ),
        ),
      );

      expect(await authenticator.authenticate(), isFalse);
      expect(reported, isEmpty);
    },
  );

  test(
    'unexpected error is reported with FlutterError.reportError and returns false',
    () async {
      final reported = <FlutterErrorDetails>[];
      final previousOnError = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previousOnError);

      final authenticator = LocalAuthBiometricAuthenticator(
        _FakeLocalAuthentication(
          onAuthenticate: () async => throw StateError('unexpected failure'),
        ),
      );

      expect(await authenticator.authenticate(), isFalse);
      expect(reported, hasLength(1));
      expect(reported.single.exception, isA<StateError>());
    },
  );

  test('authenticate returns true when local_auth succeeds', () async {
    final authenticator = LocalAuthBiometricAuthenticator(
      _FakeLocalAuthentication(authenticateResult: true),
    );

    expect(await authenticator.authenticate(), isTrue);
  });
}
