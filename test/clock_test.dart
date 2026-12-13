import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:projects/prototype/activities.dart';
import 'package:projects/prototype/clock.dart';
import 'package:projects/prototype/homes.dart';
import 'package:projects/prototype/reminders.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/story_state.dart';

/// Clock in / clock out (task 12 part C): only the start time is stored,
/// the minutes are worked out at clock-out under the usual day rules.
final monday = DateTime(2026, 9, 28);

DateTime at(int day, int h, [int m = 0]) =>
    DateTime(monday.year, monday.month, monday.day + day, h, m);

Activity gym({int minutes = 60, Set<int> days = Activity.weekdays}) => Activity(
  id: 'gym',
  name: 'Gym',
  kind: ActivityKind.timed,
  minutes: minutes,
  days: days,
  category: PropCategory.fitness,
);

const bed = Activity(
  id: 'bed',
  name: 'Make my bed',
  kind: ActivityKind.habit,
  category: PropCategory.habits,
);

StoryState story({Set<int> days = Activity.weekdays, int minutes = 60}) =>
    StoryState()..begin(
      monday,
      name: 'Get stronger',
      outcome: 'Train',
      reason: '',
      nextMonday: false,
      startHome: Homes.momsPlace,
      activities: [
        gym(minutes: minutes, days: days),
        bed,
      ],
      goalMonths: 3,
    );

int gymOn(StoryState s, int day) =>
    s.doneIn(s.entry(dateKey(at(day, 0))))['gym'] ?? 0;

StoryState roundTrip(StoryState s) =>
    StoryState.fromMap(jsonDecode(jsonEncode(s.toMap())) as Map);

