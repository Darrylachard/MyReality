import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/design/reality_theme.dart';
import 'package:projects/prototype/homes.dart';
import 'package:projects/prototype/life_feedback.dart';
import 'package:projects/prototype/prototype_page.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/story_state.dart';

/// Monday Nov 2, 2026; Coding 120 min Mon–Fri (the default plan).
final mon = DateTime(2026, 11, 2);
DateTime day(int i) => addDays(mon, i);

StoryState story() => StoryState()
  // No one-time moving-in money here: economy rules only (start_gift_test).
  ..startGiftDone = true
  ..begin(
    mon,
    name: 'Plan',
    outcome: 'Done',
    reason: '',
    minutes: 120,
    nextMonday: false,
    startHome: Homes.firstApartment,
  );

void main() {
  group('Life happens pause', () {
    test('a paused day isn’t missed: no penalty, streak frozen, no pay', () {
      final s = story()
        ..record(day(0), 120, '', '')
        ..record(day(1), 120, '', '');
      s.pause(day(2), 'Sick');
      s.record(day(3), 120, '', '');
      final at = day(4);
      expect(s.dueDays(at).length, 3); // Wed doesn't count
      expect(s.consistency(at), 1);
      expect(s.streak(at), 3); // frozen, not broken
      expect(s.participationDays(at), 3);
      expect(s.pendingGross, 3 * 13760);
    });

    test('paused days earn nothing; essentials and rent still apply', () {
      final s = story()..pause(day(0), 'Family');
      s.settle(day(7));
      expect(s.stubs.single.gross, 0);
      // 5 × $60 essentials go to arrears (capped), rent goes on hold.
      expect(s.arrears, 30000);
      expect(s.rentOwed, 2000);
    });

    test('3 pause days per Story, shown honestly', () {
      final s = story();
      expect(s.pausesLeft, 3);
      s
        ..pause(day(0), 'Sick')
        ..pause(day(1), 'Sick')
        ..pause(day(2), 'Overwhelmed');
      expect(s.pausesLeft, 0);
      expect(() => s.pause(day(3), 'Work'), throwsStateError);
    });

    test('can’t pause after showing up; can undo; recording is blocked', () {
      final s = story()..record(day(0), 20, '', '');
      expect(() => s.pause(day(0), 'Work'), throwsStateError);
      s.pause(day(1), 'Work');
      expect(() => s.record(day(1), 30, '', ''), throwsStateError);
      s.unpause(day(1));
      expect(s.pausesLeft, 3);
      s.record(day(1), 30, '', '');
    });

    test('a little work before pausing is kept but not paid', () {
      final s = story()..record(day(0), 10, 'Tried', '');
      s.pause(day(0), 'Sick');
      expect(s.entry('2026-11-02')!.minutes, 10);
      expect(s.pendingGross, 0);
    });

    test('pauses reset with the next Story and survive save/load', () {
      final s = story()..pause(day(0), 'Sick');
      final loaded = StoryState.fromMap(
        jsonDecode(jsonEncode(s.toMap())) as Map,
      );
      expect(loaded.pauses, {'2026-11-02': 'Sick'});
      loaded.startNext(
        loaded.finishDate,
        name: 'Next',
        outcome: 'Next',
        reason: '',
        nextMonday: false,
      );
      expect(loaded.pauses, isEmpty);
      expect(loaded.pausesLeft, 3);
      expect(loaded.history.single.story.pauses, {'2026-11-02': 'Sick'});
    });
  });

  group('streak shields', () {
    test('1 per 5 Target-Met days, max 2, used on a missed day', () {
      final s = story();
      // Two weeks of Target Met: 10 days → 2 shields.
      for (var i = 0; i < 12; i++) {
        if (s.scheduled(day(i))) s.record(day(i), 120, '', '');
      }
      var st = s.streakState(day(14));
      expect(st.streak, 10);
      expect(st.shields, 2);
      expect(st.shieldEarnedOn, ['2026-11-06', '2026-11-13']);
      // Mon 16 and Tue 17 missed: both covered. Wed 18 missed: broken.
      st = s.streakState(day(15)); // Tue: Monday closed
      expect(st.streak, 10);
      expect(st.shields, 1);
      st = s.streakState(day(16)); // Wed: Tuesday closed
      expect((st.streak, st.shields), (10, 0));
      st = s.streakState(day(17)); // Thu: Wednesday closed
      expect(st.streak, 0);
      expect(s.longestStreak, 10);
    });

    test('a third shield isn’t held; paused days don’t break the run', () {
      final s = story();
      var paused = false;
      for (var i = 0; i < 19; i++) {
        if (!s.scheduled(day(i))) continue;
        if (i == 2 && !paused) {
          s.pause(day(i), 'Sick');
          paused = true;
          continue;
        }
        s.record(day(i), 120, '', '');
      }
      final st = s.streakState(day(19));
      expect(st.streak, 14);
      expect(st.shields, 2);
      expect(st.shieldEarnedOn.length, 2);
    });

    test('earning a shield shows a moment', () {
      final s = story();
      for (var i = 0; i < 4; i++) {
        s.record(day(i), 120, '', '');
      }
      final before = StoryState.fromMap(s.toMap());
      s.record(day(4), 120, '', '');
      expect(
        LifeFeedback.between(before, s, '2026-11-06')!.caption,
        'Streak shield earned. One missed day is covered.',
      );
    });
  });

  group('welcome back', () {
    test('after 2+ missed days: +10% once, capped at a full day', () {
      final s = story()..record(day(0), 120, '', '');
      // Tue, Wed missed.
      s.record(day(3), 60, '', '');
      expect(s.welcomeBack('2026-11-05'), isTrue);
      expect(s.fraction(s.entry('2026-11-05')), .5);
      expect(s.payFraction(s.entry('2026-11-05')), closeTo(.6, 1e-9));
      expect(s.grossFor(s.entry('2026-11-05')!), 8256);
      // Next day: no bonus.
      s.record(day(4), 60, '', '');
      expect(s.welcomeBack('2026-11-06'), isFalse);
      // Capped: a full day stays a full day.
      final t = story()
        ..record(day(0), 120, '', '')
        ..record(day(3), 120, '', '');
      expect(t.payFraction(t.entry('2026-11-05')), 1);
    });

    test('one missed day, paused days and a first-ever day: no bonus', () {
      final one = story()
        ..record(day(0), 120, '', '')
        ..record(day(2), 60, '', '');
      expect(one.welcomeBack('2026-11-04'), isFalse);
      final paused = story()
        ..record(day(0), 120, '', '')
        ..pause(day(1), 'Sick');
      paused.record(day(3), 60, '', ''); // only Wed missed
      expect(paused.welcomeBack('2026-11-05'), isFalse);
      final first = story()..record(day(3), 60, '', '');
      expect(first.welcomeBack('2026-11-05'), isFalse);
    });

    test('the welcome moment is warm and comes once', () {
      final s = story()..record(day(0), 120, '', '');
      final before = StoryState.fromMap(s.toMap());
      s.record(day(3), 30, '', '');
      expect(
        LifeFeedback.between(before, s, '2026-11-05')!.caption,
        'Welcome back. Good to see you.',
      );
      final again = StoryState.fromMap(s.toMap())..record(day(3), 60, '', '');
      expect(
        LifeFeedback.between(s, again, '2026-11-05')?.caption,
        isNot('Welcome back. Good to see you.'),
      );
    });
  });

  group('screens', () {
    setUp(() async {
      await Hive.openBox<dynamic>('account', bytes: Uint8List(0));
    });
    tearDown(() async {
      await Hive.close();
    });

    testWidgets('Life happens pauses today; Undo gives the day back', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await Hive.box<dynamic>('account')
          .put(StoryRepository.key, story().toMap());
      await tester.pumpWidget(
        MaterialApp(
          theme: RealityTheme.dark,
          home: PrototypePage(now: () => DateTime(2026, 11, 3, 10)),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.text('Life happens');
      await tester.scrollUntilVisible(
        button,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('3 of 3 pause days left'), findsOneWidget);
      await tester.tap(find.text('Overwhelmed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pause today'));
      await tester.pumpAndSettle();
      StoryState saved() => StoryState.fromMap(
        Hive.box<dynamic>('account').get(StoryRepository.key),
      );
      expect(saved().pauses, {'2026-11-03': 'Overwhelmed'});
      // The paused day shows on the Today card, above Details.
      await tester.scrollUntilVisible(
        find.text('Paused · Overwhelmed'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Paused · Overwhelmed'), findsOneWidget);
      expect(find.text('2 of 3 pause days left'), findsOneWidget);
      await tester.tap(find.text('Undo pause'));
      await tester.pumpAndSettle();
      expect(saved().pauses, isEmpty);
      await tester.scrollUntilVisible(
        find.text('Record today'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Record today'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
