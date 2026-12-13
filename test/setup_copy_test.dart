import 'package:flutter_test/flutter_test.dart';
import 'package:projects/prototype/activities.dart';
import 'package:projects/prototype/prototype_page.dart';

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

  test('a 3-month goal reads as a goal with a 3-week chapter', () {
    final line = setupRulesLine(goalMonths: 3, storyDays: 21, plan: [gym]);
    expect(line, startsWith('3-month goal · chapter: 3 weeks · Plan days'));
    expect(line, contains('Mon–Fri'));
    expect(line.toLowerCase(), isNot(contains('deliverable')));
    expect(line, contains('finish what you set out to do'));
  });

  test('a 1-month goal is one 4-week chapter', () {
    final line = setupRulesLine(goalMonths: 1, storyDays: 28, plan: [gym]);
    expect(line, startsWith('1-month goal: one 4-week chapter'));
  });

  test('without a goal it still names the chapter', () {
    final line = setupRulesLine(goalMonths: null, storyDays: 21, plan: [gym]);
    expect(line, startsWith('This chapter: 3 weeks'));
  });
}
