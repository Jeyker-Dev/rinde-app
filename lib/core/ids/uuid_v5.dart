import 'dart:convert';
import 'dart:typed_data';

const _uuidByteLength = 16;
const _versionByteIndex = 6;
const _variantByteIndex = 8;
const _versionMask = 0x0f;
const _versionV5Bits = 0x50;
const _variantMask = 0x3f;
const _variantRfc4122Bits = 0x80;
const _hexRadix = 16;
const _mask32 = 0xffffffff;

/// Generates a deterministic RFC 4122 version 5 UUID from [namespaceUuid] and [name].
String uuidV5(String namespaceUuid, String name) {
  final namespaceBytes = _parseUuidBytes(namespaceUuid);
  final nameBytes = utf8.encode(name);
  final input = Uint8List(namespaceBytes.length + nameBytes.length)
    ..setAll(0, namespaceBytes)
    ..setAll(namespaceBytes.length, nameBytes);

  final digest = _sha1(input);
  final bytes = Uint8List.fromList(digest.sublist(0, _uuidByteLength));
  bytes[_versionByteIndex] =
      (bytes[_versionByteIndex] & _versionMask) | _versionV5Bits;
  bytes[_variantByteIndex] =
      (bytes[_variantByteIndex] & _variantMask) | _variantRfc4122Bits;

  return '${_hexRange(bytes, 0, 4)}-'
      '${_hexRange(bytes, 4, 6)}-'
      '${_hexRange(bytes, 6, 8)}-'
      '${_hexRange(bytes, 8, 10)}-'
      '${_hexRange(bytes, 10, 16)}';
}

Uint8List _parseUuidBytes(String uuid) {
  final hex = uuid.replaceAll('-', '');
  if (hex.length != _uuidByteLength * 2 ||
      !RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(hex)) {
    throw FormatException('Invalid UUID namespace: $uuid');
  }
  final bytes = Uint8List(_uuidByteLength);
  for (var i = 0; i < _uuidByteLength; i++) {
    bytes[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: _hexRadix);
  }
  return bytes;
}

String _hexRange(List<int> bytes, int start, int end) {
  final buffer = StringBuffer();
  for (var i = start; i < end; i++) {
    buffer.write(bytes[i].toRadixString(_hexRadix).padLeft(2, '0'));
  }
  return buffer.toString();
}

Uint8List _sha1(Uint8List data) {
  final bitLength = data.length * 8;
  final paddedLength = ((data.length + 9 + 63) ~/ 64) * 64;
  final padded = Uint8List(paddedLength)..setAll(0, data);
  padded[data.length] = 0x80;

  final byteData = ByteData.sublistView(padded);
  byteData.setUint32(paddedLength - 8, (bitLength >> 32) & _mask32);
  byteData.setUint32(paddedLength - 4, bitLength & _mask32);

  var h0 = 0x67452301;
  var h1 = 0xEFCDAB89;
  var h2 = 0x98BADCFE;
  var h3 = 0x10325476;
  var h4 = 0xC3D2E1F0;
  final w = Uint32List(80);

  for (var offset = 0; offset < paddedLength; offset += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = byteData.getUint32(offset + i * 4);
    }
    for (var i = 16; i < 80; i++) {
      w[i] = _rotl32(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    }

    var a = h0;
    var b = h1;
    var c = h2;
    var d = h3;
    var e = h4;

    for (var i = 0; i < 80; i++) {
      final int f;
      final int k;
      if (i < 20) {
        f = (b & c) | ((~b & _mask32) & d);
        k = 0x5A827999;
      } else if (i < 40) {
        f = b ^ c ^ d;
        k = 0x6ED9EBA1;
      } else if (i < 60) {
        f = (b & c) | (b & d) | (c & d);
        k = 0x8F1BBCDC;
      } else {
        f = b ^ c ^ d;
        k = 0xCA62C1D6;
      }

      final temp = (_rotl32(a, 5) + f + e + k + w[i]) & _mask32;
      e = d;
      d = c;
      c = _rotl32(b, 30);
      b = a;
      a = temp;
    }

    h0 = (h0 + a) & _mask32;
    h1 = (h1 + b) & _mask32;
    h2 = (h2 + c) & _mask32;
    h3 = (h3 + d) & _mask32;
    h4 = (h4 + e) & _mask32;
  }

  final out = Uint8List(20);
  final outData = ByteData.sublistView(out);
  outData.setUint32(0, h0);
  outData.setUint32(4, h1);
  outData.setUint32(8, h2);
  outData.setUint32(12, h3);
  outData.setUint32(16, h4);
  return out;
}

int _rotl32(int value, int bits) {
  final v = value & _mask32;
  return ((v << bits) | (v >> (32 - bits))) & _mask32;
}
