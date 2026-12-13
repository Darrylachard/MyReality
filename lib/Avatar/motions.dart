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
/// view blends to it.
enum CharacterMotion { idle, walk, sit, ride }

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
  });

  final double seconds;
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
      joints: {
        for (final e in (m['joints'] as Map<String, dynamic>).entries)
          e.key: [for (final k in e.value as List) q(k as List)],
      },
      pelvisOffset: [for (final k in m['pelvisOffset'] as List) v3(k as List)],
    );
  }
}

/// The character's motion library.
class Motions {
  Motions({
    required this.clips,
    required this.walkStride,
    required this.sitDrop,
    required this.rideLift,
  });

  final Map<CharacterMotion, MotionClip> clips;

  /// Metres covered by one walk loop (two steps): the stage sets the
  /// playback speed from it so feet don't slide.
  final double walkStride;

  /// How far the body sits lower when seated, and higher on the bike.
  final double sitDrop;
  final double rideLift;

  static Future<Motions>? _loading;

  /// Loaded once and shared.
  static Future<Motions> load() => _loading ??= rootBundle
      .loadString('assets/avatar3d/motions.json')
      .then((s) => parse(jsonDecode(s) as Map<String, dynamic>));

  static Motions parse(Map<String, dynamic> m) {
    final clips = m['clips'] as Map<String, dynamic>;
    return Motions(
      clips: {
        for (final motion in CharacterMotion.values)
          if (clips[motion.name] case final Map<String, dynamic> c)
            motion: MotionClip.fromJson(c),
      },
      walkStride: (m['walkStride'] as num?)?.toDouble() ?? 1.4,
      sitDrop: (m['sitDrop'] as num?)?.toDouble() ?? 0.47,
      rideLift: (m['rideLift'] as num?)?.toDouble() ?? 0.18,
    );
  }

  /// Builds [clip] as an engine animation for one loaded part ([part] is the
  /// glTF scene root holding the skeleton and the idle clip).
  /// A glTF-frame rotation in flutter_scene's baked frame (`F * R * F`).
  static vm.Quaternion native(vm.Quaternion q) =>
      vm.Quaternion(-q.x, -q.y, q.z, q.w);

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
