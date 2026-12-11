import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/design/reality_theme.dart';
import 'package:projects/home3d/home_scene.dart';
import 'package:projects/prototype/activities.dart';
import 'package:projects/prototype/debug_fixtures.dart';
import 'package:projects/prototype/prototype_page.dart';
import 'package:projects/prototype/room_props.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/story_state.dart';

final catalog = PropCatalog.fromJson(
  File(PropCatalog.asset).readAsStringSync(),
);

HomeScene home(String id) => HomeScene.fromJson(
  jsonDecode(File('assets/home3d/$id/home.json').readAsStringSync())
      as Map<String, dynamic>,
);

StoryState fixture(String name) => debugFixture(name)!.story;

Set<String> earned(String name) => RoomProps.earned(catalog, fixture(name));

void main() {
  group('catalogue', () {
    test('every prop has a model, a known spot kind and a category', () {
      const kinds = {
        'desk',
        'table',
        'desk_wall',
        'wall',
        'floor',
        'door',
        'corner',
        'open',
        'bed',
      };
      final ids = <String>{};
      for (final p in catalog.props) {
        expect(ids.add(p.id), isTrue, reason: 'duplicate ${p.id}');
        expect(kinds, contains(p.slot), reason: p.id);
        expect(
          File('assets/home3d/${p.model}.glb').existsSync(),
          isTrue,
          reason: '${p.id}: ${p.model}.glb',
        );
        expect(p.earnable != (p.rule != null), isTrue, reason: p.id);
        if (p.rule != null) expect(RoomProps.habitRules, contains(p.rule));
        if (p.replaces != null) expect(catalog.byId(p.replaces!), isNotNull);
      }
    });

    test('several props per activity, earned in order', () {
      for (final c in PropCategory.values) {
        if (c == PropCategory.habits) continue;
        final ladder = catalog.ladder(c);
        expect(ladder.length, greaterThanOrEqualTo(5), reason: c.name);
        expect(ladder.first.hours, 1);
      }
      expect(
        catalog.props.where((p) => p.category == PropCategory.habits),
        hasLength(5),
      );
    });
  });

  group('thresholds', () {
    test('props come with hours of real effort in that category', () {
      expect(earned('props_fitness_0_studio'), isEmpty);
      expect(earned('props_fitness_2_studio'), {'water_bottle'});
      expect(earned('props_fitness_12_studio'), {
        'water_bottle',
        'dumbbells',
        'yoga_mat',
      });
      expect(earned('props_fitness_50_studio'), hasLength(6));
      // Coding hours don't buy gym things.
      expect(earned('props_tech_12_studio'), {
        'sticky_notes',
        'mech_keyboard',
        'second_monitor',
      });
    });

    test('what is next, and how far', () {
      final s = fixture('props_study_12_studio');
      final next = RoomProps.next(catalog, s, PropCategory.study)!;
      expect(next.prop.id, 'bookshelf');
      final m = RoomProps.minutes(s)[PropCategory.study]!;
      expect(next.minutesToGo, 18 * 60 - m);
      expect(
        RoomProps.next(
          catalog,
          fixture('props_study_50_studio'),
          PropCategory.study,
        ),
        isNull,
      );
    });

    test('a grown prop replaces its earlier form', () {
      final s = fixture('props_study_35_house');
      final ids = RoomProps.visible(
        catalog,
        s,
        DateTime(2026, 12, 11, 18, 30),
      ).map((p) => p.id);
      expect(ids, contains('bookshelf_full'));
      expect(ids, isNot(contains('bookshelf')));
      expect(RoomProps.earned(catalog, s), contains('bookshelf'));
    });

    test('habits earn no timed props', () {
      final s = fixture('props_habits_done_moms_place');
      expect(RoomProps.minutes(s).keys, isNot(contains(PropCategory.habits)));
    });
  });

  group('carry-over and never removed', () {
    test('effort from finished Stories counts in the next one', () {
      final s = fixture('props_fitness_12_studio');
      s.settle(s.finishDate);
      s.startNext(
        s.finishDate,
        name: 'Learn to code',
        outcome: 'An app',
        reason: 'A new job',
        nextMonday: false,
        activities: [ActivityTemplates.byId('coding')!.make()],
      );
      expect(RoomProps.minutes(s)[PropCategory.fitness], 12 * 60);
      expect(RoomProps.earned(catalog, s), contains('yoga_mat'));
      // Saved and loaded again: still there.
      final back = StoryState.fromMap(
        jsonDecode(jsonEncode(s.toMap())) as Map<String, dynamic>,
      );
      expect(RoomProps.earned(catalog, back), contains('yoga_mat'));
    });

    test('an earned prop stays when its minutes move elsewhere', () {
      final s = fixture('props_fitness_12_studio');
      s.propsEarned.addAll(RoomProps.derived(catalog, s));
      // The user changes the activity's category: the minutes now count
      // as coding, but the gym things already earned stay.
      s.activities = [
        for (final a in s.activities) a.copyWith(category: PropCategory.tech),
      ];
      expect(RoomProps.derived(catalog, s), isNot(contains('dumbbells')));
      expect(RoomProps.earned(catalog, s), contains('dumbbells'));
      expect(RoomProps.earned(catalog, s), contains('mech_keyboard'));
    });

    test('hidden props stay earned; showing them again works', () {
      final s = fixture('props_fitness_12_studio')..propsHidden.add('yoga_mat');
      final now = DateTime(2026, 12, 11, 18, 30);
      ids() => RoomProps.visible(catalog, s, now).map((p) => p.id);
      expect(ids(), isNot(contains('yoga_mat')));
      expect(RoomProps.earned(catalog, s), contains('yoga_mat'));
      s.propsHidden.remove('yoga_mat');
      expect(ids(), contains('yoga_mat'));
      final back = StoryState.fromMap(
        jsonDecode(jsonEncode((s..propsHidden.add('dumbbells')).toMap()))
            as Map<String, dynamic>,
      );
      expect(back.propsHidden, {'dumbbells'});
    });
  });

  group('custom activities', () {
    test('map to the closest category; the user can pick another', () {
      expect(
        ActivityTemplates.guessCategory('Running', ActivityKind.timed),
        PropCategory.fitness,
      );
      expect(
        ActivityTemplates.guessCategory('Build my app', ActivityKind.timed),
        PropCategory.tech,
      );
      expect(
        ActivityTemplates.guessCategory('Language class', ActivityKind.timed),
        PropCategory.study,
      );
      expect(
        ActivityTemplates.guessCategory('Find clients', ActivityKind.timed),
        PropCategory.business,
      );
      final custom = Activity(
        id: 'c1',
        name: 'Pottery',
        kind: ActivityKind.timed,
        minutes: 60,
        category: PropCategory.creative,
      );
      expect(Activity.fromMap(custom.toMap()).category, PropCategory.creative);
    });
  });

  group('daily habits', () {
    final now = DateTime(2026, 12, 11, 18, 30);
    test('a good week: made bed, tidy room, thriving plant', () {
      final state = RoomProps.habitState(
        fixture('props_habits_done_moms_place'),
        now,
      );
      expect(state, {'bed_made', 'week_tidy', 'week_thriving'});
    });

    test('a missed week: bed not made yet, clothes on the floor', () {
      final state = RoomProps.habitState(
        fixture('props_habits_missed_moms_place'),
        now,
      );
      expect(state, {'bed_unmade', 'week_messy'});
    });

    test('only the last 7 days count: a good week tidies up', () {
      // Habits missed Dec 4–10; a good week Dec 14–18 tidies the room.
      final s = fixture('props_habits_missed_moms_place');
      for (var d = DateTime(2026, 12, 14); d.day <= 18; d = addDays(d, 1)) {
        if (!s.scheduled(d)) continue;
        s.recordDay(d, {'bed': 1, 'shower': 1, 'water': 1}, '', '');
      }
      expect(RoomProps.habitState(s, DateTime(2026, 12, 19)), {
        'week_tidy',
        'week_thriving',
      });
    });
  });

  group('placing', () {
    test('every home has spots; bigger homes fit more', () {
      final counts = {
        for (final id in HomeScene.ids)
          id: home(id).propSlots.values.fold(0, (n, l) => n + l.length),
      };
      for (final id in HomeScene.ids) {
        expect(counts[id], greaterThan(5), reason: id);
        expect(home(id).propSlots['desk'], isNotEmpty, reason: id);
        expect(home(id).propSlots['floor'], isNotEmpty, reason: id);
        expect(home(id).propSlots['bed'], isNotEmpty, reason: id);
      }
      expect(counts['house']!, greaterThan(counts['moms_place']!));
      expect(counts['studio']!, greaterThan(counts['first_apartment']!));
    });

    test('props fill spots of their kind; the rest wait for a bigger home', () {
      final s = fixture('props_fitness_50_moms_place');
      final wanted = [
        for (final p in RoomProps.visible(
          catalog,
          s,
          DateTime(2026, 12, 11, 18, 30),
        ))
          PropRequest(p.id, p.model, p.slot),
      ];
      final small = HomeDressing.placeProps(home('moms_place'), wanted);
      final big = HomeDressing.placeProps(home('house'), wanted);
      expect(small.waiting, isNotEmpty);
      expect(big.waiting.length, lessThan(small.waiting.length));
      // Newest first: the kettlebell gets a floor spot before the dumbbells.
      expect(small.placed.map((p) => p.item), contains('props/kettlebell'));
      final spots = small.placed.map((p) => p.slot).toList();
      expect(spots.toSet(), hasLength(spots.length));
      for (final spot in spots) {
        expect(home('moms_place').slots, contains(spot));
      }
    });

    test('small things can use a desk; a monitor never goes on a table', () {
      final studio = home('studio');
      expect(studio.propSlots['table'], isNotEmpty);
      final fit = HomeDressing.placeProps(studio, const [
        PropRequest('second_monitor', 'items/monitor', 'desk'),
        PropRequest('circuit_board', 'props/circuit_board', 'desk'),
        PropRequest('planner', 'props/planner', 'table'),
        PropRequest('headphones', 'props/headphones', 'table'),
      ]);
      final at = {for (final p in fit.placed) p.item: p.slot};
      expect(at['items/monitor'], 'prop.desk.0');
      expect(at['props/planner'], 'prop.table.0');
      // Table and desk are both taken: the headphones wait.
      expect(at['props/headphones'], isNull);
      expect(fit.waiting.map((p) => p.id), {'circuit_board', 'headphones'});
      final moms = HomeDressing.placeProps(home('moms_place'), const [
        PropRequest('planner', 'props/planner', 'table'),
      ]);
      expect(moms.placed.single.slot, 'prop.desk.0');
    });

    test('dressing includes props only with a home', () {
      final d = HomeDressing.of(
        owned: const {},
        activeSubscriptions: const {},
        freshFood: const {},
        props: const [
          PropRequest('water_bottle', 'props/water_bottle', 'desk'),
        ],
      );
      expect(d.items.map((p) => p.item), isNot(contains('props/water_bottle')));
      final withHome = HomeDressing.of(
        owned: const {},
        activeSubscriptions: const {},
        freshFood: const {},
        home: home('studio'),
        props: const [
          PropRequest('water_bottle', 'props/water_bottle', 'desk'),
        ],
      );
      expect(
        withHome.items,
        contains(const HomePlacement('props/water_bottle', 'prop.desk.0')),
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

    testWidgets('Home shows what the work built; hiding saves', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final f = debugFixture('props_fitness_12_studio')!;
      await Hive.box<dynamic>('account')
          .put(StoryRepository.key, f.story.toMap());
      await tester.pumpWidget(
        MaterialApp(
          theme: RealityTheme.dark,
          home: PrototypePage(now: () => f.now),
        ),
      );
      await tester.pumpAndSettle();
      final next = find.byKey(const ValueKey('nextProp:fitness'));
      await tester.scrollUntilVisible(
        next,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('WHAT YOUR WORK BUILT'), findsOneWidget);
      expect(find.text('Next: Kettlebell in 6 h'), findsOneWidget);
      StoryState saved() => StoryState.fromMap(
        Hive.box<dynamic>('account').get(StoryRepository.key),
      );
      // Loading noted what the effort earned, for good.
      expect(saved().propsEarned, {'water_bottle', 'dumbbells', 'yoga_mat'});

      await tester.ensureVisible(find.byKey(const ValueKey('manageProps')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('manageProps')));
      await tester.pumpAndSettle();
      expect(find.text('In your room'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('prop:yoga_mat')));
      await tester.pumpAndSettle();
      expect(saved().propsHidden, {'yoga_mat'});
      expect(saved().propsEarned, contains('yoga_mat'));
      await tester.pumpWidget(const SizedBox());
    });
  });
}
