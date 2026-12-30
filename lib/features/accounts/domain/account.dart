/// Supported account kinds for Phase 4.
enum AccountKind {
  cash('cash'),
  bank('bank'),
  binance('binance');

  const AccountKind(this.wireValue);

  final String wireValue;

  /// Parses an API wire string into [AccountKind], rejecting unknown values.
  static AccountKind fromWire(String raw) {
    for (final kind in values) {
      if (kind.wireValue == raw) return kind;
    }
    throw FormatException('Unknown account kind: $raw');
  }
}

/// Currencies supported for accounts and their recorded balances.
enum AccountCurrency {
  usd('usd'),
  ves('ves');

  const AccountCurrency(this.wireValue);

  final String wireValue;

  /// Parses an API wire string into [AccountCurrency], rejecting unknown values.
  static AccountCurrency fromWire(String raw) {
    for (final currency in values) {
      if (currency.wireValue == raw) return currency;
    }
    throw FormatException('Unknown account currency: $raw');
  }
}

/// Pure-Dart domain entity representing a single-currency financial account.
class Account {
  const Account({
    required this.id,
    required this.name,
    required this.kind,
    required this.currency,
    this.deletedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final AccountKind kind;
  final AccountCurrency currency;
  final DateTime? deletedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Account &&
            id == other.id &&
            name == other.name &&
            kind == other.kind &&
            currency == other.currency &&
            deletedAt == other.deletedAt &&
            createdAt == other.createdAt &&
            updatedAt == other.updatedAt;
  }

  @override
  int get hashCode =>
      Object.hash(id, name, kind, currency, deletedAt, createdAt, updatedAt);
}
