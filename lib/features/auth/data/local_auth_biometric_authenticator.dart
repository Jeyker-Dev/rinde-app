import 'package:ahorra_app/features/auth/domain/biometric_authenticator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

const _unlockLocalizedReason = 'Unlock Rinde with your fingerprint';

/// [BiometricAuthenticator] backed by `local_auth`'s [LocalAuthentication].
class LocalAuthBiometricAuthenticator implements BiometricAuthenticator {
  LocalAuthBiometricAuthenticator([LocalAuthentication? localAuth])
    : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  @override
  Future<bool> isAvailable() async {
    try {
      final supported = await _localAuth.canCheckBiometrics;
      if (!supported) {
        return false;
      }
      final enrolled = await _localAuth.getAvailableBiometrics();
      return enrolled.isNotEmpty;
    } on PlatformException {
      return false;
    } on LocalAuthException {
      return false;
    } on MissingPluginException {
      return false;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'local auth availability',
        ),
      );
      return false;
    }
  }

  @override
  Future<bool> authenticate() async {
    if (!await isAvailable()) {
      return false;
    }

    try {
      return await _localAuth.authenticate(
        localizedReason: _unlockLocalizedReason,
        biometricOnly: true,
      );
    } on PlatformException {
      return false;
    } on LocalAuthException {
      return false;
    } on MissingPluginException {
      return false;
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'local auth authenticate',
        ),
      );
      return false;
    }
  }
}
