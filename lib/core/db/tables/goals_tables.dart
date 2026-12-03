import 'package:ahorra_app/core/db/converters/decimal_text_converter.dart';
import 'package:drift/drift.dart';

/// Local copy of the API `goals` resource.
@DataClassName('GoalRow')
class Goals extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  /// `savings` or `investment`, as the API spells it.
  TextColumn get kind => text()();
  TextColumn get targetUsd => text().map(const DecimalTextConverter())();

  /// Calendar date `YYYY-MM-DD`, without time.
  TextColumn get targetDate => text().nullable()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get archivedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local copy of the API `goal_contributions` resource.
///
/// The rate columns hold the app's preview until the server confirms the rates
/// in force for `contributedOn`; after a sync they hold the server's values and
/// are never recalculated.
@DataClassName('GoalContributionRow')
@TableIndex(
  name: 'ix_goal_contributions_goal_id_contributed_on',
  columns: {#goalId, #contributedOn},
)
class GoalContributions extends Table {
  TextColumn get id => text()();
  TextColumn get goalId => text().references(Goals, #id)();

  /// `deposit` in Phase 3.
  TextColumn get kind => text()();
  TextColumn get amount => text().map(const DecimalTextConverter())();

  /// `usd` or `ves`, as the API spells it.
  TextColumn get currency => text()();

  /// Calendar date `YYYY-MM-DD`, without time.
  TextColumn get contributedOn => text()();
  TextColumn get note => text().nullable()();
  TextColumn get bcvRateValue =>
      text().map(const DecimalTextConverter()).nullable()();
  TextColumn get bcvRateDate => text().nullable()();
  TextColumn get usdtRateValue =>
      text().map(const DecimalTextConverter()).nullable()();
  TextColumn get usdtRateDate => text().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
