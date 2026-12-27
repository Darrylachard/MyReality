// The moving-in moment without 3D (as on Android 9 and older): the new home
// fades in with its name, and the page is always told it was shown.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/Avatar/avatar_model.dart';
import 'package:projects/home3d/home_room.dart';
import 'package:projects/home3d/home_stage.dart';

Widget room({
  required bool playMoveIn,
  required VoidCallback onShown,
  bool reduced = false,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Scaffold(
      body: SingleChildScrollView(
        child: HomeRoom(
          avatar: AvatarModel(),
          owned: const {},
          activeSubscriptions: const {},
          freshFood: const {},
          onEdit: null,
          homeId: 'motel',
          playMoveIn: playMoveIn,
          onMoveInShown: onShown,
        ),
      ),
    ),
  ),
);

const _skip = ValueKey('skipMoveIn');
final _whole = Duration(
  milliseconds: (MoveInTimeline.total * 1000).round() + 100,
);

void main() {
  testWidgets('a move fades in the new home, then reports it shown once', (
    tester,
  ) async {
    var shown = 0;
    await tester.pumpWidget(room(playMoveIn: true, onShown: () => shown++));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.byKey(_skip), findsOneWidget);
    expect(find.textContaining('Moving in · '), findsOneWidget);
    expect(shown, 0);
    await tester.pump(_whole);
    await tester.pump();
    expect(shown, 1);
    expect(find.byKey(_skip), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Skip ends it at once, reported once', (tester) async {
    var shown = 0;
    await tester.pumpWidget(room(playMoveIn: false, onShown: () => shown++));
    await tester.pump();
    expect(shown, 0);
    await tester.pumpWidget(room(playMoveIn: true, onShown: () => shown++));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(_skip));
    await tester.pump();
    await tester.pump();
    expect(shown, 1);
    expect(find.byKey(_skip), findsNothing);
    await tester.pump(_whole);
    expect(shown, 1);
  });

  testWidgets('reduced motion: the new home is simply there', (tester) async {
    var shown = 0;
    await tester.pumpWidget(
      room(playMoveIn: true, onShown: () => shown++, reduced: true),
    );
    await tester.pump();
    await tester.pump();
    expect(shown, 1);
    expect(find.byKey(_skip), findsNothing);
  });
}
