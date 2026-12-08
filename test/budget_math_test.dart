import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/features/budget/budget_math.dart';

void main() {
  group('budgetRatio', () {
    test('spent over limit is clamped by the caller but reports the raw ratio',
        () {
      expect(budgetRatio(50, 100), 0.5);
      expect(budgetRatio(100, 100), 1.0);
      expect(budgetRatio(150, 100), 1.5);
    });

    test('zero or negative limit is 0, not infinity', () {
      expect(budgetRatio(100, 0), 0);
      expect(budgetRatio(100, -5), 0);
      expect(budgetRatio(0, 0), 0);
    });
  });

  group('budget thresholds', () {
    test('over budget at exactly 100%', () {
      expect(isOverBudget(1.0), isTrue);
      expect(isOverBudget(1.01), isTrue);
      expect(isOverBudget(0.999), isFalse);
    });

    test('warning band starts at 80% and ends below 100%', () {
      expect(isNearBudgetLimit(0.8), isTrue);
      expect(isNearBudgetLimit(0.99), isTrue);
      expect(isNearBudgetLimit(1.0), isFalse);
      expect(isNearBudgetLimit(0.79), isFalse);
      expect(isNearBudgetLimit(0.0), isFalse);
    });

    test('custom warning threshold', () {
      expect(isNearBudgetLimit(0.9, threshold: 0.9), isTrue);
      expect(isNearBudgetLimit(0.89, threshold: 0.9), isFalse);
    });
  });

  group('daysLeftInMonth', () {
    test('counts today as a day left', () {
      expect(
          daysLeftInMonth(DateTime(2026, 12, 10), now: DateTime(2026, 12, 10)),
          22);
      expect(
          daysLeftInMonth(DateTime(2026, 12, 31), now: DateTime(2026, 12, 31)),
          1);
      expect(daysLeftInMonth(DateTime(2026, 12, 1), now: DateTime(2026, 12, 1)),
          31);
    });

    test('handles February in a leap year', () {
      expect(daysLeftInMonth(DateTime(2024, 2, 28), now: DateTime(2024, 2, 28)),
          2);
      expect(
          daysLeftInMonth(DateTime(2024, 2, 1), now: DateTime(2024, 2, 1)), 29);
    });

    test('is zero for other months', () {
      expect(
          daysLeftInMonth(DateTime(2026, 11, 10), now: DateTime(2026, 12, 10)),
          0);
      expect(
          daysLeftInMonth(DateTime(2027, 1, 10), now: DateTime(2026, 12, 10)),
          0);
    });
  });

  group('budgetTotals', () {
    test('sums limits and matching spending', () {
      final totals = budgetTotals(
        {'Groceries': 1000, 'Transport': 500},
        {'Groceries': 400, 'Transport': 100, 'Betting': 250},
      );
      expect(totals.limit, 1500);
      expect(totals.spent, 500);
      expect(totals.left, 1000);
      expect(totals.unbudgeted, 250);
    });

    test('empty limits still count unbudgeted spend', () {
      final totals = budgetTotals(const {}, {'A': 10});
      expect(totals.limit, 0);
      expect(totals.spent, 0);
      expect(totals.left, 0);
      expect(totals.unbudgeted, 10);
    });
  });
}
