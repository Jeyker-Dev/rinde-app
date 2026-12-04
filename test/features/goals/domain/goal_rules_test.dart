import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_contribution.dart';
import 'package:ahorra_app/features/goals/domain/goal_errors.dart';
import 'package:ahorra_app/features/goals/domain/goal_rules.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GoalKind', () {
    test('parses savings and investment wire values', () {
      expect(GoalKind.fromWire('savings'), GoalKind.savings);
      expect(GoalKind.fromWire('investment'), GoalKind.investment);
      expect(GoalKind.savings.wireValue, 'savings');
      expect(GoalKind.investment.wireValue, 'investment');
    });

    test('rejects unknown goal kind values', () {
      expect(() => GoalKind.fromWire('emergency'), throwsFormatException);
      expect(() => GoalKind.fromWire(''), throwsFormatException);
    });
  });

  group('GoalContributionKind and GoalCurrency', () {
    test('parses deposit contribution kind and rejects unknown values', () {
      expect(
        GoalContributionKind.fromWire('deposit'),
        GoalContributionKind.deposit,
      );
      expect(GoalContributionKind.deposit.wireValue, 'deposit');
      expect(
        () => GoalContributionKind.fromWire('withdrawal'),
        throwsFormatException,
      );
      expect(() => GoalContributionKind.fromWire(''), throwsFormatException);
    });

    test('parses usd and ves currencies and rejects unknown values', () {
      expect(GoalCurrency.fromWire('usd'), GoalCurrency.usd);
      expect(GoalCurrency.fromWire('ves'), GoalCurrency.ves);
      expect(() => GoalCurrency.fromWire('eur'), throwsFormatException);
    });
  });

  group('goal name validation', () {
    test('trims valid names between 1 and 50 characters', () {
      expect(normalizeGoalName('  Emergency fund  '), 'Emergency fund');
      expect(normalizeGoalName('A'), 'A');
      expect(normalizeGoalName('x' * 50), 'x' * 50);
    });

    test('rejects empty, blank, or over-50-character names', () {
      expect(
        () => normalizeGoalName(''),
        throwsA(isA<InvalidGoalNameException>()),
      );
      expect(
        () => normalizeGoalName('   '),
        throwsA(isA<InvalidGoalNameException>()),
      );
      expect(
        () => normalizeGoalName('x' * 51),
        throwsA(isA<InvalidGoalNameException>()),
      );
    });
  });

  group('positive amount validation', () {
    test('accepts positive target_usd and rounds half-even to 2 decimals', () {
      expect(
        normalizeGoalTargetUsd(Decimal.parse('100.005')),
        Decimal.parse('100.00'),
      );
      expect(
        normalizeGoalTargetUsd(Decimal.parse('100.015')),
        Decimal.parse('100.02'),
      );
    });

    test('rejects zero, negative, or sub-cent target_usd', () {
      expect(
        () => normalizeGoalTargetUsd(Decimal.zero),
        throwsA(isA<InvalidGoalTargetException>()),
      );
      expect(
        () => normalizeGoalTargetUsd(Decimal.parse('-10.00')),
        throwsA(isA<InvalidGoalTargetException>()),
      );
      expect(
        () => normalizeGoalTargetUsd(Decimal.parse('0.004')),
        throwsA(isA<InvalidGoalTargetException>()),
      );
    });

    test('accepts positive contribution amount and rejects non-positive', () {
      expect(
        normalizeContributionAmount(Decimal.parse('25.505')),
        Decimal.parse('25.50'),
      );
      expect(
        () => normalizeContributionAmount(Decimal.zero),
        throwsA(isA<InvalidContributionAmountException>()),
      );
      expect(
        () => normalizeContributionAmount(Decimal.parse('-1.00')),
        throwsA(isA<InvalidContributionAmountException>()),
      );
      expect(
        () => normalizeContributionAmount(Decimal.parse('0.005')),
        throwsA(isA<InvalidContributionAmountException>()),
      );
    });
  });

  group('parseGoalTargetUsd', () {
    test(
      'parses es-VE and dot-decimal targets into positive 2-decimal Decimal',
      () {
        expect(parseGoalTargetUsd('1500'), Decimal.parse('1500.00'));
        expect(parseGoalTargetUsd('1500,5'), Decimal.parse('1500.50'));
        expect(parseGoalTargetUsd('1.500,25'), Decimal.parse('1500.25'));
        expect(parseGoalTargetUsd('250.75'), Decimal.parse('250.75'));
      },
    );

    test('rejects blank, zero, negative, and malformed target inputs', () {
      expect(
        () => parseGoalTargetUsd(''),
        throwsA(isA<InvalidGoalTargetException>()),
      );
      expect(
        () => parseGoalTargetUsd('   '),
        throwsA(isA<InvalidGoalTargetException>()),
      );
      expect(
        () => parseGoalTargetUsd('0'),
        throwsA(isA<InvalidGoalTargetException>()),
      );
      expect(
        () => parseGoalTargetUsd('0,00'),
        throwsA(isA<InvalidGoalTargetException>()),
      );
      expect(
        () => parseGoalTargetUsd('-50'),
        throwsA(isA<InvalidGoalTargetException>()),
      );
      expect(
        () => parseGoalTargetUsd('abc'),
        throwsA(isA<InvalidGoalTargetFormatException>()),
      );
      expect(
        () => parseGoalTargetUsd('10,123'),
        throwsA(isA<InvalidGoalTargetFormatException>()),
      );
      expect(
        () => parseGoalTargetUsd('10.123'),
        throwsA(isA<InvalidGoalTargetFormatException>()),
      );
    });
  });

  group('parseContributionAmount', () {
    test(
      'parses es-VE and dot-decimal amounts into positive 2-decimal Decimal',
      () {
        expect(parseContributionAmount('100'), Decimal.parse('100.00'));
        expect(parseContributionAmount('1.000,5'), Decimal.parse('1000.50'));
        expect(parseContributionAmount('25.75'), Decimal.parse('25.75'));
      },
    );

    test(
      'rejects blank, zero, negative, and malformed contribution inputs',
      () {
        expect(
          () => parseContributionAmount(''),
          throwsA(isA<InvalidContributionAmountException>()),
        );
        expect(
          () => parseContributionAmount('   '),
          throwsA(isA<InvalidContributionAmountException>()),
        );
        expect(
          () => parseContributionAmount('0'),
          throwsA(isA<InvalidContributionAmountException>()),
        );
        expect(
          () => parseContributionAmount('-10'),
          throwsA(isA<InvalidContributionAmountException>()),
        );
        expect(
          () => parseContributionAmount('abc'),
          throwsA(isA<InvalidContributionAmountFormatException>()),
        );
        expect(
          () => parseContributionAmount('10,123'),
          throwsA(isA<InvalidContributionAmountFormatException>()),
        );
      },
    );
  });

  group('note validation', () {
    test('normalizes blank notes to null and enforces 500-char limit', () {
      expect(normalizeGoalNote(null), isNull);
      expect(normalizeGoalNote('   '), isNull);
      expect(normalizeGoalNote('  Reserve  '), 'Reserve');
      expect(
        () => normalizeGoalNote('n' * 501),
        throwsA(isA<InvalidGoalNoteException>()),
      );
      expect(
        () => normalizeContributionNote('n' * 501),
        throwsA(isA<InvalidContributionNoteException>()),
      );
    });
  });
}
