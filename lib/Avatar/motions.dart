import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_scene/scene.dart';
// The engine builds clips from glTF only through its public API; making our
// own keyframed clips needs these (stable since 0.20).
// ignore: implementation_imports
import 'package:flutter_scene/src/animation.dart'
    show
        AnimationChannel,
        AnimationProperty,
        BindKey,
        PropertyResolver,
        RotationTimelineResolver,
        TranslationTimelineResolver;
import 'package:vector_math/vector_math.dart' as vm;

/// What the character's body is doing. The set (Home) asks for one; the
/// view blends to it. [board], [mount] and [dismount] play once from the
/// start each time they are asked for (the rest loop).
enum CharacterMotion {
  idle,
  walk,
  sit,
  ride,
  board,
  mount,
  dismount;

  bool get oneShot => this == board || this == mount || this == dismount;
}

/// Root motion of a one-shot clip: where the character's root goes while it
/// plays (seconds, metres forward, up, to the character's left).
class RootPath {
  const RootPath(this.samples);
  final List<(double, double, double, double)> samples;

  double get seconds => samples.isEmpty ? 0 : samples.last.$1;

  /// (forward, up, left) at [t] seconds, linearly between samples.
  (double, double, double) at(double t) {
    if (samples.isEmpty) return (0, 0, 0);
    if (t <= samples.first.$1) {
      final s = samples.first;
      return (s.$2, s.$3, s.$4);
    }
    for (var i = 0; i + 1 < samples.length; i++) {
      final a = samples[i], b = samples[i + 1];
      if (t > b.$1) continue;
      final f = b.$1 <= a.$1 ? 1.0 : (t - a.$1) / (b.$1 - a.$1);
      return (
        a.$2 + (b.$2 - a.$2) * f,
        a.$3 + (b.$3 - a.$3) * f,
        a.$4 + (b.$4 - a.$4) * f,
      );
    }
    final s = samples.last;
    return (s.$2, s.$3, s.$4);
  }

  static RootPath parse(List<dynamic>? raw) => RootPath([
    for (final e in raw ?? const [])
      (
        ((e as List)[0] as num).toDouble(),
        (e[1] as num).toDouble(),
        (e[2] as num).toDouble(),
        (e[3] as num).toDouble(),
      ),
  ]);
}

/// One loop from `assets/avatar3d/motions.json` (written by the pipeline's
/// `scripts/make_motions.py`): delta rotations per joint in the bone's own
/// frame, applied on top of the idle clip's first frame.
///
/// The file is in glTF coordinates. flutter_scene bakes glTF assets into
/// its own frame at build time (Z mirrored: rotations become (-x, -y, z, w),
/// translations (x, y, -z)), so [Motions.build] converts the same way;
/// without it every bend runs backwards (knees forward, sitting legs back).
class MotionClip {
  MotionClip({
    required this.seconds,
    required this.joints,
    required this.pelvisOffset,
    this.loop = true,
  });

  final double seconds;
  final bool loop;
  final Map<String, List<vm.Quaternion>> joints;
  final List<vm.Vector3> pelvisOffset;

  int get keys => pelvisOffset.length;

  static MotionClip fromJson(Map<String, dynamic> m) {
    vm.Quaternion q(List<dynamic> v) => vm.Quaternion(
      (v[0] as num).toDouble(),
      (v[1] as num).toDouble(),
      (v[2] as num).toDouble(),
      (v[3] as num).toDouble(),
    );
    vm.Vector3 v3(List<dynamic> v) => vm.Vector3(
      (v[0] as num).toDouble(),
      (v[1] as num).toDouble(),
      (v[2] as num).toDouble(),
    );
    return MotionClip(
      seconds: (m['seconds'] as num).toDouble(),
      loop: m['loop'] as bool? ?? true,
      joints: {
        for (final e in (m['joints'] as Map<String, dynamic>).entries)
          e.key: [for (final k in e.value as List) q(k as List)],
      },
      pelvisOffset: [for (final k in m['pelvisOffset'] as List) v3(k as List)],
    );
  }
}

/// The character's motion library for one body.
///
/// Session 14 files (`version` 2) hold a set per body (`bodies.female`,
/// `bodies.male`, solved with IK on each rig, so the feet stay planted);
/// older files hold one shared set.
class Motions {
  Motions({
    required this.clips,
    required this.walkStride,
    this.saddle = 0.82,
    this.rootPaths = const {},
    this.sitRootAtSeat = false,
  });

  final Map<CharacterMotion, MotionClip> clips;

  /// Metres covered by one walk loop (two steps): the view sets the
  /// playback speed from it so feet don't slide.
  final double walkStride;

  /// Saddle height on the bike for this body (metres above the ground).
  final double saddle;

  /// Root motion of the one-shots (board, mount; dismount is mount
  /// played backwards).
  final Map<CharacterMotion, RootPath> rootPaths;

