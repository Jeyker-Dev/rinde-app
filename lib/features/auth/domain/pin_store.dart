/// Persistence port for the local 4-digit unlock PIN stored securely on device.
abstract interface class PinStore {
  Future<bool> hasPin();

  Future<void> setPin(String pin);

  Future<bool> verifyPin(String pin);

  Future<void> clearPin();
}
