import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:projects/prototype/activities.dart';
import 'package:projects/prototype/backup_restore.dart';
import 'package:projects/prototype/homes.dart';
import 'package:projects/prototype/journey.dart';
import 'package:projects/prototype/raises.dart';
import 'package:projects/prototype/shop_catalog.dart';
import 'package:projects/prototype/story_state.dart';

/// Task 13, Part A: consistency raises (small, permanent, never a shortcut
/// up the ladder) and the 50% balance.
final monday = DateTime(2026, 9, 28);

Activity gym(int minutes) => Activity(
  id: 'gym',
  name: 'Gym',
  kind: ActivityKind.timed,
  minutes: minutes,
  category: PropCategory.fitness,
);

StoryState fresh(int months, {int plan = 120}) => StoryState()
  ..begin(
    monday,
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

class Run {
  Run(this.s);
  final StoryState s;
  final moved = <int, int>{};
  int takeouts = 0, mondaysAfterRaise = 0;
  int get top => s.homeInfo!.rung;
}

const funSubs = ['streaming', 'music', 'gym'];

/// Plays a journey like a real user (same as goal_pace_test): settle,
/// next Story, record at [completion], catch up rent, save the rest, move
/// when allowed. With [treats], once the first raise lands the user keeps
/// three subscriptions and orders takeout every Monday.
Run play(
  int months,
  double Function(int day) completion, {
  StoryState? from,
  int startDay = 0,
  int? days,
  bool treats = false,
}) {
  final s = from ?? fresh(months);
  final run = Run(s);
  final total = days ?? Journey.daysFor(months);
  for (var i = startDay; i < startDay + total; i++) {
    final day = addDays(monday, i);
    s.settle(day);
    if (s.ended(day)) {
      s.startNext(
        day,
        name: 'Next chapter',
        outcome: 'Keep going',
        reason: '',
        nextMonday: false,
        activities: [gym(120)],
      );
    }
    if (s.scheduled(day)) s.record(day, (completion(i) * 120).round(), '', '');
    if (s.rentOwed > 0 && s.available > 0) s.payRent(day);
    if (treats && s.raises.isNotEmpty && !s.ended(day)) {
      for (final id in funSubs) {
        if (s.subscription(id) == null) s.subscribe(day, id);
      }
      if (day.weekday == DateTime.monday) {
        run.mondaysAfterRaise++;
        s.buyFood(day, 'takeout');
        run.takeouts++;
      }
    }
    if (s.available > 0) s.transfer(day, s.available, toSavings: true);
    final next = Homes.nextAfter(s.home!);
    if (next != null && s.canMove(day, next.id)) {
      s.moveTo(day, next.id);
      run.moved[next.rung] = i;
    }
  }
  return run;
}

double everyday(int _) => 1;
const lengths = [1, 2, 3, 6, 9, 12];

void main() {
  tearDown(() => StoryState.raisesEnabled = true);

  group('raise rules', () {
    test('small steps, three per goal, six in a lifetime', () {
      expect(Raises.stepCents, 85);
      expect(Raises.stepCents / Raises.baseWage, closeTo(.05, .002));
      expect(Raises.wageWith(3), 1975);
      expect(Raises.topWage, 2230);
      expect(Raises.wageWith(9), Raises.topWage);
      // The top wage still fits the prototype tax simulation.
      expect(
        PayStub.calculate('a', 'b', 'c', Raises.topWage * 40, 40, 2230).net,
        greaterThan(0),
      );
    });

    test('an everyday user earns a raise every two weeks, up to three', () {
      final run = play(3, everyday);
      final s = run.s;
      expect(s.raises.length, 3);
      expect(
        [for (final r in s.raises) r.from],
        ['2026-10-12', '2026-10-26', '2026-11-09'],
      );
      // Each takes effect from the next pay period (a Monday).
      for (final r in s.raises) {
        expect(DateTime.parse(r.from).weekday, DateTime.monday);
        expect(r.goal, dateKey(monday));
      }
      expect(s.wageOn(DateTime(2026, 10, 9)), 1720);
      expect(s.wageOn(DateTime(2026, 10, 12)), 1805);
      expect(s.wageOn(DateTime(2026, 11, 9)), 1975);
      expect(s.canEarnRaise, isFalse);
      // A warm note from Work for each.
      final notes = s.inbox.where((m) => m.from == 'Work').toList();
      expect(notes.map((m) => m.subject), [
        r'You earned a raise: $18.05/h',
        r'You earned a raise: $18.90/h',
        r'You earned a raise: $19.75/h',
      ]);
      expect(notes.first.body, contains('Consistency pays.'));
      expect(s.raises.length, greaterThan(s.raisesSeen));
    });

    test('consistency, not volume: solid progress (65%) earns none', () {
      expect(play(3, (_) => .65).s.raises, isEmpty);
      expect(play(3, (_) => .85).s.raises, isEmpty);
    });

    test('most targets met (90%) earns raises too', () {
      expect(
        play(3, (d) => d % 7 == 4 ? .5 : 1).s.raises.length,
        Raises.perGoal,
      );
    });

    test('paused days never count against a raise', () {
      final s = fresh(3);
      for (var i = 0; i < 21; i++) {
        final d = addDays(monday, i);
        s.settle(d);
        if (!s.scheduled(d)) continue;
        // Sick Tuesday to Thursday of week 1; every other plan day at target.
        if (i >= 1 && i <= 3) {
          s.pause(d, 'Sick');
        } else {
          s.record(d, 120, '', '');
        }
      }
      // Week 2's payday: 7 full days, not yet 10, and nothing held against.
      expect(s.raiseProgress(DateTime(2026, 10, 12)), (7.0, 1.0));
      s.settle(s.finishDate);
      // The final settlement (12 full days, 100% recent) earns the raise.
      expect(s.raises.single.from, dateKey(s.finishDate));
    });

    test('a new goal can earn three more, then the lifetime cap holds', () {
      final first = play(3, everyday);
      final s = first.s;
      final d1 = Journey.daysFor(3);
      s.newJourney(addDays(monday, d1), 3);
      play(3, everyday, from: s, startDay: d1);
      expect(s.raises.length, 6);
      expect(s.wageOn(addDays(monday, 2 * d1)), Raises.topWage);
      s.newJourney(addDays(monday, 2 * d1), 3);
      play(3, everyday, from: s, startDay: 2 * d1);
      expect(s.raises.length, Raises.lifetime);
    });

    test('raises are never taken away: bad weeks, new Stories, restore', () {
      final run = play(3, everyday, days: 21);
      final s = run.s;
      final held = s.raises.length;
      expect(held, greaterThan(0));
      // Two empty weeks: nothing is lost.
      play(3, (_) => 0, from: s, startDay: 21, days: 14);
      expect(s.raises.length, held);
      expect(s.wageOn(addDays(monday, 35)), Raises.wageWith(held));
      final back = roundTrip(s);
      expect(back.raises.length, held);
      expect(back.raisesSeen, s.raisesSeen);
      expect(back.wageOn(addDays(monday, 35)), Raises.wageWith(held));
      final restored = parseBackup(jsonEncode(s.toMap()), addDays(monday, 35));
      expect(
        restored.raises.map((r) => r.toMap()),
        s.raises.map((r) => r.toMap()),
      );
    });

    test('an old save keeps its raise for good (as one raise, seen)', () {
      final s = fresh(3);
      final old = s.toMap()
        ..remove('raises')
        ..remove('raisesSeen')
        ..['raise'] = '2026-10-12';
      final loaded = StoryState.fromMap(jsonDecode(jsonEncode(old)) as Map);
      expect(loaded.raises.length, 1);
      expect(loaded.raises.single.from, '2026-10-12');
      expect(loaded.raisesSeen, 1);
      // Better than the old +$0.50, and it survives the next Story.
      expect(loaded.wageOn(DateTime(2026, 10, 12)), 1805);
      final none = StoryState.fromMap(
        jsonDecode(jsonEncode(fresh(3).toMap()..remove('raises'))) as Map,
      );
      expect(none.raises, isEmpty);
    });
  });

  group('raises never speed up the homes', () {
    for (final m in lengths) {
      test('$m months: everyday user moves on the same days with or without '
          'raises, and the raises pay for subscriptions and takeout', () {
        StoryState.raisesEnabled = false;
        final plain = play(m, everyday, days: Journey.daysFor(m) + 7);
        StoryState.raisesEnabled = true;
        final raised = play(
          m,
          everyday,
          days: Journey.daysFor(m) + 7,
          treats: true,
        );
        expect(plain.s.raises, isEmpty);
        expect(raised.s.raises, isNotEmpty);
        expect(raised.moved, plain.moved);
        expect(raised.top, 4);
        expect(raised.moved[4]!, lessThan(Journey.daysFor(m)));
        // Every treat went through and no subscription was ever paused.
        expect(raised.takeouts, raised.mondaysAfterRaise);
        expect(
          raised.s.ledger.where((e) => e.title.contains('paused')),
          isEmpty,
        );
      });
    }

    test('3 months: the extra take-home covers 3 subscriptions + takeout', () {
      // Weekly net for a full week (40 equivalent hours), by raises held.
      int net(int raises) => PayStub.calculate(
        'a',
        'b',
        'c',
        Raises.wageWith(raises) * 40,
        40,
        Raises.wageWith(raises),
      ).net;
      final treats =
          [for (final id in funSubs) ShopCatalog.subscriptionById(id)!.cents]
              .fold(0, (a, b) => a + b) +
          ShopCatalog.foodById('takeout')!.cents;
      expect(treats, 4200); // $18 of subscriptions + $24 takeout
      // One raise covers the weekly takeout; three cover all of it, twice.
      expect(net(1) - net(0), greaterThan(2400));
      expect(net(3) - net(0), greaterThan(treats * 1.5));
    });
  });

  group('the 50% balance', () {
    for (final m in lengths) {
      test('$m months: half effort pays essentials and rent, saves little, '
          'never climbs', () {
        final run = play(m, (_) => .5, days: Journey.daysFor(m) + 7);
        final s = run.s;
        expect(run.moved, isEmpty);
        expect(s.home, Homes.momsPlace);
        expect(s.rentOwed, 0);
        expect(s.arrears, 0);
        // A few dollars a week at most: short of even the motel deposit.
        // The one-time \$30 moving-in money is in Savings here too, but it
        // never counts toward a deposit (task 17), so it can't move them.
        expect(s.depositSavings, lessThan(Homes.byId('motel')!.depositFor(m)));
        expect(s.depositSavings, lessThan(Journey.weeksFor(m) * 300));
        expect(s.savings - s.depositSavings, StoryState.startGiftCents);
        expect(s.raises, isEmpty);
      });
    }

    test('solid (65%) saves slowly; showed up only is never moved down', () {
      final solid = play(3, (_) => .65, days: 21);
      expect(solid.s.savings, greaterThan(15000));
      final shown = play(3, (_) => .15, days: Journey.daysFor(3) + 14);
      expect(shown.s.home, Homes.momsPlace);
      expect(shown.moved, isEmpty);
    });
  });
}
