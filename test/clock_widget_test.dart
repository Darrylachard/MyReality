import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/design/reality_theme.dart';
import 'package:projects/prototype/debug_fixtures.dart';
import 'package:projects/prototype/prototype_page.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/story_state.dart';

/// Clock in / clock out on Home (task 12 part C), on an in-memory box.
void main() {
  setUp(() async {
    await Hive.openBox<dynamic>('account', bytes: Uint8List(0));
  });
  tearDown(() async {
    await Hive.close();
  });

  Future<DebugFixture> open(
    WidgetTester tester,
    String name, {
    bool reduced = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final f = debugFixture(name)!;
    final box = Hive.box<dynamic>('account');
    await box.put(StoryRepository.key, f.story.toMap());
    await tester.pumpWidget(
      MaterialApp(
        theme: RealityTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!,
        ),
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

  testWidgets('reduced motion: clock in skips heading out, saves the start', (
    tester,
  ) async {
    final f = await open(tester, 'clock_ready', reduced: true);
    await tapKey(tester, 'clockIn:gym');
    expect(find.byKey(const ValueKey('clockMoment')), findsNothing);
    expect(find.text('At the gym · 0:00'), findsWidgets);
    expect(saved().clock?.start, f.now);
    expect(find.byKey(const ValueKey('clockIn:gym')), findsNothing);
  });

  testWidgets('clock out adds the minutes and shows the recap', (tester) async {
    final f = await open(tester, 'clock_away');
    expect(find.text('At the gym · 0:42'), findsWidgets);
    await tapKey(tester, 'clockOut');
    expect(find.text('42 min'), findsOneWidget);
    final s = saved();
    expect(s.clock, isNull);
    expect(s.doneIn(s.entry(dateKey(f.now)))['gym'], 42);
  });

  testWidgets('forgot to clock out: nothing is credited until asked', (
    tester,
  ) async {
    final f = await open(tester, 'clock_forgot');
    expect(find.text('Still at the gym?'), findsOneWidget);
    expect(find.textContaining('You clocked in at 6:10'), findsOneWidget);
    expect(saved().entry(dateKey(f.now)), isNull);
    await tester.tap(find.byKey(const ValueKey('forgotCancel')));
    await tester.pumpAndSettle();
    final s = saved();
    expect(s.clock, isNull);
    expect(s.entry(dateKey(f.now)), isNull);
    expect(find.byKey(const ValueKey('clockBanner')), findsNothing);
  });

  testWidgets('past midnight: Clock out now counts on the start day', (
    tester,
  ) async {
    final f = await open(tester, 'clock_midnight');
    expect(find.textContaining('up to midnight'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('forgotNow')));
    await tester.pumpAndSettle();
    final s = saved();
    final start = addDays(dateOnly(f.now), -1);
    expect(
      s.doneIn(s.entry(dateKey(start)))['gym'],
      5 * 60 + 50,
    ); // 6:10 pm–midnight
    expect(s.entry(dateKey(f.now)), isNull);
  });
}