  /// True when the sit clip expects the root on the seat (session 14);
  /// older clips hung the root [TripPlan.sitBelowSeat] below it.
  final bool sitRootAtSeat;

  static Future<Map<String, dynamic>>? _raw;

  /// Loaded once and shared; [body] is 'female' or 'male'.
  static Future<Motions> load([String body = 'female']) =>
      (_raw ??= rootBundle
              .loadString('assets/avatar3d/motions.json')
              .then((s) => jsonDecode(s) as Map<String, dynamic>))
          .then((m) => parse(m, body: body));

  static Motions parse(Map<String, dynamic> m, {String body = 'female'}) {
    final bodies = m['bodies'] as Map<String, dynamic>?;
    final set = (bodies?[body] ?? bodies?['female'] ?? m) as Map<String, dynamic>;
    final clips = set['clips'] as Map<String, dynamic>;
    final paths = m['rootPaths'] as Map<String, dynamic>? ?? const {};
    final mount = RootPath.parse(paths['mount'] as List?);
    return Motions(
      clips: {
        for (final motion in CharacterMotion.values)
          if (clips[motion.name] case final Map<String, dynamic> c)
            motion: MotionClip.fromJson(c),
      },
      walkStride: (set['walkStride'] as num?)?.toDouble() ?? 1.4,
      saddle: (set['saddle'] as num?)?.toDouble() ?? 0.82,
      sitRootAtSeat: m['sitRootAtSeat'] as bool? ?? false,
      rootPaths: {
        if (paths['board'] != null)
          CharacterMotion.board: RootPath.parse(paths['board'] as List),
        if (paths['mount'] != null) CharacterMotion.mount: mount,
        if (paths['mount'] != null)
          CharacterMotion.dismount: RootPath([
            for (final s in mount.samples.reversed)
              (mount.seconds - s.$1, s.$2, s.$3, s.$4),
          ]),
      },
    );
  }

  /// Playback rate that matches [speed] (m/s) for [motion].
  double rateFor(CharacterMotion motion, double speed) => switch (motion) {
    CharacterMotion.walk => (speed / walkStride).clamp(0.55, 1.6) *
        (clips[CharacterMotion.walk]?.seconds ?? 1),
    CharacterMotion.ride => (speed / 3.2).clamp(0.35, 1.4),
    _ => 1.0,
  };

  /// A glTF-frame rotation in flutter_scene's baked frame (`F * R * F`).
  static vm.Quaternion native(vm.Quaternion q) =>
      vm.Quaternion(-q.x, -q.y, q.z, q.w);

  /// Builds [clip] as an engine animation for one loaded part ([part] is the
  /// glTF scene root holding the skeleton and the idle clip).

  static Animation build(String name, MotionClip clip, Node part) {
    final idle = part.findAnimationByName('idle');
    vm.Quaternion? idleRotation(String joint) {
      for (final ch in idle?.channels ?? const <AnimationChannel>[]) {
        if (ch.bindTarget.nodeName != joint ||
            ch.bindTarget.property != AnimationProperty.rotation) {
          continue;
        }
        final r = ch.resolver;
        if (r is RotationTimelineResolver && r.values.isNotEmpty) {
          return r.values.first;
        }
      }
      return null;
    }

    vm.Vector3? idleTranslation(String joint) {
      for (final ch in idle?.channels ?? const <AnimationChannel>[]) {
        if (ch.bindTarget.nodeName != joint ||
            ch.bindTarget.property != AnimationProperty.translation) {
          continue;
        }
        final r = ch.resolver;
        if (r is TranslationTimelineResolver && r.values.isNotEmpty) {
          return r.values.first;
        }
      }
      return null;
    }

    final times = [
      for (var i = 0; i < clip.keys; i++) clip.seconds * i / (clip.keys - 1),
    ];
    final channels = <AnimationChannel>[];
    for (final e in clip.joints.entries) {
      final node = part.getChildByName(e.key);
      if (node == null) continue;
      final base =
          idleRotation(e.key) ??
          vm.Quaternion.fromRotation(node.localTransform.getRotation());
      channels.add(
        AnimationChannel(
          bindTarget: BindKey(
            nodeName: e.key,
            property: AnimationProperty.rotation,
          ),
          resolver: PropertyResolver.makeRotationTimeline(times, [
            for (final d in e.value) (base * Motions.native(d))..normalize(),
          ]),
        ),
      );
    }
    final pelvis = part.getChildByName('pelvis');
    if (pelvis != null) {
      final base =
          idleTranslation('pelvis') ?? pelvis.localTransform.getTranslation();
      channels.add(
        AnimationChannel(
          bindTarget: BindKey(
            nodeName: 'pelvis',
            property: AnimationProperty.translation,
          ),
          resolver: PropertyResolver.makeTranslationTimeline(times, [
            for (final o in clip.pelvisOffset)
              base + vm.Vector3(o.x, o.y, -o.z),
          ]),
        ),
      );
    }
    return Animation(name: name, channels: channels);
  }
}
