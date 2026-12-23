import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:projects/prototype/backup_restore.dart';
import 'package:projects/prototype/homes.dart';
import 'package:projects/prototype/story_state.dart';

StoryState fresh(DateTime start, {String startHome = Homes.firstApartment}) =>
    StoryState()
      ..startGiftDone = true
      ..begin(
      start,
      name: 'Ship MyReality',
      outcome: 'Friend tests the app',
      reason: '',
      minutes: 120,
      nextMonday: false,
      startHome: startHome,
    );

StoryState roundTrip(StoryState s) =>
    StoryState.fromMap(jsonDecode(jsonEncode(s.toMap())) as Map);

/// Plays the current Story to its end, day by day (settle as every save does,
/// then [onDay], then record that day's minutes). Ends on the final
/// settlement day.
void playStory(
  StoryState s,
  int Function(int index) minutes, {
  void Function(StoryState s, DateTime day, bool payday)? onDay,
}) {
  var index = 0;
  for (
    var day = s.startDate;
    !day.isAfter(s.finishDate);
    day = addDays(day, 1)
  ) {
    final before = s.stubs.length;
    s.settle(day);
    onDay?.call(s, day, s.stubs.length > before);
    if (s.scheduled(day)) s.record(day, minutes(index++), '', '');
  }
}

void next(StoryState s) => s.startNext(
  s.finishDate,
  name: 'Next chapter',
  outcome: 'Something shipped',
  reason: '',
  minutes: 120,
  nextMonday: false,
);

int spent(StoryState s, String category) => -s.ledger
    .where((e) => e.category == category)
    .fold<int>(0, (n, e) => n + e.cents);

