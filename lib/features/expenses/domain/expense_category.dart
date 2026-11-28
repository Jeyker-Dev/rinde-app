/// Pure-Dart domain entity representing an expense category.
class ExpenseCategory {
  const ExpenseCategory({
    required this.id,
    required this.name,
    required this.isArchived,
  });

  final String id;
  final String name;
  final bool isArchived;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ExpenseCategory &&
            id == other.id &&
            name == other.name &&
            isArchived == other.isArchived;
  }

  @override
  int get hashCode => Object.hash(id, name, isArchived);
}
