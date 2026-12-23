/// "How bad do you want it?": a weekly pace message toward the next home,
/// projected from the last two weeks' real numbers. Honest, never cruel
/// (VISION.md): when the next home is out of reach at this pace, it says so
/// kindly and asks for one small addition. The math is shown only if asked.
library;

import 'dart:math' as math;

import 'homes.dart';
import 'journey.dart';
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
              e.category != 'gift' &&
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
    if (s.journeyDay(now) < 7 && s.history.isEmpty) {
      return const PaceMessage(
        'Your pace shows after your first full week.',
        'Not enough days yet.',
      );
    }
    final name = next.name.toLowerCase();
    final weeksHere = today.difference(homeSince(s)).inDays ~/ 7;
    final lived = s.homesLived.contains(next.id);
    final notes = <String>[
      'Week ${s.journeyWeek(now)} of ${s.journeyWeeks} · '
          '${Journey.label(s.goal)}.',
    ];

    // 1. The journey milestone.
    final unlock = s.unlockDate(next) ?? today;
    final unlockWeek = Journey.weekOfDay(
      unlock.difference(s.journeyStart ?? today).inDays,
    );
    final timeDays = math.max(0, unlock.difference(today).inDays);
    if (!lived) {
      notes.add(
        timeDays > 0
            ? 'The $name opens in week $unlockWeek (${_day(unlock)}).'
            : 'The $name opened in week $unlockWeek.',
      );
    }

    // 2. Consistency: full plan days needed to reach the bar.
    final (score, counted) = s.journeyScore(now);
    final bar = lived ? 0.0 : next.consistencyNeeded;
    final fullDays = Journey.fullDaysToReach(score, counted, bar);
    final perWeek = math.max(1, s.planDays.length);
    if (bar > 0) {
      notes.add(
        'Consistency ${(score * 100).round()}%, '
        '${(bar * 100).round()}% needed.',
      );
    }

    // 3. Money for the deposit (and rent on hold).
    final deposit = s.depositFor(next);
    final have = math.max(0, s.savings + s.available - s.giftUnspent);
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
    final extra = extraWeekly(s, now);
    if (extra > 0 && gap > 0) {
      notes.add(
        '$extraMinutes more minutes a plan day ≈ +${_money(extra)} a week.',
      );
    }
    final mathText = notes.join('\n');

    // Weeks until each requirement is met at this pace (null = never).
    final moneyWeeks = gap == 0 ? 0 : (gain > 0 ? (gap / gain).ceil() : null);
    final timeWeeks = (timeDays / 7).ceil();
    final onPaceWeeks = moneyWeeks == null || fullDays > 0
        ? null
        : math.max(timeWeeks, moneyWeeks);

    String about(int w) => w <= 1 ? 'about a week' : 'about $w weeks';
    // Everything is there but where the money sits: say the one step.
    if (timeDays == 0 && fullDays == 0 && gap == 0) {
      return PaceMessage(
        s.rentOwed > 0
            ? 'Catch up your rent on hold and you can move into ${_at(next)}.'
            : 'Move ${_money(deposit)} to Savings and you can move into '
                  '${_at(next)}.',
        mathText,
        weeks: 0,
      );
    }
    if (onPaceWeeks != null && onPaceWeeks <= timeWeeks) {
      return PaceMessage(
        'On pace for ${_at(next)} by week $unlockWeek.',
        mathText,
        weeks: onPaceWeeks,
      );
    }

    // Behind, but a few full days or weeks close the gap: say how.
    final daysWeeks = fullDays == 0
        ? 0
        : fullDays <= perWeek * horizonWeeks
        ? (fullDays / perWeek).ceil()
        : null;
    if (daysWeeks != null &&
        moneyWeeks != null &&
        math.max(daysWeeks, moneyWeeks) <= horizonWeeks) {
      final needWeeks = math.max(daysWeeks, moneyWeeks);
      final late = math.max(1, needWeeks - timeWeeks);
      final weeks = math.max(timeWeeks, needWeeks);
      if (fullDays > 0 && daysWeeks >= moneyWeeks) {
        final days = fullDays == 1
            ? 'one extra full day'
            : '$fullDays full days';
        if (timeDays > 0 && daysWeeks <= timeWeeks) {
          return PaceMessage(
            'The $name opens in week $unlockWeek. '
            '${_cap(days)} before then keep you on pace.',
            mathText,
            weeks: weeks,
          );
        }
        return PaceMessage(
          'Behind by ${about(late)}: '
          '$days${daysWeeks <= 1 ? ' this week' : ''} '
          '${fullDays == 1 ? 'catches' : 'catch'} you up.',
          mathText,
          weeks: weeks,
        );
      }
      final faster = extra > 0 ? (gap / (gain + extra)).ceil() : moneyWeeks;
      final tip = faster < moneyWeeks
          ? ' $extraMinutes more minutes a plan day makes it ${about(faster)}.'
          : '';
      return PaceMessage(
        timeDays == 0
            ? 'Behind by ${about(late)}: the deposit needs '
                  '${_money(gap)} more.$tip'
            : 'At this pace you move into ${_at(next)} in '
                  '${about(moneyWeeks)}.$tip',
        mathText,
        weeks: weeks,
      );
    }

    // Out of reach at this pace: honest, kind, one small step.
    final need = fullDays > 0
        ? 'The $name needs ${(bar * 100).round()}% consistency; '
              'you’re at ${(score * 100).round()}%.'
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
    );
  }

  static String _cap(String t) => t[0].toUpperCase() + t.substring(1);
}
