import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_scene/scene.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'avatar_3d_look.dart';
import 'avatar_model.dart';
import '../prototype/graphics_info.dart';
import 'avatar_still.dart';
import 'avatar_still_layers.dart';
import 'motions.dart';

export 'motions.dart' show CharacterMotion, Motions, RootPath;

/// How much of the character the camera shows.
enum Avatar3dFraming {
  /// Head to feet (the editor).
  fullBody,

  /// Head and shoulders (small spots such as Home).
  bust,
}

/// A set the character stands in (Home's 3D room). It owns the camera, the
/// light around the character and where the character stands; the view
/// rebuilds when it notifies (for camera cuts).
abstract class Avatar3dStage extends ChangeNotifier {
  Camera get camera;

  /// Adds the set to [scene]. A throw shows the 2D fallback instead.
  Future<void> attach(Scene scene);

  /// Each frame: place, turn or hide the [character] (null while loading).
  void tick(double dt, Node? character, {required bool reducedMotion});

  /// What the body is doing (walk, sit at the desk, ride); the view blends
  /// to it. Read after [tick] each frame.
  CharacterMotion get motion => CharacterMotion.idle;

  /// How fast the character moves along its path (m/s): the view turns it
  /// into the walk or pedal rate with the body's own stride.
  double get motionSpeed => 0;

  /// After each frame's blend: which body is shown, its motion library and
  /// how far round the ride loop it is (0..1, the bike's crank follows it).
  void didAnimate({
    required String body,
    required Motions? motions,
    required double ridePhase,
  }) {}
}

/// The user's character in 3D (flutter_scene), styled from [avatar].
///
/// Any 3D failure (no Flutter GPU, a model that won't load, an engine error)
/// shows the rendered still ([AvatarStill]) instead: never a blank box, never a crash.
/// With reduced motion (MediaQuery.disableAnimations) the character holds a
/// still pose and never turns by itself.
class Avatar3dView extends StatefulWidget {
  const Avatar3dView({
    super.key,
    required this.avatar,
    required this.width,
    required this.height,
    this.framing = Avatar3dFraming.fullBody,
    this.draggable = false,
    this.idleTurn = false,
    this.maxFrameRate,
    this.fallback,
    this.stage,
    this.loading,
    this.onFailed,
  });

  final AvatarModel avatar;
  final double width;
  final double height;
  final Avatar3dFraming framing;

  /// Drag turns the character, a pinch zooms in (the editor).
  final bool draggable;

  /// Slow left-right turn while idle (Home). Off with reduced motion.
  final bool idleTurn;

  /// Frame cap; small views use 30 to save battery.
  final double? maxFrameRate;

  /// Shown when 3D is unavailable. Defaults to the rendered
  /// still ([AvatarStill]).
  final Widget? fallback;

  /// Optional set (camera, light, placement); null is the plain studio.
  final Avatar3dStage? stage;

  /// Shown while the models load; defaults to a still render of the figure.
  final Widget? loading;

  /// Told once, after the frame, when the 3D can't run or gives up.
  final VoidCallback? onFailed;

  /// Whether the idle clip plays (breathing, weight shift). Off with reduced
  /// motion: the character then holds the first frame of the idle pose.
  static bool playsIdle({required bool reducedMotion}) => !reducedMotion;

  /// Character turn in radians at [seconds]: the user's drag, plus a slow
  /// +-16 degree sway every 12 s when [idleTurn] is on and motion is allowed.
  static double yawAt({
    required double seconds,
    required double dragYaw,
    required bool idleTurn,
    required bool reducedMotion,
  }) =>
      dragYaw +
      (idleTurn && !reducedMotion
          ? 0.28 * math.sin(seconds * 2 * math.pi / 12)
          : 0);

  /// Tests and the preview tools set this to force the 2D fallback.
  @visibleForTesting
  static bool debugDisable3d = false;

