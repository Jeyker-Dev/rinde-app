import 'package:ahorra_app/features/shopping/data/shopping_mapper.dart';
import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('shoppingItemBuyPayload', () {
    test('includes exact rate strings, YYYY-MM-DD dates and the purchase moment', () {
      final payload = shoppingItemBuyPayload(
        listId: 'list-1',
        price: Decimal.parse('12.5'),
        currency: ShoppingCurrency.usd,
        bcvRate: Decimal.parse('220.12345678'),
        bcvRateDate: DateTime.utc(2026, 1, 5),
        usdtRate: Decimal.parse('305.87654321'),
        usdtRateDate: DateTime.utc(2026, 12, 6),
        boughtAt: DateTime.utc(2026, 12, 22, 23, 30),
      );

      expect(payload, {
        'list_id': 'list-1',
        'price': '12.50',
        'currency': 'usd',
        'bcv_rate': '220.12345678',
        'bcv_rate_date': '2026-01-05',
        'usdt_rate': '305.87654321',
        'usdt_rate_date': '2026-12-06',
        'bought_at': '2026-12-22T23:30:00.000Z',
      });
    });
  });
}
