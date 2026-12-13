import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:projects/prototype/activities.dart';
import 'package:projects/prototype/backup_restore.dart';
import 'package:projects/prototype/homes.dart';
import 'package:projects/prototype/journey.dart';
import 'package:projects/prototype/pace.dart';
import 'package:projects/prototype/story_state.dart';

/// "Your goal sets the pace" (task 12): goal lengths of 1 to 12 months, the
/// journey milestones, consistency bars and deposits scaled to the goal.
final monday = DateTime(2026, 9, 28);

Activity gym(int minutes) => Activity(
  id: 'gym',
  name: 'Gym',
  kind: ActivityKind.timed,
  minutes: minutes,
  category: PropCategory.fitness,
);

StoryState fresh(int months, {int plan = 120, DateTime? start}) =>
    StoryState()..begin(
      start ?? monday,
      name: 'Get stronger',
      outcome: 'Train every planned day',
      reason: '',
      nextMonday: false,
      startHome: Homes.momsPlace,
      activities: [gym(plan)],
      goalMonths: months,
    );

StoryState roundTrip(StoryState s) =>
    StoryState.fromMap(jsonDecode(jsonEncode(s.toMap())) as Map);

/// What happened on a played journey.
class Run {
  Run(this.s);
  final StoryState s;

  /// Journey day (0-based) each rung was moved into.
  final moved = <int, int>{};
  int get top => s.homeInfo!.rung;
}

/// Plays a journey day by day like a real user: settle (as every save
/// does), start the next Story when one ends, record the plan day at
/// [completion] of the plan, catch up rent and save what's left, then move
/// up whenever every requirement is met. Plays [extraDays] past the end.
Run play(
  int months,
  double Function(int day) completion, {
  int plan = 120,
  int extraDays = 0,
}) {
  final s = fresh(months, plan: plan);
  final run = Run(s);
  final days = Journey.daysFor(months) + extraDays;
  for (var i = 0; i < days; i++) {
    final day = addDays(monday, i);
    s.settle(day);
    if (s.ended(day)) {
      s.startNext(
        day,
        name: 'Next chapter',
        outcome: 'Keep going',
        reason: '',
        nextMonday: false,
        activities: [gym(plan)],
      );
    }
    if (s.scheduled(day)) {
      s.record(day, (completion(i) * plan).round(), '', '');
    }
    if (s.rentOwed > 0 && s.available > 0) s.payRent(day);
    if (s.available > 0) s.transfer(day, s.available, toSavings: true);
    final next = Homes.nextAfter(s.home!);
    if (next != null && s.canMove(day, next.id)) {
      s.moveTo(day, next.id);
      run.moved[next.rung] = i;
    }
  }
  return run;
}

/// "Most targets met": 4 plan days a week at target, one at half (90%).
double most(int day) => day % 7 == 4 ? .5 : 1;

const lengths = [1, 2, 3, 6, 9, 12];

