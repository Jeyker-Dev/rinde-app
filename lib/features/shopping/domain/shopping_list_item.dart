import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:decimal/decimal.dart';

/// Lifecycle status of a shopping list item, matching `ahorra-api` wire values.
enum ShoppingItemStatus {
  pending('pending'),
  bought('bought');

  const ShoppingItemStatus(this.wireValue);

  final String wireValue;

  /// Parses an API wire string into [ShoppingItemStatus], rejecting unknown values.
  static ShoppingItemStatus fromWire(String raw) {
    for (final status in values) {
      if (status.wireValue == raw) return status;
    }
    throw FormatException('Unknown shopping item status: $raw');
  }
}

/// Pure-Dart domain entity representing an item on a shopping list.
class ShoppingListItem {
  const ShoppingListItem({
    required this.id,
    required this.listId,
    required this.productId,
    required this.quantity,
    required this.status,
    this.boughtPrice,
    this.boughtCurrency,
    this.boughtAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String listId;
  final String productId;
  final Decimal quantity;
  final ShoppingItemStatus status;
  final Decimal? boughtPrice;
  final ShoppingCurrency? boughtCurrency;
  final DateTime? boughtAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ShoppingListItem &&
            id == other.id &&
            listId == other.listId &&
            productId == other.productId &&
            quantity == other.quantity &&
            status == other.status &&
            boughtPrice == other.boughtPrice &&
            boughtCurrency == other.boughtCurrency &&
            boughtAt == other.boughtAt &&
            createdAt == other.createdAt &&
            updatedAt == other.updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    listId,
    productId,
    quantity,
    status,
    boughtPrice,
    boughtCurrency,
    boughtAt,
    createdAt,
    updatedAt,
  );
}