void main() {
  group('clock math', () {
    test('clock out adds now − start to today’s total', () {
      final s = story()..clockIn(at(1, 18, 10), 'gym');
      expect(s.clock!.activity, 'gym');
      final r = s.clockOut(at(1, 19, 2));
      expect(r.added, 52);
      expect(r.total, 52);
      expect(gymOn(s, 1), 52);
      expect(s.entry(dateKey(at(1, 0)))!.reason, '', reason: 'not an absence');
      expect(s.clock, isNull);
      expect(Clock.back(r.added), 'Back home. 52 minutes done.');
    });

    test('adds to what was already recorded today; habits stay', () {
      final s = story()
        ..recordDay(at(1, 8), {'gym': 20, 'bed': 1}, '', '')
        ..clockIn(at(1, 18), 'gym');
      final r = s.clockOut(at(1, 18, 45));
      expect(r.added, 45);
      expect(gymOn(s, 1), 65);
      expect(s.doneIn(s.entry(dateKey(at(1, 0))))['bed'], 1);
    });

    test('partial minutes round down; a 0-minute session adds nothing', () {
      final s = story()..clockIn(at(1, 18), 'gym');
      final r = s.clockOut(at(1, 18).add(const Duration(seconds: 59)));
      expect(r.added, 0);
      expect(s.entry(dateKey(at(1, 0))), isNull);
    });

    test('one activity at a time, timed and planned today only', () {
      final s = story()..clockIn(at(1, 18), 'gym');
      expect(() => s.clockIn(at(1, 18, 5), 'gym'), throwsStateError);
      final t = story();
      expect(() => t.clockIn(at(1, 18), 'bed'), throwsStateError);
      expect(() => t.clockIn(at(5, 10), 'gym'), throwsStateError); // Saturday
    });

    test('the day holds at most 1,440 minutes', () {
      final s = story()
        ..recordDay(at(1, 8), {'gym': 1430}, '', '')
        ..clockIn(at(1, 22), 'gym');
      final r = s.clockOut(at(1, 22, 30));
      expect(r.added, 10);
      expect(r.capped, isTrue);
      expect(gymOn(s, 1), 1440);
    });

    test('elapsed reads like a clock', () {
      expect(Clock.elapsed(const Duration(minutes: 42)), '0:42');
      expect(Clock.elapsed(const Duration(minutes: 65)), '1:05');
      expect(Clock.away(gym()), 'At the gym');
      expect(Clock.headingOut(gym()), 'Off to the gym. Let’s go.');
      expect(Clock.button(gym()), 'Clock in · Gym');
    });
  });

  group('forgot to clock out', () {
    test('asks after target × 3 or past midnight, never before', () {
      final s = story()..clockIn(at(1, 18, 10), 'gym');
      expect(s.clockForgot(at(1, 21, 9)), isFalse); // 2:59
      expect(s.clockForgot(at(1, 21, 11)), isTrue); // 3:01
      final late = story()..clockIn(at(1, 23, 30), 'gym');
      expect(late.clockForgot(at(1, 23, 59)), isFalse);
      expect(late.clockForgot(at(2, 0, 1)), isTrue);
    });

    test('a small plan asks sooner, but never under 45 minutes', () {
      final s = story(minutes: 15)..clockIn(at(1, 18), 'gym');
      expect(s.clockTarget, 15);
      expect(s.clockForgot(at(1, 18, 44)), isFalse);
      expect(s.clockForgot(at(1, 18, 46)), isTrue);
    });

    test('the real end time is credited, not the whole gap', () {
      final s = story()..clockIn(at(1, 18, 10), 'gym');
      final r = s.clockOut(at(1, 23, 50), end: at(1, 19, 5));
      expect(r.added, 55);
      expect(gymOn(s, 1), 55);
    });

    test('an end time before the start or after now is refused', () {
      final s = story()..clockIn(at(1, 18, 10), 'gym');
      expect(() => s.clockOut(at(1, 20), end: at(1, 18)), throwsArgumentError);
      expect(
        () => s.clockOut(at(1, 20), end: at(1, 20, 5)),
        throwsArgumentError,
      );
      expect(s.clock, isNotNull);
    });

    test('cancel closes the session with nothing added', () {
      final s = story()..clockIn(at(1, 18), 'gym');
      s.cancelClock();
      expect(s.clock, isNull);
      expect(s.entry(dateKey(at(1, 0))), isNull);
    });
  });

  group('midnight and settled days', () {
    test('a session past midnight counts on the start day, up to midnight', () {
      final s = story()..clockIn(at(1, 23, 30), 'gym');
      final r = s.clockOut(at(2, 0, 40));
      expect(r.day, dateKey(at(1, 0)));
      expect(r.added, 30);
      expect(r.afterMidnight, 40);
      expect(gymOn(s, 1), 30);
      expect(s.entry(dateKey(at(2, 0))), isNull);
    });

    test('Sunday night → Monday: payroll waits for the clock-out', () {
      final s = story(days: Activity.everyDay)..clockIn(at(6, 23), 'gym');
      final now = at(7, 0, 30);
      s.settle(now);
      expect(s.stubs, isEmpty, reason: 'the open session holds the week');
      final r = s.clockOut(now);
      expect(r.added, 60);
      s.settle(now);
      expect(s.stubs, hasLength(1));
      expect(s.work.any((e) => e.day == dateKey(at(6, 0))), isTrue);
    });

    test('a day settled before clock-out stays locked', () {
      final s = story(days: Activity.everyDay)..clockIn(at(6, 20), 'gym');
      final now = at(8, 9); // more than a day later
      s.settle(now);
      expect(s.stubs, hasLength(1));
      final r = s.clockOut(now, end: at(6, 21));
      expect(r.locked, isTrue);
      expect(r.added, 0);
      expect(s.clock, isNull);
      expect(s.entry(dateKey(at(6, 0))), isNull);
    });

    test('pause is refused while clocked in; a paused day can’t clock in', () {
      final s = story()..clockIn(at(1, 18), 'gym');
      expect(() => s.pause(at(1, 18, 5), 'Sick'), throwsStateError);
      final t = story()..pause(at(1, 9), 'Sick');
      expect(() => t.clockIn(at(1, 18), 'gym'), throwsStateError);
    });
  });

  group('saving', () {
    test('only the start time is saved; old saves have no clock', () {
      final s = story()..clockIn(at(1, 18, 10), 'gym');
      final m = jsonDecode(jsonEncode(s.toMap())) as Map;
      expect(m['clock'], {
        'activity': 'gym',
        'start': at(1, 18, 10).toIso8601String(),
      });
      final back = roundTrip(s);
      expect(back.clock!.start, at(1, 18, 10));
      expect(back.clockOut(at(1, 19)).added, 50);
      final old = story().toMap()..remove('clock');
      expect(StoryState.fromMap(old).clock, isNull);
    });

    test(
      'app killed mid-session: reopening and clocking out still works',
      () async {
        final dir = await Directory.systemTemp.createTemp('myreality_clock_');
        try {
          Hive.init(dir.path);
          var box = await Hive.openBox<dynamic>('account');
          await StoryRepository(box).update(at(1, 18, 10), (s) {
            s.begin(
              monday,
              name: 'Get stronger',
              outcome: 'Train',
              reason: '',
              nextMonday: false,
              startHome: Homes.momsPlace,
              activities: [gym()],
              goalMonths: 3,
            );
            s.clockIn(at(1, 18, 10), 'gym');
          });
          await Hive.close(); // the app is killed
          Hive.init(dir.path);
          box = await Hive.openBox<dynamic>('account');
          final repo = StoryRepository(box);
          expect(repo.state.clock?.activity, 'gym');
          late ClockResult r;
          await repo.update(at(1, 19, 2), (s) => r = s.clockOut(at(1, 19, 2)));
          expect(r.added, 52);
          expect(repo.state.clock, isNull);
          expect(gymOn(repo.state, 1), 52);
        } finally {
          await Hive.close();
          await dir.delete(recursive: true);
        }
      },
    );
  });

  group('reminders', () {
    const on = ReminderSettings(enabled: true);

    test('no daily reminder today while clocked in', () {
      final s = story();
      final before = ReminderPlanner.plan(s, at(1, 17), on);
      expect(before.first.at, at(1, 19));
      s.clockIn(at(1, 17), 'gym');
      final during = ReminderPlanner.plan(s, at(1, 17), on);
      expect(
        during.where((n) => n.kind == NoticeKind.daily && n.at == at(1, 19)),
        isEmpty,
      );
    });

    test('“Still clocked in?” after target × 2, optional', () {
      final s = story()..clockIn(at(1, 17), 'gym');
      final n = ReminderPlanner.plan(
        s,
        at(1, 17),
        on,
      ).where((n) => n.kind == NoticeKind.clock);
      expect(n.single.at, at(1, 19));
      expect(n.single.title, 'At the gym');
      expect(n.single.body, startsWith('Still clocked in?'));
      final off = ReminderPlanner.plan(
        s,
        at(1, 17),
        on.copyWith(clockNudge: false),
      );
      expect(off.where((n) => n.kind == NoticeKind.clock), isEmpty);
      // In quiet hours: skipped.
      final late = story()..clockIn(at(1, 21), 'gym');
      expect(
        ReminderPlanner.plan(
          late,
          at(1, 21),
          on,
        ).where((n) => n.kind == NoticeKind.clock),
        isEmpty,
      );
    });
  });
}
