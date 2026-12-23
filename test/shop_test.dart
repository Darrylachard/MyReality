import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:projects/prototype/backup_restore.dart';
import 'package:projects/prototype/debug_fixtures.dart';
import 'package:projects/prototype/life_feedback.dart';
import 'package:projects/prototype/shop_catalog.dart';
import 'package:projects/prototype/story_state.dart';

StoryState story(DateTime start) => StoryState()
  // No one-time moving-in money here: economy rules only (start_gift_test).
  ..startGiftDone = true
  ..begin(
    start,
    name: 'Ship MyReality',
    outcome: 'Friend tests the app',
    reason: '',
    minutes: 120,
    nextMonday: false,
  );

StoryState roundTrip(StoryState s) =>
    StoryState.fromMap(jsonDecode(jsonEncode(s.toMap())) as Map);

int price(String id) => ShopCatalog.byId(id)!.cents;

/// Works through a whole Story day by day: settle (as every save does),
/// then [onDay] (spending), then record that day's minutes.
StoryState play(
  DateTime start,
  int Function(int index) minutes, {
  void Function(StoryState s, DateTime day, bool payday)? onDay,
}) {
  final s = story(start);
  var index = 0;
  for (
    var day = s.startDate;
    !day.isAfter(s.finishDate);
    day = addDays(day, 1)
  ) {
    final stubsBefore = s.stubs.length;
    s.settle(day);
    onDay?.call(s, day, s.stubs.length > stubsBefore);
    if (s.scheduled(day)) s.record(day, minutes(index++), '', '');
  }
  return s;
}

int spentOn(StoryState s, String category) => -s.ledger
    .where((e) => e.category == category)
    .fold<int>(0, (n, e) => n + e.cents);

