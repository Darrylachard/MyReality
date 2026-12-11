import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/design/reality_theme.dart';
import 'package:projects/prototype/prototype_page.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/story_state.dart';

void main() {
  setUp(() async {
    await Hive.openBox<dynamic>('account', bytes: Uint8List(0));
  });
  tearDown(() async {
    await Hive.close();
  });

  StoryState saved() =>
      StoryState.fromMap(Hive.box<dynamic>('account').get(StoryRepository.key));

  testWidgets('skip onboarding, add a habit, start, check it on Today', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final day = DateTime(2026, 11, 2, 9); // Monday
    await tester.pumpWidget(
      MaterialApp(
        theme: RealityTheme.dark,
        home: PrototypePage(now: () => day),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Your effort builds your life'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('introNext')));
    await tester.pumpAndSettle();
    expect(find.text('Pick where you start'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('introSkip')));
    await tester.pumpAndSettle();

    // Story setup: default plan is one timed activity; add a habit.
    expect(find.text('Your daily plan'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('addHabit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('addHabit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('template:bed')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('activitySave')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('plan:bed')), findsOneWidget);
    await tester.tap(find.text('Start my Story'));
    await tester.pumpAndSettle();
    expect(saved().activities.map((a) => a.id), ['coding', 'bed']);

    // Today panel: tap the habit to check it.
    final habit = find.byKey(const ValueKey('today:bed'));
    await tester.scrollUntilVisible(
      habit,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(habit);
    await tester.pumpAndSettle();
    final s = saved();
    expect(s.entry('2026-11-02')!.items, {'bed': 1});
    expect(s.progressFor(s.entry('2026-11-02')).state.label, 'Started');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
