/// Lifecycle status of a shopping list, matching `ahorra-api` wire values.
enum ShoppingListStatus {
  open('open'),
  closed('closed');

  const ShoppingListStatus(this.wireValue);

  final String wireValue;

  /// Parses an API wire string into [ShoppingListStatus], rejecting unknown values.
  static ShoppingListStatus fromWire(String raw) {
    for (final status in values) {
      if (status.wireValue == raw) return status;
    }
    throw FormatException('Unknown shopping list status: $raw');
  }
}

/// Pure-Dart domain entity representing a shopping list.
class ShoppingList {
  const ShoppingList({
    required this.id,
    required this.name,
    required this.status,
    this.isTemplate = false,
    this.closedAt,
    this.expenseId,
    this.deletedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final ShoppingListStatus status;
  final bool isTemplate;
  final DateTime? closedAt;
  final String? expenseId;
  final DateTime? deletedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ShoppingList &&
            id == other.id &&
            name == other.name &&
            status == other.status &&
            isTemplate == other.isTemplate &&
            closedAt == other.closedAt &&
            expenseId == other.expenseId &&
            deletedAt == other.deletedAt &&
            createdAt == other.createdAt &&
            updatedAt == other.updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    status,
    isTemplate,
    closedAt,
    expenseId,
    deletedAt,
    createdAt,
    updatedAt,
  );
}
