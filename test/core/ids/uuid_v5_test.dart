import 'package:ahorra_app/core/ids/uuid_v5.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uuidV5 matches RFC 4122 and Python uuid.uuid5 vectors', () {
    const shoppingExpenseNamespace = '6f3e2c7d-9b5a-4e82-8f1c-3d4e5a6b7c8d';

    expect(
      uuidV5(shoppingExpenseNamespace, ''),
      '3cccffb6-1f9d-5108-9e29-86a7c7912d34',
    );
    expect(
      uuidV5(shoppingExpenseNamespace, 'list-1'),
      '1afd7707-7bb1-5299-a613-c59599cb519f',
    );
    expect(
      uuidV5(shoppingExpenseNamespace, '11111111-2222-3333-4444-555555555555'),
      '7432573b-b16b-5f00-b33c-e9f4b3c02ea7',
    );
    expect(
      uuidV5(shoppingExpenseNamespace, 'a3f1c2d4-5b6e-4f7a-8c9d-0e1f2a3b4c5d'),
      '39e9c2e1-d0cc-5121-b349-f69ab4afb3b6',
    );
  });
}
