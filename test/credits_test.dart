// Credits: reachable from the Account tab, lists every CC BY asset with its
// author and licence, and lays out on a narrow phone at 2x text.
// In-memory Hive and a fixed date only.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/Avatar/avatar_3d_look.dart';
import 'package:projects/design/reality_theme.dart';
import 'package:projects/prototype/credits_page.dart';
import 'package:projects/prototype/prototype_page.dart';

void main() {
  setUp(() async {
    await Hive.openBox<dynamic>('account', bytes: Uint8List(0));
  });
  tearDown(() async {
    await Hive.close();
  });

  testWidgets('Account tab opens Credits with every CC BY hairstyle', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: RealityTheme.dark,
        home: PrototypePage(now: () => DateTime(2026, 11, 5)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Account'),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.text('Credits');
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(CreditsPage), findsOneWidget);
    for (final c in hairCredits) {
      expect(find.text('${c.title} by ${c.author}'), findsOneWidget);
      expect(find.text('${c.usedFor} · CC BY'), findsOneWidget);
    }
    final creditsList = find
        .descendant(
          of: find.byType(CreditsPage),
          matching: find.byType(Scrollable),
        )
        .first;
    for (final c in clothingCredits) {
      final title = find.text('${c.title} by ${c.author}');
      await tester.scrollUntilVisible(title, 200, scrollable: creditsList);
      expect(title, findsOneWidget);
      expect(find.text('${c.usedFor} · CC BY'), findsOneWidget);
    }
    final engine = find.textContaining('flutter_scene');
    await tester.scrollUntilVisible(
      engine,
      200,
      scrollable: find
          .descendant(
            of: find.byType(CreditsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.textContaining('MakeHuman Community, CC0'), findsOneWidget);
    expect(engine, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('every 3D hairstyle except the CC0 buzz cut is credited', () {
    final credited = hairCredits.map((c) => c.usedFor).toSet();
    // Editor labels for the CC BY styles.
    expect(credited, {'Side swept', 'Long', 'Locs', 'Ponytail', 'Curls'});
    expect(Avatar3dLook.hairStyles.length, credited.length + 1);
  });

  test('the CC BY hoodie and jeans are credited; the CC0 sweater and jacket need not be', () {
    expect(clothingCredits.map((c) => c.usedFor).toSet(), {
      'Hoodie',
      'Slim jeans',
      'Straight jeans',
    });
    expect(Avatar3dLook.outfits, containsAll(['sweater', 'hoodie', 'jacket']));
  });

  testWidgets('Credits lays out at 320x640 with 2x text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: RealityTheme.dark,
        home: const MediaQuery(
          data: MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(2),
          ),
          child: CreditsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Scroll to the last line; any overflow on the way fails the test.
    final last = find.textContaining('Basis Universal');
    await tester.scrollUntilVisible(
      last,
      150,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(last, findsOneWidget);
  });
}
