/// Port for local biometric authentication (for example, fingerprint unlock).
abstract interface class BiometricAuthenticator {
  Future<bool> isAvailable();

  Future<bool> authenticate();
}
