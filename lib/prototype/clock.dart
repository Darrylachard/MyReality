/// Clock in / clock out (Dec 12 2026, task 12 part C). Pure Dart: the open
/// session is only a start time (no background timer); the minutes are
/// worked out when the user clocks out.
library;

import 'dart:math' as math;

import 'activities.dart';

/// An open session: which timed activity, and when it started.
class ClockSession {
  const ClockSession(this.activity, this.start);
  final String activity;
  final DateTime start;

  Map<String, dynamic> toMap() => {
    'activity': activity,
    'start': start.toIso8601String(),
  };

  static ClockSession? fromMap(Object? m) {
    if (m is! Map) return null;
    final start = DateTime.tryParse('${m['start']}');
    final activity = m['activity'];
    if (start == null || activity is! String) return null;
    return ClockSession(activity, start);
  }
}

/// What clocking out did.
class ClockResult {
  const ClockResult({
    required this.day,
    required this.added,
    required this.total,
    this.afterMidnight = 0,
    this.capped = false,
    this.locked = false,
  });

  /// The day the time counted on (the day the session started).
  final String day;

  /// Minutes added to that day's total, and the new total for the activity.
  final int added, total;

  /// Minutes after midnight that were not added (the session counts on the
  /// day it started).
  final int afterMidnight;

  /// The day's 1,440-minute limit cut the session short.
  final bool capped;

  /// The day was settled (or no longer a plan day): nothing was added.
  final bool locked;
}

abstract final class Clock {
  /// Open longer than this many times the target: ask before crediting.
  static const forgotFactor = 3;

  /// "Still clocked in?" comes after this many times the target.
  static const nudgeFactor = 2;

  /// Whole minutes from [from] to [to] (never negative).
  static int minutesBetween(DateTime from, DateTime to) =>
      math.max(0, to.difference(from).inSeconds ~/ 60);

  /// "0:42", "1:05".
  static String elapsed(Duration d) {
    final m = math.max(0, d.inMinutes);
    return '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
  }

  /// Where the character goes for [a] (made-up, brand-free places).
  static String? place(Activity a) {
    if (a.id == 'gym') return 'the gym';
    return switch (a.category) {
      PropCategory.fitness => 'the gym',
      PropCategory.study => 'the library',
      PropCategory.tech || PropCategory.business => 'the co-working space',
      PropCategory.creative => 'the studio',
      PropCategory.habits => null,
    };
  }

  /// "At the gym" (or "Out · Volunteering" when there's no place).
  static String away(Activity a) {
    final p = place(a);
    return p == null ? 'Out · ${a.name}' : 'At $p';
  }

  /// The heading-out caption.
  static String headingOut(Activity a) {
    final p = place(a);
    return p == null
        ? 'Off to ${a.name.toLowerCase()}. Let’s go.'
        : 'Off to $p. Let’s go.';
  }

  /// The coming-home caption.
  static String back(int minutes) =>
      'Back home. $minutes minute${minutes == 1 ? '' : 's'} done.';

  /// "Clock in · Gym".
  static String button(Activity a) => 'Clock in · ${a.name}';
}
