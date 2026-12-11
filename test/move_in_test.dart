// The moving-in moment with the 2D fallback (no Flutter GPU in tests, as on
// phones without it): the new home is simply there and the page is told the
// moment was shown, so it never waits forever.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/Avatar/avatar_model.dart';
import 'package:projects/home3d/home_room.dart';

Widget room({required bool playMoveIn, required VoidCallback onShown}) =>
    MaterialApp(
      home: Scaffold(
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
    );

void main() {
  testWidgets('2D: a move shows the new home at once and reports it shown', (
    tester,
  ) async {
    var shown = 0;
    await tester.pumpWidget(room(playMoveIn: true, onShown: () => shown++));
    await tester.pump();
    expect(shown, 1);
    expect(find.byKey(const ValueKey('skipMoveIn')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('2D: a move while Home is open is reported shown too', (
    tester,
  ) async {
    var shown = 0;
    await tester.pumpWidget(room(playMoveIn: false, onShown: () => shown++));
    await tester.pump();
    expect(shown, 0);
    await tester.pumpWidget(room(playMoveIn: true, onShown: () => shown++));
    await tester.pump();
    expect(shown, 1);
  });
}
