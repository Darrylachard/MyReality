import 'package:flutter/foundation.dart';

import '../Avatar/avatar_model.dart';
import 'story_state.dart';

/// Debug builds only: `--dart-define=MR_FIXTURE=<name>` starts the app on a
/// separate Hive box (`fixture_<name>`) seeded with sample data, and a fixed
/// clock. The normal `account` box is never opened, so a real save on the
/// device can't be touched. Release builds ignore it.
const debugFixtureName = kReleaseMode
    ? ''
    : String.fromEnvironment('MR_FIXTURE');

class DebugFixture {
  const DebugFixture(this.story, this.now);
  final StoryState story;
  final DateTime now;
}

DebugFixture? debugFixture(String name) {
  final start = DateTime(2026, 11, 30); // a Monday
  final payday = DateTime(2026, 12, 7, 18, 30);
  StoryState paidWeek() {
    final s = StoryState()
      ..begin(
        start,
        name: 'Ship my portfolio site',
        outcome: 'Site live with three projects',
        reason: 'A better job',
        minutes: 120,
        nextMonday: false,
      );
    for (var i = 0; i < 5; i++) {
      s.record(addDays(start, i), [120, 120, 90, 120, 120][i], 'Session', '');
    }
    s.avatar = AvatarModel(hairStyle: 'curly', skinTone: 'brown').toMap();
    s.settle(payday);
    return s;
  }

  switch (name) {
    case 'shop': // payday, money to spend, nothing bought yet
      return DebugFixture(paidWeek(), payday);
    case 'tv': // every subscription, food bought today
      final s = paidWeek();
      for (final id in ['streaming', 'music', 'gym', 'gaming']) {
        s.subscribe(payday, id);
      }
      s.buyFood(payday, 'coffee');
      s.buyFood(payday, 'takeout');
      return DebugFixture(s, payday);
    case 'paused': // second payday with no work: subscriptions paused
      final s = paidWeek();
      s.subscribe(payday, 'streaming');
      s.subscribe(payday, 'gym');
      s.buyFood(payday, 'takeout');
      s.transfer(payday, s.available, toSavings: true);
      final next = DateTime(2026, 12, 14, 18, 30);
      s.settle(next);
      return DebugFixture(s, next);
  }
  return null;
}
