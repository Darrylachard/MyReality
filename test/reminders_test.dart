import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/design/reality_theme.dart';
import 'package:projects/prototype/homes.dart';
import 'package:projects/prototype/notification_scheduler.dart';
import 'package:projects/prototype/prototype_page.dart';
import 'package:projects/prototype/reminder_lines.dart';
import 'package:projects/prototype/reminders.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/story_state.dart';

/// Monday Nov 2, 2026; Coding 120 min Mon–Fri; Story ends Nov 23.
final mon = DateTime(2026, 11, 2);
const on = ReminderSettings(enabled: true); // 19:00, quiet 22:00–08:00

StoryState story() => StoryState()
  ..begin(
    mon,
    name: 'Plan',
    outcome: 'Done',
    reason: '',
    minutes: 120,
    nextMonday: false,
    startHome: Homes.momsPlace,
  );

List<String> daily(List<PlannedNotice> plan) => [
  for (final n in plan)
    if (n.kind == NoticeKind.daily || n.kind == NoticeKind.lastCall)
      '${dateKey(n.at)} ${n.kind.name}',
];

class FakeScheduler implements NotificationScheduler {
  bool allow = true;
  int asked = 0;
  final plans = <List<PlannedNotice>>[];
  @override
  Future<bool> requestPermission() async {
    asked++;
    return allow;
  }

  @override
  Future<void> replaceAll(List<PlannedNotice> notices) async =>
      plans.add(notices);
}

