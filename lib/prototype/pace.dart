/// "How bad do you want it?": a weekly pace message toward the next home,
/// projected from the last two weeks' real numbers. Honest, never cruel
/// (VISION.md): when the next home is out of reach at this pace, it says so
/// kindly and asks for one small addition. The math is shown only if asked.
library;

import 'dart:math' as math;

import 'homes.dart';
import 'story_state.dart';

class PaceMessage {
  const PaceMessage(this.text, this.math, {this.stagnant = false, this.weeks});
  final String text;

  /// The numbers behind [text], shown only when asked.
  final String math;
  final bool stagnant;

  /// Weeks until the move at this pace (null = not projectable).
  final int? weeks;
}

class Pace {
  Pace._();

  /// Beyond this many weeks the projection is called stagnant.
  static const horizonWeeks = 8;

  /// "Same home for 3+ weeks" counts as stuck when out of reach.
  static const stuckWeeks = 3;
  static const extraMinutes = 15;

  /// "the motel room", "Mom’s place", "your first apartment".
  static String _at(HomeInfo h) => switch (h.id) {
    Homes.momsPlace => 'Mom’s place',
    Homes.firstApartment => 'your first apartment',
    _ => 'the ${h.name.toLowerCase()}',
  };

  static String _day(DateTime d) =>
      '${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]} ${d.day}';

  static String _money(int cents) =>
      '\$${(cents / 100).toStringAsFixed(cents % 100 == 0 ? 0 : 2)}';

  /// Money in or out of Checking + Savings per week, over the last 14 days.
  static int weeklyGain(StoryState s, DateTime now) {
    final from = dateKey(addDays(dateOnly(now), -14));
    final to = dateKey(addDays(dateOnly(now), 1));
    final cents = s.ledger
        .where(
          (e) =>
              (e.account == 'checking' || e.account == 'savings') &&
              e.day.compareTo(from) >= 0 &&
              e.day.compareTo(to) < 0,
        )
        .fold(0, (n, e) => n + e.cents);
    return (cents / 2).round();
  }

  /// When the user moved into the current home (or first started).
  static DateTime homeSince(StoryState s) {
    for (final e in s.ledger.reversed) {
      if (e.id.startsWith('move:')) return DateTime.parse(e.day);
    }
    final starts = [
      for (final p in s.history) DateTime.parse(p.start),
      if (s.started) s.startDate,
    ];
    starts.sort();
    return starts.isEmpty ? DateTime(2000) : starts.first;
  }

  /// Extra money per week from [extraMinutes] more a plan day (net of tax,
  /// capped at each day's plan), from the last two weeks' days.
  static int extraWeekly(StoryState s, DateTime now) {
    final today = dateOnly(now);
    final days = [
      for (var d = addDays(today, -14); d.isBefore(today); d = addDays(d, 1))
        if (s.started &&
            !d.isBefore(s.startDate) &&
            s.scheduled(d) &&
            !s.paused(d))
          d,
    ];
    if (days.isEmpty) return 0;
    var cents = 0.0;
    for (final d in days) {
      final weight = s.planOn(d).weight;
      if (weight <= 0) continue;
      final room = 1 - s.fraction(s.entry(dateKey(d)));
      final extra = math.min(extraMinutes / weight, math.max(0.0, room));
      cents += extra * 8 * s.wageOn(d);
    }
    final stubs = s.stubs.where((p) => p.gross > 0).toList();
    final netRatio = stubs.isEmpty ? .8 : stubs.last.net / stubs.last.gross;
    return (cents / days.length * (days.length / 2) * netRatio).round();
  }