  /// Whether 3D is switched off (tests, preview tools): callers that build
  /// their own 3D sets use the same switch. Debug builds can also force the
  /// 2D fallback on a device with `--dart-define=MR_FORCE_2D=true`, to check
  /// what a phone without Flutter GPU sees (session 14).
  static bool get disabled =>
      debugDisable3d ||
      (!kReleaseMode && const bool.fromEnvironment('MR_FORCE_2D'));

  @override
  State<Avatar3dView> createState() => _Avatar3dViewState();
}

/// One loaded character: a root holding every part, each on its own copy of
/// the same skeleton and playing the same idle clip.
class _Character {
  _Character(this.key, this.root, this.parts, this.clips, this.body);
  final String key;
  final Node root;

  /// 'body', 'pants', 'shoes', plus `hair_<style>`, `top_<outfit>` and
  /// 'glasses' once loaded.
  final Map<String, Node> parts;
  final List<AnimationClip> clips;
  final Node? body;

  /// Walk, sit and ride loops on every part, blended against the idle.
  final motionClips = <CharacterMotion, List<AnimationClip>>{};
  final motionWeights = <CharacterMotion, double>{};
  CharacterMotion lastWanted = CharacterMotion.idle;
  Motions? motions;

  /// Hairs, outfits and glasses load on first use: loading every option up
  /// front would triple the load time.
  final lazy = <String, Future<Node>>{};

  /// Body, brow and lash meshes that carry the face-shape morph.
  final morphed = <(Node, int)>[];
  double jaw = 0;
}

/// Always-loaded parts, matching `assets/avatar3d/<character>/<character>_<part>.glb`.
/// (The plain T-shirt, `<character>_top.glb`, is no longer shown: every
/// editor outfit now has its own 3D top.)
const _baseParts = ['body', 'pants', 'shoes'];

/// Skin textures are shared by every view; loaded once per path.
final _skinTextures = <String, Future<Texture2D>>{};

/// Hair strands, shared by every hairstyle of every character.
Future<Texture2D>? _hairTexture;

/// The ground-shadow texture, shared by every view.
Future<Texture2D>? _groundShadow;

/// The soft studio environment (image-based light), shared by every view.
Future<EnvironmentMap>? _studioEnvironment;

/// Light levels. Debug builds can override each at build time for
/// side-by-side checks, e.g. `--dart-define=MR_LIGHT_RIM=0`; release builds
/// always use the defaults.
abstract final class _Lighting {
  static double _level(String define, double normal) =>
      kReleaseMode ? normal : double.tryParse(define) ?? normal;

  static final key = _level(const String.fromEnvironment('MR_LIGHT_KEY'), 3.4);
  static final fill = _level(
    const String.fromEnvironment('MR_LIGHT_FILL'),
    0.35,
  );
  static final rim = _level(const String.fromEnvironment('MR_LIGHT_RIM'), 2.0);
  static final ambient = _level(
    const String.fromEnvironment('MR_LIGHT_AMBIENT'),
    0.5,
  );

  /// Light channels: the rim light uses its own, which the hair leaves out.
  static const rimChannels = 0x02;
  static const hairChannels = 0xFF & ~rimChannels;

  static const groundShadow =
      kReleaseMode || !bool.fromEnvironment('MR_NO_GROUND_SHADOW');
  static const studioEnvironment =
      kReleaseMode || !bool.fromEnvironment('MR_DEFAULT_ENV');

  /// Debug builds only: `--dart-define=MR_DEBUG_FRAMING=face` turns the
  /// full-body camera into a face close-up (for checking the mouth and eyes).
  static const debugFace =
      !kReleaseMode && String.fromEnvironment('MR_DEBUG_FRAMING') == 'face';
}

class _Avatar3dViewState extends State<Avatar3dView> {
  Scene? _scene;
  Object? _error;
  final _characters = <String, Future<_Character>>{};
  _Character? _shown;
  String? _shownKey;
  Texture2D? _skin;
  String? _skinPath;
  double _dragYaw = 0;

  /// Pinch zoom, 1 (the framing as it is) to [_maxZoom].
  double _zoom = 1, _zoomFrom = 1;
  static const _maxZoom = 2.5;
  double _time = 0;
  late Avatar3dLook _look = Avatar3dLook.of(widget.avatar);