void main() {
  test('off by default, and nothing without a running Story', () {
    expect(ReminderPlanner.plan(story(), mon, const ReminderSettings()), []);
    expect(ReminderPlanner.plan(StoryState(), mon, on), []);
    final s = story();
    expect(ReminderPlanner.plan(s, s.finishDate, on), []);
  });

  test('back-off: today, then daily → every 2 → every 4 → last call', () {
    // Monday 10:00, nothing logged today.
    final plan = ReminderPlanner.plan(story(), DateTime(2026, 11, 2, 10), on);
    expect(daily(plan), [
      '2026-11-02 daily', // today
      '2026-11-03 daily', // +1
      '2026-11-04 daily', // +2
      '2026-11-06 daily', // +4
      '2026-11-09 daily', // +6 is Sunday → next plan day
      '2026-11-12 daily', // +10
      '2026-11-16 daily', // +14
      '2026-11-20 lastCall', // 4 days after the last one, then silence
    ]);
    expect(plan.first.at, DateTime(2026, 11, 2, 19));
    expect(plan.first.title, 'Mom’s place');
    expect(
      plan.where((n) => n.kind == NoticeKind.lastCall).single.body,
      'Whenever you’re ready, I’ll be here.',
    );
  });

  test('no reminder today once it’s logged, paused or past the time', () {
    final s = story()..record(DateTime(2026, 11, 2, 9), 20, '', '');
    expect(
      daily(ReminderPlanner.plan(s, DateTime(2026, 11, 2, 10), on)).first,
      '2026-11-03 daily',
    );
    final p = story()..pause(DateTime(2026, 11, 2, 9), 'Sick');
    expect(
      daily(ReminderPlanner.plan(p, DateTime(2026, 11, 2, 10), on)).first,
      '2026-11-03 daily',
    );
    expect(
      daily(ReminderPlanner.plan(story(), DateTime(2026, 11, 2, 19, 30), on))
          .first,
      '2026-11-03 daily',
    );
  });

  test('opening the app later restarts the back-off from that day', () {
    final plan = ReminderPlanner.plan(story(), DateTime(2026, 11, 11, 8), on);
    expect(daily(plan).take(3), [
      '2026-11-11 daily',
      '2026-11-12 daily',
      '2026-11-13 daily',
    ]);
    // Nothing after the Story's last day except the last call.
    expect(
      plan
          .where((n) => n.kind == NoticeKind.daily)
          .every((n) => n.at.isBefore(story().finishDate)),
      isTrue,
    );
  });

  test('quiet hours move the reminder to before they start', () {
    const late = ReminderSettings(
      enabled: true,
      minuteOfDay: 23 * 60,
      quietStart: 22 * 60,
      quietEnd: 8 * 60,
    );
    expect(late.quiet(23 * 60), isTrue);
    expect(late.quiet(7 * 60), isTrue);
    expect(late.quiet(12 * 60), isFalse);
    final plan = ReminderPlanner.plan(story(), DateTime(2026, 11, 2, 10), late);
    expect(plan.first.at, DateTime(2026, 11, 2, 21, 30));
    const day = ReminderSettings(quietStart: 13 * 60, quietEnd: 14 * 60);
    expect(day.outsideQuiet(13 * 60 + 30), 12 * 60 + 30);
  });

  test('lines vary, fill from real life and never leave placeholders', () {
    final s = story()..dream = 'Open my own studio';
    final seen = <String>{};
    for (var i = 0; i < 20; i++) {
      final line = ReminderPlanner.dailyLine(s, addDays(mon, i));
      expect(line, isNot(contains('{')));
      seen.add(line);
    }
    expect(seen.length, greaterThan(10));
    expect(ReminderLines.daily.length, 20);
    // Without a dream, dream lines are skipped.
    final plain = story();
    for (var i = 0; i < 20; i++) {
      expect(
        ReminderPlanner.dailyLine(plain, addDays(mon, i)),
        isNot(contains('dream')),
      );
    }
    for (final line in ReminderLines.daily) {
      expect(line.length, lessThan(90));
      for (final word in [
        'must',
        'fail',
        'lose',
        'hurry',
        'last chance',
        'disappoint',
      ]) {
        expect(
          RegExp('\\b$word\\b').hasMatch(line.toLowerCase()),
          isFalse,
          reason: line,
        );
      }
      expect(line, isNot(contains('!')));
    }
  });

  test('payday good news from recorded work', () {
    final s = story()
      ..record(mon, 120, '', '')
      ..record(addDays(mon, 1), 120, '', '');
    final plan = ReminderPlanner.plan(s, DateTime(2026, 11, 4, 10), on);
    final pay = plan.where((n) => n.kind == NoticeKind.payday).single;
    expect(pay.at, DateTime(2026, 11, 9, 9));
    expect(pay.body, startsWith('Payday: \$'));
    expect(pay.body, endsWith('landed in Checking.'));
    // Nothing recorded → no payday notice.
    expect(
      ReminderPlanner.plan(
        story(),
        DateTime(2026, 11, 4, 10),
        on,
      ).where((n) => n.kind == NoticeKind.payday),
      isEmpty,
    );
  });

  test('payday that catches up rent says so', () {
    final s = story()..rentOwed = 2000;
    for (var i = 0; i < 5; i++) {
      s.record(addDays(mon, i), 120, '', '');
    }
    final pay = ReminderPlanner.payday(s, DateTime(2026, 11, 7), on)!;
    expect(pay.body, contains('catch up your rent'));
  });

  test('settings survive save/load and a new Story', () {
    final s = story()
      ..reminders = const ReminderSettings(
        enabled: true,
        minuteOfDay: 18 * 60,
      ).toMap()
      ..dream = 'Studio';
    final loaded = StoryState.fromMap(s.toMap());
    expect(ReminderSettings.fromMap(loaded.reminders).minuteOfDay, 18 * 60);
    loaded.startNext(
      loaded.finishDate,
      name: 'Next',
      outcome: 'Next',
      reason: '',
      nextMonday: false,
    );
    expect(ReminderSettings.fromMap(loaded.reminders).enabled, isTrue);
    expect(loaded.dream, 'Studio');
  });

  group('screen', () {
    setUp(() async {
      await Hive.openBox<dynamic>('account', bytes: Uint8List(0));
    });
    tearDown(() async {
      await Hive.close();
    });

    testWidgets('permission is asked only after turning reminders on', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await Hive.box<dynamic>('account')
          .put(StoryRepository.key, story().toMap());
      final fake = FakeScheduler();
      await tester.pumpWidget(
        MaterialApp(
          theme: RealityTheme.dark,
          home: PrototypePage(
            now: () => DateTime(2026, 11, 3, 10),
            notifications: fake,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(fake.asked, 0);
      expect(fake.plans.last, isEmpty); // off by default
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      final toggle = find.byKey(const ValueKey('remindersSwitch'));
      await tester.scrollUntilVisible(
        toggle,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('Turn on reminders?'), findsOneWidget);
      expect(fake.asked, 0);
      await tester.tap(find.byKey(const ValueKey('remindersAllow')));
      await tester.pumpAndSettle();
      expect(fake.asked, 1);
      expect(fake.plans.last, isNotEmpty);
      expect(fake.plans.last.first.at, DateTime(2026, 11, 3, 19));
      expect(find.text('Daily reminder'), findsOneWidget);
      expect(
        ReminderSettings.fromMap(
          StoryState.fromMap(
            Hive.box<dynamic>('account').get(StoryRepository.key),
          ).reminders,
        ).enabled,
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('denied permission keeps reminders off', (tester) async {
      await Hive.box<dynamic>('account')
          .put(StoryRepository.key, story().toMap());
      final fake = FakeScheduler()..allow = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: RealityTheme.dark,
          home: PrototypePage(
            now: () => DateTime(2026, 11, 3, 10),
            notifications: fake,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      final toggle = find.byKey(const ValueKey('remindersSwitch'));
      await tester.scrollUntilVisible(
        toggle,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('remindersAllow')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Notifications are off'), findsOneWidget);
      expect(find.text('Daily reminder'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
