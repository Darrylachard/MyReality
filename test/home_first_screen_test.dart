import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/prototype/home_details.dart';
import 'package:projects/prototype/prototype_page.dart';
import 'package:projects/prototype/story_repository.dart';
import 'package:projects/prototype/story_state.dart';

/// Session 14: Home reads in five seconds. The first screen is the room, one
/// action and one progress line; the rest waits under "Details".
void main() {
  setUp(() async {
    HomeDetails.openByDefault = false; // the app's default
    await Hive.openBox<dynamic>('account', bytes: Uint8List(0));
  });
  tearDown(() async {
    HomeDetails.openByDefault = true; // flutter_test_config's, for the rest
    await Hive.close();
  });

  Future<void> open(WidgetTester tester, StoryState s, DateTime now) async {
    await Hive.box<dynamic>('account').put(StoryRepository.key, s.toMap());
    await tester.pumpWidget(MaterialApp(home: PrototypePage(now: () => now)));
    await tester.pumpAndSettle();
  }

  StoryState story(DateTime day) => StoryState()
    ..begin(
      day,
      name: 'Build',
      outcome: 'Test',
      reason: '',
      minutes: 120,
      nextMonday: false,
    );

  testWidgets('one name, one action, one progress line, details closed', (
    tester,
  ) async {
    final day = DateTime(2026, 9, 29, 18, 30); // a Tuesday
    await open(tester, story(day), day);
    // The name, spelled one way.
    expect(find.text('MyReality'), findsOneWidget);
    expect(find.text('myReality'), findsNothing);
    // No duplicate labels on the room.
    expect(find.text('YOUR SPACE'), findsNothing);
    expect(find.text('Your space'), findsNothing);
    // One action: the timed activity's clock-in (record waits in Details).
    final actions = find.byWidgetPredicate(
      (w) =>
          w is ButtonStyleButton &&
          w.key is ValueKey<String> &&
          ((w.key! as ValueKey<String>).value.startsWith('clockIn:') ||
              (w.key! as ValueKey<String>).value == 'recordToday'),
    );
    await tester.scrollUntilVisible(
      find.text('Details'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(actions, findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    // The rest is closed away.
    expect(find.text('Life happens'), findsNothing);
    expect(find.text('Your days'), findsNothing);
    expect(find.text('Record today'), findsNothing);

    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Life happens'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Life happens'), findsOneWidget);
    expect(find.text('Record today'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reduced motion: Details opens without animating', (
    tester,
  ) async {
    final day = DateTime(2026, 9, 29, 18, 30);
    await Hive.box<dynamic>('account').put(
      StoryRepository.key,
      story(day).toMap(),
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(home: PrototypePage(now: () => day)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Details'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Details'));
    await tester.pump();
    expect(find.byType(AnimatedSize), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
