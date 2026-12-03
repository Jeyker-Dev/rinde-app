import 'package:decimal/decimal.dart';

/// Kind of financial goal, matching `ahorra-api` wire values.
enum GoalKind {
  savings('savings'),
  investment('investment');

  const GoalKind(this.wireValue);

  final String wireValue;

  /// Parses an API wire string into [GoalKind], rejecting unknown values.
  static GoalKind fromWire(String raw) {
    for (final kind in values) {
      if (kind.wireValue == raw) return kind;
    }
    throw FormatException('Unknown goal kind: $raw');
  }
}

/// Pure-Dart domain entity representing a savings or investment goal.
class Goal {
  const Goal({
    required this.id,
    required this.name,
    required this.kind,
    required this.targetUsd,
    this.targetDate,
    this.note,
    this.archivedAt,
    this.deletedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final GoalKind kind;
  final Decimal targetUsd;
  final DateTime? targetDate;
  final String? note;
  final DateTime? archivedAt;
  final DateTime? deletedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Goal &&
            id == other.id &&
            name == other.name &&
            kind == other.kind &&
            targetUsd == other.targetUsd &&
            targetDate == other.targetDate &&
            note == other.note &&
            archivedAt == other.archivedAt &&
            deletedAt == other.deletedAt &&
            createdAt == other.createdAt &&
            updatedAt == other.updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    kind,
    targetUsd,
    targetDate,
    note,
    archivedAt,
    deletedAt,
    createdAt,
    updatedAt,
  );
}
