import 'dart:io';

import 'package:flutter/foundation.dart';

import '../Avatar/avatar_model.dart';
import 'activities.dart';
import 'homes.dart';
import 'story_state.dart';

/// Debug builds only: `--dart-define=MR_FIXTURE=<name>` starts the app on a
/// separate Hive box (`fixture_<name>`) seeded with sample data, and a fixed
/// clock. The normal `account` box is never opened, so a real save on the
/// device can't be touched. Release builds ignore it.
const debugFixtureName = kReleaseMode
    ? ''
    : String.fromEnvironment('MR_FIXTURE');

/// Debug builds only: the fixture to open. The dart-define wins; otherwise a
/// one-line file `mr_fixture` in the app's own documents folder (written with
/// `adb shell run-as` on the test emulator) picks one without a rebuild.
/// Release builds always return ''.
String resolveFixtureName() {
  if (kReleaseMode) return '';
  if (debugFixtureName.isNotEmpty) return debugFixtureName;
  try {
    if (!Platform.isAndroid) return '';
    final f = File('/data/user/0/com.darryl.myreality/app_flutter/mr_fixture');
    return f.existsSync() ? f.readAsStringSync().trim() : '';
  } catch (_) {
    return '';
  }
}

class DebugFixture {
  const DebugFixture(this.story, this.now);
  final StoryState story;
  final DateTime now;
}

/// Sample saves model existing users: no one-time moving-in money in them
/// (a new user's first Story, from `start`, still gets it at runtime).
DebugFixture? debugFixture(String name) {
  final was = StoryState.startGiftEnabled;
  StoryState.startGiftEnabled = false;
  try {
    return _fixture(name);
  } finally {
    StoryState.startGiftEnabled = was;
  }
}

