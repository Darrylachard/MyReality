import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/design/reality_theme.dart';
import 'package:projects/prototype/activities.dart';
import 'package:projects/prototype/homes.dart';
import 'package:projects/prototype/plan_views.dart';
import 'package:projects/prototype/prototype_page.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/story_state.dart';

import 'support/first_run.dart';

/// Task 17, Part A: one clear first-run path and a full-screen setup.
void main() {
  setUp(() async {
    await Hive.openBox<dynamic>('account', bytes: Uint8List(0));
  });
  tearDown(() async {
    await Hive.close();
  });

  StoryState saved() =>
      StoryState.fromMap(Hive.box<dynamic>('account').get(StoryRepository.key));

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: RealityTheme.dark,
        home: PrototypePage(now: () => DateTime(2026, 11, 2, 9)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Skip is on the first page only and opens the start choice', (
    tester,
  ) async {
    await open(tester);
    // The room isn't shown under the onboarding card.
    expect(find.text('Create avatar'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('introSkip')));
    await tester.pumpAndSettle();
    expect(find.text('Pick where you start'), findsOneWidget);
    expect(find.byKey(const ValueKey('introSkip')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('introNext')));
    await tester.pumpAndSettle();
    expect(find.text('Pick what you’re working on'), findsOneWidget);
    expect(find.byKey(const ValueKey('introSkip')), findsNothing);
    // Nothing is picked for the user: Next waits for a choice.
    final next = tester.widget<FilledButton>(
      find.byKey(const ValueKey('introNext')),
    );
    expect(next.onPressed, isNull);
    expect(saved().started, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Home opens at the top after setup, even at 2x text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: RealityTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: PrototypePage(now: () => DateTime(2026, 11, 2, 9)),
      ),
    );
    await tester.pumpAndSettle();
    // At 2x the onboarding card scrolls to reach its buttons.
    await walkFirstRun(tester, template: 'gym');
    final note = find.text('\$30 to get you started. The Shop’s open.');
    expect(note, findsOneWidget);
    final top = tester.getTopLeft(note).dy;
    expect(top, inInclusiveRange(0, 915));
    expect(tester.getBottomLeft(note).dy, lessThanOrEqualTo(915));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('gym: 30 min by default, any time, back keeps what was typed', (
    tester,
  ) async {
    await open(tester);
    await walkFirstRun(tester, template: 'gym', start: false);
    // On the summary: walk back to step 1 and change things.
    await tester.tap(find.byKey(const ValueKey('setupBack')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setupBack')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setupBack')));
    await tester.pumpAndSettle();
    expect(find.text('Your plan'), findsOneWidget);
    expect(find.text(MinutesChooser.note), findsOneWidget);
    final c30 = tester.widget<ChoiceChip>(
      find.byKey(const ValueKey('minutes:gym:30')),
    );
    expect(c30.selected, isTrue);
    // A custom amount: 25 minutes.
    await tester.tap(find.byKey(const ValueKey('minutes:gym:other')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('minutes:gym:custom')),
      '25',
    );
    await tester.pumpAndSettle();
    // Bus to the gym (keyboard closed first, as a person would).
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final bus = find.byKey(const ValueKey('commute:bus'));
    await tester.scrollUntilVisible(
      bus,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(bus);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setupNext')));
    await tester.pumpAndSettle();
    expect(find.text('Your goal'), findsOneWidget);
    expect(find.text('You’ll do it in 3-week Stories.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setupNext')));
    await tester.pumpAndSettle();
    expect(find.text('Make it yours'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('storyName')), 'Lift');
    await tester.enterText(find.byKey(const ValueKey('dreamField')), 'Run 5K');
    // Back and forward again: nothing typed is lost.
    await tester.tap(find.byKey(const ValueKey('setupBack')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setupBack')));
    await tester.pumpAndSettle();
    expect(find.text('25'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setupNext')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setupNext')));
    await tester.pumpAndSettle();
    expect(find.text('Lift'), findsOneWidget);
    expect(find.text('Run 5K'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setupNext')));
    await tester.pumpAndSettle();
    // The summary: "Gym: 25 min · Mon–Fri" without repeating the place.
    expect(find.text('Gym: 25 min · Mon–Fri'), findsOneWidget);
    expect(find.text('Bus'), findsOneWidget);
    await tester.tap(find.text('Start my Story'));
    await tester.pumpAndSettle();
    final s = saved();
    expect(s.activities.single.minutes, 25);
    expect(s.activities.single.place, Place.gym);
    expect(s.title, 'Lift');
    expect(s.dream, 'Run 5K');
    expect(s.commuteName, 'bus');
    expect(s.goalMonths, 3);
    expect(s.ledger.single.id, StoryState.startGiftId);
    // The one-time note, and closing it for good.
    expect(find.byKey(const ValueKey('tip:gift')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tipClose:gift')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tip:gift')), findsNothing);
    expect(saved().tipsSeen, contains('gift'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a plan time outside 15–480 is refused with a clear reason', (
    tester,
  ) async {
    await open(tester);
    await walkFirstRun(tester, template: 'study', start: false);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('setupBack')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('minutes:study:other')));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('minutes:study:custom'));
    // Too long, too short, empty and zero are all refused, and stay put.
    for (final bad in ['500', '481', '14', '', '0']) {
      await tester.enterText(field, bad);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('setupNext')));
      await tester.pumpAndSettle();
      expect(find.text('Your plan'), findsOneWidget, reason: bad);
      expect(find.byKey(const ValueKey('planError')), findsOneWidget);
    }
    // The edges themselves are fine.
    for (final ok in ['15', '480']) {
      // 15 comes back as its own chip, so pick Other again each time.
      await tester.tap(find.byKey(const ValueKey('minutes:study:other')));
      await tester.pumpAndSettle();
      await tester.enterText(field, ok);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('setupNext')));
      await tester.pumpAndSettle();
      expect(find.text('Your goal'), findsOneWidget, reason: ok);
      await tester.tap(find.byKey(const ValueKey('setupBack')));
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('closing setup after typing asks first', (tester) async {
    await open(tester);
    await walkFirstRun(tester, template: 'study', start: false);
    // Back to step 1, then close: a question, not a lost setup.
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('setupBack')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('setupClose')));
    await tester.pumpAndSettle();
    expect(find.text('Leave setup?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setupStay')));
    await tester.pumpAndSettle();
    expect(find.text('Your plan'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setupNext')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setupNext')));
    await tester.pumpAndSettle();
    // What was typed on step 3 is still there.
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const ValueKey('storyName')),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text,
      isNotEmpty,
    );
    await tester.pumpWidget(const SizedBox());
  });

  test('summary leaves out the place when the name says it', () {
    final gym = ActivityTemplates.byId('gym')!.make();
    expect(gym.minutes, 30);
    expect(activitySummary(gym), '30 min · Mon–Fri');
    final study = ActivityTemplates.byId('study')!.make();
    expect(activitySummary(study), '30 min · Mon–Fri · Library');
    for (final t in ActivityTemplates.timed) {
      expect(t.minutes, 30, reason: t.id);
    }
    // No template, no plan: nothing the user didn't pick.
    expect(defaultPlan(null), isEmpty);
    // Old saves keep their Coding target.
    expect(Activity.legacyCoding(120).minutes, 120);
  });
  testWidgets('a time changed elsewhere shows as Other with its minutes', (
    tester,
  ) async {
    var minutes = 30;
    late StateSetter set;
    await tester.pumpWidget(
      MaterialApp(
        theme: RealityTheme.dark,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return MinutesChooser(
                minutes: minutes,
                onChanged: (m) => setState(() => minutes = m),
              );
            },
          ),
        ),
      ),
    );
    ChoiceChip chip(String id) =>
        tester.widget<ChoiceChip>(find.byKey(ValueKey('minutes:$id')));
    expect(chip('30').selected, isTrue);

    set(() => minutes = 50); // e.g. saved from the edit dialog
    await tester.pump();
    expect(chip('other').selected, isTrue);
    expect(chip('30').selected, isFalse);
    expect(find.text('50'), findsOneWidget);

    set(() => minutes = 45);
    await tester.pump();
    expect(chip('45').selected, isTrue);
    expect(chip('other').selected, isFalse);
  });

  testWidgets('a new person gets the tone of the face they pick', (
    tester,
  ) async {
    await open(tester);
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.byKey(const ValueKey('introSkip')));
    await tap(find.byKey(const ValueKey('start:${Homes.momsPlace}')));
    await tap(find.byKey(const ValueKey('introNext')));
    await tap(find.byKey(const ValueKey('intro:coding')));
    await tap(find.byKey(const ValueKey('introNext')));
    expect(find.text('Create your character'), findsOneWidget);
    await tap(find.text('Face & skin'));
    await tap(find.bySemanticsLabel('Face 3'));
    await tap(find.text('Save appearance'));
    expect(saved().avatar?['face'], 3);
    expect(saved().avatar?['skin'], 'brown');
    await tester.pumpWidget(const SizedBox());
  });
}