void main() {
  group('journey math', () {
    test('goal length → weeks, Story length and milestones', () {
      expect(
        [for (final m in lengths) Journey.weeksFor(m)],
        [4, 9, 13, 26, 39, 52],
      );
      expect(Journey.storyDaysFor(1), 28);
      expect(Journey.storyDaysFor(3), 21);
      // Even shares; the house opens at the start of the last 10%.
      expect(
        [for (var r = 1; r <= 4; r++) Journey.unlockShare(r)],
        [
          closeTo(.225, 1e-9),
          closeTo(.45, 1e-9),
          closeTo(.675, 1e-9),
          closeTo(.9, 1e-9),
        ],
      );
      expect(
        [for (var r = 1; r <= 4; r++) Journey.unlockDay(r, 1)],
        [7, 13, 19, 26],
      );
      expect(
        [for (var r = 1; r <= 4; r++) Journey.unlockDay(r, 3)],
        [21, 41, 62, 82],
      );
      // A new goal from the studio spreads the two steps left.
      expect(Journey.unlockShare(3, fromRung: 2), closeTo(.45, 1e-9));
      expect(Journey.unlockShare(4, fromRung: 2), closeTo(.9, 1e-9));
      expect(Journey.unlockShare(2, fromRung: 2), 0);
    });

    test('deposits scale with the goal length, rents do not', () {
      expect(
        [for (final m in lengths) Homes.byId('house')!.depositFor(m)],
        [12500, 25500, 38000, 76000, 114000, 152000],
      );
      expect(
        [for (final m in lengths) Homes.byId('motel')!.depositFor(m)],
        [1000, 2500, 3500, 7000, 10500, 14000],
      );
      expect(Homes.byId(Homes.momsPlace)!.depositFor(12), 0);
      // Every length 1–12 works and deposits grow with it.
      for (var m = 2; m <= 12; m++) {
        for (var r = 1; r <= 4; r++) {
          final h = Homes.atRung(r);
          expect(h.depositFor(m), greaterThanOrEqualTo(h.depositFor(m - 1)));
        }
      }
    });

    test('consistency bars rise with each step', () {
      expect(
        [for (var r = 1; r <= 4; r++) Homes.atRung(r).consistencyNeeded],
        [.25, .5, .7, .8],
      );
      expect(Journey.fullDaysToReach(.6, 10, .7), 4);
      expect(Journey.fullDaysToReach(.8, 10, .7), 0);
    });

    test('a daily plan needs at least 15 minutes', () {
      expect(() => StoryState.validatePlan([gym(10)]), throwsArgumentError);
      StoryState.validatePlan([gym(15)]);
      // Habits count 10 each: three habits are a whole small day.
      StoryState.validatePlan([
        for (final id in ['bed', 'water', 'shower'])
          ActivityTemplates.byId(id)!.make(),
      ]);
    });
  });

  group('steady effort reaches the house in the last 10%', () {
    for (var m = 1; m <= 12; m++) {
      test('$m-month goal, most targets met', () {
        final run = play(m, most, extraDays: 14);
        final total = Journey.daysFor(m);
        expect(run.top, 4, reason: 'reached ${run.moved}');
        final house = run.moved[4]!;
        expect(house, greaterThanOrEqualTo((.9 * total).floor()));
        expect(house, lessThan(total));
        // One step at a time, each at its milestone, never early.
        for (var r = 1; r <= 4; r++) {
          expect(run.moved[r], greaterThanOrEqualTo(Journey.unlockDay(r, m)));
        }
        expect(run.s.rentOwed, 0);
        expect(run.s.journeyComplete(addDays(monday, house)), isTrue);
      });
    }
  });

  group('other paces', () {
    for (final m in lengths) {
      test('$m months: solid progress (65%) gets halfway up', () {
        final run = play(m, (_) => .65, extraDays: 7);
        expect(run.top, 2, reason: 'reached ${run.moved}');
        expect(run.s.journeyConsistency(addDays(monday, 1)), closeTo(.65, .01));
        expect(run.s.rentOwed, 0);
      });

      test('$m months: solid, then full effort, catches up to the house', () {
        final total = Journey.daysFor(m);
        final run = play(m, (d) => d < total / 3 ? .65 : 1);
        expect(run.top, 4, reason: 'reached ${run.moved}');
        expect(run.moved[4], lessThan(total));
      });

      test('$m months: showed up only stays at the start, never moved', () {
        final run = play(m, (_) => .15, extraDays: 14);
        expect(run.top, 0);
        expect(run.s.home, Homes.momsPlace);
        expect(run.moved, isEmpty);
      });

      test('$m months: a 20-minute plan climbs exactly like 120 minutes', () {
        final small = play(m, most, plan: 20);
        final big = play(m, most, plan: 120);
        expect(small.moved, big.moved);
        expect(small.s.savings, big.s.savings);
        expect(small.s.checking, big.s.checking);
      });
    }

    test('half effort (60 of 120 min) pays its way but stays put', () {
      // Task 13 (Darryl): at 50% the $60/day essentials and the starter
      // rent are paid with a couple of dollars left over a week, too little
      // for a deposit, so the user stays at the start, never moved down.
      final run = play(3, (_) => .5, extraDays: 7);
      expect(run.top, 0);
      expect(run.s.home, Homes.momsPlace);
      expect(run.s.rentOwed, 0);
    });
  });

  group('pause days', () {
    test('paused days never count against consistency', () {
      final s = fresh(3);
      s.record(monday, 120, '', '');
      s.pause(addDays(monday, 1), 'Sick');
      s.record(addDays(monday, 2), 120, '', '');
      expect(s.journeyScore(addDays(monday, 3)), (1.0, 2));
    });
  });

  group('editing the goal', () {
    test('a longer goal moves the milestones later; nothing is lost', () {
      final run = play(3, most);
      final s = fresh(3);
      final week5 = addDays(monday, 30);
      for (var i = 0; i <= 30; i++) {
        final d = addDays(monday, i);
        s.settle(d);
        if (s.ended(d)) {
          s.startNext(
            d,
            name: 'n',
            outcome: 'o',
            reason: '',
            nextMonday: false,
            activities: [gym(120)],
          );
        }
        if (s.scheduled(d)) s.record(d, 120, '', '');
      }
      expect(run.top, 4);
      final before = s.toMap();
      final studio = Homes.byId('studio')!;
      final was = s.unlockDate(studio)!;
      s.setGoal(week5, 6);
      expect(s.goal, 6);
      expect(s.journeyStart, monday);
      expect(s.unlockDate(studio)!.isAfter(was), isTrue);
      expect(s.journeyWeek(week5), 5);
      expect(s.journeyWeeks, 26);
      for (final k in ['ledger', 'home', 'lived', 'work', 'history']) {
        expect(jsonEncode(s.toMap()[k]), jsonEncode(before[k]));
      }
      // Too short to still be ahead: refused with a clear reason.
      expect(() => s.setGoal(week5, 1), throwsArgumentError);
      s.setGoal(week5, 2);
      expect(s.journeyWeeks, 9);
    });
  });

  group('old saves', () {
    test('asked once, counted from the first Story, default 3 months', () {
      final s = fresh(3, start: monday);
      for (final d in s.scheduledDays.take(5)) {
        s.record(d, 120, '', '');
      }
      final old = s.toMap();
      for (final k in [
        'goalMonths',
        'journeyStart',
        'journeyFrom',
        'journeyAck',
        'days',
      ]) {
        old.remove(k);
      }
      final loaded = StoryState.fromMap(jsonDecode(jsonEncode(old)) as Map);
      expect(loaded.needsGoalQuestion, isTrue);
      expect(loaded.goalMonths, isNull);
      expect(loaded.goal, 3);
      expect(loaded.storyDays, 21);
      expect(loaded.finishDate, addDays(monday, 21));
      expect(loaded.journeyStart, monday);
      expect(loaded.work.length, 5);
      // Skip = 3 months; answering any length works even if long ago.
      loaded.setGoal(addDays(monday, 40), 1);
      expect(loaded.needsGoalQuestion, isFalse);
      expect(loaded.journeyStartKey, dateKey(monday));
      // A brand-new user is never asked: they choose at setup.
      expect(StoryState().needsGoalQuestion, isFalse);
    });

    test('an old save with history counts from Story #1', () {
      final run = play(3, most);
      final m = run.s.toMap()
        ..remove('goalMonths')
        ..remove('journeyStart');
      final loaded = StoryState.fromMap(jsonDecode(jsonEncode(m)) as Map);
      expect(loaded.journeyStart, monday);
      expect(loaded.needsGoalQuestion, isTrue);
    });

    test('backups round-trip with and without the new keys', () {
      final run = play(1, most);
      final text = const JsonEncoder.withIndent('  ').convert(run.s.toMap());
      final at = addDays(monday, 30);
      expect(parseBackup(text, at).toMap(), run.s.toMap());
      final old = run.s.toMap()
        ..remove('goalMonths')
        ..remove('journeyStart')
        ..remove('days');
      final back = parseBackup(jsonEncode(old), at);
      expect(back.goal, 3);
      expect(back.storyDays, 21);
    });
  });

  group('end of the journey', () {
    test('house reached: celebrate once, then keep going or a new goal', () {
      final run = play(1, most);
      final s = run.s;
      final day = addDays(monday, run.moved[4]!);
      expect(s.reachedHouse, isTrue);
      expect(s.showJourneyEnd(day), isTrue);
      s.journeyAck = true;
      expect(s.showJourneyEnd(day), isFalse);
      expect(roundTrip(s).journeyAck, isTrue);
      // A new goal from the house: nothing left to climb, it ends on time.
      s.newJourney(day, 6);
      expect(s.journeyFromRung, 4);
      expect(s.reachedHouse, isFalse);
      expect(s.showJourneyEnd(addDays(day, 1)), isFalse);
      expect(s.journeyComplete(addDays(day, Journey.daysFor(6))), isTrue);
      expect(s.home, 'house');
    });

    test('end date passed below the house: keep climbing afterwards', () {
      final run = play(1, (_) => .65, extraDays: 3);
      final s = run.s;
      final after = addDays(monday, 29);
      expect(s.journeyComplete(after), isTrue);
      expect(s.reachedHouse, isFalse);
      // All milestones have opened; consistency and money still decide.
      final next = Homes.nextAfter(s.home!)!;
      final reqs = s.moveRequirements(after, next.id);
      expect(reqs.first.label, startsWith('Reach week'));
      expect(reqs.first.met, isTrue);
      // A new goal climbs on from here.
      s.newJourney(after, 3);
      expect(s.journeyFromRung, 2);
      expect(Journey.unlockDay(3, 3, fromRung: 2), 41);
    });
  });

  group('pace message', () {
    test('on pace, with the journey week', () {
      final s = fresh(3);
      var now = monday;
      for (var i = 0; i < 10; i++) {
        now = addDays(monday, i);
        s.settle(now);
        if (s.scheduled(now)) s.record(now, 120, '', '');
        if (s.available > 0) s.transfer(now, s.available, toSavings: true);
      }
      final p = Pace.of(s, now)!;
      expect(p.text, 'On pace for the motel room by week 4.');
      expect(p.math, contains('Week 2 of 13 · 3-month goal.'));
      expect(p.math, contains('Consistency 100%, 25% needed.'));
      expect(p.stagnant, isFalse);
    });

    test('behind by about a week: one extra day catches you up', () {
      // Three full weeks, the motel, then 16 missed plan days: consistency
      // 15 of 31 days (48%) just under the studio's 50% as it opens.
      final s = fresh(3);
      var now = monday;
      for (var i = 0; i <= 42; i++) {
        now = addDays(monday, i);
        s.settle(now);
        if (s.ended(now)) {
          s.startNext(
            now,
            name: 'n',
            outcome: 'o',
            reason: '',
            nextMonday: false,
            activities: [gym(120)],
          );
        }
        if (s.scheduled(now)) s.record(now, i < 21 ? 120 : 0, '', '');
        if (s.available > 0) s.transfer(now, s.available, toSavings: true);
        if (s.canMove(now, 'motel')) s.moveTo(now, 'motel');
      }
      expect(s.home, 'motel');
      expect(s.journeyScore(now).$2, 31);
      final p = Pace.of(s, now)!;
      expect(
        p.text,
        'Behind by about a week: one extra full day this week catches you up.',
      );
      expect(p.stagnant, isFalse);
    });
  });
}