DebugFixture? _fixture(String name) {
  // male_<fixture> / female_<fixture>: the same fixture with that body
  // (session 14: both characters checked on every trip).
  for (final (prefix, body) in [('male_', 'M'), ('female_', 'F')]) {
    if (name.startsWith(prefix)) {
      final f = debugFixture(name.substring(prefix.length));
      if (f != null) {
        f.story.avatar = {
          ...AvatarModel.fromMap(f.story.avatar).toMap(),
          'body': body,
          if (body == 'M') 'hair': 'short',
        };
      }
      return f;
    }
  }
  // as_<key-value.key-value>_<fixture>: the same fixture with those avatar
  // choices, as saved (as_body-F.skin-dark.face-3_shop), for checking looks.
  if (RegExp(r'^as_([^_]+)_(.+)$').firstMatch(name) case final m?) {
    final f = debugFixture(m.group(2)!);
    f?.story.avatar = AvatarModel.fromMap({
      ...?f.story.avatar,
      for (final p in m.group(1)!.split('.'))
        if (p.split('-') case [final k, final v]) k: int.tryParse(v) ?? v,
    }).toMap();
    return f;
  }
  // at_<home id>_<fixture>: the same fixture in that home (session 14:
  // trips and Mom's place checked without a rebuild).
  for (final h in Homes.all) {
    if (name.startsWith('at_${h.id}_')) {
      final f = debugFixture(name.substring(h.id.length + 4));
      f?.story.home = h.id;
      return f;
    }
  }
  // dream_<fixture>: the same fixture with a dream (poster, Dream card).
  if (name.startsWith('dream_')) {
    final f = debugFixture(name.substring(6));
    f?.story
      ?..dream = 'Open my own barbershop'
      ..dreamReward = 'Professional clippers';
    return f;
  }
  // props_<category>_<hours>_<home>: room props for that much effort.
  final props = _propsFixture(name);
  if (props != null) return props;
  // journey_<months>_<day>: a "most targets met" user that many days into
  // a goal of that many months, moving up whenever they can.
  final journey = _journeyFixture(name);
  if (journey != null) return journey;
  // clock_<ready|away|forgot|midnight>: clock in / out (task 12 part C).
  final clock = _clockFixture(name);
  if (clock != null) return clock;
  final start = DateTime(2026, 11, 30); // a Monday
  final payday = DateTime(2026, 12, 7, 18, 30);
  StoryState paidWeek() {
    final s = StoryState()
      ..begin(
        start,
        name: 'Ship my portfolio site',
        outcome: 'Site live with three projects',
        reason: 'A better job',
        minutes: 120,
        nextMonday: false,
      );
    for (var i = 0; i < 5; i++) {
      s.record(addDays(start, i), [120, 120, 90, 120, 120][i], 'Session', '');
    }
    s.avatar = AvatarModel(hairStyle: 'curly', skinTone: 'brown').toMap();
    s.settle(payday);
    return s;
  }

  switch (name) {
    case 'raise': // two full weeks at the gym: the first raise lands today
      final r = StoryState()
        ..begin(
          start,
          name: 'Get stronger',
          outcome: 'Train every planned day',
          reason: '',
          nextMonday: false,
          startHome: Homes.momsPlace,
          activities: [_t('gym')],
          goalMonths: 3,
        );
      r.avatar = AvatarModel(hairStyle: 'curly', skinTone: 'brown').toMap();
      final day3 = DateTime(2026, 12, 14, 18, 30);
      for (var i = 0; i < 14; i++) {
        final d = addDays(start, i);
        r.settle(d);
        if (r.scheduled(d)) r.record(d, 60, 'Session', '');
      }
      r.settle(day3);
      return DebugFixture(r, day3);
    case 'shop': // payday, money to spend, nothing bought yet
      return DebugFixture(paidWeek(), payday);
    case 'tv': // every subscription, food bought today
      final s = paidWeek();
      for (final id in ['streaming', 'music', 'gym', 'gaming']) {
        s.subscribe(payday, id);
      }
      s.buyFood(payday, 'coffee');
      s.buyFood(payday, 'takeout');
      return DebugFixture(s, payday);
    case 'paused': // second payday with no work: subscriptions paused
      final s = paidWeek();
      s.subscribe(payday, 'streaming');
      s.subscribe(payday, 'gym');
      s.buyFood(payday, 'takeout');
      s.transfer(payday, s.available, toSavings: true);
      final next = DateTime(2026, 12, 14, 18, 30);
      s.settle(next);
      return DebugFixture(s, next);
    case 'start': // brand-new user: the start-home choice
      return DebugFixture(StoryState(), payday);
    case 'props': // every activity prop earned, top level (C2 checks)
      final s = StoryState()
        ..begin(
          start,
          name: 'Every prop',
          outcome: 'All props out',
          reason: '',
          nextMonday: false,
          activities: [_t('gym')],
          goalMonths: 3,
        );
      s.propsEarned.addAll(const [
        'water_bottle',
        'dumbbells',
        'yoga_mat',
        'kettlebell',
        'exercise_ball',
        'weight_bench',
        'sticky_notes',
        'mech_keyboard',
        'second_monitor',
        'pc_tower',
        'circuit_board',
        'server_shelf',
        'notepads',
        'book_stack',
        'backpack',
        'bookshelf',
        'bookshelf_full',
        'chalkboard',
        'planner',
        'phone_stand',
        'shipping_boxes',
        'ring_light',
        'plan_board',
        'product_shelf',
        'headphones',
        'camera',
        'guitar',
        'easel',
        'tripod_camera',
        'piano',
      ]);
      return DebugFixture(s, DateTime(2026, 12, 7, 18, 30));
    case 'old_save': // a Story from before goal lengths: asked once
      final s = paidWeek()..goalMonths = null;
      s.journeyStartKey = null;
      return DebugFixture(s, payday);
    case 'plan': // gym + study + 3 habits, Thursday, today half done
      return DebugFixture(_planStory(), DateTime(2026, 12, 3, 18, 30));
    case 'notify': // reminders on, rent on hold, payday Monday (previews)
      final n = debugFixture('plan')!;
      n.story
        ..reminders = const {'enabled': true}
        ..dream = 'Open my own barbershop';
      return n;
    case 'pause': // Wednesday paused after two good days
    case 'welcome': // Mon done, Tue–Thu missed: Friday is a welcome back
    case 'shields': // 9 Target-Met days in a row: one shield held
      final s = StoryState()
        ..begin(
          start,
          name: 'Get stronger',
          outcome: 'Train every planned day',
          reason: '',
          nextMonday: false,
          startHome: Homes.momsPlace,
          activities: [_t('gym'), _t('bed'), _t('water'), _t('shower')],
        );
      s.avatar = AvatarModel(hairStyle: 'curly', skinTone: 'brown').toMap();
      const full = {'gym': 60, 'bed': 1, 'water': 1, 'shower': 1};
      if (name == 'pause') {
        s.recordDay(start, full, '', '');
        s.recordDay(addDays(start, 1), full, '', '');
        s.pause(addDays(start, 2), 'Sick');
        return DebugFixture(s, DateTime(2026, 12, 2, 18, 30));
      }
      if (name == 'welcome') {
        s.recordDay(start, full, '', '');
        return DebugFixture(s, DateTime(2026, 12, 4, 18, 30));
      }
      for (var i = 0; i < 11; i++) {
        final d = addDays(start, i);
        if (s.scheduled(d)) {
          s.settle(d);
          s.recordDay(d, full, '', '');
        }
      }
      return DebugFixture(s, DateTime(2026, 12, 10, 18, 30));
  }
  return _housingFixture(name);
}

