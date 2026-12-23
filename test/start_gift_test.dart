import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:projects/prototype/activities.dart';
import 'package:projects/prototype/homes.dart';
import 'package:projects/prototype/journey.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/story_state.dart';

/// Task 17, Part A2: $30 "Moving-in money" once in a lifetime, for a
/// brand-new user's first Story. It isn't pay.
final monday = DateTime(2026, 9, 28);

Activity gym(int minutes) => Activity(
  id: 'gym',
  name: 'Gym',
  kind: ActivityKind.timed,
  minutes: minutes,
  category: PropCategory.fitness,
);

void begin(StoryState s, DateTime day, {int plan = 60, int? months = 3}) =>
    s.begin(
      day,
      name: 'Get stronger',
      outcome: 'Train',
      reason: '',
      nextMonday: false,
      startHome: Homes.momsPlace,
      activities: [gym(plan)],
      goalMonths: months,
    );

void next(StoryState s, DateTime day) => s.startNext(
  day,
  name: 'Next',
  outcome: 'Keep going',
  reason: '',
  nextMonday: false,
  activities: [gym(60)],
);

StoryState roundTrip(StoryState s) =>
    StoryState.fromMap(jsonDecode(jsonEncode(s.toMap())) as Map);

int gifts(StoryState s) =>
    s.ledger.where((e) => e.id == StoryState.startGiftId).length;

/// A journey played day by day (as in goal_pace_test), with or without
/// the gift. Returns the journey day each rung was moved into, and the
/// final state.
(Map<int, int>, StoryState) play(
  int months,
  double Function(int day) completion, {
  required bool gift,
  int extraDays = 0,
}) {
  final s = StoryState()..startGiftDone = !gift;
  begin(s, monday, plan: 120, months: months);
  final moved = <int, int>{};
  for (var i = 0; i < Journey.daysFor(months) + extraDays; i++) {
    final day = addDays(monday, i);
    s.settle(day);
    if (s.ended(day)) {
      s.startNext(
        day,
        name: 'n',
        outcome: 'o',
        reason: '',
        nextMonday: false,
        activities: [gym(120)],
      );
    }
    if (s.scheduled(day)) s.record(day, (completion(i) * 120).round(), '', '');
    if (s.rentOwed > 0 && s.available > 0) s.payRent(day);
    if (s.available > 0) s.transfer(day, s.available, toSavings: true);
    final n = Homes.nextAfter(s.home!);
    if (n != null && s.canMove(day, n.id)) {
      s.moveTo(day, n.id);
      moved[n.rung] = i;
    }
  }
  return (moved, s);
}

