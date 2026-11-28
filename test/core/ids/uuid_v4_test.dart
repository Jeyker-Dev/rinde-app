import 'package:ahorra_app/core/ids/uuid_v4.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'newUuidV4 generates RFC 4122 v4 UUIDs with no duplicates in 1,000 calls',
    () {
      final pattern = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      final seen = <String>{};

      for (var i = 0; i < 1000; i++) {
        final uuid = newUuidV4();
        expect(
          pattern.hasMatch(uuid),
          isTrue,
          reason: 'Invalid UUID v4 format: $uuid',
        );
        expect(
          seen.add(uuid),
          isTrue,
          reason: 'Duplicate UUID generated: $uuid',
        );
      }

      expect(seen, hasLength(1000));
    },
  );
}