Activity _t(String id) => ActivityTemplates.byId(id)!.make();

StoryState _planStory() {
  final start = DateTime(2026, 11, 30);
  final s = StoryState()
    ..begin(
      start,
      name: 'Get stronger and pass my course',
      outcome: 'Course exam passed',
      reason: 'A better job',
      nextMonday: false,
      startHome: Homes.momsPlace,
      activities: [
        _t('gym'),
        _t('study').copyWith(days: {1, 2, 3, 4}),
        _t('bed'),
        _t('shower'),
        _t('water'),
      ],
    );
  s.avatar = AvatarModel(hairStyle: 'curly', skinTone: 'brown').toMap();
  final days = [
    {'gym': 60, 'study': 90, 'bed': 1, 'shower': 1, 'water': 1},
    {'gym': 45, 'study': 60, 'bed': 1, 'water': 1},
    {'gym': 60, 'study': 30, 'shower': 1},
    {'gym': 30, 'bed': 1},
  ];
  for (var i = 0; i < days.length; i++) {
    s.recordDay(addDays(start, i), days[i], 'Session', '');
  }
  return s;
}

/// Housing fixtures: Story #1 began Mon Nov 9 at Mom's place and ended
/// Mon Nov 30 (most targets met).
StoryState _firstStoryDone({bool perfect = false}) {
  final start = DateTime(2026, 11, 9);
  final s = StoryState()
    ..begin(
      start,
      name: 'Ship my portfolio site',
      outcome: 'Site live with three projects',
      reason: 'A better job',
      minutes: 120,
      nextMonday: false,
      startHome: Homes.momsPlace,
    );
  s.avatar = AvatarModel(hairStyle: 'curly', skinTone: 'brown').toMap();
  var i = 0;
  for (var d = start; !d.isAfter(s.finishDate); d = addDays(d, 1)) {
    s.settle(d);
    if (s.scheduled(d)) {
      s.record(d, !perfect && i++ % 5 == 4 ? 60 : 120, 'Session', '');
    }
  }
  s.deliverableDone = true;
  return s;
}

void _nextStory(StoryState s) => s.startNext(
  s.finishDate,
  name: 'Land three interviews',
  outcome: 'Three interviews booked',
  reason: 'A better job',
  minutes: 120,
  nextMonday: false,
);

