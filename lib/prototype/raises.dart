/// Consistency raises (task 13, Darryl Dec 12: "small raises, fun money").
///
/// People who show up every day earn small, permanent raises. They buy
/// treats and subscriptions; they never speed up the homes ladder, which is
/// gated by the journey week, consistency and the deposit (journey.dart).
///
/// Pure data and rules, no Flutter imports.
library;

abstract final class Raises {
  /// The starting hourly wage, in cents.
  static const baseWage = 1720;

  /// One raise: +$0.85/h, about 5% of the base wage (rounded to 5 cents).
  static const stepCents = 85;

  /// Raises a single goal (journey) can earn.
  static const perGoal = 3;

  /// Raises a user can ever hold. Six keeps the top wage at $22.30/h
  /// (+30%): a full week then nets about $725 against $320–$395 of
  /// essentials and rent, comfortable but still not lavish, and inside the
  /// narrow tax simulation in [PayStub.calculate] (under ~$48k a year).
  static const lifetime = 6;

  /// Full-day equivalents of plan completion needed since the last raise.
  static const units = 10;

  /// Average weighted completion needed over the recent plan days
  /// (the last [recentDays] since the last raise; paused days left out).
  static const recentBar = .9;
  static const recentDays = 20;

  static const topWage = baseWage + lifetime * stepCents;

  /// The wage with [count] raises.
  static int wageWith(int count) =>
      baseWage + count.clamp(0, lifetime) * stepCents;
}

/// One earned raise. Kept for good (life state, carried across Stories and
/// goals). [from] is the first day of the pay period it applies to; [goal]
/// is the journey (its start date key) it was earned on.
class Raise {
  const Raise({required this.from, required this.goal, required this.cents});

  final String from, goal;
  final int cents;

  Map<String, dynamic> toMap() => {'from': from, 'goal': goal, 'cents': cents};

  factory Raise.fromMap(Map m) => Raise(
    from: m['from'] as String,
    goal: m['goal'] as String,
    cents: m['cents'] as int,
  );
}
