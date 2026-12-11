/// A Story's daily plan: timed activities (minutes toward a target) and
/// daily habits (done / not done). Pure data and math, no Flutter imports, so
/// the Story rules, screens and tests all read the same numbers.
///
/// How a day completes (Dec 2026, approved by Darryl):
/// - A timed activity weighs its target minutes. Minutes above its own target
///   don't count (pay is still capped at the day's target).
/// - Each habit weighs [habitMinutes] "minute-equivalents".
/// - On a day with timed work, all habits together are capped at
///   [habitShareCap] of the day, so habits matter but can't replace the main
///   effort.
/// - On a habits-only day (a Story with no timed activities) the habits are
///   the whole day.
/// The resulting completion (0–1) feeds the existing pay formula and the
/// existing recognition labels unchanged.
library;

import 'dart:math' as math;

enum ActivityKind { timed, habit }

/// Room-prop families (see assets/home3d/props/catalog.json). A custom
/// activity maps to the closest one, which the user can change.
enum PropCategory {
  fitness('Fitness'),
  tech('Coding & tech'),
  study('Study & reading'),
  business('Business'),
  creative('Creative & music'),
  habits('Daily habits');

  const PropCategory(this.label);
  final String label;

  static PropCategory byName(String? name) => PropCategory.values.firstWhere(
    (c) => c.name == name,
    orElse: () => PropCategory.habits,
  );
}

class Activity {
  const Activity({
    required this.id,
    required this.name,
    required this.kind,
    this.minutes = 0,
    this.days = weekdays,
    required this.category,
  });

  /// Unique within a Story; recorded work is keyed by it.
  final String id;
  final String name;
  final ActivityKind kind;

  /// Daily target for a timed activity (15–480); 0 for a habit.
  final int minutes;

  /// ISO weekdays it is planned on (1 = Monday … 7 = Sunday).
  final Set<int> days;
  final PropCategory category;

  static const weekdays = {1, 2, 3, 4, 5};
  static const everyDay = {1, 2, 3, 4, 5, 6, 7};

  bool get timed => kind == ActivityKind.timed;
  bool on(DateTime date) => days.contains(date.weekday);

  Activity copyWith({
    String? name,
    int? minutes,
    Set<int>? days,
    PropCategory? category,
  }) => Activity(
    id: id,
    name: name ?? this.name,
    kind: kind,
    minutes: minutes ?? this.minutes,
    days: days ?? this.days,
    category: category ?? this.category,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    'minutes': minutes,
    'days': (days.toList()..sort()),
    'category': category.name,
  };

  factory Activity.fromMap(Map m) => Activity(
    id: m['id'],
    name: m['name'],
    kind: m['kind'] == 'habit' ? ActivityKind.habit : ActivityKind.timed,
    minutes: (m['minutes'] as int?) ?? 0,
    days: {for (final d in m['days'] as List) d as int},
    category: PropCategory.byName(m['category']),
  );

  /// What an existing (pre-activities) Story becomes: one timed activity,
  /// "Coding", with its old target on its old days (Mon–Fri).
  static Activity legacyCoding(int minutes) => Activity(
    id: 'coding',
    name: 'Coding',
    kind: ActivityKind.timed,
    minutes: minutes,
    category: PropCategory.tech,
  );

  @override
  bool operator ==(Object other) =>
      other is Activity &&
      other.id == id &&
      other.name == name &&
      other.kind == kind &&
      other.minutes == minutes &&
      other.category == category &&
      other.days.length == days.length &&
      other.days.containsAll(days);

  @override
  int get hashCode => Object.hash(id, name, kind, minutes, category);
}

/// One entry in the setup pickers.
class ActivityTemplate {
  const ActivityTemplate(
    this.id,
    this.name,
    this.kind,
    this.category, {
    this.minutes = 0,
  });
  final String id, name;
  final ActivityKind kind;
  final PropCategory category;
  final int minutes;

  Activity make({Set<int>? days}) => Activity(
    id: id,
    name: name,
    kind: kind,
    minutes: minutes,
    days: days ?? Activity.weekdays,
    category: category,
  );
}

class ActivityTemplates {
  ActivityTemplates._();

  static const timed = [
    ActivityTemplate(
      'gym',
      'Gym',
      ActivityKind.timed,
      PropCategory.fitness,
      minutes: 60,
    ),
    ActivityTemplate(
      'study',
      'Study',
      ActivityKind.timed,
      PropCategory.study,
      minutes: 90,
    ),
    ActivityTemplate(
      'coding',
      'Coding',
      ActivityKind.timed,
      PropCategory.tech,
      minutes: 120,
    ),
    ActivityTemplate(
      'business',
      'Work on my business',
      ActivityKind.timed,
      PropCategory.business,
      minutes: 90,
    ),
    ActivityTemplate(
      'creative',
      'Creative practice',
      ActivityKind.timed,
      PropCategory.creative,
      minutes: 45,
    ),
    ActivityTemplate(
      'reading',
      'Reading',
      ActivityKind.timed,
      PropCategory.study,
      minutes: 30,
    ),
  ];

