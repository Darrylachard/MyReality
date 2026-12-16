import 'package:flutter_test/flutter_test.dart';
import 'package:projects/prototype/activities.dart';
import 'package:projects/prototype/plan_views.dart';
import 'package:projects/prototype/prototype_page.dart';
import 'package:projects/prototype/story_state.dart';

/// Task 13, Part 0: the setup dialog reads in journey terms, not the old
/// "3 weeks · deliverable" wording.
void main() {
  const gym = Activity(
    id: 'gym',
    name: 'Gym',
    kind: ActivityKind.timed,
    minutes: 60,
    category: PropCategory.fitness,
  );

  test('a 3-month goal is made of 3-week Stories', () {
    final line = setupRulesLine(goalMonths: 3, storyDays: 21, plan: [gym]);
    expect(line, startsWith('3-month goal, made of 3-week Stories · Plan days'));
    expect(line, contains('Mon–Fri'));
    expect(line.toLowerCase(), isNot(contains('deliverable')));
    expect(line, contains('finish what you set out to do'));
  });

  test('a 1-month goal is one 4-week Story', () {
    final line = setupRulesLine(goalMonths: 1, storyDays: 28, plan: [gym]);
    expect(line, startsWith('1-month goal: one 4-week Story'));
  });

  test('without a goal it still says a Story is a 3-week chapter', () {
    final line = setupRulesLine(goalMonths: null, storyDays: 21, plan: [gym]);
    expect(line, startsWith('This Story: a 3-week chapter'));
  });

  test('defaults a friend can see are neutral and never say three weeks', () {
    final fresh = StoryState();
    expect(fresh.title, 'My first Story');
    expect(fresh.deliverable, 'One real step I can show');
    for (final id in ['gym', 'study', 'business', 'creative', 'habits']) {
      final (name, outcome) = storyDefaults(id);
      expect('$name $outcome'.toLowerCase(), isNot(contains('three week')));
    }
  });

  test('an existing save keeps its own title and outcome', () {
    final old = StoryState()
      ..title = 'Get MyReality ready for my friend’s first test'
      ..deliverable = 'A working app my friend can test';
    final loaded = StoryState.fromMap(old.toMap());
    expect(loaded.title, old.title);
    expect(loaded.deliverable, old.deliverable);
  });
}
