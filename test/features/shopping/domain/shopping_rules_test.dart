import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:ahorra_app/features/shopping/domain/product_price.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_errors.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_list_item.dart';
import 'package:ahorra_app/features/shopping/domain/shopping_rules.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('shopping wire enums', () {
    test('parses unit, status, currency, and price source wire values', () {
      expect(ProductUnit.fromWire('unit'), ProductUnit.unit);
      expect(ProductUnit.fromWire('kg'), ProductUnit.kg);
      expect(ProductUnit.fromWire('l'), ProductUnit.l);
      expect(ProductUnit.unit.wireValue, 'unit');
      expect(ProductUnit.kg.wireValue, 'kg');
      expect(ProductUnit.l.wireValue, 'l');

      expect(ShoppingListStatus.fromWire('open'), ShoppingListStatus.open);
      expect(ShoppingListStatus.fromWire('closed'), ShoppingListStatus.closed);

      expect(
        ShoppingItemStatus.fromWire('pending'),
        ShoppingItemStatus.pending,
      );
      expect(ShoppingItemStatus.fromWire('bought'), ShoppingItemStatus.bought);

      expect(ShoppingCurrency.fromWire('usd'), ShoppingCurrency.usd);
      expect(ShoppingCurrency.fromWire('ves'), ShoppingCurrency.ves);

      expect(ProductPriceSource.fromWire('manual'), ProductPriceSource.manual);
      expect(
        ProductPriceSource.fromWire('purchase'),
        ProductPriceSource.purchase,
      );
    });

    test('rejects unknown enum wire values with FormatException', () {
      expect(() => ProductUnit.fromWire('box'), throwsFormatException);
      expect(() => ProductUnit.fromWire(''), throwsFormatException);
      expect(
        () => ShoppingListStatus.fromWire('archived'),
        throwsFormatException,
      );
      expect(
        () => ShoppingItemStatus.fromWire('cancelled'),
        throwsFormatException,
      );
      expect(() => ShoppingCurrency.fromWire('eur'), throwsFormatException);
      expect(() => ProductPriceSource.fromWire('auto'), throwsFormatException);
    });
  });

  group('product, list, and item validation', () {
    test('accepts valid product, shopping list, and item values', () {
      final now = DateTime.utc(2026, 12, 7, 12);
      final product = Product(
        id: 'prod-1',
        name: normalizeProductName('  Whole Milk  '),
        unit: ProductUnit.l,
        lastPrice: validateProductPricePair(
          Decimal.parse('2.345'),
          ShoppingCurrency.usd,
        ),
        lastPriceCurrency: ShoppingCurrency.usd,
        createdAt: now,
        updatedAt: now,
      );
      final list = ShoppingList(
        id: 'list-1',
        name: normalizeShoppingListName('  Weekly Groceries  '),
        status: ShoppingListStatus.open,
        createdAt: now,
        updatedAt: now,
      );
      final item = ShoppingListItem(
        id: 'item-1',
        listId: list.id,
        productId: product.id,
        quantity: normalizeItemQuantity(Decimal.parse('1.2345')),
        status: ShoppingItemStatus.pending,
        createdAt: now,
        updatedAt: now,
      );

      expect(product.name, 'Whole Milk');
      expect(product.lastPrice, Decimal.parse('2.34'));
      expect(list.name, 'Weekly Groceries');
      expect(item.quantity, Decimal.parse('1.234'));
    });

    test('accepts boundary 1 and 80 character names', () {
      expect(normalizeProductName('A'), 'A');
      expect(normalizeProductName('x' * 80), 'x' * 80);
      expect(normalizeShoppingListName('L'), 'L');
      expect(normalizeShoppingListName('y' * 80), 'y' * 80);
    });

    test('rejects empty, blank, and over-80-character names', () {
      expect(
        () => normalizeProductName(''),
        throwsA(isA<InvalidProductNameException>()),
      );
      expect(
        () => normalizeProductName('   '),
        throwsA(isA<InvalidProductNameException>()),
      );
      expect(
        () => normalizeProductName('x' * 81),
        throwsA(isA<InvalidProductNameException>()),
      );

      expect(
        () => normalizeShoppingListName(''),
        throwsA(isA<InvalidShoppingListNameException>()),
      );
      expect(
        () => normalizeShoppingListName('   '),
        throwsA(isA<InvalidShoppingListNameException>()),
      );
      expect(
        () => normalizeShoppingListName('y' * 81),
        throwsA(isA<InvalidShoppingListNameException>()),
      );
    });

    test('rejects zero, negative, and sub-thousandth quantities', () {
      expect(
        () => normalizeItemQuantity(Decimal.zero),
        throwsA(isA<InvalidItemQuantityException>()),
      );
      expect(
        () => normalizeItemQuantity(Decimal.parse('-1.500')),
        throwsA(isA<InvalidItemQuantityException>()),
      );
      expect(
        () => normalizeItemQuantity(Decimal.parse('0.0004')),
        throwsA(isA<InvalidItemQuantityException>()),
      );
      expect(
        normalizeItemQuantity(Decimal.parse('0.001')),
        Decimal.parse('0.001'),
      );
    });

    test('rejects non-positive prices and incomplete price/currency pairs', () {
      expect(
        () => normalizeProductPrice(Decimal.zero),
        throwsA(isA<InvalidProductPriceException>()),
      );
      expect(
        () => normalizeProductPrice(Decimal.parse('-5.00')),
        throwsA(isA<InvalidProductPriceException>()),
      );
      expect(
        () => normalizeProductPrice(Decimal.parse('0.004')),
        throwsA(isA<InvalidProductPriceException>()),
      );
      expect(
        () => validateProductPricePair(Decimal.parse('3.50'), null),
        throwsA(isA<IncompleteProductPriceException>()),
      );
      expect(
        () => validateProductPricePair(null, ShoppingCurrency.usd),
        throwsA(isA<IncompleteProductPriceException>()),
      );
      expect(validateProductPricePair(null, null), isNull);
    });

    test('parses positive item quantity strings and rounds to 3 decimals', () {
      expect(parseItemQuantity('1'), Decimal.parse('1.000'));
      expect(parseItemQuantity(' 2,5 '), Decimal.parse('2.500'));
      expect(parseItemQuantity('1.2345'), Decimal.parse('1.234'));
      expect(parseItemQuantity('0,001'), Decimal.parse('0.001'));

      expect(
        () => parseItemQuantity('0'),
        throwsA(isA<InvalidItemQuantityException>()),
      );
      expect(
        () => parseItemQuantity('-1.5'),
        throwsA(isA<InvalidItemQuantityException>()),
      );
      expect(
        () => parseItemQuantity('0.0004'),
        throwsA(isA<InvalidItemQuantityException>()),
      );
      expect(
        () => parseItemQuantity(''),
        throwsA(isA<InvalidItemQuantityException>()),
      );
      expect(
        () => parseItemQuantity('abc'),
        throwsA(isA<InvalidItemQuantityFormatException>()),
      );
    });

    test(
      'parses positive unit price strings and rejects blank, zero, negative, or >2 decimals',
      () {
        expect(parseProductPrice('1,40'), Decimal.parse('1.40'));
        expect(parseProductPrice('1.234,56'), Decimal.parse('1234.56'));
        expect(parseProductPrice('8.5'), Decimal.parse('8.50'));

        expect(
          () => parseProductPrice('   '),
          throwsA(isA<ProductPriceRequiredException>()),
        );
        expect(
          () => parseProductPrice('0'),
          throwsA(isA<InvalidProductPriceException>()),
        );
        expect(
          () => parseProductPrice('-1.20'),
          throwsA(isA<InvalidProductPriceException>()),
        );
        expect(
          () => parseProductPrice('1,234'),
          throwsA(isA<InvalidProductPriceFormatException>()),
        );
        expect(
          () => parseProductPrice('abc'),
          throwsA(isA<InvalidProductPriceFormatException>()),
        );
      },
    );

    test(
      'builds deterministic shopping expense id and standard note for a list',
      () {
        expect(
          shoppingExpenseIdForList('list-1'),
          '1afd7707-7bb1-5299-a613-c59599cb519f',
        );
        expect(
          shoppingExpenseNoteForList('Weekly Market'),
          'Shopping list: Weekly Market',
        );
      },
    );
  });
}