  bool get _reduced => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    if (Avatar3dView.disabled) {
      _error = 'disabled';
      GraphicsInfo.failed('3D switched off for a test');
      return;
    }
    try {
      // Throws at once when Flutter GPU is unavailable (old devices, tests).
      _scene = Scene();
      _light(_scene!);
    } catch (e) {
      _fail(e, null);
      return;
    }
    widget.stage?.addListener(_stageChanged);
    unawaited(_load());
  }

  void _stageChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(Avatar3dView old) {
    super.didUpdateWidget(old);
    if (old.framing != widget.framing) _zoom = 1;
    final look = Avatar3dLook.of(widget.avatar);
    if (look != _look) {
      _look = look;
      if (_scene != null && _error == null) unawaited(_load());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _applyMotion();
  }

  @override
  void dispose() {
    widget.stage?.removeListener(_stageChanged);
    try {
      _scene?.dispose();
    } catch (_) {}
    super.dispose();
  }

  /// Soft studio lighting without real-time shadows (they halve the frame
  /// rate): a warm key from the upper front, a cool fill from the other
  /// front side and a cool rim from the side-back, over a soft studio
  /// environment. Creases and the inner mouth are darkened in the skin
  /// textures instead (`bake_body_ao.py`), so the fill and rim don't light
  /// up the inside of the mouth.
  void _light(Scene scene) {
    scene.directionalLight = DirectionalLight(
      direction: vm.Vector3(0.75, -0.65, 0.6),
      color: vm.Vector3(1.0, 0.95, 0.9),
      intensity: _Lighting.key,
    );
    // No distance falloff: each light reaches the whole figure evenly, like
    // a large studio softbox.
    for (final (name, position, color, intensity, channels) in [
      (
        'fill',
        vm.Vector3(-2.6, 1.4, -2.4),
        vm.Vector3(0.86, 0.91, 1.0),
        _Lighting.fill,
        0xFF,
      ),
      (
        'rim',
        vm.Vector3(2.4, 2.2, 2.0),
        vm.Vector3(0.78, 0.86, 1.0),
        _Lighting.rim,
        _Lighting.rimChannels,
      ),
    ]) {
      if (intensity <= 0) continue;
      scene.add(
        Node(name: 'light.$name')
          ..position = position
          ..addComponent(
            PointLightComponent(
              PointLight(
                color: color,
                intensity: intensity,
                falloffExponent: 0,
                radius: 0.6,
                channelMask: channels,
              ),
            ),
          ),
      );
    }
    scene.environmentIntensity = _Lighting.ambient;
    // A stage brings its own environment and shadows.
    if (widget.stage != null) return;
    if (_Lighting.studioEnvironment) unawaited(_useStudioEnvironment(scene));
    if (widget.framing == Avatar3dFraming.fullBody && _Lighting.groundShadow) {
      unawaited(_addGroundShadow(scene));
    }
  }

  /// Replaces the engine's even default ambient with a soft studio: bright
  /// ceiling, dark navy floor, warm key side, cool fill side
  /// (`make_studio_env.py`). Until it loads, the default is used.
  Future<void> _useStudioEnvironment(Scene scene) async {
    try {
      final environment = await (_studioEnvironment ??=
          EnvironmentMap.fromEquirectImageAsset(
            assetPath: 'assets/avatar3d/studio_env.png',
          ));
      if (mounted) scene.environment = environment;
    } catch (e) {
      _studioEnvironment = null;
      debugPrint('Avatar3dView: default environment kept. $e');
    }
  }

  /// A soft dark blob under the feet, so the figure stands on something.
  Future<void> _addGroundShadow(Scene scene) async {
    try {
      final texture = await (_groundShadow ??= Texture2D.fromAsset(
        'assets/avatar3d/shadow_blob.png',
      ));
      if (!mounted) return;
      final material = UnlitMaterial(colorTexture: texture)
        ..alphaMode = AlphaMode.blend
        ..baseColorFactor = vm.Vector4(0, 0, 0, 0.55);
      scene.add(
        Node(
          name: 'ground.shadow',
          mesh: Mesh(PlaneGeometry(width: 0.95, depth: 0.6), material),
        )..position = vm.Vector3(0, 0.003, 0.02),
      );
    } catch (e) {
      // Cosmetic only: the figure still shows without it.
      _groundShadow = null;
      debugPrint('Avatar3dView: no ground shadow. $e');
    }
  }

  void _fail(Object e, StackTrace? st) {
    debugPrint(
      'Avatar3dView: 3D unavailable, showing 2D. $e${st == null ? '' : '\n$st'}',
    );
    _error = e;
    GraphicsInfo.failed(e);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFailed?.call();
    });
  }

  AnimationClip? _idleClip(Node part) {
    final idle = part.findAnimationByName('idle');
    return idle == null ? null : (part.createAnimationClip(idle)..loop = true);
  }

  Future<_Character> _loadCharacter(String key) async {
    final root = Node(name: '$key.root');
    final loaded = await Future.wait([
      for (final p in _baseParts)
        loadScene('assets/avatar3d/$key/${key}_$p.glb'),
    ]);
    final parts = <String, Node>{};
    final clips = <AnimationClip>[];
    for (var i = 0; i < _baseParts.length; i++) {
      parts[_baseParts[i]] = loaded[i];
      root.add(loaded[i]);
      final clip = _idleClip(loaded[i]);
      if (clip != null) clips.add(clip);
    }
    Node? body;
    void visit(Node n) {
      if (n.name.endsWith('.body') && n.mesh != null) body = n;
      for (final c in n.children) {
        visit(c);
      }
    }

    visit(parts['body']!);
    final c = _Character(key, root, parts, clips, body);
    try {
      c.motions = await Motions.load(key);
      for (final p in parts.values) {
        _addMotions(c, p);
      }
    } catch (e) {
      // No walk or sit: the character glides and stands, as before.
      debugPrint('Avatar3dView: motions unavailable. $e');
    }
    for (final n in parts['body']!.meshNodes) {
      final i = n.morphTargetNames.indexOf(Avatar3dLook.jawMorph);
      if (i >= 0) c.morphed.add((n, i));
    }
    return c;
  }

  /// Adds the motion loops to one part, in step with the parts already shown.
  void _addMotions(_Character c, Node part) {
    final motions = c.motions;
    if (motions == null) return;
    for (final e in motions.clips.entries) {
      if (e.key == CharacterMotion.idle) continue;
      final clip = part.createAnimationClip(
        Motions.build(e.key.name, e.value, part),
      )..loop = e.value.loop;
      final list = c.motionClips.putIfAbsent(e.key, () => []);
      final lead = list.isEmpty ? null : list.first;
      clip
        ..weight = lead?.weight ?? 0
        ..playbackTimeScale = lead?.playbackTimeScale ?? 1
        ..seek(lead?.playbackTime ?? 0);
      if (lead?.playing ?? true) clip.play();
      list.add(clip);
    }
  }

  /// Blends the character toward the stage's motion (about 0.2 s). A
  /// one-shot (step up, get on the bike) starts from its first frame each
  /// time it is asked for.
  void _blendMotion(_Character c, Avatar3dStage stage, double dt) {
    if (c.motionClips.isEmpty) return;
    final want = stage.motion;
    if (want != c.lastWanted) {
      if (want.oneShot) {
        for (final clip in c.motionClips[want] ?? const <AnimationClip>[]) {
          clip
            ..seek(0)
            ..play();
        }
      }
      c.lastWanted = want;
    }
    // One-shots cut in fast so the feet land where the path expects them.
    final k = math.min(1.0, dt * (want.oneShot ? 16 : 9));
    var others = 0.0;
    final speedRate = c.motions?.rateFor(want, stage.motionSpeed) ?? 1.0;
    for (final e in c.motionClips.entries) {
      final target = e.key == want ? 1.0 : 0.0;
      final was = c.motionWeights[e.key] ?? 0;
      var w = was + (target - was) * k;
      if ((w - target).abs() < 0.01) w = target;
      c.motionWeights[e.key] = w;
      others += w;
      final rate = e.key == want ? speedRate : 1.0;
      for (final clip in e.value) {
        if (clip.weight != w) clip.weight = w;
        if (clip.playbackTimeScale != rate) clip.playbackTimeScale = rate;
        if (_reduced) {
          if (clip.playing) {
            clip
              ..seek(0)
              ..pause();
          }
        } else if (!clip.playing && !e.key.oneShot) {
          clip.play();
        }
      }
    }
    final idle = (1 - others).clamp(0.0, 1.0);
    for (final clip in c.clips) {
      if (clip.weight != idle) clip.weight = idle;
    }
    final ride = c.motionClips[CharacterMotion.ride];
    final seconds = c.motions?.clips[CharacterMotion.ride]?.seconds ?? 1;
    stage.didAnimate(
      body: c.key,
      motions: c.motions,
      ridePhase: ride == null || ride.isEmpty
          ? 0
          : (ride.first.playbackTime / seconds) % 1.0,
    );
  }

  /// Loads one optional part (`hair_<style>`, `top_<outfit>`, `glasses`)
  /// into [c] (once), in step with the body's idle.
  Future<void> _loadPart(_Character c, String part) async {
    final node = await (c.lazy[part] ??= () async {
      final node = await loadScene(
        'assets/avatar3d/${c.key}/${c.key}_$part.glb',
      );
      if (part.startsWith('hair_')) {
        final strands = Avatar3dLook.sharesHairTexture(part)
            ? await (_hairTexture ??= Texture2D.fromAsset(
                Avatar3dLook.hairTexture,
              ))
            : null;
        for (final n in node.meshNodes) {
          for (final p in n.mesh!.primitives) {
            // Hair sits a few millimetres off the scalp; on phones the depth
            // buffer can let the scalp win and show bald patches. Two depth
            // layers toward the camera settle the tie in the hair's favour.
            final m = p.material..depthLayer = 2;
            if (strands != null && m is PhysicallyBasedMaterial) {
              m.baseColorTexture = strands;
            }
          }
          // Keep the rim light off the hair: it only made it look shinier.
          n.lightChannelMask = _Lighting.hairChannels;
        }
      }
      return node;
    }());
    if (c.parts.containsKey(part)) return;
    c.parts[part] = node;
    c.root.add(node);
    final clip = _idleClip(node);
    if (clip != null) {
      final lead = c.clips.isEmpty ? null : c.clips.first;
      clip.seek(lead?.playbackTime ?? 0);
      if (lead?.playing ?? false) clip.play();
      clip.weight = lead?.weight ?? 1;
      c.clips.add(clip);
    }
    _addMotions(c, node);
  }

  /// Loads (or reuses) the character, hair and skin for [_look], then shows them.
  Future<void> _load() async {
    final look = _look;
    final watch = Stopwatch()..start();
    try {
      final stage = widget.stage;
      if (stage != null && _shown == null) await stage.attach(_scene!);
      final character = await (_characters[look.character] ??= _loadCharacter(
        look.character,
      ));
      await Future.wait([
        if (look.hair != null) _loadPart(character, 'hair_${look.hair}'),
        _loadPart(character, 'top_${look.outfit}'),
        if (look.glasses) _loadPart(character, 'glasses'),
      ]);
      final skin = await (_skinTextures[look.skinAsset] ??= Texture2D.fromAsset(
        look.skinAsset,
      ));
      if (!mounted || look != _look) return;
      final scene = _scene!;
      if (_shownKey != look.character) {
        final old = _shown;
        if (old != null && scene.root.children.contains(old.root)) {
          scene.remove(old.root);
        }
        await _warmUp(character);
        if (!mounted || look != _look) return;
        scene.add(character.root);
        for (final clip in character.clips) {
          clip.seek(0);
        }
        _shown = character;
        _shownKey = look.character;
      }
      _skin = skin;
      _skinPath = look.skinAsset;
      _applyLook();
      _applyMotion();
      if (!kReleaseMode) {
        debugPrint(
          'Avatar3dView ${widget.framing.name} ready: ${look.character} '
          'hair ${look.hair} in ${watch.elapsedMilliseconds} ms',
        );
      }
      GraphicsInfo.ok();
      setState(() {});
    } catch (e, st) {
      _characters.remove(look.character);
      _skinTextures.remove(look.skinAsset);
      _hairTexture = null;
      if (!mounted) return;
      setState(() => _fail(e, st));
    }
  }

  /// Lets the GPU prepare [c] in small steps while the room is already on
  /// screen. Added cold, the first frame with a person froze Home for seconds.
  Future<void> _warmUp(_Character c) async {
    if (c.root.parent != null) return;
    try {
      await _scene!.warmUp(
        [RenderView(camera: _camera)],
        sliceBudget: const Duration(milliseconds: 8),
        extraNodes: [c.root],
      );
    } catch (e) {
      debugPrint('Avatar3dView: shown without warming up. $e');
    }
  }

  void _applyMotion() {
    final c = _shown;
    if (c == null) return;
    final play = Avatar3dView.playsIdle(reducedMotion: _reduced);
    for (final clip in c.clips) {
      if (!play) {
        // Paused clips still pose the skeleton at their current time.
        clip.seek(0);
        clip.pause();
      } else {
        clip.play();
      }
    }
  }

  /// Materials are shared between every view of the same model (the engine
  /// caches loaded templates), so each view re-applies its own look before
  /// it draws. Values are only written when they differ.
  void _applyLook() {
    final c = _shown;
    if (c == null) return;
    for (final h in Avatar3dLook.hairStyles) {
      c.parts['hair_$h']?.visible = _look.hair == h;
    }
    for (final o in Avatar3dLook.outfits) {
      c.parts['top_$o']?.visible = _look.outfit == o;
    }
    c.parts['glasses']?.visible = _look.glasses;
    final hair = c.parts['hair_${_look.hair}'];
    if (hair != null) _tint(hair, _look.hairColor);
    final top = c.parts['top_${_look.outfit}'];
    if (top != null) _tint(top, _look.topColor);
    if (c.jaw != _look.jaw) {
      // Morph weights are per node instance (not shared like materials).
      for (final (node, i) in c.morphed) {
        node.setMorphWeight(i, _look.jaw);
      }
      c.jaw = _look.jaw;
    }
    final skin = _skin;
    final body = c.body;
    if (skin != null && body != null && _skinPath == _look.skinAsset) {
      for (final p in body.mesh!.primitives) {
        final m = p.material;
        if (m is PhysicallyBasedMaterial &&
            !identical(m.baseColorTexture, skin)) {
          m.baseColorTexture = skin;
        }
      }
    }
  }

  void _tint(Node part, List<double> rgba) {
    for (final n in part.meshNodes) {
      for (final p in n.mesh!.primitives) {
        final m = p.material;
        // Untextured materials (the jacket's inner shirt) keep their colour.
        if (m is! PhysicallyBasedMaterial || m.baseColorTexture == null) {
          continue;
        }
        final f = m.baseColorFactor;
        if (f.x != rgba[0] ||
            f.y != rgba[1] ||
            f.z != rgba[2] ||
            f.w != rgba[3]) {
          m.baseColorFactor = vm.Vector4(rgba[0], rgba[1], rgba[2], rgba[3]);
        }
      }
    }
  }

  int _frames = 0;
  double _fpsWindow = 0;

  void _tick(Duration elapsed, double dt) {
    _time += dt;
    if (!kReleaseMode) {
      _frames++;
      _fpsWindow += dt;
      if (_fpsWindow >= 5) {
        debugPrint(
          'Avatar3dView ${widget.framing.name} fps '
          '${(_frames / _fpsWindow).toStringAsFixed(1)}',
        );
        _frames = 0;
        _fpsWindow = 0;
      }
    }
    _applyLook();
    final c = _shown;
    final stage = widget.stage;
    if (stage != null) {
      stage.tick(dt, c?.root, reducedMotion: _reduced);
      if (c != null) _blendMotion(c, stage, dt);
      return;
    }
    if (c == null) return;
    final yaw = Avatar3dView.yawAt(
      seconds: _time,
      dragYaw: _dragYaw,
      idleTurn: widget.idleTurn,
      reducedMotion: _reduced,
    );
    c.root.rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), yaw);
  }

  /// Approximate eye-line height of each generated character, in metres.
  double get _eyeY => _look.character == 'male' ? 1.71 : 1.54;

  /// The top of the tallest hairstyle (bun, afro): well above the eyes.
  double get _hairTop => _eyeY + 0.30;

  /// Feet (y = 0) to above the tallest hair, plus ~8% margin, so no
  /// hairstyle touches the frame (task 17).
  double get _fullBodyHeight => _hairTop * 1.08;
  double get _fullBodyCenterY => _hairTop / 2;

  Camera get _camera =>
      widget.stage?.camera ??
      (_Lighting.debugFace && widget.framing == Avatar3dFraming.fullBody
          ? PerspectiveCamera(
              position: vm.Vector3(-0.25, _eyeY, -0.75),
              target: vm.Vector3(0, _eyeY - 0.06, 0),
              fovRadiansY: 22 * math.pi / 180,
            )
          : switch (widget.framing) {
              // Level camera, head to feet with a small margin, so the figure fills
              // the card's height whichever body is shown.
              Avatar3dFraming.fullBody => PerspectiveCamera(
                position: vm.Vector3(0, _fullBodyCenterY, -4.6),
                target: vm.Vector3(0, _fullBodyCenterY, 0),
                fovRadiansY: 2 * math.atan(_fullBodyHeight / 2 / 4.6 / _zoom),
              ),
              Avatar3dFraming.bust => PerspectiveCamera(
                position: vm.Vector3(0, _eyeY + 0.02, -1.55),
                target: vm.Vector3(0, _eyeY - 0.07 + 0.07 * (1 - 1 / _zoom), 0),
                fovRadiansY: 2 * math.atan(math.tan(math.pi / 15) / _zoom),
              ),
            });

  Widget _fallback2d() {
    final custom = widget.fallback;
    if (custom != null) return custom;
    return AvatarStill(
      avatar: widget.avatar,
      framing: widget.framing == Avatar3dFraming.bust
          ? StillFraming.bust
          : StillFraming.full,
      breathe: true,
    );
  }

  /// A still render of the 3D character while the models load (a second or
  /// two on a mid-range phone), so the spot is never empty.
  Widget _loadingImage() {
    final custom = widget.loading;
    if (custom != null) return custom;
    return AvatarStill(
      avatar: widget.avatar,
      framing: widget.framing == Avatar3dFraming.bust
          ? StillFraming.bust
          : StillFraming.full,
      semantics: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget child;
    final scene = _scene;
    if (_error != null || scene == null) {
      // The still carries its own "Your character" semantics.
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: _fallback2d(),
      );
    } else if (_shown == null) {
      child = _loadingImage();
    } else {
      Widget view = SceneView(
        scene,
        warmUp: true,
        camera: _camera,
        maxFrameRate: widget.maxFrameRate,
        onTick: _tick,
        // Covers the engine's first shader load too.
        loadingBuilder: (context, _) => _loadingImage(),
        errorBuilder: (context, e, retry) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _error == null) setState(() => _fail(e, null));
          });
          return _fallback2d();
        },
      );
      if (widget.draggable) {
        view = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (_) => _zoomFrom = _zoom,
          onScaleUpdate: (d) {
            _dragYaw += d.focalPointDelta.dx * 0.012;
            if (d.pointerCount < 2) return;
            final zoom = (_zoomFrom * d.scale).clamp(1.0, _maxZoom);
            if (zoom != _zoom) setState(() => _zoom = zoom);
          },
          child: view,
        );
      }
      child = view;
    }
    return Semantics(
      label: 'Your character',
      image: true,
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: ExcludeSemantics(child: child),
      ),
    );
  }
}
