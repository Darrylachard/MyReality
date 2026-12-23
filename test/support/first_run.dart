import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/Avatar/avatar_creation_page.dart';
import 'package:projects/prototype/homes.dart';
import 'package:projects/prototype/story_setup.dart';

/// Walks the first run the way a person does (task 17): Skip the intro,
/// pick where you start and an activity, keep the default character, then
/// go through the setup steps without changing anything else.
/// Stops on the setup summary when [start] is false.
Future<void> walkFirstRun(
  WidgetTester tester, {
  String template = 'coding',
  String startHome = Homes.momsPlace,
  bool start = true,
  Future<void> Function(int step)? onStep,
}) async {
  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  await tap(find.byKey(const ValueKey('introSkip')));
  await tap(find.byKey(ValueKey('start:$startHome')));
  await tap(find.byKey(const ValueKey('introNext')));
  await tap(find.byKey(ValueKey('intro:$template')));
  await tap(find.byKey(const ValueKey('introNext')));
  // The character editor: keep the default look.
  if (find.byType(AvatarCreatorPage).evaluate().isNotEmpty) {
    Navigator.of(tester.element(find.byType(AvatarCreatorPage))).pop();
    await tester.pumpAndSettle();
  }
  await finishSetup(tester, start: start, onStep: onStep);
}

/// Presses Next through every setup step; then Start my Story if [start].
/// [onStep] runs on every screen, the summary included (for layout checks).
Future<void> finishSetup(
  WidgetTester tester, {
  bool start = true,
  Future<void> Function(int step)? onStep,
}) async {
  expect(find.byType(StorySetupFlow), findsOneWidget);
  for (var i = 0; i < 4 && find.text('Start my Story').evaluate().isEmpty; i++) {
    await onStep?.call(i);
    await tester.tap(find.byKey(const ValueKey('setupNext')));
    await tester.pumpAndSettle();
  }
  await onStep?.call(99);
  expect(find.text('Start my Story'), findsOneWidget);
  if (start) {
    await tester.tap(find.byKey(const ValueKey('setupNext')));
    await tester.pumpAndSettle();
  }
}