DebugFixture? _housingFixture(String name) {
  final finish = DateTime(2026, 11, 30, 18, 30);
  switch (name) {
    case 'ready': // Story #1 done, deposit saved: ready to move to the motel
      final s = _firstStoryDone();
      s.transfer(finish, 20000, toSavings: true);
      return DebugFixture(s, finish);
    case 'hold': // Story #2 in the motel; first payday came up short
    case 'caught_up':
    case 'reminders':
      final s = _firstStoryDone();
      s.transfer(finish, 3500, toSavings: true);
      s.moveTo(finish, 'motel');
      _nextStory(s);
      s.subscribe(finish, 'streaming');
      // Everything else to Savings; a light week of work.
      s.transfer(finish, s.available, toSavings: true);
      if (name == 'reminders') {
        // Three weeks without work: three paydays with rent on hold.
        s.settle(DateTime(2026, 12, 21));
      } else {
        for (var k = 0; k < 5; k++) {
          s.record(addDays(s.startDate, k), 55, 'Session', '');
        }
        s.settle(DateTime(2026, 12, 7));
      }
      final now = name == 'reminders'
          ? DateTime(2026, 12, 21, 18, 30)
          : DateTime(2026, 12, 7, 18, 30);
      if (name == 'reminders') {
        s.markAllRead();
        s.inbox.last.read = false;
        s.inbox[s.inbox.length - 2].read = false;
        return DebugFixture(s, now);
      }
      // The user moved some Savings back to Checking to catch up.
      s.transfer(now, 5000, toSavings: false);
      if (name == 'caught_up') s.payRent(now);
      return DebugFixture(s, now);
  }
  // In each home with every item and subscription: in_<home id>.
  if (name.startsWith('in_') && Homes.byId(name.substring(3)) != null) {
    final s = _firstStoryDone(perfect: true);
    s.transfer(finish, 40000, toSavings: true);
    s.buy(finish, 'reward');
    s.buy(finish, 'plant');
    s.buy(finish, 'workspace');
    _nextStory(s);
    final id = name.substring(3);
    s.home = id;
    if (!s.homesLived.contains(id)) s.homesLived.add(id);
    for (final sub in ['streaming', 'music', 'gym', 'gaming']) {
      s.subscribe(finish, sub);
    }
    s.buyFood(finish, 'coffee');
    return DebugFixture(s, finish);
  }
  return null;
}

/// Room props: one activity of a category with [hours] recorded (spread
/// over Nov 30 – Dec 10), in a given home, on Fri Dec 11. `habits` uses
/// the habits Story instead: `props_habits_<done|missed>_<home>`.
DebugFixture? _propsFixture(String name) {
  final parts = name.split('_');
  if (parts.length < 4 || parts.first != 'props') return null;
  final home = parts.sublist(3).join('_');
  if (Homes.byId(home) == null) return null;
  const template = {
    'fitness': 'gym',
    'tech': 'coding',
    'study': 'study',
    'business': 'business',
    'creative': 'creative',
  };
  final start = DateTime(2026, 11, 30);
  final now = DateTime(2026, 12, 11, 18, 30);
  late StoryState s;
  if (parts[1] == 'habits') {
    s = _planStory();
    final missed = parts[2] == 'missed';
    for (
      var d = addDays(start, 4);
      d.isBefore(dateOnly(now));
      d = addDays(d, 1)
    ) {
      if (!s.scheduled(d)) continue;
      s.recordDay(
        d,
        {
          'gym': 45,
          if (!missed) ...{'bed': 1, 'shower': 1, 'water': 1},
        },
        'Session',
        '',
      );
    }
    if (!missed) s.recordDay(now, {'gym': 30, 'bed': 1}, 'Session', '');
  } else {
    final id = template[parts[1]];
    final hours = int.tryParse(parts[2]);
    if (id == null || hours == null) return null;
    s = StoryState()
      ..begin(
        start,
        name: 'Keep building',
        outcome: 'Steady work',
        reason: 'A better life',
        nextMonday: false,
        activities: [_t(id)],
      );
    s.avatar = AvatarModel(hairStyle: 'curly', skinTone: 'brown').toMap();
    final days = [
      for (var d = start; d.isBefore(dateOnly(now)); d = addDays(d, 1))
        if (s.scheduled(d)) d,
    ];
    final per = (hours * 60 / days.length).ceil();
    for (final d in days) {
      s.recordDay(d, {id: per}, 'Session', '');
    }
  }
  s.home = home;
  if (!s.homesLived.contains(home)) s.homesLived.add(home);
  return DebugFixture(s, now);
}