void main() {
  final monday = DateTime(2026, 9, 28);

  group('homes table', () {
    test('ladder order, rising rent, equal starter homes', () {
      expect(Homes.all.where((h) => !h.starter).map((h) => h.name), [
        'Motel room',
        'Studio apartment',
        '1-bedroom apartment',
        'House',
      ]);
      final mom = Homes.byId(Homes.momsPlace)!;
      final apt = Homes.byId(Homes.firstApartment)!;
      expect(mom.weeklyRentCents, apt.weeklyRentCents);
      expect(mom.depositCents, 0);
      expect(apt.depositCents, 0);
      var rent = apt.weeklyRentCents;
      for (var rung = 1; rung <= 4; rung++) {
        final h = Homes.atRung(rung);
        expect(h.weeklyRentCents, greaterThan(rent));
        expect(h.depositCents, greaterThanOrEqualTo(h.weeklyRentCents));
        rent = h.weeklyRentCents;
      }
      expect(Homes.nextAfter(Homes.momsPlace)!.id, 'motel');
      expect(Homes.nextAfter('house'), isNull);
    });
  });

  group('start and migration', () {
    test('a new user picks a start home on their first Story', () {
      expect(StoryState().home, isNull);
      final s = fresh(monday, startHome: Homes.momsPlace);
      expect(s.home, Homes.momsPlace);
      expect(s.startHome, Homes.momsPlace);
      expect(s.rentApplies, isTrue);
      expect(
        () => StoryState().begin(
          monday,
          name: 'a',
          outcome: 'b',
          reason: '',
          minutes: 60,
          nextMonday: false,
          startHome: 'house',
        ),
        throwsArgumentError,
      );
    });

    test(
      'an old save becomes Story #1 in First apartment, nothing lost, no rent',
      () {
        final s = fresh(monday);
        for (final d in s.scheduledDays.take(5)) {
          s.record(d, 120, 'old work', '');
        }
        final old = s.toMap();
        for (final k in [
          'home',
          'startHome',
          'lived',
          'rentOwed',
          'holdPaydays',
          'inbox',
          'history',
          'rent',
        ]) {
          old.remove(k);
        }
        final loaded = StoryState.fromMap(jsonDecode(jsonEncode(old)) as Map);
        expect(loaded.home, Homes.firstApartment);
        expect(loaded.startHome, Homes.firstApartment);
        expect(loaded.homesLived, [Homes.firstApartment]);
        expect(loaded.storyNumber, 1);
        expect(loaded.history, isEmpty);
        expect(loaded.work.length, 5);
        expect(loaded.rentApplies, isFalse);
        // The Story already under way pays no rent: never worse off.
        loaded.settle(loaded.finishDate);
        expect(spent(loaded, 'rent'), 0);
        expect(loaded.rentOwed, 0);
        // Same money as an identical Story without housing.
        final plain = StoryState.fromMap(jsonDecode(jsonEncode(old)) as Map)
          ..rentApplies = false;
        plain.settle(plain.finishDate);
        expect(loaded.checking, plain.checking);
      },
    );

    test(
      'an existing legacy user starts in First apartment without a question',
      () {
        final s = StoryState.fromLegacy({
          'completedDays': <String>[],
          'balanceCents': 1000,
        });
        expect(s.home, Homes.firstApartment);
        expect(StoryState.fromLegacy(null).home, isNull);
      },
    );

    test('old backups restore; new backups round-trip', () {
      final s = fresh(monday);
      final old = s.toMap()
        ..remove('home')
        ..remove('inbox')
        ..remove('history')
        ..remove('subs');
      expect(
        parseBackup(jsonEncode(old), DateTime(2026, 9, 29)).home,
        Homes.firstApartment,
      );

      final t = fresh(monday, startHome: Homes.momsPlace);
      playStory(t, (_) => 120);
      t.transfer(t.finishDate, 5000, toSavings: true);
      t.moveTo(t.finishDate, 'motel');
      next(t);
      t.transfer(t.startDate, t.available, toSavings: true);
      t.settle(addDays(t.startDate, 7)); // no work: rent on hold
      expect(t.rentOwed, greaterThan(0));
      final text = const JsonEncoder.withIndent('  ').convert(t.toMap());
      final back = parseBackup(text, addDays(t.startDate, 7));
      expect(back.toMap(), t.toMap());
      expect(back.history.single.title, 'Ship MyReality');
      expect(back.home, 'motel');
      expect(back.inbox.length, t.inbox.length);
    });
  });

  group('rent', () {
    test('charged after essentials and before subscriptions', () {
      final s = fresh(monday);
      for (final d in s.scheduledDays.take(5)) {
        s.record(d, 120, '', '');
      }
      s.settle(DateTime(2026, 10, 5));
      s.subscribe(DateTime(2026, 10, 5), 'music');
      for (final d in s.scheduledDays.skip(5).take(5)) {
        s.record(d, 120, '', '');
      }
      s.settle(DateTime(2026, 10, 12));
      expect(
        s.ledger
            .where((e) => e.day == '2026-10-12')
            .map((e) => e.id.split(':').first),
        ['pay', 'bill', 'rent', 'sub'],
      );
      expect(s.ledger.where((e) => e.category == 'rent').map((e) => e.cents), [
        -2000,
        -2000,
      ]);
    });

    test('a Tuesday start pays three weeks of rent over the Story', () {
      final s = fresh(DateTime(2026, 9, 29));
      playStory(s, (_) => 120);
      expect(spent(s, 'rent'), 3 * 2000);
    });

    test(
      'short on payday: on hold, home kept, Savings untouched, gentle inbox',
      () {
        final s = fresh(monday);
        for (final d in s.scheduledDays.take(5)) {
          s.record(d, 120, '', '');
        }
        s.settle(DateTime(2026, 10, 5));
        s.transfer(DateTime(2026, 10, 5), s.available, toSavings: true);
        final savings = s.savings;
        s.settle(DateTime(2026, 10, 12)); // no work in week 2
        expect(s.rentOwed, 2000);
        expect(s.home, Homes.firstApartment);
        expect(s.savings, savings);
        expect(s.checking, 0);
        final m = s.inbox.single;
        expect(m.from, 'Your landlord');
        expect(m.subject, 'No rush: rent is on hold');
        expect(m.body, contains('Catch up when you can'));
        expect(m.action, 'payRent');
        expect(m.read, isFalse);
        expect(s.unreadCount, 1);
        // Owed rent blocks moving up only.
        expect(
          s.moveRequirements(DateTime(2026, 10, 12), 'motel').last.met,
          isFalse,
        );
      },
    );

    test(
      'reminders are spaced out and stop after three; owed grows only by rent',
      () {
        final s = fresh(monday);
        // Nothing worked for three Stories: 9 paydays.
        for (var i = 0; i < 3; i++) {
          playStory(s, (_) => 0);
          if (i < 2) next(s);
        }
        expect(s.home, Homes.firstApartment, reason: 'never moved out');
        expect(s.rentOwed, 9 * 2000, reason: 'no interest, no fees');
        expect(s.inbox.map((m) => m.subject), [
          'No rush: rent is on hold',
          'Just a friendly reminder',
          'Still here when you’re ready',
        ]);
        expect(
          s.ledger.where((e) => e.cents > 0 && e.category != 'income'),
          isEmpty,
        );
      },
    );

    test('pay any time from Checking; caught up says thank you', () {
      final s = fresh(monday);
      for (final d in s.scheduledDays.take(5)) {
        s.record(d, 120, '', '');
      }
      s.settle(DateTime(2026, 10, 5));
      // As if an earlier payday came up short.
      s.rentOwed = 2000;
      s.holdPaydays = 1;
      s.transfer(DateTime(2026, 10, 5), s.available, toSavings: true);
      expect(() => s.payRent(DateTime(2026, 10, 12)), throwsStateError);
      s.transfer(DateTime(2026, 10, 12), 1500, toSavings: false);
      s.payRent(DateTime(2026, 10, 12)); // part of it
      expect(s.rentOwed, 500);
      s.transfer(DateTime(2026, 10, 12), 500, toSavings: false);
      s.payRent(DateTime(2026, 10, 12));
      expect(s.rentOwed, 0);
      expect(s.holdPaydays, 0);
      expect(s.inbox.last.subject, 'All caught up. Thank you!');
      s.markAllRead();
      expect(s.unreadCount, 0);
    });
  });

  group('moving and next Story', () {
    test(
      'requirements, deposit from Savings, welcome message, no skipping',
      () {
        final s = fresh(monday);
        playStory(s, (_) => 120);
        expect(
          s.canMove(s.finishDate, 'studio'),
          isFalse,
          reason: 'one step at a time',
        );
        expect(
          s.canMove(s.finishDate, 'motel'),
          isFalse,
          reason: 'no deposit yet',
        );
        s.transfer(s.finishDate, 3500, toSavings: true);
        expect(
          s.moveRequirements(s.finishDate, 'motel').every((r) => r.met),
          isTrue,
        );
        s.moveTo(s.finishDate, 'motel');
        expect(s.home, 'motel');
        expect(s.savings, 0);
        expect(s.ledger.last.category, 'housing');
        expect(s.inbox.last.subject, 'Welcome to your new place');
        // Back to the start home is always allowed, and free.
        expect(s.canMove(s.finishDate, Homes.firstApartment), isTrue);
        expect(s.canMove(s.finishDate, Homes.momsPlace), isFalse);
      },
    );

    test(
      'next Story keeps home, money, items and inbox; old Story viewable',
      () {
        final s = fresh(monday, startHome: Homes.momsPlace);
        expect(
          () => s.startNext(
            monday,
            name: 'x',
            outcome: 'y',
            reason: '',
            minutes: 60,
            nextMonday: false,
          ),
          throwsStateError,
          reason: 'not finished',
        );
        playStory(s, (_) => 120);
        s.buy(s.finishDate, 'plant');
        s.subscribe(DateTime(2026, 10, 12), 'music');
        final checking = s.checking;
        final net = s.stubs.fold(0, (n, p) => n + p.net);
        final past1Finish = dateKey(s.finishDate);
        next(s);
        expect(s.storyNumber, 2);
        expect(s.home, Homes.momsPlace);
        expect(s.checking, checking);
        expect(s.owned, contains('plant'));
        expect(s.subscription('music'), isNotNull);
        expect(s.work, isEmpty);
        expect(s.stubs, isEmpty);
        expect(s.start, past1Finish);
        final past = s.history.single;
        expect(past.number, 1);
        expect(past.home, Homes.momsPlace);
        expect(past.progress, 1);
        expect(past.netCents, net);
        expect(past.story.work.length, 15);
        expect(past.story.stubs.length, 3);
        expect(roundTrip(s).toMap(), s.toMap());
      },
    );
  });

  group('affordability ladder (real wage, tax, essentials, rent)', () {
    // "Most targets": 12 of 15 days at target, 3 at half (one a week).
    int most(int i) => i % 5 == 4 ? 60 : 120;

    test('meeting most targets climbs one step per Story, with treats', () {
      final s = fresh(monday, startHome: Homes.momsPlace);
      final rows = <String>[];
      for (var story = 1; story <= 4; story++) {
        var firstPayday = true;
        final checkingBefore = s.checking;
        playStory(
          s,
          most,
          onDay: (s, day, payday) {
            if (!payday || !day.isBefore(s.finishDate)) return;
            if (firstPayday && s.subscription('streaming') == null) {
              s.subscribe(day, 'streaming');
            }
            firstPayday = false;
            s.buyFood(day, 'takeout'); // a weekly treat
          },
        );
        if (story == 1) {
          s.deliverableDone = true;
          s.transfer(s.finishDate, 40000, toSavings: true);
          s.buy(s.finishDate, 'reward');
        }
        expect(s.rentOwed, 0, reason: 'story $story');
        final target = Homes.nextAfter(s.home!)!;
        // Save what the move needs from Checking.
        final need = target.depositCents - s.savings;
        if (need > 0) s.transfer(s.finishDate, need, toSavings: true);
        rows.add(
          'Story $story in ${s.homeInfo!.name}: net ${s.stubs.fold(0, (n, p) => n + p.net)} '
          'rent ${s.ledger.where((e) => e.category == 'rent' && e.day.compareTo(dateKey(s.startDate)) > 0).fold<int>(0, (n, e) => n - e.cents)} '
          'checking $checkingBefore->${s.checking} deposit ${target.depositCents}',
        );
        expect(
          s.canMove(s.finishDate, target.id),
          isTrue,
          reason:
              'story $story → ${target.name}: '
              '${s.moveRequirements(s.finishDate, target.id).where((r) => !r.met).map((r) => r.label)}',
        );
        s.moveTo(s.finishDate, target.id);
        next(s);
      }
      expect(s.home, 'house');
      expect(s.subscription('streaming')!.paused, isFalse);
      // ignore: avoid_print
      print(rows.join('\n'));
      // A 5th Story in the House is still affordable with treats.
      playStory(
        s,
        most,
        onDay: (s, day, payday) {
          if (payday && day.isBefore(s.finishDate)) s.buyFood(day, 'takeout');
        },
      );
      expect(s.rentOwed, 0);
      expect(s.arrears, 0);
      // ignore: avoid_print
      print('Story 5 in House: checking ${s.checking} savings ${s.savings}');
    });

    test('Showed Up only: keeps their home, never climbs', () {
      final s = fresh(monday);
      for (var story = 1; story <= 3; story++) {
        playStory(s, (_) => 20);
        expect(s.home, Homes.firstApartment);
        expect(s.canMove(s.finishDate, 'motel'), isFalse);
        if (story < 3) next(s);
      }
      expect(s.rentOwed, greaterThan(0));
      expect(s.inbox.length, lessThanOrEqualTo(3));
      // ignore: avoid_print
      print(
        'Showed-Up only after 3 Stories: owed ${s.rentOwed} arrears ${s.arrears}',
      );
    });

    test('perfect month without raise in Story 1 cannot jump two steps', () {
      final s = fresh(monday);
      playStory(s, (_) => 120);
      s.transfer(s.finishDate, s.available, toSavings: true);
      s.moveTo(s.finishDate, 'motel');
      expect(
        s.canMove(s.finishDate, 'studio'),
        isFalse,
        reason: 'needs 2 Stories',
      );
    });
  });
}
