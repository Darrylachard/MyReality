import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/design/reality_theme.dart';
import 'package:projects/home3d/commute.dart';
import 'package:projects/prototype/activities.dart';
import 'package:projects/prototype/backup_restore.dart';
import 'package:projects/prototype/clock.dart';
import 'package:projects/prototype/clock_views.dart';
import 'package:projects/prototype/debug_fixtures.dart';
import 'package:projects/prototype/plan_views.dart';
import 'package:projects/prototype/prototype_page.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/story_state.dart';

/// Task 13, Part B: where each activity happens, and how the user gets
/// there.
Place guess(String id, String name, PropCategory c) =>
    ActivityTemplates.placeFor(id, name, c, ActivityKind.timed);

StoryState roundTrip(StoryState s) =>
    StoryState.fromMap(jsonDecode(jsonEncode(s.toMap())) as Map);

void main() {
  group('where an activity happens', () {
    test('sensible defaults from the activity', () {
      expect(guess('gym', 'Gym', PropCategory.fitness), Place.gym);
      expect(guess('x', 'Running', PropCategory.fitness), Place.park);
      expect(guess('x', 'Morning jog', PropCategory.fitness), Place.park);
      expect(guess('x', 'Yoga', PropCategory.fitness), Place.home);
      expect(guess('x', 'Boxing', PropCategory.fitness), Place.gym);
      expect(guess('coding', 'Coding', PropCategory.tech), Place.home);
      expect(guess('x', 'Build my website', PropCategory.tech), Place.home);
      expect(guess('study', 'Study', PropCategory.study), Place.library);
      expect(guess('x', 'Biology class', PropCategory.study), Place.campus);
      expect(guess('reading', 'Reading', PropCategory.study), Place.home);
      expect(
        guess('business', 'Work on my business', PropCategory.business),
        Place.office,
      );
      expect(
        guess('x', 'Warehouse shift', PropCategory.business),
        Place.jobSite,
      );
      expect(
        guess('x', 'Guitar practice', PropCategory.creative),
        Place.studio,
      );
      expect(guess('x', 'Brunch prep', PropCategory.study), Place.library);
      expect(
        ActivityTemplates.placeFor(
          'bed',
          'Make my bed',
          PropCategory.habits,
          ActivityKind.habit,
        ),
        Place.home,
      );
      // Every place has a made-up sign; at home has none.
      for (final p in Place.outside) {
        expect(p.sign, isNotEmpty);
        expect(p.out, isTrue);
      }
      expect(Place.home.out, isFalse);
    });

    test('a chosen place is saved; old saves get the default', () {
      final a = ActivityTemplates.byId('coding')!.make();
      expect(a.place, Place.home);
      final cafe = a.copyWith(place: Place.cafe);
      final back = Activity.fromMap(
        jsonDecode(jsonEncode(cafe.toMap())) as Map,
      );
      expect(back.place, Place.cafe);
      expect(back, cafe);
      final old = a.toMap()..remove('place');
      expect(Activity.fromMap(old).place, Place.home);
      expect(Activity.fromMap(a.toMap()..['place'] = 'moon').place, Place.home);
    });

    test('changing the place later never changes pay or progress', () {
      final f = debugFixture('clock_ready')!;
      final s = f.story;
      final before = jsonEncode(s.toMap()['work']);
      final pending = s.pendingGross;
      s.setPlace('gym', Place.park);
      expect(s.activities.firstWhere((a) => a.id == 'gym').place, Place.park);
      expect(jsonEncode(s.toMap()['work']), before);
      expect(s.pendingGross, pending);
      expect(roundTrip(s).activities.first.place, Place.park);
      s.clockIn(f.now, 'gym');
      expect(() => s.setPlace('gym', Place.gym), throwsStateError);
    });
  });

  group('how you get there', () {
    test('walk by default; bus and bike are kept; no car', () {
      final s = debugFixture('clock_ready')!.story;
      expect(s.commute, Commute.walk);
      expect(commuteFor(s), CommuteClip.walk);
      s.commuteName = 'bus';
      expect(commuteFor(roundTrip(s)), CommuteClip.bus);
      s.commuteName = 'bike';
      expect(commuteFor(roundTrip(s)).vehicle, 'vehicles/bike');
      expect(Commute.values.map((c) => c.name), ['walk', 'bus', 'bike']);
      final car = s.toMap()..['commute'] = 'car';
      expect(StoryState.fromMap(car).commute, Commute.walk);
      // In a backup too.
      final restored = parseBackup(
        jsonEncode(s.toMap()),
        DateTime(2026, 12, 11),
      );
      expect(restored.commute, Commute.bike);
    });
  });

  group('words follow the place', () {
    Activity at(Place p) =>
        ActivityTemplates.byId('study')!.make().copyWith(place: p);

    test('heading out, away and back', () {
      expect(Clock.headingOut(at(Place.library)), 'Off to the library.');
      expect(Clock.away(at(Place.cafe)), 'At the café');
      expect(Clock.away(at(Place.campus)), 'On campus');
      expect(Clock.away(at(Place.jobSite)), 'At work');
      expect(Clock.away(at(Place.home)), 'Working at home');
      expect(Clock.place(at(Place.home)), isNull);
      expect(Clock.back(52), 'Back home. 52 minutes done.');
      expect(Clock.back(52, place: Place.home), 'Done. 52 minutes at home.');
      expect(Clock.back(0), 'Back home. No time added.');
      expect(Clock.arrived(at(Place.office)), 'Made it. Let’s work.');
    });

    test('"At the café · 0:42" while clocked in', () {
      final f = debugFixture('clock_away_cafe')!;
      expect(clockLine(f.story, f.now), 'At the café · 0:42');
      final h = debugFixture('clock_away_home')!;
      expect(clockLine(h.story, h.now), 'Working at home · 0:42');
    });
  });

  group('screens', () {
    setUp(() async {
      await Hive.openBox<dynamic>('account', bytes: Uint8List(0));
    });
    tearDown(() async => Hive.close());

    Future<DebugFixture> open(WidgetTester tester, String name) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final f = debugFixture(name)!;
      await Hive.box<dynamic>('account')
          .put(StoryRepository.key, f.story.toMap());
      await tester.pumpWidget(
        MaterialApp(
          theme: RealityTheme.dark,
          home: PrototypePage(now: () => f.now),
        ),
      );
      await tester.pumpAndSettle();
      return f;
    }

    StoryState saved() => StoryState.fromMap(
      Hive.box<dynamic>('account').get(StoryRepository.key) as Map,
    );

    Future<void> tapKey(WidgetTester tester, String key) async {
      final f = find.byKey(ValueKey(key));
      await tester.scrollUntilVisible(
        f,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    testWidgets('at home: clock in stays home, no trip', (tester) async {
      final f = await open(tester, 'clock_ready_home');
      await tapKey(tester, 'clockIn:gym');
      expect(find.byKey(const ValueKey('clockMoment')), findsNothing);
      expect(find.text('Working at home · 0:00'), findsWidgets);
      expect(saved().clock?.start, f.now);
    });

    testWidgets('at home: clock out goes straight to the recap', (
      tester,
    ) async {
      final f = await open(tester, 'clock_away_home');
      await tapKey(tester, 'clockOut');
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Done. 42 minutes at home.'), findsOneWidget);
      expect(saved().doneIn(saved().entry(dateKey(f.now)))['gym'], 42);
    });

    testWidgets('Account: pick bus, move an activity to the park', (
      tester,
    ) async {
      await open(tester, 'clock_ready');
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Account'),
        ),
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'commute:bus');
      expect(saved().commute, Commute.bus);
      await tapKey(tester, 'where:gym');
      await tester.tap(find.byKey(const ValueKey('place:park')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('placeSave')));
      await tester.pumpAndSettle();
      expect(saved().activities.first.place, Place.park);
    });

    testWidgets('activity editor: Where follows the name until chosen', (
      tester,
    ) async {
      Activity? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: RealityTheme.dark,
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async => result = await showDialog<Activity>(
                context: c,
                builder: (_) =>
                    const ActivityEditDialog(kind: ActivityKind.timed),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('activityName')),
        'Running',
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const ValueKey('place:park')))
            .selected,
        isTrue,
      );
      final cafe = find.byKey(const ValueKey('place:cafe'));
      await tester.ensureVisible(cafe);
      await tester.tap(cafe);
      await tester.pumpAndSettle();
      final save = find.byKey(const ValueKey('activitySave'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(result?.place, Place.cafe);
    });
  });
}
