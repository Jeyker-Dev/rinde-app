import 'package:ahorra_app/features/auth/domain/auth_errors.dart';
import 'package:ahorra_app/features/auth/domain/pin_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accepts any 4 ASCII digits from 0000 to 9999', () {
    expect(() => validatePin('0000'), returnsNormally);
    expect(() => validatePin('1234'), returnsNormally);
    expect(() => validatePin('9999'), returnsNormally);
  });

  test('rejects empty PIN with InvalidPinFormatException', () {
    expect(() => validatePin(''), throwsA(isA<InvalidPinFormatException>()));
  });

  test('rejects short PINs with InvalidPinFormatException', () {
    for (final pin in ['1', '12', '123']) {
      expect(() => validatePin(pin), throwsA(isA<InvalidPinFormatException>()));
    }
  });

  test('rejects long PINs with InvalidPinFormatException', () {
    for (final pin in ['12345', '123456']) {
      expect(() => validatePin(pin), throwsA(isA<InvalidPinFormatException>()));
    }
  });

  test(
    'rejects non-digit characters and whitespace with InvalidPinFormatException',
    () {
      for (final pin in [
        'abcd',
        '12a4',
        '12 4',
        ' 123',
        '1234\n',
        '12-4',
        '١٢٣٤',
      ]) {
        expect(
          () => validatePin(pin),
          throwsA(isA<InvalidPinFormatException>()),
        );
      }
    },
  );
}
