/// Local reminders, planned in pure Dart so the schedule is testable with an
/// injected clock. Nothing leaves the phone: the plan is handed to the
/// device's own notification scheduler (see notification_scheduler.dart).
///
/// The plan is rebuilt every time the app opens or the Story changes, so
/// "time since the app was last opened" is simply "time since [now]":
/// today (if not recorded) → the next two plan days → every 2 days →
/// every 4 days → one last "Whenever you're ready" → nothing until the
/// app is opened again.
library;

import 'dart:math' as math;

import 'clock.dart';
import 'homes.dart';
import 'pace.dart';
import 'reminder_lines.dart';
import 'story_state.dart';

class ReminderSettings {
  const ReminderSettings({
    this.enabled = false,
    this.minuteOfDay = 19 * 60,
    this.quietStart = 22 * 60,
    this.quietEnd = 8 * 60,
    this.clockNudge = true,
  });

  /// "Still clocked in?" after the target × 2 (optional, on by default).
  final bool clockNudge;

  final bool enabled;

  /// Daily reminder time, minutes after midnight.
  final int minuteOfDay;

  /// Quiet hours (may cross midnight). No notification lands inside them.
  final int quietStart, quietEnd;

  ReminderSettings copyWith({
    bool? enabled,
    int? minuteOfDay,
    int? quietStart,
    int? quietEnd,
    bool? clockNudge,
  }) => ReminderSettings(
    enabled: enabled ?? this.enabled,
    minuteOfDay: minuteOfDay ?? this.minuteOfDay,
    quietStart: quietStart ?? this.quietStart,
    quietEnd: quietEnd ?? this.quietEnd,
    clockNudge: clockNudge ?? this.clockNudge,
  );

  bool quiet(int minute) => quietStart == quietEnd
      ? false
      : quietStart < quietEnd
      ? minute >= quietStart && minute < quietEnd
      : minute >= quietStart || minute < quietEnd;

  /// [minute], moved out of quiet hours: to just before they start
  /// (an evening reminder stays the same evening).
  int outsideQuiet(int minute) {
    if (!quiet(minute)) return minute;
    final before = (quietStart - 30) % (24 * 60);
    return quiet(before) ? quietEnd : before;
  }

  Map<String, dynamic> toMap() => {
    'enabled': enabled,
    'minute': minuteOfDay,
    'quietStart': quietStart,
    'quietEnd': quietEnd,
    'clockNudge': clockNudge,
  };

  factory ReminderSettings.fromMap(Map? m) => m == null
      ? const ReminderSettings()
      : ReminderSettings(
          enabled: m['enabled'] == true,
          minuteOfDay: (m['minute'] as int?) ?? 19 * 60,
          quietStart: (m['quietStart'] as int?) ?? 22 * 60,
          quietEnd: (m['quietEnd'] as int?) ?? 8 * 60,
          clockNudge: m['clockNudge'] != false,
        );

  @override
  bool operator ==(Object other) =>
      other is ReminderSettings &&
      other.toMap().toString() == toMap().toString();
  @override
  int get hashCode => toMap().toString().hashCode;
}

enum NoticeKind { daily, lastCall, payday, pace, clock }

class PlannedNotice {
  const PlannedNotice(this.id, this.kind, this.at, this.title, this.body);
  final int id;
  final NoticeKind kind;
  final DateTime at;
  final String title, body;

  @override
  String toString() => '$id ${kind.name} $at "$body"';
}

class ReminderPlanner {
  ReminderPlanner._();

  /// Days after today for the daily reminders (plan days only, each moved
  /// to the next plan day if needed): daily, then every 2, then every 4.
  static const backoffDays = [1, 2, 4, 6, 10, 14];

  /// The last call comes this many days after the last reminder.
  static const lastCallAfter = 4;

  static List<PlannedNotice> plan(
    StoryState s,
    DateTime now,
    ReminderSettings settings,
  ) {
    if (!settings.enabled || !s.started || s.ended(now)) return const [];
    final today = dateOnly(now);
    final minute = settings.outsideQuiet(settings.minuteOfDay);
    DateTime at(DateTime day, int m) =>
        DateTime(day.year, day.month, day.day, m ~/ 60, m % 60);

    final days = <DateTime>[];
    // Clocked in: no daily reminder today (they're already on it).
    final todayOpen =
        s.clock == null &&
        s.scheduled(today) &&
        !s.paused(today) &&
        s.entry(dateKey(today)) == null &&
        at(today, minute).isAfter(now);
    if (todayOpen) days.add(today);
    for (final offset in backoffDays) {
      var d = addDays(today, offset);
      while (d.isBefore(s.finishDate) && !s.scheduled(d)) {
        d = addDays(d, 1);
      }
      if (!d.isBefore(s.finishDate)) break;
      if (days.isEmpty || d.isAfter(days.last)) days.add(d);
    }

    final title = s.homeInfo?.name ?? 'MyReality';
    final notices = <PlannedNotice>[];
    for (var i = 0; i < days.length; i++) {
      notices.add(
        PlannedNotice(
          100 + i,
          NoticeKind.daily,
          at(days[i], minute),
          title,
          dailyLine(s, days[i]),
        ),
      );
    }
    if (days.isNotEmpty) {
      notices.add(
        PlannedNotice(
          120,
          NoticeKind.lastCall,
          at(addDays(days.last, lastCallAfter), minute),
          title,
          ReminderLines.lastCall,
        ),
      );
    }
    final pay = payday(s, now, settings);
    if (pay != null) notices.add(pay);
    final week = weekly(s, now, settings);
    if (week != null) notices.add(week);
    final still = clockNudge(s, now, settings);
    if (still != null) notices.add(still);
    notices.sort((a, b) => a.at.compareTo(b.at));
    return notices;
  }

