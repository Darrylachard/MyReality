import 'package:flutter_test/flutter_test.dart';
import 'package:projects/prototype/debug_fixtures.dart';

void main() {
  test('housing fixtures build the states the screenshots need', () {
    expect(debugFixture('start')!.story.home, isNull);
    final ready = debugFixture('ready')!;
    expect(ready.story.canMove(ready.now, 'motel'), isTrue);
    final hold = debugFixture('hold')!;
    expect(hold.story.home, 'motel');
    expect(hold.story.rentOwed, greaterThan(0));
    expect(hold.story.available, greaterThan(hold.story.rentOwed));
    final caught = debugFixture('caught_up')!;
    expect(caught.story.rentOwed, 0);
    expect(caught.story.inbox.last.subject, 'All caught up. Thank you!');
    final rem = debugFixture('reminders')!;
    expect(
      rem.story.inbox.map((m) => m.subject),
      containsAll(['No rush: rent is on hold', 'Just a friendly reminder']),
    );
    for (final id in [
      'moms_place',
      'first_apartment',
      'motel',
      'studio',
      'one_bedroom',
      'house',
    ]) {
      final f = debugFixture('in_$id')!;
      expect(f.story.home, id);
      expect(f.story.subscriptions.length, 4);
    }
  });
}