/// A "most targets met" user (4 plan days a week at target, one at half),
/// played day by day from Monday: settle, record, save what's left, move up
/// whenever every requirement is met, next Story as soon as one ends.
DebugFixture? _journeyFixture(String name) {
  final parts = name.split('_');
  if (parts.length != 3 || parts.first != 'journey') return null;
  final months = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (months == null || day == null || months < 1 || months > 12) return null;
  final start = addDays(DateTime(2026, 12, 14), -day); // ends near "today"
  final first = addDays(start, 1 - start.weekday); // that week's Monday
  final s = StoryState()
    ..begin(
      first,
      name: 'Get stronger',
      outcome: 'Train every planned day',
      reason: 'Feel strong',
      nextMonday: false,
      startHome: Homes.momsPlace,
      activities: [_t('gym')],
      goalMonths: months,
    );
  s.avatar = AvatarModel(hairStyle: 'curly', skinTone: 'brown').toMap();
  s.dream = 'Run a half marathon';
  final last = addDays(first, day);
  for (var i = 0; i <= day; i++) {
    final d = addDays(first, i);
    s.settle(d);
    if (s.ended(d)) {
      s.startNext(
        d,
        name: 'Get stronger',
        outcome: 'Train every planned day',
        reason: 'Feel strong',
        nextMonday: false,
        activities: [_t('gym')],
      );
    }
    if (s.scheduled(d) && i < day) {
      s.record(d, i % 7 == 4 ? 30 : 60, 'Session', '');
    }
    if (s.rentOwed > 0 && s.available > 0) s.payRent(d);
    if (s.available > 2000) {
      s.transfer(d, s.available - 2000, toSavings: true);
    }
    final next = Homes.nextAfter(s.home!);
    if (next != null && s.canMove(d, next.id)) s.moveTo(d, next.id);
  }
  s.markAllRead();
  s.raisesSeen = s.raises.length;
  return DebugFixture(s, DateTime(last.year, last.month, last.day, 18, 30));
}

/// A gym user in week 7 of a 3-month goal, Thursday evening, nothing
/// recorded today: ready to clock in, clocked in 42 minutes ago, still
/// clocked in late that night, or still clocked in the next morning.
///
/// Task 13: `clock_<state>_<place>_<commute>` (both optional, e.g.
/// `clock_ready_library_bus`, `clock_away_home`) renames the activity to
/// fit the place and sets how the user gets there.
DebugFixture? _clockFixture(String name) {
  final parts = name.split('_');
  if (parts.length > 2) {
    final place = Place.byName(parts[2]);
    final commute = parts.length > 3 ? parts[3] : null;
    final f = _clockFixture('${parts[0]}_${parts[1]}');
    if (f == null || place == null) return null;
    final s = f.story;
    final i = s.activities.indexWhere((a) => a.id == 'gym');
    final (label, category) = switch (place) {
      Place.gym => ('Gym', PropCategory.fitness),
      Place.park => ('Running', PropCategory.fitness),
      Place.office => ('Work on my business', PropCategory.business),
      Place.jobSite => ('Work shift', PropCategory.business),
      Place.campus => ('Class', PropCategory.study),
      Place.library => ('Study', PropCategory.study),
      Place.cafe => ('Coding', PropCategory.tech),
      Place.studio => ('Music', PropCategory.creative),
      Place.home => ('Coding', PropCategory.tech),
    };
    s.activities[i] = s.activities[i].copyWith(
      name: label,
      category: category,
      place: place,
    );
    if (commute != null) s.commuteName = Commute.byName(commute).name;
    return f;
  }
  final base = _journeyFixture('journey_3_45')!;
  final s = base.story, evening = base.now; // Thu 6:30 pm
  DateTime at(int h, int m, [int day = 0]) =>
      DateTime(evening.year, evening.month, evening.day + day, h, m);
  switch (name) {
    case 'clock_ready':
      return base;
    case 'clock_away':
      s.clockIn(evening.subtract(const Duration(minutes: 42)), 'gym');
      return DebugFixture(s, evening);
    case 'clock_forgot':
      s.clockIn(at(18, 10), 'gym');
      return DebugFixture(s, at(22, 15));
    case 'clock_midnight':
      s.clockIn(at(18, 10), 'gym');
      return DebugFixture(s, at(8, 40, 1));
  }
  return null;
}
