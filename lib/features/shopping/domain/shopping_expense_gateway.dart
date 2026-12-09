import 'package:ahorra_app/features/shopping/domain/product.dart';
import 'package:decimal/decimal.dart';

/// Minimal active expense category view exposed to Shopping without importing
/// `features/expenses`.
class ShoppingExpenseCategory {
  const ShoppingExpenseCategory({required this.id, required this.name});

  final String id;
  final String name;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ShoppingExpenseCategory &&
            id == other.id &&
            name == other.name;
  }

  @override
  int get hashCode => Object.hash(id, name);
}

/// Cross-feature bridge allowing Shopping to list active expense categories
/// and record an expense when closing a list.
abstract interface class ShoppingExpenseGateway {
  /// Watches active (non-archived) expense categories ordered by name.
  Stream<List<ShoppingExpenseCategory>> watchActiveCategories();

  /// Creates an expense locally with deterministic [id] (storing rates in
  /// force on [spentOn]) and queues its sync upsert. Idempotent for [id].
  Future<void> createExpense({
    required String id,
    required String categoryId,
    required Decimal amount,
    required ShoppingCurrency currency,
    required DateTime spentOn,
    required String note,
  });
}