void main() {
  test('a brand-new user gets \$30 once, in Checking, not as pay', () {
    final s = StoryState();
    expect(s.startGiftEligible, isTrue);
    begin(s, monday);
    expect(gifts(s), 1);
    final e = s.ledger.single;
    expect(e.id, 'gift:start');
    expect(e.title, 'Moving-in money');
    expect(e.category, 'gift');
    expect(e.account, 'checking');
    expect(e.cents, 3000);
    expect(s.checking, 3000);
    expect(s.startGiftDone, isTrue);
    // Not pay: no statement, nothing pending, not in earnings.
    expect(s.stubs, isEmpty);
    expect(s.pendingGross, 0);
    // Saved and loaded again (an app restart): still once, never repeated.
    final again = roundTrip(s);
    expect(again.startGiftDone, isTrue);
    expect(again.startGiftEligible, isFalse);
    expect(gifts(again), 1);
  });

  test('takeout is affordable on day one', () {
    final s = StoryState();
    begin(s, monday);
    expect(s.available, greaterThanOrEqualTo(2400));
  });

  test('never for a next Story, a new goal or an existing save', () {
    // Next Story.
    final s = StoryState();
    begin(s, monday);
    for (var i = 0; i <= 21; i++) {
      s.settle(addDays(monday, i));
    }
    final day = addDays(monday, 22);
    s.settle(day);
    expect(s.ended(day), isTrue);
    next(s, day);
    expect(gifts(s), 1);

    // A new goal.
    s.newJourney(addDays(day, 1), 3);
    expect(gifts(s), 1);

    // An existing save from before the gift: no gift flag, but a Story.
    final old = StoryState()..startGiftDone = true;
    begin(old, monday);
    final map = old.toMap()..remove('startGift');
    final loaded = StoryState.fromMap(jsonDecode(jsonEncode(map)) as Map);
    expect(loaded.startGiftDone, isFalse);
    expect(loaded.startGiftEligible, isFalse);
    expect(() => begin(loaded, monday), throwsStateError);

    // An existing user between Stories (history, no Story running).
    final between = StoryState()..startGiftDone = true;
    begin(between, monday);
    for (var i = 0; i <= 22; i++) {
      between.settle(addDays(monday, i));
    }
    final m = between.toMap()..remove('startGift');
    final reloaded = StoryState.fromMap(jsonDecode(jsonEncode(m)) as Map);
    expect(reloaded.startGiftEligible, isFalse);
  });

  test('never for a migrated (pre-Story) save', () {
    final s = StoryState.fromLegacy({
      'completedDays': <String>[],
      'lastStatementCents': null,
      'balanceCents': 0,
    });
    expect(s.startGiftEligible, isFalse);
    begin(s, monday);
    expect(gifts(s), 0);
  });

  test('never for a restored backup, even one from before any Story', () async {
    await Hive.openBox<dynamic>('gift_restore', bytes: Uint8List(0));
    addTearDown(Hive.close);
    final box = Hive.box<dynamic>('gift_restore');
    final restored = await StoryRepository.writeRestore(
      box,
      monday,
      StoryState(),
    );
    expect(restored.startGiftDone, isTrue);
    expect(restored.startGiftEligible, isFalse);
    begin(restored, monday);
    expect(gifts(restored), 0);
  });

  test('old saves and backups without the new fields still load', () {
    final s = StoryState()..startGiftDone = true;
    begin(s, monday);
    final map = s.toMap()
      ..remove('startGift')
      ..remove('tipsSeen');
    final loaded = StoryState.fromMap(jsonDecode(jsonEncode(map)) as Map);
    expect(loaded.tipsSeen, isEmpty);
    expect(loaded.title, 'Get stronger');
  });

  group('homes don\'t unlock any sooner', () {
    double most(int day) => day % 7 == 4 ? .5 : 1;
    for (final m in [1, 3, 6, 12]) {
      for (final (name, f) in [
        ('most targets', most),
        ('full effort', (int _) => 1.0),
        ('65% then full', (int d) => d < Journey.daysFor(m) / 3 ? .65 : 1.0),
        ('half effort', (int _) => .5),
      ]) {
        test('$m months, $name', () {
          final (withGift, _) = play(m, f, gift: true, extraDays: 7);
          final (without, _) = play(m, f, gift: false, extraDays: 7);
          expect(withGift, without);
        });
      }
    }
  });

  test('half effort (60 of 120 min) still pays its way but stays put', () {
    final (moved, s) = play(3, (_) => .5, gift: true, extraDays: 7);
    expect(moved, isEmpty);
    expect(s.home, Homes.momsPlace);
    expect(s.rentOwed, 0);
  });

  test('a start that fails doesn’t use up the gift', () {
    final s = StoryState();
    expect(
      () => s.begin(
        monday,
        name: '',
        outcome: 'Train',
        reason: '',
        nextMonday: false,
        startHome: Homes.momsPlace,
        activities: [gym(60)],
        goalMonths: 3,
      ),
      throwsArgumentError,
    );
    expect(() => begin(s, monday, months: 13), throwsArgumentError);
    expect(s.startGiftDone, isFalse);
    expect(s.ledger, isEmpty);
    begin(s, monday);
    expect(gifts(s), 1);
  });

  test(
    'unspent gift: Shop spending uses it up, moving it to Savings doesn’t',
    () {
      final s = StoryState();
      begin(s, monday);
      expect(s.giftUnspent, 3000);
      s.buyFood(monday, 'coffee');
      final coffee = s.ledger.last.cents;
      expect(coffee, isNegative);
      expect(s.giftUnspent, 3000 + coffee);
      // Moving money to Savings isn't spending: the deposit still leaves the
      // unspent gift out.
      s.transfer(monday, 1000, toSavings: true);
      expect(s.savings, 1000);
      expect(s.giftUnspent, 3000 + coffee);
      final expected = (s.savings + s.checking - s.giftUnspent).clamp(
        0,
        s.savings,
      );
      expect(s.depositSavings, expected);
    },
  );

  test('an odd tipsSeen entry is skipped, never a failed load', () {
    final s = StoryState();
    begin(s, monday);
    final m = jsonDecode(jsonEncode(s.toMap())) as Map<String, dynamic>;
    m['tipsSeen'] = ['gift', 7, null, 'clock'];
    expect(StoryState.fromMap(m).tipsSeen, {'gift', 'clock'});
  });
}