  static const habits = [
    ActivityTemplate(
      'bed',
      'Make my bed',
      ActivityKind.habit,
      PropCategory.habits,
    ),
    ActivityTemplate(
      'shower',
      'Shower',
      ActivityKind.habit,
      PropCategory.habits,
    ),
    ActivityTemplate(
      'clean',
      'Clean for 10 min',
      ActivityKind.habit,
      PropCategory.habits,
    ),
    ActivityTemplate(
      'water',
      'Drink water',
      ActivityKind.habit,
      PropCategory.habits,
    ),
    ActivityTemplate('walk', 'Walk', ActivityKind.habit, PropCategory.fitness),
  ];

  static ActivityTemplate? byId(String id) {
    for (final t in [...timed, ...habits]) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Best-guess prop family for a custom name ("Running" → fitness). The user
  /// can change it.
  static PropCategory guessCategory(String name, ActivityKind kind) {
    final n = name.toLowerCase();
    bool any(List<String> words) => words.any(n.contains);
    if (any([
      'gym',
      'run',
      'lift',
      'yoga',
      'workout',
      'train',
      'swim',
      'bike',
      'cycl',
      'walk',
      'sport',
      'fit',
      'box',
      'stretch',
      'push',
      'pilates',
      'hike',
    ])) {
      return PropCategory.fitness;
    }
    if (any([
      'code',
      'coding',
      'program',
      'dev',
      'app',
      'web',
      'software',
      'tech',
      'data',
      'design',
      'game',
    ])) {
      return PropCategory.tech;
    }
    if (any([
      'study',
      'read',
      'book',
      'school',
      'class',
      'exam',
      'learn',
      'course',
      'homework',
      'language',
      'research',
    ])) {
      return PropCategory.study;
    }
    if (any([
      'business',
      'shop',
      'store',
      'sell',
      'client',
      'market',
      'brand',
      'job',
      'side',
      'hustle',
      'startup',
      'invoice',
      'sales',
    ])) {
      return PropCategory.business;
    }
    if (any([
      'music',
      'guitar',
      'piano',
      'sing',
      'draw',
      'paint',
      'art',
      'write',
      'writing',
      'photo',
      'video',
      'film',
      'craft',
      'creative',
      'dance',
      'beat',
    ])) {
      return PropCategory.creative;
    }
    return kind == ActivityKind.habit
        ? PropCategory.habits
        : PropCategory.study;
  }
}

/// A Story's plan for one date: the activities scheduled that day and the
/// weighting rules above.
class DayPlan {
  DayPlan(Iterable<Activity> activities)
    : items = List.unmodifiable(activities);

  /// Each habit's weight before any cap, in minute-equivalents.
  static const habitMinutes = 10.0;

  /// All habits together never weigh more than this share of a day with
  /// timed work.
  static const habitShareCap = .25;

  final List<Activity> items;

  bool get isEmpty => items.isEmpty;
  List<Activity> get timedItems => items.where((a) => a.timed).toList();
  List<Activity> get habitItems => items.where((a) => !a.timed).toList();
  bool get hasTimed => items.any((a) => a.timed);

  /// Sum of the timed targets (minutes).
  int get timedTarget => timedItems.fold(0, (n, a) => n + a.minutes);

  /// Weight of one habit on this day.
  double get habitWeight {
    final habits = habitItems.length;
    if (habits == 0) return 0;
    final raw = habits * habitMinutes;
    if (!hasTimed) return habitMinutes;
    // habits / (timed + habits) <= cap  ⇔  habits <= timed * cap / (1 - cap)
    final cap = timedTarget * habitShareCap / (1 - habitShareCap);
    return math.min(raw, cap) / habits;
  }

  double weightOf(Activity a) => a.timed ? a.minutes.toDouble() : habitWeight;

  /// The whole day, in minute-equivalents.
  double get weight => items.fold(0.0, (n, a) => n + weightOf(a));

  /// Credit earned for [done] (activity id → minutes for timed, 1 for a done
  /// habit). Timed minutes count up to that activity's own target.
  double credit(Map<String, int> done) {
    var total = 0.0;
    for (final a in items) {
      final v = done[a.id] ?? 0;
      if (v <= 0) continue;
      total += a.timed ? math.min(v, a.minutes).toDouble() : habitWeight;
    }
    return total;
  }

  double completion(Map<String, int> done) =>
      weight <= 0 ? 0 : (credit(done) / weight).clamp(0.0, 1.0);

  /// Minutes recorded on timed activities (all of them, uncapped).
  int timedMinutes(Map<String, int> done) =>
      timedItems.fold(0, (n, a) => n + math.max(0, done[a.id] ?? 0));

  int habitsDone(Map<String, int> done) =>
      habitItems.where((a) => (done[a.id] ?? 0) > 0).length;
}
