import 'package:ahorra_app/features/auth/domain/auth_errors.dart';

const int pinLength = 4;
final RegExp _asciiPinPattern = RegExp(r'^[0-9]{4}$');

/// Validates that [pin] consists of exactly 4 ASCII digits (`0`–`9`).
void validatePin(String pin) {
  if (pin.length != pinLength || !_asciiPinPattern.hasMatch(pin)) {
    throw const InvalidPinFormatException();
  }
}
