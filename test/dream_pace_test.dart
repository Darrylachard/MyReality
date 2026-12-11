import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/design/reality_theme.dart';
import 'package:projects/home3d/dream_poster.dart';
import 'package:projects/home3d/home_scene.dart';
import 'package:projects/prototype/debug_fixtures.dart';
import 'package:projects/prototype/homes.dart';
import 'package:projects/prototype/pace.dart';
import 'package:projects/prototype/prototype_page.dart';
import 'package:projects/prototype/reminders.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/story_state.dart';

PaceMessage pace(String fixture) {
  final f = debugFixture(fixture)!;
  return Pace.of(f.story, f.now)!;
}

void main() {
  group('pace', () {
    test('first week: too early to tell', () {
      expect(pace('plan').text, 'Your pace shows after your first full week.');
      expect(pace('plan').weeks, isNull);
    });

    test('everything met: you can move now', () {
      expect(pace('ready').text, 'You can move into the motel room now.');
      expect(pace('ready').weeks, 0);
    });

    test('on track: projected from real numbers, waits for the Story', () {
      final p = pace('hold');
      // Motel → studio needs 2 finished Stories; this one ends Dec 20.
      expect(
        p.text,
        'At this pace you move into the studio apartment in ~2 weeks.',
      );
      expect(p.stagnant, isFalse);
      expect(p.math, contains('Stories: 1 of 2'));
      expect(p.math, contains('Last 2 weeks: +\$'));
      // The math is only in [math], never in the message.
      expect(p.text, isNot(contains('Last 2 weeks')));
    });

    test('stagnant: honest, kind, one small step', () {
      final p = pace('reminders');
      expect(p.stagnant, isTrue);
      expect(p.text, startsWith('You’ve been at the motel room 3 weeks.'));
      expect(p.text, contains('needs a Story at 70% or more'));
      expect(p.text, endsWith('What’s one thing you can add this week?'));
      for (final w in ['fail', 'lazy', 'lose', 'behind']) {
        expect(p.text.toLowerCase(), isNot(contains(w)));
      }
    });

    test('top of the ladder', () {
      expect(pace('in_house').text, startsWith('You’re in the house.'));
    });

    test('15 more minutes a day: only counts room left in each day', () {
      final f = debugFixture('hold')!; // light week: 60 of 120 min
      expect(Pace.extraWeekly(f.story, f.now), greaterThan(0));
      final full = debugFixture('in_motel')!; // every day full
      expect(Pace.extraWeekly(full.story, full.now), 0);
    });

    test('money-gated projection and the 15-minute speed-up', () {
      // Mom's place, Story #1 done; the motel needs a $35 deposit.
      final f = debugFixture('ready')!;
      final s = f.story;
      // Move everything out of Savings and spend it, so the deposit is
      // what's left to earn; then a second Story at half effort.
      s.transfer(f.now, s.savings, toSavings: false);
      s.ledger.add(
        MoneyEntry(
          'test:spend',
          dateKey(f.now),
          'Spent',
          'checking',
          'test',
          -s.checking,
        ),
      );
      s.startNext(
        f.now,
        name: 'Next',
        outcome: 'Next',
        reason: '',
        nextMonday: false,
      );
      for (var i = 0; i < 14; i++) {
        final d = addDays(s.startDate, i);
        s.settle(d);
        if (s.scheduled(d)) s.record(d, 90, '', '');
      }
      final now = addDays(s.startDate, 14);
      s.settle(now);
      final p = Pace.of(s, now)!;
      expect(p.math, contains('Deposit \$35'));
      expect(p.weeks, isNotNull);
      expect(p.text, startsWith('At this pace you move into the motel room'));
      // Half effort at Mom's doesn't cover essentials and rent: honest.
      final half = StoryState.fromMap(s.toMap());
      for (final e in half.work) {
        half.work[half.work.indexOf(e)] = WorkEntry(
          e.day,
          60,
          e.note,
          e.reason,
          e.wage,
        );
      }
      expect(Pace.weeklyGain(half, now), Pace.weeklyGain(s, now));
    });

    test('weekly pace notice on Sunday when reminders are on', () {
      final f = debugFixture('hold')!; // Monday Dec 7
      final n = ReminderPlanner.weekly(
        f.story,
        f.now,
        const ReminderSettings(enabled: true),
      )!;
      expect(n.at, DateTime(2026, 12, 13, 19));
      expect(n.body, pace('hold').text);
    });
  });

  group('dream poster', () {
    test('every home has a poster spot on the back wall', () {
      for (final id in HomeScene.ids) {
        final m = jsonDecode(
          File('assets/home3d/$id/home.json').readAsStringSync(),
        );
        final home = HomeScene.fromJson(m);
        expect(home.posterCenter, isNotNull, reason: id);
        expect(home.posterWidth, inInclusiveRange(.7, 1.4), reason: id);
        expect(home.posterHeight, inInclusiveRange(.45, 0.9), reason: id);
        // Behind the TV's front, above the floor, below the ceiling.
        expect(
          home.posterCenter!.z.abs(),
          greaterThan(home.tvCenter.z.abs()),
          reason: id,
        );
        expect(home.posterCenter!.y, inInclusiveRange(1.3, 2.7), reason: id);
      }
    });

    testWidgets('the texture is painted at the poster’s shape', (tester) async {
      await tester.runAsync(() async {
        final image = await paintDreamPoster('Launch my app', aspect: 1.5);
        expect(image.width, 1024);
        expect(image.height, 683);
        final bytes = (await image.toByteData())!;
        // Not blank: the light text is on the dark paper.
        var light = 0;
        for (var i = 0; i < bytes.lengthInBytes; i += 4 * 97) {
          if (bytes.getUint8(i) > 200) light++;
        }
        expect(light, greaterThan(20));
        image.dispose();
      });
    });
  });

  group('screens', () {
    setUp(() async {
      await Hive.openBox<dynamic>('account', bytes: Uint8List(0));
    });
    tearDown(() async {
      await Hive.close();
    });

    testWidgets('Home shows the dream and pace; math only when asked', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final f = debugFixture('hold')!;
      f.story
        ..dream = 'Open my own barbershop'
        ..dreamReward = 'New clippers';
      await Hive.box<dynamic>('account')
          .put(StoryRepository.key, f.story.toMap());
      await tester.pumpWidget(
        MaterialApp(
          theme: RealityTheme.dark,
          home: PrototypePage(now: () => f.now),
        ),
      );
      await tester.pumpAndSettle();
      final card = find.byKey(const ValueKey('paceText'));
      await tester.scrollUntilVisible(
        card,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Open my own barbershop'), findsOneWidget);
      expect(find.text('Reward: New clippers'), findsOneWidget);
      expect(find.textContaining('Last 2 weeks'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('paceMath')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Last 2 weeks'), findsOneWidget);

      // Edit the dream.
      await tester.ensureVisible(find.byKey(const ValueKey('editDream')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('editDream')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('dreamField')),
        'Run a 5K',
      );
      await tester.tap(find.byKey(const ValueKey('dreamSave')));
      await tester.pumpAndSettle();
      expect(
        StoryState.fromMap(
          Hive.box<dynamic>('account').get(StoryRepository.key),
        ).dream,
        'Run a 5K',
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Story setup asks for the dream and keeps the last one', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = StoryState()
        ..home = Homes.momsPlace
        ..homesLived = [Homes.momsPlace]
        ..startHome = Homes.momsPlace
        ..dream = 'Move out for real';
      await Hive.box<dynamic>('account').put(StoryRepository.key, s.toMap());
      await tester.pumpWidget(
        MaterialApp(
          theme: RealityTheme.dark,
          home: PrototypePage(now: () => DateTime(2026, 11, 2, 10)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create my Story'));
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('dreamField'));
      await tester.scrollUntilVisible(
        field,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Move out for real'), findsOneWidget);
      await tester.enterText(field, 'Launch my app');
      await tester.enterText(
        find.byKey(const ValueKey('dreamReward')),
        'A real monitor',
      );
      await tester.tap(find.text('Start my Story'));
      await tester.pumpAndSettle();
      final saved = StoryState.fromMap(
        Hive.box<dynamic>('account').get(StoryRepository.key),
      );
      expect(saved.started, isTrue);
      expect(saved.dream, 'Launch my app');
      expect(saved.dreamReward, 'A real monitor');
      await tester.pumpWidget(const SizedBox());
    });
  });
}
