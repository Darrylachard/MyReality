import 'dart:math' as math;

import 'activities.dart';
import 'clock.dart';
import 'daily_progress.dart';
import 'homes.dart';
import 'journey.dart';
import 'raises.dart';
import 'shop_catalog.dart';

String dateKey(DateTime value) {
  final d = value.toLocal();
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime addDays(DateTime d, int count) =>
    DateTime(d.year, d.month, d.day + count);

/// Fixed, deliberately narrow 2026 Ontario simulation: weekly regular pay,
/// standard personal credits, CPP-eligible adult, one three-week employer.
/// Maximum prototype wage is $22.30 (six raises, see raises.dart), about
/// $46k a year, so higher brackets / annual caps cannot be reached. Do not reuse this as a general-purpose payroll calculator.
class PayStub {
  final String periodStart, periodEnd, payday;
  final int gross, federal, ontario, cpp, ei;
  final double hours;
  final int wage;
  int get deductions => federal + ontario + cpp + ei;
  int get net => gross - deductions;

  PayStub({
    required this.periodStart,
    required this.periodEnd,
    required this.payday,
    required this.gross,
    required this.federal,
    required this.ontario,
    required this.cpp,
    required this.ei,
    required this.hours,
    required this.wage,
  });

  factory PayStub.calculate(
    String start,
    String end,
    String payday,
    int gross,
    double hours,
    int wage,
  ) {
    if (gross < 0 || gross > Raises.topWage * 40) {
      throw StateError('Pay is outside the app’s limits');
    }
    final g = gross / 100;
    final cpp = (math.max(0, g - 67.30) * .0595 * 100).round();
    final ei = (g * .0163 * 100).round();
    final enhanced = cpp / 100 * .01 / .0595;
    final base = cpp / 100 * .0495 / .0595;
    final annual = 52 * (g - enhanced);
    final federal =
        (math.max(
                  0,
                  .14 *
                      (annual -
                          16452 -
                          math.min(1501, g * 52) -
                          52 * (base + ei / 100)),
                ) /
                52 *
                100)
            .round();
    final basic = math.max(
      0.0,
      .0505 * (annual - 12989 - 52 * (base + ei / 100)),
    );
    final reduction = math.min(basic, math.max(0.0, 600 - basic));
    final health = annual <= 20000
        ? 0.0
        : annual <= 36000
        ? math.min(300.0, .06 * (annual - 20000))
        : math.min(450.0, 300 + .06 * (annual - 36000));
    final ontario = ((basic - reduction + health) / 52 * 100).round();
    return PayStub(
      periodStart: start,
      periodEnd: end,
      payday: payday,
      gross: gross,
      federal: federal,
      ontario: ontario,
      cpp: cpp,
      ei: ei,
      hours: hours,
      wage: wage,
    );
  }

  Map<String, dynamic> toMap() => {
    'start': periodStart,
    'end': periodEnd,
    'payday': payday,
    'gross': gross,
    'federal': federal,
    'ontario': ontario,
    'cpp': cpp,
    'ei': ei,
    'hours': hours,
    'wage': wage,
    'rules': 'Ontario-2026-prototype-v1',
  };
  factory PayStub.fromMap(Map m) => PayStub(
    periodStart: m['start'],
    periodEnd: m['end'],
    payday: m['payday'],
    gross: m['gross'],
    federal: m['federal'],
    ontario: m['ontario'],
    cpp: m['cpp'],
    ei: m['ei'],
    hours: (m['hours'] as num).toDouble(),
    wage: m['wage'],
  );
}

class WorkEntry {
  final String day, note, reason;

  /// Minutes recorded on timed activities that day (all of them).
  final int minutes, wage;
  final bool legacy;

  /// Per activity: minutes for a timed one, 1 for a done habit. Empty for
  /// entries saved before activities existed: then [minutes] belong to the
  /// Story's first timed activity ("Coding" after migration).
  final Map<String, int> items;

  WorkEntry(
    this.day,
    this.minutes,
    this.note,
    this.reason,
    this.wage, {
    this.legacy = false,
    this.items = const {},
  });
  Map<String, dynamic> toMap() => {
    'day': day,
    'minutes': minutes,
    'note': note,
    'reason': reason,
    'wage': wage,
    'legacy': legacy,
    // Added Dec 2026 (activities); optional on load.
    if (items.isNotEmpty) 'items': items,
  };
  factory WorkEntry.fromMap(Map m) => WorkEntry(
    m['day'],
    m['minutes'],
    m['note'],
    m['reason'],
    m['wage'],
    legacy: m['legacy'] ?? false,
    items: {
      for (final e in ((m['items'] as Map?) ?? const {}).entries)
        e.key as String: e.value as int,
    },
  );
}

class MoneyEntry {
  final String id, day, title, account, category;
  final int cents;
  MoneyEntry(
    this.id,
    this.day,
    this.title,
    this.account,
    this.category,
    this.cents,
  );
  Map<String, dynamic> toMap() => {
    'id': id,
    'day': day,
    'title': title,
    'account': account,
    'category': category,
    'cents': cents,
  };
  factory MoneyEntry.fromMap(Map m) => MoneyEntry(
    m['id'],
    m['day'],
    m['title'],
    m['account'],
    m['category'],
    m['cents'],
  );
}

/// A weekly subscription. Active ones are charged each payday after payroll
/// and essentials; one Checking can't cover is paused (no debt, Savings
/// untouched) and retried next payday. Cancelling removes it.
class Subscription {
  final String id, since;
  bool paused;
  String? lastCharged;
  Subscription(this.id, this.since, {this.paused = false, this.lastCharged});
  Map<String, dynamic> toMap() => {
    'id': id,
    'since': since,
    'paused': paused,
    'lastCharged': lastCharged,
  };
  factory Subscription.fromMap(Map m) => Subscription(
    m['id'],
    m['since'],
    paused: m['paused'] ?? false,
    lastCharged: m['lastCharged'],
  );
}

/// A local, in-app message (not real email). [action] is 'payRent' for a
/// message with a Pay button.
class InboxMessage {
  final String id, from, subject, body, day;
  final String? action;
  bool read;
  InboxMessage(
    this.id,
    this.from,
    this.subject,
    this.body,
    this.day, {
    this.action,
    this.read = false,
  });
  Map<String, dynamic> toMap() => {
    'id': id,
    'from': from,
    'subject': subject,
    'body': body,
    'day': day,
    'action': action,
    'read': read,
  };
  factory InboxMessage.fromMap(Map m) => InboxMessage(
    m['id'],
    m['from'],
    m['subject'],
    m['body'],
    m['day'],
    action: m['action'],
    read: m['read'] ?? false,
  );
}

/// One requirement for moving into a home, for the checklist on screen.
class MoveRequirement {
  const MoveRequirement(this.label, this.met, {this.progress});
  final String label;
  final bool met;

  /// Optional "2 of 3" style progress.
  final String? progress;
}

/// Streak replay result (see [StoryState.streakState]).
class StreakState {
  const StreakState(
    this.streak,
    this.longest,
    this.shields,
    this.shieldUsedOn,
    this.shieldEarnedOn,
  );
  final int streak, longest, shields;
  final List<String> shieldUsedOn, shieldEarnedOn;
}

/// A finished Story, kept read-only so its history stays viewable.
class PastStory {
  PastStory(this.data);
  final Map<String, dynamic> data;
  int get number => data['number'];
  String get title => data['title'];
  String get deliverable => data['deliverable'];
  String get start => data['start'];
  String get home => data['home'] ?? Homes.firstApartment;
  double get progress => (data['progress'] as num).toDouble();
  int get targetMet => data['targetMet'];
  int get scheduled => data['scheduled'];
  int get netCents => data['net'];
  bool get deliverableDone => data['done'] ?? false;
  bool get raise => data['raise'] != null;

  /// The full Story, rebuilt for read-only views (pay statements, days)
  /// and the journey's consistency. Built once.
  late final StoryState story = StoryState.fromMap({
    ...StoryState().toMap()..remove('activities'),
    'days': 21,
    ...data,
    'version': 1,
  });

  /// Each counted plan day of this finished Story and its completion
  /// (paused days left out). Built once, for the journey's consistency.
  late final List<(DateTime, double)> dueFractions = [
    for (final d in story.dueDays(story.finishDate))
      (d, story.fraction(story.entry(dateKey(d)))),
  ];
}

/// Persist the entire command result in one Hive value. Ledger balances are
/// derived; a purchase, transfer or payroll cannot commit only half its state.
class StoryState {
  String? start;
  String title = 'My first Story';
  String why = '';
  String deliverable = 'One real step I can show';
  int targetMinutes = 120;
  int goalCents = 40000;
  String reward = 'My upgraded workspace';
  bool deliverableDone = false;

  /// Story-only: the payday of the first raise earned in this Story (shown
  /// in its history). Wages come from [raises].
  String? raisedFrom;

  /// Life state (task 13): consistency raises, kept for good.
  List<Raise> raises = [];

  /// Raises the user has seen celebrated (the rest show on next open).
  int raisesSeen = 0;

  /// Life state (task 13): how the user usually gets there. Null until
  /// chosen (walking is assumed).
  String? commuteName;
  Commute get commute => Commute.byName(commuteName);

  /// Story-only: the daily plan. Saves from before activities existed load
  /// as one timed activity, "Coding", with the old target, Mon–Fri.
  List<Activity> activities = [Activity.legacyCoding(120)];

  /// Story-only: "Life happens" pause days (date key → reason).
  Map<String, String> pauses = {};

  /// The open clock-in session, if any (only its start time is stored).
  ClockSession? clock;
  Map<String, dynamic>? avatar;

  /// Life state (kept across Stories): reminder settings (see reminders.dart)
  /// and the user's dream goal.
  Map<String, dynamic> reminders = {};
  String dream = '';
  String dreamReward = '';

  /// Room props earned by effort (kept for good, see room_props.dart) and
  /// the ones the user chose to hide.
  Set<String> propsEarned = {};
  Set<String> propsHidden = {};
  List<WorkEntry> work = [];
  List<PayStub> stubs = [];
  List<MoneyEntry> ledger = [];
  List<String> owned = [];
  List<Subscription> subscriptions = [];
  List<String> legacyDays = [];
  int? legacyStatement;
  int arrears = 0;

  // Life state (added Dec 2026): outlives a Story. Ledger (Checking and
  // Savings), owned items, subscriptions, arrears and avatar also carry over.
  /// Current home id; null only for a brand-new user before their first
  /// Story (they pick a start). Older saves load as First apartment.
  String? home;
  String? startHome;
  List<String> homesLived = [];

  /// Rent on hold: owed, no interest, no fees. Only blocks moving up.
  int rentOwed = 0;

  /// Paydays in a row that ended with rent still on hold (spaces reminders).
  int holdPaydays = 0;
  List<InboxMessage> inbox = [];
  List<PastStory> history = [];

  /// Story-only: whether this Story pays rent. False for a Story begun
  /// before rent existed, so an existing user is never made worse off.
  bool rentApplies = false;

  // Life state (Dec 12 2026, "your goal sets the pace"; see journey.dart).
  /// The goal length in months (1–12). Null only for a save from before
  /// goals existed, until the user answers or skips the one-time question
  /// (skipping means [Journey.defaultMonths]).
  int? goalMonths;

  /// When the current journey began (date key). Null for an old save: the
  /// journey then counts from the first Story.
  String? journeyStartKey;

  /// The ladder rung the current journey began on (0 for the first one).
  int journeyFromRung = 0;

  /// The user saw the end-of-journey celebration and chose to keep going.
  bool journeyAck = false;

  /// Story-only: the chapter's length in days (21; 28 for a 1-month goal).
  int storyDays = 21;

  // Life state (Dec 22 2026, task 17); optional on load.
  /// The one-time $30 "Moving-in money" was given (or can never be: set on
  /// a restored backup). Once in a lifetime.
  bool startGiftDone = false;

  /// One-time Home notes the user has seen or dismissed (ids).
  Set<String> tipsSeen = {};

  static const startGiftCents = 3000;
  static const startGiftId = 'gift:start';

  /// Debug fixtures only: off while sample saves are built, so each keeps
  /// the money it was written for.
  static bool startGiftEnabled = true;

  /// A brand-new user: no history, no ledger, no work, nothing migrated.
  bool get startGiftEligible =>
      startGiftEnabled &&
      !startGiftDone &&
      !started &&
      home == null &&
      history.isEmpty &&
      ledger.isEmpty &&
      work.isEmpty &&
      stubs.isEmpty &&
      legacyDays.isEmpty &&
      legacyStatement == null;

  int get goal => goalMonths ?? Journey.defaultMonths;

  /// An existing user who hasn't been asked how long their goal is.
  bool get needsGoalQuestion =>
      goalMonths == null && (started || history.isNotEmpty);

  /// The journey's first day: set explicitly, or the first Story's start.
  DateTime? get journeyStart {
    if (journeyStartKey != null) return DateTime.parse(journeyStartKey!);
    if (history.isNotEmpty) return DateTime.parse(history.first.start);
    return started ? startDate : null;
  }

  int get journeyDays => Journey.daysFor(goal);
  int get journeyWeeks => Journey.weeksFor(goal);
  DateTime? get journeyEnd {
    final js = journeyStart;
    return js == null ? null : addDays(js, journeyDays);
  }

  /// Days since the journey began (0 on its first day, never negative).
  int journeyDay(DateTime now) {
    final js = journeyStart;
    if (js == null) return 0;
    return math.max(0, dateOnly(now).difference(js).inDays);
  }

  /// "Week 5 of 13": the current journey week, 1 to [journeyWeeks].
  int journeyWeek(DateTime now) =>
      math.min(journeyWeeks, Journey.weekOfDay(journeyDay(now)));

  /// When [home] unlocks on this journey (null before any Story).
  DateTime? unlockDate(HomeInfo home) {
    final js = journeyStart;
    if (js == null) return null;
    return addDays(
      js,
      Journey.unlockDay(home.rung, goal, fromRung: journeyFromRung),
    );
  }

  /// The journey's consistency: average weighted completion of every due
  /// plan day since the journey began, across its Stories (paused days are
  /// left out, so they neither help nor hurt). Returns (average, days).
  (double, int) journeyScore(DateTime now) {
    final from = journeyStart;
    if (from == null) return (0, 0);
    var sum = 0.0;
    var n = 0;
    for (final p in history) {
      for (final (d, f) in p.dueFractions) {
        if (d.isBefore(from)) continue;
        sum += f;
        n++;
      }
    }
    if (started) {
      for (final d in dueDays(now)) {
        if (d.isBefore(from)) continue;
        sum += fraction(entry(dateKey(d)));
        n++;
      }
    }
    return (n == 0 ? 0.0 : sum / n, n);
  }

  double journeyConsistency(DateTime now) => journeyScore(now).$1;

  /// Reached the top of the ladder on this journey.
  bool get reachedHouse =>
      (homeInfo?.rung ?? 0) >= Homes.topRung && journeyFromRung < Homes.topRung;

  /// The journey is over: the house reached, or its end date passed.
  bool journeyComplete(DateTime now) {
    final end = journeyEnd;
    if (end == null) return false;
    return reachedHouse || !dateOnly(now).isBefore(end);
  }

  /// Time for the celebration and "What's next?".
  bool showJourneyEnd(DateTime now) => journeyComplete(now) && !journeyAck;

  /// The deposit for [home] on this goal (0 for a home lived in before).
  int depositFor(HomeInfo home) =>
      homesLived.contains(home.id) ? 0 : home.depositFor(goal);

  /// Sets (or changes) the goal length. A change mid-journey keeps the same
  /// start, so it changes the pace from today; nothing earned is lost. The
  /// new end must still be ahead (except for the first answer of an
  /// existing user, whose journey counts from their first Story).
  void setGoal(DateTime now, int months) {
    if (months < Journey.minMonths || months > Journey.maxMonths) {
      throw ArgumentError('Pick 1 to 12 months');
    }
    final js = journeyStart;
    if (goalMonths != null && js != null && !journeyComplete(now)) {
      final end = addDays(js, Journey.daysFor(months));
      if (!end.isAfter(dateOnly(now))) {
        throw ArgumentError(
          'You’re in week ${journeyWeek(now)}: pick a longer goal',
        );
      }
    }
    goalMonths = months;
    if (js != null) journeyStartKey = dateKey(js);
  }

  /// "What's next?": a new goal from today, climbing on from this home.
  /// Home, money, things and history all stay.
  void newJourney(DateTime now, int months) {
    if (months < Journey.minMonths || months > Journey.maxMonths) {
      throw ArgumentError('Pick 1 to 12 months');
    }
    goalMonths = months;
    journeyStartKey = dateKey(now);
    journeyFromRung = homeInfo?.rung ?? 0;
    journeyAck = false;
  }

  // TRANSPORT LADDER HOOK (later, for long-term users, VISION.md): after
  // the house, a second ladder (walk → bus/rideshare → bike → used car →
  // dream car) would continue the journey here. Not built yet.

  HomeInfo? get homeInfo => Homes.byId(home);
  int get unreadCount => inbox.where((m) => !m.read).length;
  int get storyNumber => history.length + 1;
  int storiesCompleted(DateTime now) => history.length + (ended(now) ? 1 : 0);

  bool get started => start != null;
  DateTime get startDate => DateTime.parse(start!);
  // Inclusive [storyDays]-day Story; the next date is the final settlement
  // boundary.
  DateTime get finishDate => addDays(startDate, storyDays);
  DateTime get lastDate => addDays(finishDate, -1);
  bool ended(DateTime now) => started && !dateOnly(now).isBefore(finishDate);
  int balance(String account) =>
      ledger.where((e) => e.account == account).fold(0, (n, e) => n + e.cents);
  int get checking => balance('checking');
  int get savings => balance('savings');
  int get available => math.max(0, checking - arrears);

  /// The part of the moving-in money not yet spent in the Shop.
  int get giftUnspent {
    if (!ledger.any((e) => e.id == startGiftId)) return 0;
    final spent = ledger
        .where(
          (e) =>
              e.cents < 0 &&
              (e.category == 'food' ||
                  e.category == 'subscription' ||
                  e.id.startsWith('buy:')),
        )
        .fold(0, (n, e) => n - e.cents);
    return math.max(0, startGiftCents - spent);
  }

  /// Savings as they count toward a deposit: the unspent moving-in money
  /// never helps, so homes open no sooner than without it (task 17).
  int get depositSavings =>
      math.max(0, math.min(savings, savings + checking - giftUnspent));
  WorkEntry? entry(String day) {
    for (final e in work) {
      if (e.day == day) return e;
    }
    return null;
  }

  /// Weekdays with planned effort: the days of the timed activities, or of
  /// the habits in a habits-only Story. Habits count on these days only.
  Set<int> get planDays {
    final timed = activities.where((a) => a.timed);
    return {for (final a in timed.isEmpty ? activities : timed) ...a.days};
  }

  bool scheduled(DateTime date) =>
      started &&
      !date.isBefore(startDate) &&
      date.isBefore(finishDate) &&
      planDays.contains(date.weekday);

  /// The activities planned on [date] (empty on a rest day).
  DayPlan planOn(DateTime date) => DayPlan(
    planDays.contains(date.weekday)
        ? activities.where((a) => a.on(date))
        : const <Activity>[],
  );

  /// The main timed activity: where minutes from [record] go.
  Activity? get mainActivity {
    for (final a in activities) {
      if (a.timed) return a;
    }
    return null;
  }

  /// What was done in [e], per activity id.
  Map<String, int> doneIn(WorkEntry? e) {
    if (e == null) return const {};
    if (e.items.isNotEmpty) return e.items;
    final main = mainActivity;
    return main == null ? const {} : {main.id: e.minutes};
  }

  DayPlan _planFor(WorkEntry? e, DateTime? date) {
    final d = date ?? (e == null ? null : DateTime.parse(e.day));
    if (d != null) {
      final plan = planOn(d);
      if (!plan.isEmpty) return plan;
    }
    // No date (or an unplanned one): the first planned weekday's plan.
    final days = planDays.toList()..sort();
    return DayPlan(
      activities.where((a) => days.isEmpty || a.days.contains(days.first)),
    );
  }

  List<DateTime> get scheduledDays => !started
      ? []
      : [
          for (var i = 0; i < storyDays; i++)
            if (scheduled(addDays(startDate, i))) addDays(startDate, i),
        ];

  /// The day's weighted completion (0–1): what pay, progress, streaks and
  /// the raise use.
  double fraction(WorkEntry? e) =>
      e == null ? 0 : _planFor(e, null).completion(doneIn(e));

  /// Recognition for [e] (or for [date] when nothing is recorded yet).
  DailyProgress progressFor(WorkEntry? e, [DateTime? date]) {
    final plan = _planFor(e, date);
    final done = doneIn(e);
    final simple = plan.items.length == 1 && plan.hasTimed;
    return DailyProgress(
      actualMinutes: e == null ? 0 : plan.timedMinutes(done),
      targetMinutes: plan.timedTarget,
      credit: simple ? null : plan.credit(done),
      weight: simple ? null : plan.weight,
      needsMainEffort: !simple && plan.hasTimed,
    );
  }

  int participationDays(DateTime now) =>
      dueDays(now)
          .where((d) => progressFor(entry(dateKey(d))).participated)
          .length;
  int get targetMetDays => scheduledDays
      .where((d) => progressFor(entry(dateKey(d))).targetMet)
      .length;
  int grossFor(WorkEntry e) =>
      e.legacy ? 0 : (payFraction(e) * 8 * e.wage).round();

  /// What a day pays on: its completion, 0 on a paused day, plus the
  /// one-time welcome-back bonus (capped at a full day).
  double payFraction(WorkEntry? e) {
    if (e == null || pauses.containsKey(e.day)) return 0;
    final f = fraction(e);
    return welcomeBack(e.day) ? math.min(1.0, f + welcomeBackBonus) : f;
  }

  /// The hourly wage on [date]: the base plus every raise in effect.
  int wageOn(DateTime date) {
    final key = dateKey(date);
    return Raises.baseWage +
        raises
            .where((r) => r.from.compareTo(key) <= 0)
            .fold(0, (n, r) => n + r.cents);
  }

  /// Tests only: off to compare a journey with and without raises.
  static bool raisesEnabled = true;

  /// Raises earned on the current goal (journey).
  int get raisesThisGoal {
    final js = journeyStart;
    if (js == null) return 0;
    final key = dateKey(js);
    return raises.where((r) => r.goal == key).length;
  }

  /// Another raise is still possible on this goal and in a lifetime.
  bool get canEarnRaise =>
      raisesThisGoal < Raises.perGoal && raises.length < Raises.lifetime;

  /// Progress toward the next raise: full-day equivalents since the last
  /// raise on this goal and the recent average (paused days left out),
  /// counting plan days before [until] (default: all closed days).
  (double units, double recent) raiseProgress(DateTime until) {
    final js = journeyStart;
    if (js == null) return (0, 0);
    final since = raises.isEmpty ? null : raises.last.from;
    bool counts(DateTime d) =>
        !d.isBefore(js) &&
        d.isBefore(until) &&
        (since == null || dateKey(d).compareTo(since) >= 0);
    final days = <double>[
      for (final p in history)
        for (final (d, f) in p.dueFractions)
          if (counts(d)) f,
      for (final d in scheduledDays)
        if (counts(d) && !pauses.containsKey(dateKey(d)))
          fraction(entry(dateKey(d))),
    ];
    final units = days.fold<double>(0, (n, f) => n + f);
    final recent = days.length > Raises.recentDays
        ? days.sublist(days.length - Raises.recentDays)
        : days;
    final score = recent.isEmpty
        ? 0.0
        : recent.fold<double>(0, (n, f) => n + f) / recent.length;
    return (units, score);
  }

  /// On a payday: a raise when consistency earned one (10 full-day
  /// equivalents since the last raise at 90%+ recent completion). Takes
  /// effect from [end], the next pay period. Never taken away.
  void _checkRaise(DateTime end) {
    if (!raisesEnabled || !canEarnRaise) return;
    final (units, score) = raiseProgress(end);
    if (units < Raises.units - 1e-9 || score < Raises.recentBar - 1e-9) {
      return;
    }
    final from = dateKey(end);
    raises.add(
      Raise(from: from, goal: dateKey(journeyStart!), cents: Raises.stepCents),
    );
    raisedFrom ??= from;
    final wage = _money(wageOn(end));
    _send(
      'Work',
      'You earned a raise: $wage/h',
      'You kept showing up, day after day. From this pay period you earn '
          '$wage an hour. Consistency pays. Treat yourself a little. '
          '– Sam, your manager',
      from,
      id: 'raise:$from',
    );
  }

  /// Plan days that count so far: closed ones and today once recorded.
  /// Paused days never count (no penalty, no progress lost).
  List<DateTime> dueDays(DateTime now) => scheduledDays
      .where(
        (d) =>
            !pauses.containsKey(dateKey(d)) &&
            (d.isBefore(dateOnly(now)) ||
                (dateKey(d) == dateKey(now) && entry(dateKey(d)) != null)),
      )
      .toList();
  double consistency(DateTime now) {
    final days = dueDays(now);
    return days.isEmpty
        ? 0
        : days.fold<double>(0, (n, d) => n + fraction(entry(dateKey(d)))) /
              days.length;
  }

  int streak(DateTime now) => streakState(now).streak;

  int get longestStreak => streakState(finishDate).longest;

  /// Streak and streak shields, replayed from the recorded days up to
  /// [now]. Target Met extends the streak; a paused day is skipped (frozen);
  /// a closed day below target uses a shield if one is held, otherwise
  /// breaks the streak. Every [shieldRun] Target-Met days in a row earn a
  /// shield (hold at most [maxShields]). An unfinished today never breaks.
  StreakState streakState(DateTime now) {
    final today = dateOnly(now);
    var streak = 0, longest = 0, run = 0, shields = 0;
    final used = <String>[], earned = <String>[];
    for (final d in scheduledDays) {
      if (d.isAfter(today)) break;
      final key = dateKey(d);
      if (pauses.containsKey(key)) continue;
      if (fraction(entry(key)) >= 1) {
        streak++;
        longest = math.max(longest, streak);
        if (++run == shieldRun) {
          run = 0;
          if (shields < maxShields) {
            shields++;
            earned.add(key);
          }
        }
      } else if (d == today) {
        break;
      } else if (shields > 0) {
        shields--;
        used.add(key);
      } else {
        streak = 0;
        run = 0;
      }
    }
    return StreakState(streak, longest, shields, used, earned);
  }

  // Safety net (Dec 2026). Constants are easy to tune.
  static const maxPauses = 3;

  /// Essentials per scheduled plan day, and the most arrears can reach
  /// (one starter week). No late fees.
  static const essentialsPerDay = 6000;
  static const maxArrears = 30000;
  static const shieldRun = 5;
  static const maxShields = 2;
  static const welcomeBackBonus = .10;
  static const welcomeBackGap = 2;

  int get pausesLeft => math.max(0, maxPauses - pauses.length);
  bool paused(DateTime date) => pauses.containsKey(dateKey(date));

  /// Whether [day] is the first recorded day after at least
  /// [welcomeBackGap] missed plan days (paused days don't count either way),
  /// following some earlier effort in this Story.
  bool welcomeBack(String day) {
    final e = entry(day);
    if (e == null || pauses.containsKey(day) || fraction(e) <= 0) return false;
    var missed = 0;
    for (final d in scheduledDays.reversed) {
      final key = dateKey(d);
      if (key.compareTo(day) >= 0 || pauses.containsKey(key)) continue;
      if (fraction(entry(key)) > 0) return missed >= welcomeBackGap;
      missed++;
    }
    return false;
  }

  /// "Life happens": today doesn't count as missed. The streak is frozen,
  /// there's no Show-Up penalty and no pay for the day. Essentials and rent
  /// are unchanged (rent goes on hold if Checking is short, as always).
  void pause(DateTime now, String reason) {
    final d = dateOnly(now), key = dateKey(now);
    if (!scheduled(d)) throw StateError('Today isn’t a plan day');
    if (settledDay(d)) throw StateError('This day is settled and locked');
    if (pauses.containsKey(key)) throw StateError('Today is already paused');
    if (pausesLeft == 0) throw StateError('No pause days left this Story');
    if (clock != null) throw StateError('You’re clocked in. Clock out first.');
    final e = entry(key);
    if (e?.legacy == true || progressFor(e, d).participated) {
      throw StateError('You already showed up today, so today counts');
    }
    pauses[key] = reason;
  }

  /// Undoes today's pause (the pause day is given back).
  void unpause(DateTime now) {
    final key = dateKey(now);
    if (settledDay(dateOnly(now))) {
      throw StateError('This day is settled and locked');
    }
    if (pauses.remove(key) == null) throw StateError('Today isn’t paused');
  }

  int get pendingGross =>
      work.fold(0, (n, e) => n + grossFor(e)) -
      stubs.fold(0, (n, p) => n + p.gross);

  factory StoryState.fromLegacy(Map? legacy) {
    final s = StoryState();
    if (legacy != null) {
      // An existing user: no start question, First apartment.
      s.home = s.startHome = Homes.firstApartment;
      s.homesLived = [Homes.firstApartment];
      s.legacyDays = List<String>.from(legacy['completedDays'] as List);
      s.legacyStatement = legacy['lastStatementCents'] as int?;
      s.ledger.add(
        MoneyEntry(
          'legacy-opening',
          '',
          'Opening balance from previous version',
          'checking',
          'opening',
          legacy['balanceCents'] as int,
        ),
      );
    }
    return s;
  }
  StoryState();

  void begin(
    DateTime now, {
    required String name,
    required String outcome,
    required String reason,
    int minutes = 120,
    required bool nextMonday,
    String? startHome,
    List<Activity>? activities,
    int? goalMonths,
  }) {
    if (started) throw StateError('You already have a Story running');
    final plan = activities ?? [Activity.legacyCoding(minutes)];
    validatePlan(plan);
    final chosen = home ?? startHome ?? Homes.firstApartment;
    if (Homes.byId(chosen)?.starter != true && home == null) {
      throw ArgumentError('Choose where your story starts');
    }
    final gift = startGiftEligible;
    if (name.trim().isEmpty || outcome.trim().isEmpty) {
      throw ArgumentError('Name your Story and say what you’ll finish');
    }
    if (goalMonths != null &&
        (goalMonths < Journey.minMonths || goalMonths > Journey.maxMonths)) {
      throw ArgumentError('Pick 1 to 12 months');
    }
    final today = dateOnly(now);
    final first = nextMonday ? addDays(today, 8 - today.weekday) : today;
    start = dateKey(first);
    // A new user picks the length at setup (3 months if not given). An
    // existing user who hasn't answered yet keeps null until they do.
    if (this.goalMonths == null && (goalMonths != null || history.isEmpty)) {
      this.goalMonths = goalMonths ?? Journey.defaultMonths;
    }
    // The journey starts with the first Story (an existing user's too).
    journeyStartKey ??= history.isEmpty ? start : history.first.start;
    storyDays = Journey.storyDaysFor(goal);
    title = name.trim();
    deliverable = outcome.trim();
    why = reason.trim();
    this.activities = List.of(plan);
    targetMinutes = mainActivity?.minutes ?? 0;
    if (home == null) {
      home = this.startHome = chosen;
      homesLived = [chosen];
    }
    rentApplies = true;
    // A little money to start, so day one can include a treat. Not pay: no
    // tax, no statement, not in earnings or raises.
    if (gift) {
      ledger.add(
        MoneyEntry(
          startGiftId,
          dateKey(today),
          'Moving-in money',
          'checking',
          'gift',
          startGiftCents,
        ),
      );
      startGiftDone = true;
    }
    if (legacyDays.contains(dateKey(today)) &&
        scheduled(today) &&
        mainActivity != null) {
      work.add(
        WorkEntry(
          dateKey(today),
          targetMinutes,
          'Check-in completed before migration; already paid.',
          '',
          Raises.baseWage,
          legacy: true,
        ),
      );
    }
  }

  static const maxActivities = 12;

  /// The smallest daily plan, in "minutes" (a habit counts 10): small and
  /// reachable, but still showing up.
  static const minPlanMinutes = 15;

  /// Throws ArgumentError with short user-facing copy if [plan] can't be a
  /// Story's daily plan.
  static void validatePlan(List<Activity> plan) {
    if (plan.isEmpty) throw ArgumentError('Add at least one activity');
    if (plan.length > maxActivities) {
      throw ArgumentError('Keep it to $maxActivities activities or fewer');
    }
    if (plan.map((a) => a.id).toSet().length != plan.length) {
      throw ArgumentError('Each activity needs its own name');
    }
    for (final a in plan) {
      if (a.name.trim().isEmpty || a.name.length > 40) {
        throw ArgumentError('Give each activity a short name');
      }
      if (a.days.isEmpty || a.days.any((d) => d < 1 || d > 7)) {
        throw ArgumentError('Pick at least one day for ${a.name}');
      }
      if (a.timed && (a.minutes < 15 || a.minutes > 480)) {
        throw ArgumentError('${a.name}: choose 15–480 minutes');
      }
    }
    if (!plan.any((a) => a.timed) && plan.length < 3) {
      // One tap shouldn't be a whole day's work.
      throw ArgumentError('Add a timed activity or at least 3 habits');
    }
    final timed = plan.where((a) => a.timed);
    final days = {for (final a in timed.isEmpty ? plan : timed) ...a.days};
    for (final d in days) {
      final weight = DayPlan(plan.where((a) => a.days.contains(d))).weight;
      if (weight < minPlanMinutes) {
        throw ArgumentError(
          'Plan at least $minPlanMinutes minutes a day (a habit counts 10)',
        );
      }
    }
  }

  bool settledDay(DateTime date) {
    final key = dateKey(date);
    return stubs.any(
      (p) =>
          key.compareTo(p.periodStart) >= 0 && key.compareTo(p.periodEnd) <= 0,
    );
  }

  /// Records today's total on the main timed activity (other activities and
  /// habits recorded today are kept).
  void record(
    DateTime now,
    int minutes,
    String note,
    String reason, {
    String? expectedDay,
  }) {
    final main = mainActivity;
    if (main == null) throw StateError('This Story has no timed activity');
    recordDay(
      now,
      {...doneIn(entry(dateKey(now))), main.id: minutes},
      note,
      reason,
      expectedDay: expectedDay,
    );
  }

  /// Records today's totals per activity (minutes for timed, 1 for a done
  /// habit). Totals replace earlier ones and can't go down; a checked habit
  /// stays checked. Settled days are locked.
  void recordDay(
    DateTime now,
    Map<String, int> items,
    String note,
    String reason, {
    String? expectedDay,
  }) {
    if (expectedDay != null && dateKey(now) != expectedDay) {
      throw StateError(
        'The date changed. Reopen the form for today before saving.',
      );
    }
    _writeDay(dateOnly(now), items, note, reason);
  }

  void _writeDay(
    DateTime d,
    Map<String, int> items,
    String note,
    String reason,
  ) {
    final key = dateKey(d);
    if (!scheduled(d)) {
      throw StateError('Effort can only be recorded on a plan day');
    }
    if (settledDay(d)) {
      throw StateError(
        'This day belongs to a settled pay period and is locked',
      );
    }
    if (pauses.containsKey(key)) {
      throw StateError('Today is paused. Undo the pause to record.');
    }
    final previous = entry(key);
    if (previous?.legacy == true) {
      throw StateError('Today’s earlier check-in has already been paid');
    }
    final plan = planOn(d);
    final before = doneIn(previous);
    final merged = <String, int>{};
    for (final a in plan.items) {
      final old = before[a.id] ?? 0;
      final value = items[a.id] ?? old;
      if (value < old) {
        throw ArgumentError(
          a.timed
              ? 'Record your total for today, at least $old min'
              : 'A habit you checked today stays checked',
        );
      }
      if (value < 0 ||
          (a.timed && value > DailyProgress.maximumDailyMinutes) ||
          (!a.timed && value > 1)) {
        throw ArgumentError('Record your total for today, up to 1440 minutes');
      }
      if (value > 0) merged[a.id] = value;
    }
    final minutes = plan.timedMinutes(merged);
    if (minutes > DailyProgress.maximumDailyMinutes) {
      throw ArgumentError('Record your total for today, up to 1440 minutes');
    }
    work.removeWhere((e) => e.day == key);
    work.add(
      WorkEntry(key, minutes, note.trim(), reason, wageOn(d), items: merged),
    );
  }

  /// Clock in on a timed activity planned today. Only the start time is
  /// stored; one activity at a time.
  void clockIn(DateTime now, String activityId) {
    final d = dateOnly(now), key = dateKey(now);
    if (clock != null) throw StateError('You’re already clocked in');
    if (!started || ended(now) || !scheduled(d)) {
      throw StateError('You can clock in on a plan day');
    }
    if (settledDay(d)) throw StateError('This day is settled and locked');
    if (pauses.containsKey(key)) {
      throw StateError('Today is paused. Undo the pause to clock in.');
    }
    if (entry(key)?.legacy == true) {
      throw StateError('Today’s earlier check-in has already been paid');
    }
    final a = planOn(d).items.where((a) => a.id == activityId && a.timed);
    if (a.isEmpty) throw StateError('Pick a timed activity planned today');
    clock = ClockSession(
      activityId,
      DateTime(now.year, now.month, now.day, now.hour, now.minute, now.second),
    );
  }

  /// The activity of the open session (null if none or it was removed).
  /// Changes where an activity happens (any time; it never changes pay or
  /// progress). Refused while clocked in to it.
  void setPlace(String activityId, Place place) {
    final i = activities.indexWhere((a) => a.id == activityId);
    if (i < 0 || !activities[i].timed) throw StateError('Activity not found');
    if (clock?.activity == activityId) {
      throw StateError('You’re clocked in. Clock out first.');
    }
    activities[i] = activities[i].copyWith(place: place);
  }

  Activity? get clockActivity {
    final c = clock;
    if (c == null) return null;
    for (final a in activities) {
      if (a.id == c.activity) return a;
    }
    return null;
  }

  /// The open session's target: the activity's minutes (60 if unknown).
  int get clockTarget => math.max(15, clockActivity?.minutes ?? 60);

  /// Ask before crediting: open longer than the target × 3, or past midnight.
  bool clockForgot(DateTime now) {
    final c = clock;
    if (c == null) return false;
    return Clock.minutesBetween(c.start, now) >
            clockTarget * Clock.forgotFactor ||
        dateOnly(now).isAfter(dateOnly(c.start));
  }

  /// Clock out at [end] (default [now]). The minutes are added to the start
  /// day's total for the activity, under the usual rules: time after
  /// midnight doesn't count, the day holds at most 1,440 minutes, and a
  /// settled day stays locked (the session is closed with nothing added).
  ClockResult clockOut(DateTime now, {DateTime? end}) {
    final c = clock;
    if (c == null) throw StateError('You’re not clocked in');
    final stop = end ?? now;
    if (stop.isBefore(c.start)) {
      throw ArgumentError('The end time is before you clocked in');
    }
    if (stop.isAfter(now)) {
      throw ArgumentError('The end time can’t be later than now');
    }
    final d = dateOnly(c.start), key = dateKey(d);
    final midnight = addDays(d, 1);
    final credited = stop.isAfter(midnight) ? midnight : stop;
    final minutes = Clock.minutesBetween(c.start, credited);
    final late = Clock.minutesBetween(credited, stop);
    final previous = entry(key);
    final before = doneIn(previous);
    final old = before[c.activity] ?? 0;
    final plan = planOn(d);
    final planned = plan.items.any((a) => a.id == c.activity && a.timed);
    if (!planned ||
        settledDay(d) ||
        pauses.containsKey(key) ||
        previous?.legacy == true) {
      clock = null;
      return ClockResult(day: key, added: 0, total: old, locked: true);
    }
    final room = DailyProgress.maximumDailyMinutes - plan.timedMinutes(before);
    final added = math.max(0, math.min(minutes, room));
    clock = null;
    if (added > 0) {
      _writeDay(
        d,
        {...before, c.activity: old + added},
        previous?.note ?? '',
        previous?.reason ?? '',
      );
    }
    return ClockResult(
      day: key,
      added: added,
      total: old + added,
      afterMidnight: late,
      capped: added < minutes,
    );
  }

  /// Closes the open session without adding anything.
  void cancelClock() {
    if (clock == null) throw StateError('You’re not clocked in');
    clock = null;
  }

  /// A session started in [period]..[end) less than a day ago holds that
  /// period's payroll until it's clocked out (so a Sunday-evening session
  /// isn't locked out by Monday's settlement).
  bool _clockHolds(DateTime period, DateTime end, DateTime now) {
    final c = clock;
    if (c == null) return false;
    final d = dateOnly(c.start);
    return !d.isBefore(period) &&
        d.isBefore(end) &&
        now.difference(c.start) < const Duration(hours: 24);
  }

  DateTime get nextPayday {
    var period = addDays(startDate, 1 - startDate.weekday);
    while (stubs.any((p) => p.periodStart == dateKey(period))) {
      period = addDays(period, 7);
    }
    final monday = addDays(period, 7);
    return monday.isBefore(finishDate) ? monday : finishDate;
  }

  void settle(DateTime now) {
    if (!started) return;
    final today = dateOnly(now);
    for (
      var period = addDays(startDate, 1 - startDate.weekday);
      period.isBefore(finishDate);
      period = addDays(period, 7)
    ) {
      final monday = addDays(period, 7);
      final end = monday.isBefore(finishDate) ? monday : finishDate;
      if (today.isBefore(end) ||
          stubs.any((p) => p.periodStart == dateKey(period))) {
        continue;
      }
      if (_clockHolds(period, end, now)) continue;
      final entries = work
          .where(
            (e) =>
                e.day.compareTo(dateKey(period)) >= 0 &&
                e.day.compareTo(dateKey(end)) < 0,
          )
          .toList();
      final gross = entries.fold(0, (n, e) => n + grossFor(e));
      final hours = entries
          .where((e) => !e.legacy)
          .fold<double>(0, (n, e) => n + payFraction(e) * 8);
      final stub = PayStub.calculate(
        dateKey(period),
        dateKey(addDays(end, -1)),
        dateKey(end),
        gross,
        hours,
        wageOn(period),
      );
      stubs.add(stub);
      if (stub.net > 0) {
        ledger.add(
          MoneyEntry(
            'pay:${stub.periodStart}',
            stub.payday,
            'Weekly paycheck',
            'checking',
            'income',
            stub.net,
          ),
        );
      }
      // Simple prototype essentials: $60 per scheduled weekday, settled after
      // payroll. Arrears never exceed one $300 starter week; no late fees.
      // (Was $64 / $320 until task 13: tuned so ~50% effort covers
      // essentials and starter rent with little left over.)
      final days = scheduledDays
          .where((d) => !d.isBefore(period) && d.isBefore(end))
          .length;
      final due = arrears + days * essentialsPerDay;
      final paid = math.min(checking, due);
      if (paid > 0) {
        ledger.add(
          MoneyEntry(
            'bill:${stub.periodStart}',
            stub.payday,
            'Starter essentials',
            'checking',
            'expense',
            -paid,
          ),
        );
      }
      arrears = math.min(maxArrears, due - paid);
      _chargeRent(period, end);
      // The final settlement at Story end charges nothing new.
      if (end.isBefore(finishDate)) _billSubscriptions(dateKey(end));
      _checkRaise(end);
    }
  }

  /// Weekly rent for the Story days in [period, end), after essentials and
  /// before subscriptions. Paid from Checking only; whatever Checking can't
  /// cover goes on hold (owed, no interest or fees, the home is kept).
  void _chargeRent(DateTime period, DateTime end) {
    final info = homeInfo;
    if (!rentApplies || info == null) return;
    final from = period.isBefore(startDate) ? startDate : period;
    final days = end.difference(from).inDays.clamp(0, 7);
    final rent = (info.weeklyRentCents * days / 7).round();
    final payday = dateKey(end);
    final key = dateKey(period);
    if (rent > 0) {
      final paid = math.min(available, rent);
      if (paid > 0) {
        ledger.add(
          MoneyEntry(
            'rent:$key',
            payday,
            info.rentLabel,
            'checking',
            'rent',
            -paid,
          ),
        );
      }
      if (rent > paid) {
        rentOwed += rent - paid;
        ledger.add(
          MoneyEntry(
            'renthold:$key',
            payday,
            'Rent on hold: ${_money(rent - paid)}',
            'checking',
            'notice',
            0,
          ),
        );
      }
    }
    if (rentOwed == 0) {
      holdPaydays = 0;
      return;
    }
    holdPaydays++;
    // Gentle and spaced out: the first payday on hold, then two reminders
    // further apart, then no more until it's settled.
    final owed = _money(rentOwed);
    final (subject, body) = switch (holdPaydays) {
      1 => (
        'No rush: rent is on hold',
        'Payday came up a little short, so $owed of rent is on hold. '
            'You keep your place and everything in it. No fees, no interest. '
            'Catch up when you can.',
      ),
      3 => (
        'Just a friendly reminder',
        'Your rent on hold is $owed. Still no fees. '
            'Pay any time from Account when you’re ready.',
      ),
      6 => (
        'Still here when you’re ready',
        'You still have $owed on hold. Nothing changes until you pay, '
            'and you can pay a little at a time. This is our last reminder.',
      ),
      _ => (null, null),
    };
    if (subject != null) {
      _send(
        info.sender,
        subject,
        body!,
        payday,
        id: 'rent:$key',
        action: 'payRent',
      );
    }
  }

  static String _money(int cents) =>
      '\$${(cents / 100).toStringAsFixed(cents % 100 == 0 ? 0 : 2)}';

  void _send(
    String from,
    String subject,
    String body,
    String day, {
    String? id,
    String? action,
  }) {
    inbox.add(
      InboxMessage(
        'msg:${id ?? inbox.length}',
        from,
        subject,
        body,
        day,
        action: action,
      ),
    );
  }

  /// Pays rent on hold from Checking (as much as is available). Savings is
  /// never touched.
  void payRent(DateTime now) {
    final paid = math.min(available, rentOwed);
    if (paid <= 0) {
      throw StateError('No Checking funds available for rent on hold');
    }
    final day = dateKey(now);
    ledger.add(
      MoneyEntry(
        'rentpay:${ledger.length}',
        day,
        'Rent caught up',
        'checking',
        'rent',
        -paid,
      ),
    );
    rentOwed -= paid;
    if (rentOwed == 0) {
      holdPaydays = 0;
      _send(
        homeInfo?.sender ?? 'Your landlord',
        'All caught up. Thank you!',
        'Your rent is fully paid. Nice work keeping at it.',
        day,
      );
    }
  }

  void markRead(String id) {
    for (final m in inbox) {
      if (m.id == id) m.read = true;
    }
  }

  void markAllRead() {
    for (final m in inbox) {
      m.read = true;
    }
  }

  /// Weighted progress of the most recently finished Story, or null.
  double? lastFinishedProgress(DateTime now) => ended(now)
      ? consistency(now)
      : history.isEmpty
      ? null
      : history.last.progress;

  bool get raiseEverEarned =>
      raises.isNotEmpty || raisedFrom != null || history.any((p) => p.raise);

  /// The checklist for moving into [id], in display order: the journey
  /// milestone, the consistency bar, the deposit and no rent on hold. A
  /// home lived in before only needs no rent on hold.
  List<MoveRequirement> moveRequirements(DateTime now, String id) {
    final target = Homes.byId(id);
    final current = homeInfo;
    if (target == null || current == null) return const [];
    final lived = homesLived.contains(id);
    final unlock = unlockDate(target);
    final score = journeyConsistency(now);
    final deposit = depositFor(target);
    String pct(double v) => '${(v * 100).round()}%';
    return [
      if (!lived && target.rung > 0)
        MoveRequirement(
          'Reach week ${Journey.weekOfDay(Journey.unlockDay(target.rung, goal, fromRung: journeyFromRung))} of your goal',
          unlock != null && !dateOnly(now).isBefore(unlock),
          progress: unlock == null ? null : 'Opens ${_shortDay(unlock)}',
        ),
      if (!lived && target.consistencyNeeded > 0)
        MoveRequirement(
          'Consistency ${pct(target.consistencyNeeded)} or more',
          score >= target.consistencyNeeded - 1e-9,
          progress: '${pct(score)} now',
        ),
      if (deposit > 0)
        MoveRequirement(
          'Deposit ${_money(deposit)} in Savings',
          depositSavings >= deposit,
          progress:
              '${_money(math.min(depositSavings, deposit))} of ${_money(deposit)}',
        ),
      MoveRequirement('No rent on hold', rentOwed == 0),
    ];
  }

  static String _shortDay(DateTime d) =>
      '${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]} ${d.day}';

  bool canMove(DateTime now, String id) {
    final next = home == null ? null : Homes.nextAfter(home!);
    final allowed = id == next?.id || (id == startHome && home != startHome);
    return allowed && moveRequirements(now, id).every((r) => r.met);
  }

  /// Moves up one step (or back to the start home). A deposit for a home
  /// not lived in before comes from Savings, after the user confirms.
  void moveTo(DateTime now, String id) {
    final target = Homes.byId(id);
    if (target == null || !canMove(now, id)) {
      throw StateError('You can’t move there yet');
    }
    final day = dateKey(now);
    final deposit = depositFor(target);
    if (deposit > 0) {
      ledger.add(
        MoneyEntry(
          'move:$id:${ledger.length}',
          day,
          'Deposit · ${target.name}',
          'savings',
          'housing',
          -deposit,
        ),
      );
    }
    home = id;
    if (!homesLived.contains(id)) homesLived.add(id);
    _send(
      target.sender,
      'Welcome to your new place',
      id == Homes.momsPlace
          ? 'Your old room is ready for you.'
          : 'Keys are yours. Rent is ${_money(target.weeklyRentCents)} a week, '
                'paid on payday. Enjoy the space.',
      day,
      id: 'move:$id:${ledger.length}',
    );
  }

  /// Ends the finished Story (kept in [history]) and begins the next one.
  /// Home, money, items, subscriptions and inbox carry over.
  void startNext(
    DateTime now, {
    required String name,
    required String outcome,
    required String reason,
    int minutes = 120,
    required bool nextMonday,
    List<Activity>? activities,
    int? goalMonths,
  }) {
    if (!started || !ended(now)) {
      throw StateError('Finish this Story before starting the next one');
    }
    if (clock != null) throw StateError('You’re clocked in. Clock out first.');
    final finish = finishDate;
    history.add(
      PastStory({
        for (final k in _storyKeys) k: toMap()[k],
        'number': storyNumber,
        'home': home,
        'progress': consistency(finish),
        'targetMet': targetMetDays,
        'scheduled': scheduledDays.length,
        'net': stubs.fold(0, (n, p) => n + p.net),
      }),
    );
    start = null;
    why = '';
    deliverableDone = false;
    raisedFrom = null;
    work = [];
    stubs = [];
    pauses = {};
    rentApplies = false;
    begin(
      now,
      name: name,
      outcome: outcome,
      reason: reason,
      minutes: minutes,
      nextMonday: nextMonday,
      activities: activities,
      goalMonths: goalMonths,
    );
  }

  /// Story-only keys of [toMap], archived per finished Story.
  static const _storyKeys = [
    'start',
    'title',
    'why',
    'deliverable',
    'minutes',
    'goal',
    'reward',
    'done',
    'raise',
    'work',
    'stubs',
    'rent',
    'activities',
    'pauses',
    'days',
  ];

  void payArrears(DateTime now) {
    final paid = math.min(checking, arrears);
    if (paid <= 0) {
      throw StateError('No Checking funds available for unpaid essentials');
    }
    ledger.add(
      MoneyEntry(
        'arrears:${ledger.length}',
        dateKey(now),
        'Pay unpaid essentials',
        'checking',
        'expense',
        -paid,
      ),
    );
    arrears -= paid;
  }

  void transfer(DateTime now, int cents, {required bool toSavings}) {
    if (cents <= 0 || cents > (toSavings ? available : savings)) {
      throw ArgumentError('Choose an amount within your available balance');
    }
    final id = 'transfer:${ledger.length}';
    ledger.add(
      MoneyEntry(
        '$id:checking',
        dateKey(now),
        toSavings ? 'Transfer to savings' : 'Transfer from savings',
        'checking',
        'transfer',
        toSavings ? -cents : cents,
      ),
    );
    ledger.add(
      MoneyEntry(
        '$id:savings',
        dateKey(now),
        toSavings ? 'Transfer from checking' : 'Transfer to checking',
        'savings',
        'transfer',
        toSavings ? cents : -cents,
      ),
    );
  }

  /// Payday billing, after payroll and essentials. Never touches Savings and
  /// never creates debt: a subscription Checking can't cover is paused.
  void _billSubscriptions(String payday) {
    for (final sub in subscriptions) {
      final item = ShopCatalog.subscriptionById(sub.id);
      if (item == null || sub.lastCharged == payday) continue;
      if (arrears == 0 && available >= item.cents) {
        ledger.add(
          MoneyEntry(
            'sub:${sub.id}:$payday',
            payday,
            '${item.brand} weekly',
            'checking',
            'subscription',
            -item.cents,
          ),
        );
        sub.paused = false;
        sub.lastCharged = payday;
      } else {
        ledger.add(
          MoneyEntry(
            'pause:${sub.id}:$payday',
            payday,
            '${item.brand} paused: not enough on payday',
            'checking',
            'notice',
            0,
          ),
        );
        sub.paused = true;
      }
    }
  }

  Subscription? subscription(String id) {
    for (final s in subscriptions) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// When active subscriptions are next charged, or null when no regular
  /// payday is left (the final settlement charges nothing).
  DateTime? get nextSubscriptionCharge =>
      started && nextPayday.isBefore(finishDate) ? nextPayday : null;

  /// Subscribe: the first week is charged now, from Available.
  void subscribe(DateTime now, String id) {
    final item = ShopCatalog.subscriptionById(id);
    if (!started || item == null || subscription(id) != null) {
      throw StateError('Subscription unavailable');
    }
    if (ended(now)) throw StateError('Your Story has finished');
    if (available < item.cents || arrears > 0) {
      throw StateError('Not enough available money after essentials');
    }
    final day = dateKey(now);
    ledger.add(
      MoneyEntry(
        'sub:$id:$day:start',
        day,
        '${item.brand} first week',
        'checking',
        'subscription',
        -item.cents,
      ),
    );
    subscriptions.add(Subscription(id, day, lastCharged: day));
  }

  /// Cancel any time. The current week is not refunded.
  void cancelSubscription(DateTime now, String id) {
    final sub = subscription(id);
    final item = ShopCatalog.subscriptionById(id);
    if (sub == null || item == null) throw StateError('Not subscribed');
    subscriptions.remove(sub);
    ledger.add(
      MoneyEntry(
        'cancel:$id:${ledger.length}',
        dateKey(now),
        '${item.brand} cancelled',
        'checking',
        'notice',
        0,
      ),
    );
  }

  /// One-time food or treat, paid from Available.
  void buyFood(DateTime now, String id) {
    final item = ShopCatalog.foodById(id);
    if (!started || item == null) throw StateError('Item unavailable');
    if (available < item.cents || arrears > 0) {
      throw StateError('Not enough available money after essentials');
    }
    ledger.add(
      MoneyEntry(
        'food:$id:${ledger.length}',
        dateKey(now),
        item.title,
        'checking',
        'food',
        -item.cents,
      ),
    );
  }

  /// Food bought today, oldest first. It is "fresh" in the room for that day
  /// only (visual state; nothing is stored beyond the ledger entry).
  List<String> freshFood(DateTime now) {
    final today = dateKey(now);
    return [
      for (final e in ledger)
        if (e.category == 'food' && e.day == today) e.id.split(':')[1],
    ];
  }

  static final products = {
    for (final item in ShopCatalog.home) item.id: (item.name, item.cents),
  };
  void buy(DateTime now, String id) {
    final product = products[id];
    if (!started || product == null || owned.contains(id)) {
      throw StateError('Item unavailable');
    }
    if (id == 'reward') {
      if (!ended(now) ||
          !deliverableDone ||
          consistency(now) < .8 ||
          savings < product.$2) {
        throw StateError(
          'Finish what you set out to do, do 80% of your plan and save \$400',
        );
      }
      ledger.add(
        MoneyEntry(
          'buy:$id',
          dateKey(now),
          product.$1,
          'savings',
          'expense',
          -product.$2,
        ),
      );
    } else {
      if (available < product.$2 || arrears > 0) {
        throw StateError('Not enough available money after essentials');
      }
      ledger.add(
        MoneyEntry(
          'buy:$id',
          dateKey(now),
          product.$1,
          'checking',
          'expense',
          -product.$2,
        ),
      );
    }
    owned.add(id);
  }

  Map<String, dynamic> toMap() => {
    'version': 1,
    'start': start,
    'title': title,
    'why': why,
    'deliverable': deliverable,
    'minutes': targetMinutes,
    'goal': goalCents,
    'reward': reward,
    'done': deliverableDone,
    'raise': raisedFrom,
    'avatar': avatar,
    'reminders': reminders,
    'dream': dream,
    'dreamReward': dreamReward,
    'propsEarned': (propsEarned.toList()..sort()),
    'propsHidden': (propsHidden.toList()..sort()),
    'arrears': arrears,
    'work': work.map((e) => e.toMap()).toList(),
    'stubs': stubs.map((p) => p.toMap()).toList(),
    'ledger': ledger.map((e) => e.toMap()).toList(),
    'owned': owned,
    // Added Dec 2026; optional on load, so older saves and backups still work.
    'subs': subscriptions.map((s) => s.toMap()).toList(),
    'legacyDays': legacyDays,
    'legacyStatement': legacyStatement,
    // Added Dec 2026 (housing); all optional on load.
    'home': home,
    'startHome': startHome,
    'lived': homesLived,
    'rentOwed': rentOwed,
    'holdPaydays': holdPaydays,
    'inbox': inbox.map((m) => m.toMap()).toList(),
    'history': history.map((p) => p.data).toList(),
    'rent': rentApplies,
    // Added Dec 2026 (activities); optional on load.
    'activities': activities.map((a) => a.toMap()).toList(),
    'pauses': pauses,
    // Added Dec 22 2026 (task 17); optional on load.
    'startGift': startGiftDone,
    'tipsSeen': (tipsSeen.toList()..sort()),
    // Added Dec 12 2026 (goal length, journey); all optional on load.
    'goalMonths': goalMonths,
    'journeyStart': journeyStartKey,
    'journeyFrom': journeyFromRung,
    'journeyAck': journeyAck,
    'days': storyDays,
    // Added Dec 12 2026 (clock in); optional on load.
    'clock': clock?.toMap(),
    // Added Dec 12 2026 (task 13, consistency raises); optional on load.
    'raises': raises.map((r) => r.toMap()).toList(),
    'raisesSeen': raisesSeen,
    'commute': commuteName,
  };
  factory StoryState.fromMap(Map m) {
    if (m['version'] != 1) throw StateError('Unsupported saved Story version');
    // Saves from before housing existed: First apartment, no question asked.
    final home = m.containsKey('home')
        ? m['home'] as String?
        : Homes.firstApartment;
    final s = StoryState()
      ..home = home
      ..startHome = m.containsKey('startHome')
          ? m['startHome'] as String?
          : home
      ..homesLived = m.containsKey('lived')
          ? List<String>.from(m['lived'] as List)
          : [?home]
      ..rentOwed = (m['rentOwed'] as int?) ?? 0
      ..holdPaydays = (m['holdPaydays'] as int?) ?? 0
      ..inbox = ((m['inbox'] as List?) ?? const [])
          .map((e) => InboxMessage.fromMap(e as Map))
          .toList()
      ..history = ((m['history'] as List?) ?? const [])
          .map((e) => PastStory(Map<String, dynamic>.from(e as Map)))
          .toList()
      ..rentApplies = (m['rent'] as bool?) ?? false
      ..goalMonths = m['goalMonths'] as int?
      ..journeyStartKey = m['journeyStart'] as String?
      ..journeyFromRung = (m['journeyFrom'] as int?) ?? 0
      ..journeyAck = (m['journeyAck'] as bool?) ?? false
      ..storyDays = (m['days'] as int?) ?? 21
      ..clock = ClockSession.fromMap(m['clock'])
      ..start = m['start']
      ..title = m['title']
      ..why = m['why']
      ..deliverable = m['deliverable']
      ..targetMinutes = m['minutes']
      ..goalCents = m['goal']
      ..reward = m['reward']
      ..deliverableDone = m['done']
      ..raisedFrom = m['raise']
      ..avatar = m['avatar'] == null
          ? null
          : Map<String, dynamic>.from(m['avatar'])
      ..reminders = Map<String, dynamic>.from(
        (m['reminders'] as Map?) ?? const {},
      )
      ..dream = (m['dream'] as String?) ?? ''
      ..dreamReward = (m['dreamReward'] as String?) ?? ''
      ..propsEarned = {
        for (final id in (m['propsEarned'] as List?) ?? const []) id as String,
      }
      ..propsHidden = {
        for (final id in (m['propsHidden'] as List?) ?? const []) id as String,
      }
      ..arrears = m['arrears']
      ..work = (m['work'] as List).map((e) => WorkEntry.fromMap(e)).toList()
      ..stubs = (m['stubs'] as List).map((e) => PayStub.fromMap(e)).toList()
      ..ledger = (m['ledger'] as List)
          .map((e) => MoneyEntry.fromMap(e))
          .toList()
      ..owned = List<String>.from(m['owned'])
      ..subscriptions = ((m['subs'] as List?) ?? const [])
          .map((e) => Subscription.fromMap(e as Map))
          .toList()
      ..legacyDays = List<String>.from(m['legacyDays'])
      ..legacyStatement = m['legacyStatement']
      ..pauses = {
        for (final e in ((m['pauses'] as Map?) ?? const {}).entries)
          e.key as String: e.value as String,
      }
      ..activities = ((m['activities'] as List?) ?? const []).isEmpty
          ? [Activity.legacyCoding(m['minutes'] as int)]
          : [
              for (final a in m['activities'] as List)
                Activity.fromMap(a as Map),
            ];
    s.startGiftDone = m['startGift'] == true;
    s.tipsSeen = {
      // A cosmetic field: odd entries are skipped, never a failed load.
      for (final id in (m['tipsSeen'] as List?) ?? const [])
        if (id is String) id,
    };
    s.commuteName = Commute.values.any((c) => c.name == m['commute'])
        ? m['commute'] as String
        : null;
    if (m.containsKey('raises')) {
      s.raises = [for (final r in m['raises'] as List) Raise.fromMap(r as Map)];
      s.raisesSeen = (m['raisesSeen'] as int?) ?? s.raises.length;
    } else {
      // Saves from before task 13: a raise from the old one-per-Story rule
      // (+$0.50, lost at the next Story) becomes one permanent raise from
      // its first date. Nobody is made worse off; it shows as already seen.
      final old = [
        for (final p in s.history)
          if (p.data['raise'] is String) p.data['raise'] as String,
        ?s.raisedFrom,
      ]..sort();
      if (old.isNotEmpty) {
        final js = s.journeyStart;
        s.raises = [
          Raise(
            from: old.first,
            goal: js == null ? old.first : dateKey(js),
            cents: Raises.stepCents,
          ),
        ];
      }
      s.raisesSeen = s.raises.length;
    }
    return s;
  }
}
