/// Activity props: the room shows what the user works on.
///
/// The catalogue is data (`assets/home3d/props/catalog.json`). Props are
/// earned by lifetime recorded effort per category (all Stories), are kept
/// once earned (never removed for falling behind) and can be hidden. Daily
/// habit details (made bed, tidy room, a thriving plant) reflect today and
/// the last seven days only.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import 'activities.dart';
import 'story_state.dart';

class PropDef {
  const PropDef({
    required this.id,
    required this.category,
    required this.label,
    required this.slot,
    this.hours,
    this.rule,
    this.replaces,
    String? model,
  }) : model = model ?? 'props/$id';

  final String id;
  final PropCategory category;
  final String label;

  /// Kind of spot it needs in a home (desk, floor, corner, wall, …).
  final String slot;

  /// Lifetime hours in [category] that earn it (null for habit details).
  final double? hours;

  /// Habit details only: when it shows (see [RoomProps.habitRules]).
  final String? rule;

  /// The earlier prop this one grows from (that one stops showing).
  final String? replaces;

  /// Model path under assets/home3d/ (without .glb).
  final String model;

  bool get earnable => hours != null;

  factory PropDef.fromJson(Map<String, dynamic> m) => PropDef(
    id: m['id'] as String,
    category: PropCategory.byName(m['category'] as String?),
    label: m['label'] as String,
    slot: m['slot'] as String,
    hours: (m['hours'] as num?)?.toDouble(),
    rule: m['rule'] as String?,
    replaces: m['replaces'] as String?,
    model: m['model'] as String?,
  );
}

class PropCatalog {
  PropCatalog(List<PropDef> props) : props = List.unmodifiable(props);

  static const asset = 'assets/home3d/props/catalog.json';

  final List<PropDef> props;

  factory PropCatalog.fromJson(String source) {
    final m = jsonDecode(source) as Map<String, dynamic>;
    return PropCatalog([
      for (final p in m['props'] as List)
        PropDef.fromJson(p as Map<String, dynamic>),
    ]);
  }

  static Future<PropCatalog>? _loaded;
  static Future<PropCatalog> load({AssetBundle? bundle}) =>
      _loaded ??= (bundle ?? rootBundle)
          .loadString(asset)
          .then(PropCatalog.fromJson)
          .catchError((Object e) {
            _loaded = null;
            throw e;
          });

  PropDef? byId(String id) {
    for (final p in props) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Earnable props of [c], in the order they are earned.
  List<PropDef> ladder(PropCategory c) =>
      props.where((p) => p.category == c && p.earnable).toList()
        ..sort((a, b) => a.hours!.compareTo(b.hours!));
}

/// The next prop to earn in a category.
class NextProp {
  const NextProp(this.prop, this.minutesToGo);
  final PropDef prop;
  final int minutesToGo;
}

abstract final class RoomProps {
  static const habitRules = {
    'bed_made',
    'bed_unmade',
    'week_tidy',
    'week_messy',
    'week_thriving',
  };

  /// Last-7-days habit share at or above which the room is tidy.
  static const tidyShare = .5;

  /// … and the plant thrives.
  static const thrivingShare = .8;

  /// Recorded timed minutes per category over every Story (finished and
  /// current). Habits are not timed and count nothing here.
  static Map<PropCategory, int> minutes(StoryState s) {
    final out = <PropCategory, int>{};
    void add(StoryState story) {
      final byId = {for (final a in story.activities) a.id: a};
      for (final e in story.work) {
        story.doneIn(e).forEach((id, v) {
          final a = byId[id];
          if (a == null || !a.timed || v <= 0) return;
          out[a.category] = (out[a.category] ?? 0) + v;
        });
      }
    }

    for (final p in s.history) {
      add(p.story);
    }
    add(s);
    return out;
  }

  /// Props the recorded effort has earned (not counting [StoryState.propsEarned]).
  static Set<String> derived(PropCatalog c, StoryState s) {
    final m = minutes(s);
    return {
      for (final p in c.props)
        if (p.earnable && (m[p.category] ?? 0) >= p.hours! * 60) p.id,
    };
  }

