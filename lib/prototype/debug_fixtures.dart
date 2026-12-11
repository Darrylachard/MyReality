import 'package:flutter/foundation.dart';

import '../Avatar/avatar_model.dart';
import 'homes.dart';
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
    case 'start': // brand-new user: the start-home choice
      return DebugFixture(StoryState(), payday);
  }
  return _housingFixture(name);
}

/// Housing fixtures: Story #1 began Mon Nov 9 at Mom's place and ended
/// Mon Nov 30 (most targets met).
StoryState _firstStoryDone({bool perfect = false}) {
  final start = DateTime(2026, 11, 9);
  final s = StoryState()
    ..begin(
      start,
      name: 'Ship my portfolio site',
      outcome: 'Site live with three projects',
      reason: 'A better job',
      minutes: 120,
      nextMonday: false,
      startHome: Homes.momsPlace,
    );
  s.avatar = AvatarModel(hairStyle: 'curly', skinTone: 'brown').toMap();
  var i = 0;
  for (var d = start; !d.isAfter(s.finishDate); d = addDays(d, 1)) {
    s.settle(d);
    if (s.scheduled(d)) {
      s.record(d, !perfect && i++ % 5 == 4 ? 60 : 120, 'Session', '');
    }
  }
  s.deliverableDone = true;
  return s;
}

void _nextStory(StoryState s) => s.startNext(
  s.finishDate,
  name: 'Land three interviews',
  outcome: 'Three interviews booked',
  reason: 'A better job',
  minutes: 120,
  nextMonday: false,
);

DebugFixture? _housingFixture(String name) {
  final finish = DateTime(2026, 11, 30, 18, 30);
  switch (name) {
    case 'ready': // Story #1 done, deposit saved: ready to move to the motel
      final s = _firstStoryDone();
      s.transfer(finish, 20000, toSavings: true);
      return DebugFixture(s, finish);
    case 'hold': // Story #2 in the motel; first payday came up short
    case 'caught_up':
    case 'reminders':
      final s = _firstStoryDone();
      s.transfer(finish, 3500, toSavings: true);
      s.moveTo(finish, 'motel');
      _nextStory(s);
      s.subscribe(finish, 'streaming');
      // Everything else to Savings; a light week of work.
      s.transfer(finish, s.available, toSavings: true);
      if (name == 'reminders') {
        // Three weeks without work: three paydays with rent on hold.
        s.settle(DateTime(2026, 12, 21));
      } else {
        for (var k = 0; k < 5; k++) {
          s.record(addDays(s.startDate, k), 60, 'Session', '');
        }
        s.settle(DateTime(2026, 12, 7));
      }
      final now = name == 'reminders'
          ? DateTime(2026, 12, 21, 18, 30)
          : DateTime(2026, 12, 7, 18, 30);
      if (name == 'reminders') {
        s.markAllRead();
        s.inbox.last.read = false;
        s.inbox[s.inbox.length - 2].read = false;
        return DebugFixture(s, now);
      }
      // The user moved some Savings back to Checking to catch up.
      s.transfer(now, 5000, toSavings: false);
      if (name == 'caught_up') s.payRent(now);
      return DebugFixture(s, now);
  }
  // In each home with every item and subscription: in_<home id>.
  if (name.startsWith('in_') && Homes.byId(name.substring(3)) != null) {
    final s = _firstStoryDone(perfect: true);
    s.transfer(finish, 40000, toSavings: true);
    s.buy(finish, 'reward');
    s.buy(finish, 'plant');
    s.buy(finish, 'workspace');
    _nextStory(s);
    final id = name.substring(3);
    s.home = id;
    if (!s.homesLived.contains(id)) s.homesLived.add(id);
    for (final sub in ['streaming', 'music', 'gym', 'gaming']) {
      s.subscribe(finish, sub);
    }
    s.buyFood(finish, 'coffee');
    return DebugFixture(s, finish);
  }
  return null;
}
