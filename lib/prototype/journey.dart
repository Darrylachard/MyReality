/// "Your goal sets the pace" (Darryl, Dec 12 2026): the user picks a goal of
/// 1 to 12 months, and steady effort reaches the house by the end of it.
/// Pure math, no Flutter imports, so the rules, screens and tests all read
/// the same numbers.
///
/// - A goal of N months is a journey of round(N × 52 / 12) weeks
///   (1 → 4, 2 → 9, 3 → 13, 6 → 26, 9 → 39, 12 → 52).
/// - Each step up the ladder unlocks at an even share of the journey, the
///   house at [houseAt] (the start of its last 10%). A journey that begins
///   higher up the ladder (a new goal after the first) spreads the steps
///   that are left the same way.
/// - Stories are chapters inside the journey: 21 days each, except a
///   1-month goal, which is one 28-day Story so the chapter and the goal end
///   together.
library;

import 'dart:math' as math;

import 'homes.dart';

abstract final class Journey {
  static const minMonths = 1;
  static const maxMonths = 12;
  static const defaultMonths = 3;

  /// The house unlocks here; earlier steps are spread evenly before it.
  static const houseAt = .9;

  static int weeksFor(int months) =>
      (months.clamp(minMonths, maxMonths) * 52 / 12).round();

  static int daysFor(int months) => weeksFor(months) * 7;

  /// Story (chapter) length for a goal of [months].
  static int storyDaysFor(int months) => months <= 1 ? 28 : 21;

  /// Share of the journey (0–1) at which [rung] unlocks, for a journey that
  /// began at [fromRung]. Rungs at or below the start are open from day 0.
  static double unlockShare(int rung, {int fromRung = 0}) {
    if (rung <= fromRung) return 0;
    final steps = Homes.topRung - fromRung;
    return (rung - fromRung) / steps * houseAt;
  }

  /// Days after the journey start when [rung] unlocks (whole days, rounded
  /// up so a step never opens early).
  static int unlockDay(int rung, int months, {int fromRung = 0}) =>
      (unlockShare(rung, fromRung: fromRung) * daysFor(months) - 1e-9)
          .ceil()
          .clamp(0, daysFor(months));

  /// "Week 3": the journey week (1-based) that holds day [day].
  static int weekOfDay(int day) => day ~/ 7 + 1;

  /// Full plan days needed to lift an average of [current] over [days] days
  /// to [bar] (each added day at 100%). 0 when already there.
  static int fullDaysToReach(double current, int days, double bar) {
    if (current >= bar - 1e-9) return 0;
    if (bar >= 1) return 1 << 20;
    return (days * (bar - current) / (1 - bar) - 1e-9).ceil().clamp(1, 1 << 20);
  }

  /// "Steady effort gets you to the house in 3 months".
  static String promise(int months) =>
      'Steady effort gets you to the house in $months '
      '${months == 1 ? 'month' : 'months'}.';

  static String label(int months) => '$months-month goal';

  static int clampMonths(int months) =>
      math.max(minMonths, math.min(maxMonths, months));
}
