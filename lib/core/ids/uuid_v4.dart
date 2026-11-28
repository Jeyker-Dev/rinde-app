import 'dart:math';

const _uuidByteLength = 16;
const _versionByteIndex = 6;
const _variantByteIndex = 8;
const _versionMask = 0x0f;
const _versionV4Bits = 0x40;
const _variantMask = 0x3f;
const _variantRfc4122Bits = 0x80;
const _hexRadix = 16;

final Random _secureRandom = Random.secure();

/// Generates an RFC 4122 version 4 UUID using [Random.secure].
String newUuidV4() {
  final bytes = List<int>.generate(
    _uuidByteLength,
    (_) => _secureRandom.nextInt(256),
    growable: false,
  );
  bytes[_versionByteIndex] =
      (bytes[_versionByteIndex] & _versionMask) | _versionV4Bits;
  bytes[_variantByteIndex] =
      (bytes[_variantByteIndex] & _variantMask) | _variantRfc4122Bits;

  return '${_hexRange(bytes, 0, 4)}-'
      '${_hexRange(bytes, 4, 6)}-'
      '${_hexRange(bytes, 6, 8)}-'
      '${_hexRange(bytes, 8, 10)}-'
      '${_hexRange(bytes, 10, 16)}';
}

String _hexRange(List<int> bytes, int start, int end) {
  final buffer = StringBuffer();
  for (var i = start; i < end; i++) {
    buffer.write(bytes[i].toRadixString(_hexRadix).padLeft(2, '0'));
  }
  return buffer.toString();
}