  /// One of the ~20 lines, picked by date so it varies day to day, filled
  /// from the user's real situation (a line that can't be filled is skipped).
  static String dailyLine(StoryState s, DateTime day) {
    final values = _values(s, day);
    final lines = ReminderLines.daily;
    final start = day.difference(DateTime(2026)).inDays.abs() % lines.length;
    for (var i = 0; i < lines.length; i++) {
      final line = ReminderLines.fill(
        lines[(start + i) % lines.length],
        values,
      );
      if (line != null) return line;
    }
    return 'Today’s plan is waiting. Start small.';
  }

  static Map<String, String?> _values(StoryState s, DateTime day) {
    final main = s.mainActivity;
    final name = main?.name.toLowerCase();
    final pay = s.nextPayday;
    final plan = s.planOn(day);
    final weight = plan.weight;
    final showUp = weight <= 0
        ? null
        : math.min(weight, ((weight * .15) / 5).ceil() * 5).clamp(5, 20);
    final home = s.homeInfo;
    final next = home == null ? null : Homes.nextAfter(home.id);
    return {
      'home': home?.name,
      'next': next?.name,
      'dream': s.dream.isEmpty ? null : s.dream,
      'payday': dateKey(pay) == dateKey(addDays(day, 1))
          ? 'tomorrow'
          : const [
              '',
              'Monday',
              'Tuesday',
              'Wednesday',
              'Thursday',
              'Friday',
              'Saturday',
              'Sunday',
            ][pay.weekday],
      // Only one-word activity names read well inside a sentence.
      'activity': name != null && !name.contains(' ') ? name : null,
      'minutes': plan.hasTimed && showUp != null ? '${showUp.round()}' : null,
    };
  }

  /// Good news on the next payday morning, computed from what's already
  /// recorded (the plan is rebuilt whenever more is recorded).
  static PlannedNotice? payday(
    StoryState s,
    DateTime now,
    ReminderSettings settings,
  ) {
    final day = s.nextPayday;
    if (!day.isAfter(dateOnly(now))) return null;
    final after = StoryState.fromMap(s.toMap())..settle(day);
    final landed = after.checking - s.checking;
    final next = s.home == null ? null : Homes.nextAfter(s.home!);
    final String body;
    // Catching up is the user's choice (Pay rent), so say it's possible.
    if (after.rentOwed > 0 &&
        after.stubs.length > s.stubs.length &&
        after.available >= after.rentOwed) {
      body = ReminderLines.fill(ReminderLines.paydayRent, {
        'amount': _money(math.max(0, landed)),
      })!;
    } else if (next != null &&
        !s.canMove(now, next.id) &&
        after.canMove(day, next.id)) {
      body = ReminderLines.fill(ReminderLines.paydayMove, {'next': next.name})!;
    } else if (after.stubs.length > s.stubs.length &&
        after.stubs.last.gross > 0) {
      body = ReminderLines.fill(ReminderLines.payday, {
        'amount': _money(after.stubs.last.net),
      })!;
    } else {
      return null;
    }
    final m = settings.outsideQuiet(9 * 60);
    return PlannedNotice(
      130,
      NoticeKind.payday,
      DateTime(day.year, day.month, day.day, m ~/ 60, m % 60),
      s.homeInfo?.name ?? 'MyReality',
      body,
    );
  }

  /// The weekly pace message, next Sunday at the reminder time.
  static PlannedNotice? weekly(
    StoryState s,
    DateTime now,
    ReminderSettings settings,
  ) {
    final pace = Pace.of(s, now);
    if (pace == null || (pace.weeks == null && !pace.stagnant)) return null;
    final today = dateOnly(now);
    var sunday = addDays(today, (7 - today.weekday) % 7);
    final m = settings.outsideQuiet(settings.minuteOfDay);
    var at = DateTime(sunday.year, sunday.month, sunday.day, m ~/ 60, m % 60);
    if (!at.isAfter(now)) {
      sunday = addDays(sunday, 7);
      at = DateTime(sunday.year, sunday.month, sunday.day, m ~/ 60, m % 60);
    }
    if (!sunday.isBefore(s.finishDate)) return null;
    return PlannedNotice(
      140,
      NoticeKind.pace,
      at,
      s.homeInfo?.name ?? 'MyReality',
      pace.text,
    );
  }

  /// "Still clocked in?" once the session reaches the target × 2 (skipped
  /// if that lands in quiet hours or has passed).
  static PlannedNotice? clockNudge(
    StoryState s,
    DateTime now,
    ReminderSettings settings,
  ) {
    final c = s.clock;
    if (c == null || !settings.clockNudge) return null;
    final at = c.start.add(
      Duration(minutes: s.clockTarget * Clock.nudgeFactor),
    );
    if (!at.isAfter(now) || settings.quiet(at.hour * 60 + at.minute)) {
      return null;
    }
    final a = s.clockActivity;
    return PlannedNotice(
      150,
      NoticeKind.clock,
      at,
      a == null ? 'MyReality' : Clock.away(a),
      ReminderLines.stillClockedIn,
    );
  }

  static String _money(int cents) => '\$${(cents / 100).toStringAsFixed(2)}';
}
