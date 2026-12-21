/// Fraction of [target] reached, clamped to 0..1. A zero target is 0.
double goalProgress(double saved, double target) =>
    target <= 0 ? 0 : (saved / target).clamp(0.0, 1.0);

/// Amount still to save, never negative.
double goalRemaining(double saved, double target) =>
    (target - saved) < 0 ? 0 : target - saved;

/// Whole days from [now] to [deadline] (negative once it has passed), or
/// null without a deadline.
int? goalDaysLeft(DateTime? deadline, DateTime now) {
  if (deadline == null) return null;
  final a = DateTime.utc(deadline.year, deadline.month, deadline.day);
  final b = DateTime.utc(now.year, now.month, now.day);
  return a.difference(b).inDays;
}

/// What to put aside each month to reach the target by the deadline.
///
/// Null when there is no deadline, the goal is met, or the deadline has
/// passed. Months are 30-day blocks, rounded up, with at least one, so a goal
/// due in ten days asks for the whole remainder.
double? goalMonthlyNeeded(
    double saved, double target, DateTime? deadline, DateTime now) {
  final remaining = goalRemaining(saved, target);
  final days = goalDaysLeft(deadline, now);
  if (days == null || remaining <= 0 || days < 0) return null;
  final months = (days / 30).ceil().clamp(1, 1 << 30);
  return remaining / months;
}