  static PaceMessage? of(StoryState s, DateTime now) {
    final home = s.homeInfo;
    if (home == null || !s.started) return null;
    final next = Homes.nextAfter(home.id);
    if (next == null) {
      return const PaceMessage(
        'You’re in the house. This is what steady effort built.',
        'Top of the ladder.',
      );
    }
    if (s.canMove(now, next.id)) {
      return PaceMessage(
        'You can move into ${_at(next)} now.',
        'Every requirement is met. See Homes.',
        weeks: 0,
      );
    }
    final today = dateOnly(now);
    final name = next.name.toLowerCase();
    final since = homeSince(s);
    final weeksHere = today.difference(since).inDays ~/ 7;
    if (today.difference(s.startDate).inDays < 7 && s.history.isEmpty) {
      return const PaceMessage(
        'Your pace shows after your first full week.',
        'Not enough days yet.',
      );
    }

    final notes = <String>[];
    var blocked = false;
    var storyDate = today;

    // Finished Stories.
    final lived = s.homesLived.contains(next.id);
    final done = s.storiesCompleted(now);
    if (!lived && done < next.storiesNeeded) {
      final more = next.storiesNeeded - done;
      storyDate = addDays(s.finishDate, 21 * (more - 1));
      notes.add(
        'Stories: $done of ${next.storiesNeeded} '
        '(this one ends ${_day(s.lastDate)}).',
      );
    }
    // Progress in a finished Story.
    String? progressGap;
    if (!lived && next.progressNeeded > 0) {
      final last = s.lastFinishedProgress(now);
      final current = s.ended(now) ? null : s.consistency(now);
      final need = (next.progressNeeded * 100).round();
      final metBefore = last != null && last >= next.progressNeeded - 1e-9;
      if (!metBefore && current != null) {
        // The best this Story can still reach if every day left is full.
        final due = s.dueDays(now).length;
        final total = s.scheduledDays.where((d) => !s.paused(d)).length;
        final best = total == 0 ? 0.0 : (current * due + (total - due)) / total;
        final atNow = (current * 100).round();
        if (best < next.progressNeeded - 1e-9) {
          blocked = true;
          progressGap =
              'needs a Story at $need% or more, and this one can’t reach it';
          storyDate = addDays(s.finishDate, 21);
        } else if (current < next.progressNeeded - 1e-9) {
          notes.add('Progress: $atNow% so far, $need% needed by the end.');
        }
      } else if (!metBefore) {
        blocked = true;
        progressGap = 'needs a Story at $need% or more';
      }
    }
    // A raise.
    if (!lived && next.needsRaise && !s.raiseEverEarned) {
      blocked = true;
      notes.add('Raise: not earned yet.');
    }
    // Money for the deposit (and rent on hold).
    final deposit = lived ? 0 : next.depositCents;
    final have = s.savings + s.available;
    final gap = math.max(0, deposit + s.rentOwed - have);
    final gain = weeklyGain(s, now);
    notes.add(
      'Last 2 weeks: ${gain >= 0 ? '+' : '−'}${_money(gain.abs())} a week '
      'after bills and spending.',
    );
    if (deposit > 0) {
      notes.add(
        'Deposit ${_money(deposit)}; you have ${_money(have)} '
        'in Savings and free Checking.',
      );
    }
    if (s.rentOwed > 0) notes.add('Rent on hold: ${_money(s.rentOwed)}.');

    int? weeksFor(int perWeek) {
      if (gap == 0) return 0;
      if (perWeek <= 0) return null;
      return (gap / perWeek).ceil();
    }

    int? total(int? moneyWeeks) {
      if (blocked || moneyWeeks == null) return null;
      final storyWeeks = (storyDate.difference(today).inDays / 7).ceil();
      return math.max(math.max(storyWeeks, moneyWeeks), 1);
    }

    final weeks = total(weeksFor(gain));
    final extra = extraWeekly(s, now);
    final faster = total(weeksFor(gain + extra));
    if (extra > 0) {
      notes.add(
        '$extraMinutes more minutes a plan day ≈ +${_money(extra)} a week.',
      );
    }
    final mathText = notes.join('\n');

    String inWeeks(int w) => w <= 1 ? 'about a week' : '~$w weeks';
    if (weeks != null && weeks <= horizonWeeks) {
      final more = faster != null && faster < weeks
          ? ' $extraMinutes more minutes a day makes it ${inWeeks(faster)}.'
          : '';
      return PaceMessage(
        'At this pace you move into ${_at(next)} in ${inWeeks(weeks)}.$more',
        mathText,
        weeks: weeks,
      );
    }

    // Out of reach at this pace: honest, kind, one small step.
    final need = progressGap != null
        ? 'The $name $progressGap.'
        : next.needsRaise && !s.raiseEverEarned
        ? 'The $name needs a raise first.'
        : gap > 0
        ? 'The $name needs ${_money(gap)} more.'
        : 'The $name is still a way off.';
    final lead = weeksHere >= stuckWeeks
        ? 'You’ve been at ${_at(home)} $weeksHere weeks.'
        : 'At this pace the $name is out of reach for now.';
    return PaceMessage(
      '$lead $need What’s one thing you can add this week?',
      mathText,
      stagnant: true,
      weeks: faster,
    );
  }
}
