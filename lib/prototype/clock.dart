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

  /// Where the character goes for [a] ("the library"), or null when the
  /// activity happens at home.
  static String? place(Activity a) => a.place.out ? a.place.the : null;

  /// "At the gym", "On campus", "At work", "Working at home".
  static String away(Activity a) => switch (a.place) {
    Place.home => 'Working at home',
    Place.campus => 'On campus',
    final p => 'At ${p.the}',
  };

  /// The heading-out caption ("Off to the library."); at home there's no
  /// trip ("At your desk. Let's work.").
  static String headingOut(Activity a) => switch (a.place) {
    Place.home => 'At home. Let’s work.',
    final p => 'Off to ${p.the}.',
  };

  /// The arrival caption at the place.
  static String arrived(Activity a) =>
      a.place == Place.park ? 'Made it. Let’s move.' : 'Made it. Let’s work.';

  /// The coming-home caption ("Back home. 52 minutes done."); a session at
  /// home just ends ("Done. 52 minutes.").
  static String back(int minutes, {Place place = Place.gym}) {
    if (minutes <= 0) {
      return place.out ? 'Back home. No time added.' : 'Done. No time added.';
    }
    final m = '$minutes minute${minutes == 1 ? '' : 's'}';
    return place.out ? 'Back home. $m done.' : 'Done. $m at home.';
  }

  /// "Clock in · Gym".
  static String button(Activity a) => 'Clock in · ${a.name}';
}