void main() {
  group('catalogue', () {
    test('home items are unchanged', () {
      expect(StoryState.products, {
        'plant': ('Desk plant', 3000),
        'workspace': ('Workspace upgrade', 10000),
        'reward': ('Final workspace reward', 40000),
      });
    });

    test('ids are unique and every brand is set where shown', () {
      final all = [
        ...ShopCatalog.food,
        ...ShopCatalog.subscriptions,
        ...ShopCatalog.home,
      ];
      expect(all.map((i) => i.id).toSet().length, all.length);
      for (final s in ShopCatalog.subscriptions) {
        expect(s.brand, isNotNull);
      }
    });
  });

  group('subscriptions', () {
    // Monday start: paydays Oct 5 and Oct 12, final settlement Oct 19.
    final start = DateTime(2026, 9, 28);

    StoryState paidWeek() {
      final s = play(start, (_) => 120, onDay: (s, d, p) {});
      return s;
    }

    test('first week is charged on subscribe, then each payday', () {
      final s = story(start);
      for (final d in s.scheduledDays.take(5)) {
        s.record(d, 120, '', '');
      }
      final payday1 = DateTime(2026, 10, 5);
      s.settle(payday1);
      final before = s.checking;
      s.subscribe(payday1, 'streaming');
      expect(s.checking, before - price('streaming'));
      expect(s.subscription('streaming')!.paused, isFalse);
      // A second settle on the same day changes nothing.
      s.settle(payday1);
      expect(s.checking, before - price('streaming'));

      for (final d in s.scheduledDays.skip(5).take(5)) {
        s.record(d, 120, '', '');
      }
      s.settle(DateTime(2026, 10, 12));
      final charges = s.ledger.where((e) => e.id.startsWith('sub:streaming'));
      expect(charges.map((e) => e.day), ['2026-10-05', '2026-10-12']);
      expect(
        s.nextSubscriptionCharge,
        isNull,
        reason: 'only the final is left',
      );

      // The final settlement charges nothing new.
      for (final d in s.scheduledDays.skip(10)) {
        s.record(d, 120, '', '');
      }
      s.settle(s.finishDate);
      expect(s.ledger.where((e) => e.id.startsWith('sub:streaming')).length, 2);
    });

    test('payday billing comes after payroll, essentials and rent', () {
      final s = story(start);
      for (final d in s.scheduledDays.take(5)) {
        s.record(d, 120, '', '');
      }
      s.settle(DateTime(2026, 10, 5));
      s.subscribe(DateTime(2026, 10, 5), 'gym');
      for (final d in s.scheduledDays.skip(5).take(5)) {
        s.record(d, 120, '', '');
      }
      s.settle(DateTime(2026, 10, 12));
      final ids = s.ledger
          .where((e) => e.day == '2026-10-12')
          .map((e) => e.id.split(':').first)
          .toList();
      expect(ids, ['pay', 'bill', 'rent', 'sub']);
    });

    test('pauses when Checking is short, Savings untouched, resumes', () {
      final s = story(start);
      for (final d in s.scheduledDays.take(5)) {
        s.record(d, 120, '', '');
      }
      s.settle(DateTime(2026, 10, 5));
      s.subscribe(DateTime(2026, 10, 5), 'streaming');
      s.subscribe(DateTime(2026, 10, 5), 'gym');
      // Everything left goes to Savings; week 2 has no work at all.
      s.transfer(DateTime(2026, 10, 5), s.available, toSavings: true);
      final savings = s.savings;
      s.settle(DateTime(2026, 10, 12));
      expect(s.subscription('streaming')!.paused, isTrue);
      expect(s.subscription('gym')!.paused, isTrue);
      expect(s.savings, savings, reason: 'Savings is never used for bills');
      expect(s.checking, 0, reason: 'no debt, no fee');
      expect(
        s.ledger.where((e) => e.category == 'notice').map((e) => e.title),
        [
          'Rent on hold: \$20',
          'Reelnest paused: not enough on payday',
          'Ironloft paused: not enough on payday',
        ],
      );
      expect(
        s.ledger
            .where((e) => e.category == 'notice')
            .every((e) => e.cents == 0),
        isTrue,
      );
      expect(
        s.ledger.where((e) => e.day == '2026-10-12' && e.cents < 0),
        isEmpty,
        reason: 'nothing could be paid, nothing was taken',
      );
    });

    test('a paused subscription retries and resumes next payday', () {
      // Tuesday start: paydays Oct 5, 12, 19 and a final one on Oct 20.
      final s = story(DateTime(2026, 9, 29));
      for (final d in s.scheduledDays.take(4)) {
        s.record(d, 120, '', '');
      }
      s.settle(DateTime(2026, 10, 5));
      s.subscribe(DateTime(2026, 10, 5), 'music');
      s.transfer(DateTime(2026, 10, 5), s.available, toSavings: true);
      bool inWeek(DateTime d, DateTime monday) =>
          !d.isBefore(monday) && d.isBefore(addDays(monday, 7));
      // Week 2 at half target: pay barely covers essentials.
      for (final d in s.scheduledDays) {
        if (inWeek(d, DateTime(2026, 10, 5))) s.record(d, 60, '', '');
      }
      s.settle(DateTime(2026, 10, 12));
      expect(s.arrears, 0);
      expect(s.subscription('music')!.paused, isTrue);
      expect(s.ledger.where((e) => e.id == 'sub:music:2026-10-12'), isEmpty);
      for (final d in s.scheduledDays) {
        if (inWeek(d, DateTime(2026, 10, 12))) s.record(d, 120, '', '');
      }
      s.settle(DateTime(2026, 10, 19));
      expect(s.subscription('music')!.paused, isFalse);
      expect(s.subscription('music')!.lastCharged, '2026-10-19');
    });

    test('cancel stops future charges without a refund', () {
      final s = story(start);
      for (final d in s.scheduledDays.take(5)) {
        s.record(d, 120, '', '');
      }
      s.settle(DateTime(2026, 10, 5));
      s.subscribe(DateTime(2026, 10, 5), 'gaming');
      final afterCharge = s.checking;
      s.cancelSubscription(DateTime(2026, 10, 6), 'gaming');
      expect(s.checking, afterCharge);
      expect(s.subscriptions, isEmpty);
      for (final d in s.scheduledDays.skip(5).take(5)) {
        s.record(d, 120, '', '');
      }
      s.settle(DateTime(2026, 10, 12));
      expect(s.ledger.where((e) => e.id.startsWith('sub:gaming')).length, 1);
    });

    test('subscribe needs money, a running Story and no duplicate', () {
      final s = story(start);
      expect(
        () => s.subscribe(DateTime(2026, 9, 28), 'streaming'),
        throwsStateError,
      );
      final done = paidWeek();
      expect(() => done.subscribe(done.finishDate, 'music'), throwsStateError);
      final t = story(start);
      for (final d in t.scheduledDays.take(5)) {
        t.record(d, 120, '', '');
      }
      t.settle(DateTime(2026, 10, 5));
      t.subscribe(DateTime(2026, 10, 5), 'music');
      expect(
        () => t.subscribe(DateTime(2026, 10, 5), 'music'),
        throwsStateError,
      );
      expect(
        () => t.subscribe(DateTime(2026, 10, 5), 'nope'),
        throwsStateError,
      );
    });
  });

  group('food', () {
    test('paid from Available, fresh only on the day bought', () {
      final s = story(DateTime(2026, 9, 28));
      for (final d in s.scheduledDays.take(5)) {
        s.record(d, 120, '', '');
      }
      final payday = DateTime(2026, 10, 5);
      s.settle(payday);
      final before = s.checking;
      s.buyFood(payday, 'takeout');
      s.buyFood(payday, 'coffee');
      expect(s.checking, before - price('takeout') - price('coffee'));
      expect(s.freshFood(payday), ['takeout', 'coffee']);
      expect(s.freshFood(DateTime(2026, 10, 6)), isEmpty);
      expect(s.ledger.last.category, 'food');
      expect(s.savings, 0);
    });

    test('not affordable with no money or unpaid essentials', () {
      final s = story(DateTime(2026, 9, 28));
      expect(
        () => s.buyFood(DateTime(2026, 9, 28), 'coffee'),
        throwsStateError,
      );
      s.settle(DateTime(2026, 10, 5)); // no work: essentials unpaid
      expect(s.arrears, greaterThan(0));
      expect(
        () => s.buyFood(DateTime(2026, 10, 5), 'coffee'),
        throwsStateError,
      );
    });
  });

  test('the character reacts to food and a new subscription', () {
    final s = story(DateTime(2026, 9, 28));
    for (final d in s.scheduledDays.take(5)) {
      s.record(d, 120, '', '');
    }
    s.settle(DateTime(2026, 10, 5));
    final before = roundTrip(s);
    s.buyFood(DateTime(2026, 10, 5), 'takeout');
    expect(
      LifeFeedback.between(before, s, '2026-10-05')!.caption,
      'Dinner’s here. You earned it.',
    );
    final before2 = roundTrip(s);
    s.subscribe(DateTime(2026, 10, 5), 'streaming');
    expect(
      LifeFeedback.between(before2, s, '2026-10-05')!.caption,
      'Reelnest is on. Enjoy it.',
    );
  });

  test('debug fixtures build valid Stories', () {
    expect(debugFixture('shop')!.story.available, greaterThan(0));
    expect(debugFixture('tv')!.story.subscriptions.length, 4);
    expect(
      debugFixture('paused')!.story.subscriptions.every((s) => s.paused),
      isTrue,
    );
    expect(debugFixture('nope'), isNull);
  });

  group('save format', () {
    test('an old save without subscriptions loads unchanged', () {
      final s = story(DateTime(2026, 9, 28));
      s.record(DateTime(2026, 9, 28), 60, 'note', '');
      final old = s.toMap()..remove('subs');
      final loaded = StoryState.fromMap(old);
      expect(loaded.subscriptions, isEmpty);
      expect(loaded.freshFood(DateTime(2026, 9, 28)), isEmpty);
      expect(loaded.work.single.minutes, 60);
    });

    test('an old backup (no subs key) still restores', () {
      final s = story(DateTime(2026, 9, 28));
      final old = s.toMap()..remove('subs');
      final restored = parseBackup(jsonEncode(old), DateTime(2026, 9, 30));
      expect(restored.subscriptions, isEmpty);
    });

    test('backup round-trip keeps subscriptions, pauses and food', () {
      final s = story(DateTime(2026, 9, 28));
      for (final d in s.scheduledDays.take(5)) {
        s.record(d, 120, '', '');
      }
      s.settle(DateTime(2026, 10, 5));
      s.subscribe(DateTime(2026, 10, 5), 'streaming');
      s.buyFood(DateTime(2026, 10, 5), 'takeout');
      s.transfer(DateTime(2026, 10, 5), s.available, toSavings: true);
      s.settle(DateTime(2026, 10, 12));
      final text = const JsonEncoder.withIndent('  ').convert(s.toMap());
      final back = parseBackup(text, DateTime(2026, 10, 12));
      expect(back.toMap(), s.toMap());
      expect(back.subscription('streaming')!.paused, isTrue);
      expect(back.freshFood(DateTime(2026, 10, 5)), ['takeout']);
      expect(roundTrip(back).toMap(), s.toMap());
    });
  });

  group('affordability (real wage, tax and essentials math)', () {
    // "Most targets": 12 of 15 days at target, 3 at half (one a week).
    int most(int i) => i % 5 == 4 ? 60 : 120;

    for (final entry in {
      'Monday start': DateTime(2026, 9, 28),
      'Tuesday start': DateTime(2026, 9, 29),
    }.entries) {
      test('${entry.key}: 2 subscriptions + a weekly treat + the \$400 reward', () {
        var firstPayday = true;
        final s = play(
          entry.value,
          most,
          onDay: (s, day, payday) {
            if (!payday || !day.isBefore(s.finishDate)) return;
            if (firstPayday) {
              s.subscribe(day, 'streaming');
              s.subscribe(day, 'music');
              firstPayday = false;
            }
            s.buyFood(day, 'takeout'); // weekly treat
          },
        );
        // Story end: settle happened in play(); save $400 and claim it.
        s.deliverableDone = true;
        s.transfer(s.finishDate, 40000, toSavings: true);
        s.buy(s.finishDate, 'reward');
        expect(s.owned, contains('reward'));
        expect(s.subscriptions.every((x) => !x.paused), isTrue);
        expect(s.arrears, 0);
        // ignore: avoid_print
        print(
          '${entry.key} most-targets: net ${s.stubs.fold(0, (n, p) => n + p.net)} '
          'essentials ${spentOn(s, 'expense') - 40000} subs ${spentOn(s, 'subscription')} '
          'food ${spentOn(s, 'food')} rent ${spentOn(s, 'rent')} left ${s.checking}',
        );
        // Was "over $100" before rent; 3 weeks of starter rent is $60.
        expect(s.rentOwed, 0);
        expect(s.checking, greaterThan(5000), reason: r'over $50 to spare');
      });
    }

    test('gym + streaming + weekly takeout still reaches the reward', () {
      var first = true;
      final s = play(
        DateTime(2026, 9, 28),
        most,
        onDay: (s, day, payday) {
          if (!payday || !day.isBefore(s.finishDate)) return;
          if (first) {
            s.subscribe(day, 'gym');
            s.subscribe(day, 'streaming');
            first = false;
          }
          s.buyFood(day, 'takeout');
        },
      );
      s.deliverableDone = true;
      s.transfer(s.finishDate, 40000, toSavings: true);
      s.buy(s.finishDate, 'reward');
      expect(s.owned, contains('reward'));
    });

    test('a "Showed Up"-only user can afford nothing beyond essentials', () {
      final tried = <String>[];
      final s = play(
        DateTime(2026, 9, 28),
        (_) => 20,
        onDay: (s, day, payday) {
          if (!payday) return;
          expect(s.available, 0);
          expect(() => s.buyFood(day, 'coffee'), throwsStateError);
          if (day.isBefore(s.finishDate)) {
            expect(() => s.subscribe(day, 'music'), throwsStateError);
          }
          tried.add(dateKey(day));
        },
      );
      expect(tried.length, 3);
      expect(s.arrears, greaterThan(0));
      // ignore: avoid_print
      print(
        'Showed-Up only: net ${s.stubs.fold(0, (n, p) => n + p.net)} '
        'essentials paid ${spentOn(s, 'expense')} arrears ${s.arrears}',
      );
    });

    test('Solid Progress (60 of 120 min daily) is tight but positive', () {
      final s = play(DateTime(2026, 9, 28), (_) => 60);
      // ignore: avoid_print
      print(
        'Solid-progress: net ${s.stubs.fold(0, (n, p) => n + p.net)} '
        'essentials ${spentOn(s, 'expense')} arrears ${s.arrears} left ${s.checking}',
      );
      expect(s.checking + 0, lessThan(40000), reason: 'cannot save the reward');
    });
  });
}
