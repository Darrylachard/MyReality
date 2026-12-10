import 'dart:math' as math;

import 'daily_progress.dart';
import 'homes.dart';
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
/// Maximum prototype wage is $17.70, so higher brackets / annual caps cannot
/// be reached. Do not reuse this as a general-purpose payroll calculator.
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
    if (gross < 0 || gross > 70800) {
      throw StateError('Pay outside prototype limits');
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
  final int minutes, wage;
  final bool legacy;
  WorkEntry(
    this.day,
    this.minutes,
    this.note,
    this.reason,
    this.wage, {
    this.legacy = false,
  });
  Map<String, dynamic> toMap() => {
    'day': day,
    'minutes': minutes,
    'note': note,
    'reason': reason,
    'wage': wage,
    'legacy': legacy,
  };
  factory WorkEntry.fromMap(Map m) => WorkEntry(
    m['day'],
    m['minutes'],
    m['note'],
    m['reason'],
    m['wage'],
    legacy: m['legacy'] ?? false,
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

  /// The full Story, rebuilt for read-only views (pay statements, days).
  StoryState get story =>
      StoryState.fromMap({...StoryState().toMap(), ...data, 'version': 1});
}

/// Persist the entire command result in one Hive value. Ledger balances are
/// derived; a purchase, transfer or payroll cannot commit only half its state.
class StoryState {
  String? start;
  String title = 'Get MyReality ready for my friend’s first test';
  String why = '';
  String deliverable = 'A working app my friend can test';
  int targetMinutes = 120;
  int goalCents = 40000;
  String reward = 'My upgraded workspace';
  bool deliverableDone = false;
  String? raisedFrom;
  Map<String, dynamic>? avatar;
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

  HomeInfo? get homeInfo => Homes.byId(home);
  int get unreadCount => inbox.where((m) => !m.read).length;
  int get storyNumber => history.length + 1;
  int storiesCompleted(DateTime now) => history.length + (ended(now) ? 1 : 0);

  bool get started => start != null;
  DateTime get startDate => DateTime.parse(start!);
  // Inclusive 21-day Story; the next date is the final settlement boundary.
  DateTime get finishDate => addDays(startDate, 21);
  DateTime get lastDate => addDays(finishDate, -1);
  bool ended(DateTime now) => started && !dateOnly(now).isBefore(finishDate);
  int balance(String account) =>
      ledger.where((e) => e.account == account).fold(0, (n, e) => n + e.cents);
  int get checking => balance('checking');
  int get savings => balance('savings');
  int get available => math.max(0, checking - arrears);
  WorkEntry? entry(String day) {
    for (final e in work) {
      if (e.day == day) return e;
    }
    return null;
  }

  bool scheduled(DateTime date) =>
      started &&
      !date.isBefore(startDate) &&
      date.isBefore(finishDate) &&
      date.weekday <= 5;
  List<DateTime> get scheduledDays => !started
      ? []
      : [
          for (var i = 0; i < 21; i++)
            if (scheduled(addDays(startDate, i))) addDays(startDate, i),
        ];
  double fraction(WorkEntry? e) =>
      e == null ? 0 : (e.minutes / targetMinutes).clamp(0.0, 1.0);
  DailyProgress progressFor(WorkEntry? e) => DailyProgress(
    actualMinutes: e?.minutes ?? 0,
    targetMinutes: targetMinutes,
  );
  int participationDays(DateTime now) =>
      dueDays(now)
          .where((d) => progressFor(entry(dateKey(d))).participated)
          .length;
  int get targetMetDays => scheduledDays
      .where((d) => progressFor(entry(dateKey(d))).targetMet)
      .length;
  int grossFor(WorkEntry e) =>
      e.legacy ? 0 : (fraction(e) * 8 * e.wage).round();
  int wageOn(DateTime date) =>
      raisedFrom != null && dateKey(date).compareTo(raisedFrom!) >= 0
      ? 1770
      : 1720;
  List<DateTime> dueDays(DateTime now) => scheduledDays
      .where(
        (d) =>
            d.isBefore(dateOnly(now)) ||
            (dateKey(d) == dateKey(now) && entry(dateKey(d)) != null),
      )
      .toList();
  double consistency(DateTime now) {
    final days = dueDays(now);
    return days.isEmpty
        ? 0
        : days.fold<double>(0, (n, d) => n + fraction(entry(dateKey(d)))) /
              days.length;
  }

  int streak(DateTime now) {
    var count = 0;
    for (final d in dueDays(now).reversed) {
      // An unfinished current day still has time left; only closed days can
      // break momentum. Completing today extends the streak immediately.
      if (dateKey(d) == dateKey(now) && fraction(entry(dateKey(d))) < 1) {
        continue;
      }
      if (fraction(entry(dateKey(d))) < 1) break;
      count++;
    }
    return count;
  }

  int get longestStreak {
    var best = 0, current = 0;
    for (final d in scheduledDays) {
      current = fraction(entry(dateKey(d))) == 1 ? current + 1 : 0;
      best = math.max(best, current);
    }
    return best;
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
    required int minutes,
    required bool nextMonday,
    String? startHome,
  }) {
    if (started) throw StateError('This prototype supports one Story');
    final chosen = home ?? startHome ?? Homes.firstApartment;
    if (Homes.byId(chosen)?.starter != true && home == null) {
      throw ArgumentError('Choose where your story starts');
    }
    if (name.trim().isEmpty ||
        outcome.trim().isEmpty ||
        minutes < 15 ||
        minutes > 480) {
      throw ArgumentError('Enter a goal, deliverable and 15–480 minutes');
    }
    final today = dateOnly(now);
    final first = nextMonday ? addDays(today, 8 - today.weekday) : today;
    start = dateKey(first);
    title = name.trim();
    deliverable = outcome.trim();
    why = reason.trim();
    targetMinutes = minutes;
    if (home == null) {
      home = this.startHome = chosen;
      homesLived = [chosen];
    }
    rentApplies = true;
    if (legacyDays.contains(dateKey(today)) && scheduled(today)) {
      work.add(
        WorkEntry(
          dateKey(today),
          targetMinutes,
          'Check-in completed before migration; already paid.',
          '',
          1720,
          legacy: true,
        ),
      );
    }
  }

  bool settledDay(DateTime date) {
    final key = dateKey(date);
    return stubs.any(
      (p) =>
          key.compareTo(p.periodStart) >= 0 && key.compareTo(p.periodEnd) <= 0,
    );
  }

  void record(
    DateTime now,
    int minutes,
    String note,
    String reason, {
    String? expectedDay,
  }) {
    final d = dateOnly(now), key = dateKey(now);
    if (expectedDay != null && key != expectedDay) {
      throw StateError(
        'The date changed. Reopen the form for today before saving.',
      );
    }
    if (!scheduled(d)) {
      throw StateError('Work can only be recorded on a scheduled day');
    }
    if (settledDay(d)) {
      throw StateError(
        'This workday belongs to a settled pay period and is locked',
      );
    }
    final previous = entry(key);
    if (previous?.legacy == true) {
      throw StateError('Today’s legacy check-in has already been paid');
    }
    if (minutes < (previous?.minutes ?? 0) ||
        minutes < 0 ||
        minutes > DailyProgress.maximumDailyMinutes) {
      throw ArgumentError('Record your total for today, up to 1440 minutes');
    }
    work.removeWhere((e) => e.day == key);
    work.add(WorkEntry(key, minutes, note.trim(), reason, wageOn(d)));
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
          .fold<double>(0, (n, e) => n + fraction(e) * 8);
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
      // Simple prototype essentials: $64 per scheduled weekday, settled after
      // payroll. Arrears never exceed one $320 starter week; no late fees.
      final days = scheduledDays
          .where((d) => !d.isBefore(period) && d.isBefore(end))
          .length;
      final due = arrears + days * 6400;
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
      arrears = math.min(32000, due - paid);
      _chargeRent(period, end);
      // The final settlement at Story end charges nothing new.
      if (end.isBefore(finishDate)) _billSubscriptions(dateKey(end));
      final past = scheduledDays.where((d) => d.isBefore(end)).toList();
      final units = past.fold<double>(
        0,
        (n, d) => n + fraction(entry(dateKey(d))),
      );
      final recent = past.length > 20 ? past.sublist(past.length - 20) : past;
      final score = recent.isEmpty
          ? 0
          : recent.fold<double>(0, (n, d) => n + fraction(entry(dateKey(d)))) /
                recent.length;
      if (raisedFrom == null && units >= 10 && score >= .9) {
        raisedFrom = dateKey(end);
      }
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
        'Payday came up a little short, so ${_money(rent)} of rent is on hold. '
            'You keep your place and everything in it. No fees, no interest. '
            'Catch up when you can. Owed now: $owed.',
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

  bool get raiseEverEarned => raisedFrom != null || history.any((p) => p.raise);

  /// The checklist for moving into [id], in display order.
  List<MoveRequirement> moveRequirements(DateTime now, String id) {
    final target = Homes.byId(id);
    final current = homeInfo;
    if (target == null || current == null) return const [];
    final lived = homesLived.contains(id);
    final done = storiesCompleted(now);
    final last = lastFinishedProgress(now);
    return [
      if (!lived && target.storiesNeeded > 0)
        MoveRequirement(
          target.storiesNeeded == 1
              ? 'Finish a Story'
              : 'Finish ${target.storiesNeeded} Stories',
          done >= target.storiesNeeded,
          progress:
              '${math.min(done, target.storiesNeeded)} of ${target.storiesNeeded}',
        ),
      if (!lived && target.progressNeeded > 0)
        MoveRequirement(
          'Last Story at ${(target.progressNeeded * 100).round()}% or more',
          last != null && last >= target.progressNeeded - 1e-9,
          progress: last == null ? null : '${(last * 100).round()}%',
        ),
      if (!lived && target.needsRaise)
        MoveRequirement('Earn a raise', raiseEverEarned),
      if (!lived && target.depositCents > 0)
        MoveRequirement(
          'Deposit ${_money(target.depositCents)} in Savings',
          savings >= target.depositCents,
          progress:
              '${_money(math.min(savings, target.depositCents))} of ${_money(target.depositCents)}',
        ),
      MoveRequirement('No rent on hold', rentOwed == 0),
    ];
  }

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
    if (!homesLived.contains(id) && target.depositCents > 0) {
      ledger.add(
        MoneyEntry(
          'move:$id:${ledger.length}',
          day,
          'Deposit · ${target.name}',
          'savings',
          'housing',
          -target.depositCents,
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
    required int minutes,
    required bool nextMonday,
  }) {
    if (!started || !ended(now)) {
      throw StateError('Finish this Story before starting the next one');
    }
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
    rentApplies = false;
    begin(
      now,
      name: name,
      outcome: outcome,
      reason: reason,
      minutes: minutes,
      nextMonday: nextMonday,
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
          'Finish your deliverable, reach 80% weighted plan completion and save \$400',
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
  };
  factory StoryState.fromMap(Map m) {
    if (m['version'] != 1) throw StateError('Unsupported saved Story version');
    // Saves from before housing existed: First apartment, no question asked.
    final home = m.containsKey('home')
        ? m['home'] as String?
        : Homes.firstApartment;
    return StoryState()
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
      ..legacyStatement = m['legacyStatement'];
  }
}
