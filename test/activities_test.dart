import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:projects/prototype/activities.dart';
import 'package:projects/prototype/backup_restore.dart';
import 'package:projects/prototype/daily_progress.dart';
import 'package:projects/prototype/story_state.dart';

/// The old template targets (task 17 starts every new plan at 30 min): these
/// tests are about weighting, so they keep the numbers they were written for.
const _was = {
  'gym': 60,
  'study': 90,
  'coding': 120,
  'business': 90,
  'creative': 45,
  'reading': 30,
};
Activity t(String id) {
  final a = ActivityTemplates.byId(id)!.make();
  return a.timed ? a.copyWith(minutes: _was[id]) : a;
}

/// Monday Nov 2, 2026.
final start = DateTime(2026, 11, 2);

StoryState story(List<Activity> plan) => StoryState()
  ..begin(
    start,
    name: 'Plan',
    outcome: 'Done',
    reason: '',
    nextMonday: false,
    activities: plan,
  );

void main() {
  group('day weighting', () {
    test('gym only: minutes against its target', () {
      final s = story([t('gym')]); // 60 min Mon–Fri
      s.recordDay(start, {'gym': 30}, '', '');
      expect(s.fraction(s.entry('2026-11-02')), .5);
      expect(
        s.progressFor(s.entry('2026-11-02')).state,
        DailyState.solidProgress,
      );
      expect(s.pendingGross, 6880); // half of 8 h × $17.20
      s.recordDay(addDays(start, 1), {'gym': 10}, '', '');
      expect(s.progressFor(s.entry('2026-11-03')).state, DailyState.showedUp);
    });

    test('coding + 3 habits: habits are 20% of the day', () {
      final s = story([t('coding'), t('bed'), t('shower'), t('water')]);
      final plan = s.planOn(start);
      expect(plan.weight, 150);
      expect(plan.habitWeight, 10);
      s.recordDay(start, {'coding': 120}, '', '');
      expect(s.fraction(s.entry('2026-11-02')), closeTo(.8, 1e-9));
      s.recordDay(start, {'bed': 1, 'shower': 1, 'water': 1}, '', '');
      final e = s.entry('2026-11-02')!;
      expect(s.fraction(e), 1);
      expect(s.progressFor(e).state, DailyState.targetMet);
      expect(e.items, {'coding': 120, 'bed': 1, 'shower': 1, 'water': 1});
      expect(e.minutes, 120);
    });

    test('habits alone on a day with timed work: Started, not Showed Up', () {
      final s = story([t('coding'), t('bed'), t('shower'), t('water')]);
      s.recordDay(start, {'bed': 1, 'shower': 1, 'water': 1}, '', '');
      final p = s.progressFor(s.entry('2026-11-02'));
      expect(p.completion, closeTo(.2, 1e-9));
      expect(p.state, DailyState.started);
      expect(p.participated, isFalse);
      // They still count toward pay: 20% of the day.
      expect(s.pendingGross, 2752);
    });

    test('many habits never weigh more than a quarter of the day', () {
      final plan = DayPlan([
        t('gym'),
        for (final id in ['bed', 'shower', 'clean', 'water', 'walk']) t(id),
        t('bed').copyWith(name: 'Stretch'),
      ]);
      // 7 habits would be 70; the cap is 60 × .25 / .75 = 20.
      expect(plan.habitItems.length, 6);
      expect(plan.weight, closeTo(80, 1e-9));
      final allHabits = {for (final a in plan.habitItems) a.id: 1};
      expect(plan.completion(allHabits), closeTo(.25, 1e-9));
    });

    test('habits only: each habit is an equal share of the day', () {
      final s = story([t('bed'), t('shower'), t('clean'), t('water')]);
      expect(s.planOn(start).weight, 40);
      s.recordDay(start, {'bed': 1}, '', '');
      expect(s.progressFor(s.entry('2026-11-02')).state, DailyState.showedUp);
      s.recordDay(start, {'shower': 1}, '', '');
      expect(s.fraction(s.entry('2026-11-02')), .5);
      s.recordDay(start, {'clean': 1, 'water': 1}, '', '');
      expect(s.progressFor(s.entry('2026-11-02')).state, DailyState.targetMet);
      expect(s.pendingGross, 13760);
    });

    test('minutes over one activity’s target don’t cover another', () {
      final s = story([t('gym'), t('study')]); // 60 + 90
      s.recordDay(start, {'gym': 150}, '', '');
      expect(s.fraction(s.entry('2026-11-02')), closeTo(60 / 150, 1e-9));
    });
  });

  group('schedule', () {
    test('plan days come from the timed activities’ days', () {
      final s = story([
        t('gym').copyWith(days: {1, 3, 5}),
        t('reading').copyWith(days: {6}),
        t('bed').copyWith(days: Activity.everyDay),
      ]);
      expect(s.planDays, {1, 3, 5, 6});
      expect(s.scheduled(start), isTrue); // Mon
      expect(s.scheduled(addDays(start, 1)), isFalse); // Tue
      expect(s.scheduled(addDays(start, 5)), isTrue); // Sat
      expect(s.scheduled(addDays(start, 6)), isFalse); // Sun: habit only
      // Saturday: reading plus the habit.
      expect(s.planOn(addDays(start, 5)).items.map((a) => a.id), [
        'reading',
        'bed',
      ]);
      expect(s.scheduledDays.length, 12);
    });

    test('unplanned days can’t be recorded', () {
      final s = story([
        t('gym').copyWith(days: {1}),
      ]);
      expect(
        () => s.recordDay(addDays(start, 1), {'gym': 30}, '', ''),
        throwsStateError,
      );
    });
  });

  group('recording', () {
    test('totals replace earlier ones and can’t go down', () {
      final s = story([t('gym'), t('bed')]);
      s.recordDay(start, {'gym': 40}, 'first', '');
      s.recordDay(start, {'gym': 50}, 'second', '');
      expect(s.entry('2026-11-02')!.items['gym'], 50);
      expect(s.work.length, 1);
      expect(
        () => s.recordDay(start, {'gym': 20}, '', ''),
        throwsArgumentError,
      );
    });

    test('a checked habit stays checked; other items are kept', () {
      final s = story([t('gym'), t('bed')]);
      s.recordDay(start, {'gym': 30, 'bed': 1}, '', '');
      expect(() => s.recordDay(start, {'bed': 0}, '', ''), throwsArgumentError);
      s.recordDay(start, {'gym': 45}, '', '');
      expect(s.entry('2026-11-02')!.items, {'gym': 45, 'bed': 1});
    });

    test('record() still sets the main activity and keeps habits', () {
      final s = story([t('gym'), t('bed')]);
      s.recordDay(start, {'bed': 1}, '', '');
      s.record(start, 60, 'note', '');
      expect(s.entry('2026-11-02')!.items, {'gym': 60, 'bed': 1});
    });

    test('settled days stay locked', () {
      final s = story([t('gym'), t('bed')]);
      s.recordDay(start, {'gym': 30}, '', '');
      s.settle(DateTime(2026, 11, 9));
      expect(() => s.recordDay(start, {'bed': 1}, '', ''), throwsStateError);
    });
  });

  group('plans', () {
    test('validation', () {
      expect(() => StoryState.validatePlan([]), throwsArgumentError);
      expect(
        () => StoryState.validatePlan([t('bed'), t('shower')]),
        throwsArgumentError,
      );
      StoryState.validatePlan([t('bed'), t('shower'), t('water')]);
      expect(
        () => StoryState.validatePlan([t('gym').copyWith(minutes: 5)]),
        throwsArgumentError,
      );
      expect(
        () => StoryState.validatePlan([t('gym').copyWith(days: {})]),
        throwsArgumentError,
      );
      expect(
        () => StoryState.validatePlan([t('gym'), t('gym')]),
        throwsArgumentError,
      );
    });

    test('custom names map to the closest room-prop family', () {
      PropCategory g(String n) =>
          ActivityTemplates.guessCategory(n, ActivityKind.timed);
      expect(g('Running'), PropCategory.fitness);
      expect(g('Learn Spanish'), PropCategory.study);
      expect(g('Guitar practice'), PropCategory.creative);
      expect(g('Etsy shop orders'), PropCategory.business);
      expect(g('Build my app'), PropCategory.tech);
      expect(
        ActivityTemplates.guessCategory('Floss', ActivityKind.habit),
        PropCategory.habits,
      );
    });
  });

  group('migration', () {
    Map<String, dynamic> oldSave() {
      final s = StoryState()
        ..begin(
          start,
          name: 'Ship',
          outcome: 'App',
          reason: '',
          minutes: 90,
          nextMonday: false,
        );
      s.record(start, 90, '', '');
      s.record(addDays(start, 1), 45, '', '');
      final map = jsonDecode(jsonEncode(s.toMap())) as Map<String, dynamic>;
      // What a save from before activities looks like.
      map.remove('activities');
      for (final w in map['work'] as List) {
        (w as Map).remove('items');
      }
      return map;
    }

    test('an old Story becomes one timed activity, Coding, unchanged pay', () {
      final s = StoryState.fromMap(oldSave());
      expect(s.activities, [Activity.legacyCoding(90)]);
      expect(s.activities.single.days, Activity.weekdays);
      expect(s.fraction(s.entry('2026-11-02')), 1);
      expect(s.fraction(s.entry('2026-11-03')), .5);
      expect(s.pendingGross, 13760 + 6880);
      expect(s.scheduledDays.length, 15);
      s.settle(DateTime(2026, 11, 9));
      expect(s.stubs.single.gross, 13760 + 6880);
    });

    test('old and new formats round-trip through backup', () {
      final old = StoryState.fromMap(oldSave());
      final back = parseBackup(jsonEncode(oldSave()), DateTime(2026, 11, 4));
      expect(back.activities, old.activities);
      expect(back.pendingGross, old.pendingGross);

      final s = story([t('gym'), t('bed'), t('water'), t('shower')]);
      s.recordDay(start, {'gym': 60, 'bed': 1}, 'Leg day', '');
      final restored = parseBackup(
        jsonEncode(s.toMap()),
        DateTime(2026, 11, 4),
      );
      expect(restored.activities, s.activities);
      expect(restored.entry('2026-11-02')!.items, {'gym': 60, 'bed': 1});
      expect(restored.toMap(), s.toMap());
    });

    test('activities are archived with a finished Story', () {
      final s = story([t('gym'), t('bed'), t('water'), t('shower')]);
      s.recordDay(start, {'gym': 60, 'bed': 1}, '', '');
      s.startNext(
        s.finishDate,
        name: 'Next',
        outcome: 'Next',
        reason: '',
        nextMonday: false,
        activities: [t('study')],
      );
      expect(s.activities.single.id, 'study');
      final past = s.history.single.story;
      expect(past.activities.map((a) => a.id), [
        'gym',
        'bed',
        'water',
        'shower',
      ]);
      expect(
        past.fraction(past.entry('2026-11-02')),
        // Habits capped at a quarter: (60 + 20 / 3) / 80.
        closeTo(5 / 6, 1e-9),
      );
    });
  });
}