  /// Everything earned, ever: once earned, a prop stays earned even if
  /// minutes later count elsewhere (an activity's category changed).
  static Set<String> earned(PropCatalog c, StoryState s) => {
    ...s.propsEarned,
    ...derived(c, s),
  };

  /// What is next in [category], or null when everything is earned.
  static NextProp? next(PropCatalog c, StoryState s, PropCategory category) {
    final have = earned(c, s);
    final m = minutes(s)[category] ?? 0;
    for (final p in c.ladder(category)) {
      if (!have.contains(p.id)) {
        return NextProp(p, math.max(0, (p.hours! * 60).ceil() - m));
      }
    }
    return null;
  }

  /// Categories to show, the current Story's first (in its order).
  static List<PropCategory> categories(PropCatalog c, StoryState s) {
    final m = minutes(s);
    final have = earned(c, s);
    final out = <PropCategory>[];
    for (final a in s.activities) {
      if (a.timed && !out.contains(a.category)) out.add(a.category);
    }
    for (final cat in PropCategory.values) {
      if (cat == PropCategory.habits || out.contains(cat)) continue;
      final any =
          (m[cat] ?? 0) > 0 || c.ladder(cat).any((p) => have.contains(p.id));
      if (any) out.add(cat);
    }
    return out;
  }

  /// Habit detail rules true on [now]: today's bed, and the last seven
  /// days (not counting today) for tidy / messy / thriving.
  static Set<String> habitState(StoryState s, DateTime now) {
    final out = <String>{};
    if (!s.started) return out;
    final today = dateOnly(now);
    if (s.scheduled(today) && !s.paused(today)) {
      final habits = s.planOn(today).habitItems;
      if (habits.isNotEmpty) {
        final done = s.doneIn(s.entry(dateKey(today)));
        final bed = habits.where((a) => a.name.toLowerCase().contains('bed'));
        final made = bed.isNotEmpty
            ? bed.any((a) => (done[a.id] ?? 0) > 0)
            : habits.any((a) => (done[a.id] ?? 0) > 0);
        out.add(made ? 'bed_made' : 'bed_unmade');
      }
    }
    var planned = 0, doneCount = 0;
    for (var i = 1; i <= 7; i++) {
      final d = addDays(today, -i);
      if (!s.scheduled(d) || s.paused(d)) continue;
      final habits = s.planOn(d).habitItems;
      final done = s.doneIn(s.entry(dateKey(d)));
      planned += habits.length;
      doneCount += habits.where((a) => (done[a.id] ?? 0) > 0).length;
    }
    if (planned > 0) {
      final share = doneCount / planned;
      out.add(share >= tidyShare ? 'week_tidy' : 'week_messy');
      if (share >= thrivingShare) out.add('week_thriving');
    }
    return out;
  }

  /// The props the room should show now, most important first: per
  /// category the newest earned first (a prop that grew replaces its
  /// earlier form), categories in [categories] order, habit details first.
  static List<PropDef> visible(PropCatalog c, StoryState s, DateTime now) {
    final have = earned(c, s);
    final replaced = {
      for (final p in c.props)
        if (p.replaces != null && have.contains(p.id)) p.replaces!,
    };
    final rules = habitState(s, now);
    final out = <PropDef>[
      for (final p in c.props)
        if (p.rule != null &&
            rules.contains(p.rule) &&
            !s.propsHidden.contains(p.id))
          p,
    ];
    final lists = [
      for (final cat in categories(c, s))
        c
            .ladder(cat)
            .where(
              (p) =>
                  have.contains(p.id) &&
                  !replaced.contains(p.id) &&
                  !s.propsHidden.contains(p.id),
            )
            .toList()
            .reversed
            .toList(),
    ];
    // Round-robin so every activity gets a spot before any gets a second.
    for (var i = 0; lists.any((l) => i < l.length); i++) {
      for (final l in lists) {
        if (i < l.length) out.add(l[i]);
      }
    }
    return out;
  }
}
