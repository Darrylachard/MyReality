import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint, kReleaseMode;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../Avatar/avatar_3d_view.dart';
import 'commute.dart';
import 'dream_poster.dart';
import 'home_scene.dart';

/// Timing of the takeout delivery, in seconds.
abstract final class DeliveryTimeline {
  /// Street: the car drives up and stops.
  static const street = 2.8;
  static const carDrive = 2.4;

  /// Room: the bag appears on the desk and the character turns to it.
  static const bagDrop = 0.35;
  static const turn = 0.6;
  static const total = 5.4;

  /// Which shot is on screen at [t] seconds into the delivery.
  static bool streetAt(double t) => t < street;

  /// Car progress 0..1 at [t] (ease-out: it slows to a stop).
  static double carAt(double t) {
    final x = (t / carDrive).clamp(0.0, 1.0);
    return 1 - math.pow(1 - x, 3).toDouble();
  }

  /// How far the character has turned toward the food, 0..1, at [t].
  static double turnAt(double t) {
    final inRoom = t - street;
    if (inRoom <= 0) return 0;
    final back = total - turn * 0.7;
    if (t >= back) return (1 - (t - back) / (turn * 0.7)).clamp(0.0, 1.0);
    return _smooth((inRoom - 0.15) / turn);
  }

  static double _smooth(double x) {
    final c = x.clamp(0.0, 1.0);
    return c * c * (3 - 2 * c);
  }
}

/// Timing of the moving-in moment after a move, in seconds.
abstract final class MoveInTimeline {
  /// The new room fades in from dark (drawn by HomeRoom over the view).
  static const reveal = 0.9;

  /// The character looks around the new place.
  static const lookStart = 0.9;
  static const lookEnd = 3.3;

  /// The moving boxes are unpacked (sink away) at the end.
  static const unpack = 3.3;
  static const total = 4.0;

  /// Dark veil over the view, 1..0, at [t].
  static double veilAt(double t) => 1 - DeliveryTimeline._smooth(t / reveal);

  /// Look-around turn in radians at [t]: left, right, back to front.
  static double lookAt(double t) {
    if (t <= lookStart || t >= lookEnd) return 0;
    final x = (t - lookStart) / (lookEnd - lookStart);
    return 0.7 * math.sin(x * 2 * math.pi) * math.sin(x * math.pi);
  }

  /// How far the boxes have sunk away, 0..1, at [t].
  static double unpackAt(double t) =>
      DeliveryTimeline._smooth((t - unpack) / (total - unpack - 0.2));
}

/// Timing of the heading-out moment (clock in), in seconds: grab the bag,
/// turn, walk out of the room, then the street shot for the commute clip.
abstract final class HeadingOutTimeline {
  static const grab = 0.35;
  static const turnStart = 0.2;
  static const turnEnd = 0.7;
  static const walkEnd = 2.0;

  static double total(CommuteClip c) => walkEnd + c.streetSeconds;

  /// Which shot is on screen at [t].
  static bool streetAt(double t) => t >= walkEnd;

  /// Bag scale 0..1 (it appears in hand).
  static double grabAt(double t) => DeliveryTimeline._smooth(t / grab);

  /// Turn from facing the camera to facing the way out, 0..1.
  static double turnAt(double t) =>
      DeliveryTimeline._smooth((t - turnStart) / (turnEnd - turnStart));

  /// Walk progress from the character's spot to the way out, 0..1.
  static double walkAt(double t) =>
      ((t - turnEnd) / (walkEnd - turnEnd)).clamp(0.0, 1.0);

  /// Progress along the street path, 0..1.
  static double streetWalkAt(double t, CommuteClip c) =>
      ((t - walkEnd) / c.streetSeconds).clamp(0.0, 1.0);
}

/// Timing of the coming-home moment (clock out), in seconds: walk in from
/// the way out with the bag, set it down, turn to the camera.
abstract final class ComingHomeTimeline {
  static const walkEnd = 1.5;
  static const setDown = 1.6;
  static const turnEnd = 2.1;
  static const total = 2.8;

  static double walkAt(double t) => (t / walkEnd).clamp(0.0, 1.0);

  /// Turn from facing the way in to facing the camera, 0..1.
  static double turnAt(double t) =>
      DeliveryTimeline._smooth((t - walkEnd) / (turnEnd - walkEnd));
}

/// Home's 3D set: the pre-rendered room (and street) as camera-matched
/// backdrops, with the character, the owned and fresh items, the TV screen
/// and the delivery car as real 3D in front of them.
class HomeStage extends Avatar3dStage {
  HomeStage(this.home, HomeDressing dressing, {String initialDream = ''})
    : _dressing = dressing,
      _dream = initialDream;

  final HomeScene home;
  HomeDressing _dressing;

  Scene? _scene;
  final _roomRoot = Node(name: 'home.room');
  final _streetRoot = Node(name: 'home.street');
  late final Node _backdrop;
  late final UnlitMaterial _backdropMaterial;
  late final Texture2D _roomImage;
  late final Texture2D _streetImage;
  EnvironmentMap? _roomLight;
  EnvironmentMap? _streetLight;
  Node? _tv;
  UnlitMaterial? _tvMaterial;
  String _dream;
  Node? _poster;
  int _posterVersion = 0;
  final _tvFrames = <Texture2D>[];
  Node? _car;
  Node? _shadow;
  Node? _carShadow;
  final _items = <HomePlacement, Node>{};
  final _loading = <HomePlacement>{};

  double _time = 0;
  double? _delivery;
  void Function()? _onDeliveryDone;
  double? _moveIn;
  void Function()? _onMoveInDone;
  final _boxes = <Node>[];
  Node? _mom;
  AnimationClip? _momIdle;
  bool? _momMoving;

  bool get movingIn => _moveIn != null;

  // Clock in / clock out.
  double? _out;
  double? _in;
  CommuteClip _clip = CommuteClip.walk;
  void Function()? _onOutDone;
  void Function()? _onInDone;
  Node? _bag;
  String? _bagAsset;
  bool _away = false;

  bool get headingOut => _out != null;
  bool get comingHome => _in != null;

  /// While clocked in the character is out: the room shows them away.
  bool get away => _away;
  set away(bool value) {
    if (value == _away) return;
    _away = value;
    notifyListeners();
  }

  /// Clocked in at home: the character stays in the room and works (at
  /// the desk once the set has a desk spot).
  bool get working => _working;
  bool _working = false;
  set working(bool value) {
    if (value == _working) return;
    _working = value;
    notifyListeners();
  }

  bool get delivering => _delivery != null;

  /// For tests and tools: true while the street shot is on screen.
  bool get showingStreet =>
      (_delivery != null && DeliveryTimeline.streetAt(_delivery!)) ||
      (_out != null && HeadingOutTimeline.streetAt(_out!));

  static const _backdropDistance = 40.0;

  @override
  Camera get camera {
    final c = showingStreet ? home.street.camera : home.room.camera;
    return PerspectiveCamera(
      position: c.position,
      target: c.target,
      fovRadiansY: c.fovYDegrees * vm.degrees2Radians,
      fovNear: 0.05,
      fovFar: 120,
    );
  }

  @override
  Future<void> attach(Scene scene) async {
    _scene = scene;
    final loaded = await Future.wait([
      Texture2D.fromAsset(home.room.backdrop),
      Texture2D.fromAsset(home.street.backdrop),
    ]);
    _roomImage = loaded[0];
    _streetImage = loaded[1];
    // Not display-referred: that draws over the 3D layer. The renders are
    // close to neutral, so the default tone curve barely changes them.
    _backdropMaterial = UnlitMaterial(colorTexture: _roomImage)
      ..baseColorTextureTransform = _unmirror;
    _backdrop = Node(
      name: 'home.backdrop',
      mesh: Mesh(PlaneGeometry(width: 1, depth: 1), _backdropMaterial),
    );
    _placeBackdrop(home.room.camera);
    scene.add(_backdrop);
    scene.add(_roomRoot);
    scene.add(_streetRoot..visible = false);
    if (_bag != null) scene.add(_bag!);
    // Light for the character and items; the default stays if it fails.
    unawaited(_loadLight());
    unawaited(_loadTv());
    unawaited(_loadPoster());
    unawaited(_loadShadows());
    if (home.momPosition != null) unawaited(_loadMom());
    _applyDressing();
    // A delivery asked for before the set was ready starts on the street.
    final d = _delivery;
    if (d != null) _setShot(street: DeliveryTimeline.streetAt(d));
  }

  /// Soft contact shadows under the character and the car (no real-time
  /// shadows: they halve the frame rate).
  Future<void> _loadShadows() async {
    try {
      final blob = await Texture2D.fromAsset('assets/avatar3d/shadow_blob.png');
      Node shadow(String name, double w, double d, double alpha) => Node(
        name: name,
        mesh: Mesh(
          PlaneGeometry(width: w, depth: d),
          UnlitMaterial(colorTexture: blob)
            ..alphaMode = AlphaMode.blend
            ..baseColorFactor = vm.Vector4(0, 0, 0, alpha),
        ),
      );
      _shadow = shadow('home.shadow', 0.9, 0.6, 0.5)
        ..position = home.avatarPosition + vm.Vector3(0, 0.004, 0);
      _roomRoot.add(_shadow!);
      _carShadow = shadow('home.car.shadow', 4.8, 2.3, 0.75);
      _streetRoot.add(_carShadow!);
    } catch (e) {
      debugPrint('HomeStage: no contact shadows. $e');
    }
  }

  /// Mom stands in the hall doorway at Mom's place: a background figure
  /// with an idle loop only (no dialogue, no rules).
  Future<void> _loadMom() async {
    try {
      final mom = await loadScene('assets/home3d/people/mom.glb');
      final at = home.momPosition!;
      final look = home.momLookAt ?? home.room.camera.position;
      final d = look - at;
      mom
        ..position = at
        ..rotation = vm.Quaternion.axisAngle(
          vm.Vector3(0, 1, 0),
          -math.atan2(-d.x, -d.z),
        );
      final idle = mom.findAnimationByName('idle');
      if (idle != null) _momIdle = mom.createAnimationClip(idle)..loop = true;
      _mom = mom;
      _roomRoot.add(mom);
    } catch (e) {
      debugPrint('HomeStage: Mom not shown. $e');
    }
  }

  Future<void> _loadLight() async {
    try {
      _roomLight = await EnvironmentMap.fromEquirectImageAsset(
        assetPath: home.room.environment,
      );
      _streetLight = await EnvironmentMap.fromEquirectImageAsset(
        assetPath: home.street.environment,
      );
      _scene?.environment = showingStreet ? _streetLight! : _roomLight!;
    } catch (e) {
      debugPrint('HomeStage: default light kept. $e');
    }
  }

  /// The dream on the wall (empty hides the poster).
  set dream(String value) {
    if (value == _dream) return;
    _dream = value;
    if (_scene != null) unawaited(_loadPoster());
  }

  Future<void> _loadPoster() async {
    final center = home.posterCenter;
    final version = ++_posterVersion;
    if (center == null || _dream.trim().isEmpty) {
      _poster?.visible = false;
      return;
    }
    try {
      final image = await paintDreamPoster(
        _dream.trim(),
        aspect: home.posterWidth / home.posterHeight,
      );
      final texture = await Texture2D.fromImage(image, opaque: true);
      image.dispose();
      if (version != _posterVersion) return; // a newer dream won
      final material = UnlitMaterial(colorTexture: texture)
        ..baseColorTextureTransform = _unmirror;
      final node =
          Node(
              name: 'home.poster',
              mesh: Mesh(
                PlaneGeometry(
                  width: home.posterWidth,
                  depth: home.posterHeight,
                ),
                material,
              ),
            )
            ..rotation = _facing(vm.Vector3(0, 0, 1))
            ..position = center;
      if (_poster != null) _roomRoot.remove(_poster!);
      _poster = node;
      _roomRoot.add(node);
    } catch (e) {
      debugPrint('HomeStage: dream poster unavailable. $e');
    }
  }

  Future<void> _loadTv() async {
    try {
      for (var i = 0; i < 3; i++) {
        _tvFrames.add(
          await Texture2D.fromAsset('assets/home3d/tv/tv_reelnest_$i.jpg'),
        );
      }
      _tvMaterial = UnlitMaterial(colorTexture: _tvFrames.first)
        ..baseColorTextureTransform = _unmirror;
      _tv = Node(
        name: 'home.tv',
        mesh: Mesh(
          PlaneGeometry(width: home.tvWidth, depth: home.tvHeight),
          _tvMaterial!,
        ),
      );
      // The screen faces the room camera, which looks along +Z.
      _tv!
        ..rotation = _facing(vm.Vector3(0, 0, 1))
        ..position = home.tvCenter - vm.Vector3(0, 0, 0.004)
        ..visible = _dressing.tvOn;
      _roomRoot.add(_tv!);
    } catch (e) {
      debugPrint('HomeStage: TV screen unavailable. $e');
    }
  }

  /// A plane exactly filling [c]'s (square) view, far behind everything.
  void _placeBackdrop(HomeCamera c) {
    final f = (c.target - c.position).normalized();
    final size =
        2 *
        _backdropDistance *
        math.tan(c.fovYDegrees * vm.degrees2Radians / 2);
    _backdrop
      ..position = c.position + f * _backdropDistance
      ..rotation = _facing(f)
      ..scale = vm.Vector3(size, 1, size);
  }

  /// Turns a PlaneGeometry (face +Y, texture v along +Z) to face a camera
  /// looking along [forward], texture top up.
  static vm.Quaternion _facing(vm.Vector3 forward) {
    final f = forward.normalized();
    final r = f.cross(vm.Vector3(0, 1, 0)).normalized();
    final u = r.cross(f).normalized();
    return vm.Quaternion.fromRotation(vm.Matrix3.columns(r, -f, -u));
  }

  /// flutter_scene's space is mirrored (left-handed), so an upright plane
  /// shows its texture flipped left-right; flip U back.
  static TextureTransform get _unmirror =>
      TextureTransform(scale: vm.Vector2(-1, 1), offset: vm.Vector2(1, 0));

  /// Updates what the room shows (purchases, subscriptions, fresh food).
  set dressing(HomeDressing value) {
    _dressing = value;
    if (_scene != null) _applyDressing();
  }

  void _applyDressing() {
    final wanted = _dressing.items.toSet();
    for (final p in _items.keys.toList()) {
      if (!wanted.contains(p)) _roomRoot.remove(_items.remove(p)!);
    }
    for (final p in wanted) {
      if (_items.containsKey(p) || _loading.contains(p)) continue;
      unawaited(_loadItem(p));
    }
    _tv?.visible = _dressing.tvOn;
  }

  Future<void> _loadItem(HomePlacement p) async {
    final slot = home.slots[p.slot];
    if (slot == null) return;
    _loading.add(p);
    try {
      final node = await loadScene(
        p.item.contains('/')
            ? 'assets/home3d/${p.item}.glb'
            : 'assets/home3d/items/${p.item}.glb',
      );
      _loading.remove(p);
      if (!_dressing.items.contains(p) || _items.containsKey(p)) return;
      node
        ..position = slot.position.clone()
        ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), slot.yaw);
      _items[p] = node;
      _roomRoot.add(node);
    } catch (e) {
      _loading.remove(p);
      // One missing item never takes the room down.
      debugPrint('HomeStage: ${p.item} not shown. $e');
    }
  }

  /// Plays the takeout delivery (street, then the bag on the desk). Call
  /// only when motion is allowed; reduced motion just shows the bag.
  Future<void> playDelivery({void Function()? onDone}) async {
    _onDeliveryDone = onDone;
    try {
      _car ??= await loadScene('assets/home3d/items/car.glb');
      if (!_streetRoot.children.contains(_car)) _streetRoot.add(_car!);
    } catch (e) {
      debugPrint('HomeStage: no car, delivery skipped. $e');
      _finishDelivery();
      return;
    }
    _delivery = 0;
    _setShot(street: true);
  }

  void skipDelivery() {
    if (_delivery != null) _finishDelivery();
  }

  void _finishDelivery() {
    _delivery = null;
    _setShot(street: false);
    final done = _onDeliveryDone;
    _onDeliveryDone = null;
    done?.call();
  }

  /// Plays the moving-in moment (boxes by the character, a look around the
  /// new room, the boxes unpacked). Call only when motion is allowed.
  Future<void> playMoveIn({void Function()? onDone}) async {
    _onMoveInDone = onDone;
    _moveIn = 0;
    final toCam = home.room.camera.position - home.avatarPosition
      ..y = 0
      ..normalize();
    final side = vm.Vector3(-toCam.z, 0, toCam.x);
    final base = home.avatarPosition;
    final spots = [
      (base + side * 0.62 - toCam * 0.35, 0.3),
      (base - side * 0.6 - toCam * 0.2, -0.4),
      (base + side * 0.62 - toCam * 0.35 + vm.Vector3(0, 0.36, 0), 0.9),
    ];
    try {
      for (final (at, yaw) in spots) {
        final box = await loadScene('assets/home3d/items/moving_box.glb');
        if (_moveIn == null) return;
        box
          ..position = at
          ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), yaw);
        _boxes.add(box);
        _roomRoot.add(box);
      }
    } catch (e) {
      // No boxes: the look-around still plays.
      debugPrint('HomeStage: no moving boxes. $e');
    }
    notifyListeners();
  }

  void skipMoveIn() {
    if (_moveIn != null) _finishMoveIn();
  }

  void _finishMoveIn() {
    _moveIn = null;
    for (final b in _boxes) {
      _roomRoot.remove(b);
    }
    _boxes.clear();
    final done = _onMoveInDone;
    _onMoveInDone = null;
    notifyListeners();
    done?.call();
  }

  /// Where the character leaves the room: the home's door if the set has
  /// one, else out of frame to the camera's right.
  vm.Vector3 get _exit {
    final door = home.door;
    if (door != null) return door;
    final c = home.room.camera;
    final f = (c.target - c.position)
      ..y = 0
      ..normalize();
    // flutter_scene's space is mirrored, so up × forward is screen-right.
    final right = vm.Vector3(0, 1, 0).cross(f)..normalize();
    return home.avatarPosition + right * 2.0 - f * 0.3;
  }

  /// The street path: along the road, on the near side of the stopped car.
  (vm.Vector3, vm.Vector3) get _streetPath {
    final along = (home.carTo - home.carFrom)
      ..y = 0
      ..normalize();
    final toCam = (home.street.camera.position - home.carTo)
      ..y = 0
      ..normalize();
    final mid = home.carTo + toCam * 2.2;
    final half = along * (_clip.streetMetres / 2);
    return (mid - half, mid + half);
  }

  Future<void> _loadBag(String asset) async {
    if (_bagAsset == asset && _bag != null) return;
    try {
      final bag = await loadScene('assets/home3d/$asset.glb');
      if (_bag != null) _scene?.remove(_bag!);
      _bag = bag..visible = false;
      _bagAsset = asset;
      _scene?.add(bag);
      debugPrint('HomeStage: commute bag $asset ready.');
    } catch (e) {
      debugPrint('HomeStage: no bag for the commute. $e');
    }
  }

  /// Loads the bag ahead of time so it's in hand from the first frame.
  void preloadBag(String asset) => unawaited(_loadBag(asset));

  /// Plays heading out (grab the bag, walk out, the street). Call only
  /// when motion is allowed; afterwards the room shows the character away.
  Future<void> playHeadingOut({
    CommuteClip clip = CommuteClip.walk,
    String bag = 'items/gym_bag',
    void Function()? onDone,
  }) async {
    _clip = clip;
    _onOutDone = onDone;
    _in = null;
    _out = 0;
    notifyListeners();
    await _loadBag(bag);
  }

  void skipHeadingOut() {
    if (_out != null) _finishHeadingOut();
  }

  void _finishHeadingOut() {
    _out = null;
    _away = true;
    _bag?.visible = false;
    _setShot(street: false);
    final done = _onOutDone;
    _onOutDone = null;
    notifyListeners();
    done?.call();
  }

  /// Plays coming home (walk in with the bag, set it down, face the
  /// camera). Call only when motion is allowed.
  Future<void> playComingHome({
    String bag = 'items/gym_bag',
    void Function()? onDone,
  }) async {
    _onInDone = onDone;
    _out = null;
    _away = false;
    _in = 0;
    notifyListeners();
    await _loadBag(bag);
  }

  void skipComingHome() {
    if (_in != null) _finishComingHome();
  }

  void _finishComingHome() {
    _in = null;
    _bag?.visible = false;
    final done = _onInDone;
    _onInDone = null;
    notifyListeners();
    done?.call();
  }

  void _setShot({required bool street}) {
    if (_scene == null) return;
    _streetRoot.visible = street;
    _roomRoot.visible = !street;
    _backdropMaterial.baseColorTexture = street ? _streetImage : _roomImage;
    _placeBackdrop(street ? home.street.camera : home.room.camera);
    final light = street ? _streetLight : _roomLight;
    if (light != null) _scene!.environment = light;
    notifyListeners();
  }

  @override
  void tick(double dt, Node? character, {required bool reducedMotion}) {
    _time += dt;
    if (_tvFrames.length == 3 && _tvMaterial != null) {
      final frame = _tvFrames[(_time / 4).floor() % 3];
      if (!identical(_tvMaterial!.baseColorTexture, frame)) {
        _tvMaterial!.baseColorTexture = frame;
      }
    }
    final idle = _momIdle;
    if (idle != null && _momMoving != !reducedMotion) {
      _momMoving = !reducedMotion;
      if (reducedMotion) {
        idle
          ..seek(0)
          ..pause();
      } else {
        idle.play();
      }
    }
    var look = 0.0;
    final m = _moveIn;
    if (m != null) {
      final next = m + dt;
      _moveIn = next;
      if (next >= MoveInTimeline.total) {
        _finishMoveIn();
      } else {
        look = MoveInTimeline.lookAt(next);
        final sink = MoveInTimeline.unpackAt(next);
        for (final b in _boxes) {
          b.scale = vm.Vector3.all(1 - sink);
        }
      }
    }
    var turn = 0.0;
    final d = _delivery;
    if (d != null) {
      final next = d + dt;
      final wasStreet = DeliveryTimeline.streetAt(d);
      _delivery = next;
      if (next >= DeliveryTimeline.total) {
        _finishDelivery();
      } else {
        if (wasStreet && !DeliveryTimeline.streetAt(next)) {
          _setShot(street: false);
        }
        final car = _car;
        if (car != null) {
          car.position =
              home.carFrom +
              (home.carTo - home.carFrom) * DeliveryTimeline.carAt(next);
          _carShadow?.position = car.position + vm.Vector3(0, 0.01, 0);
        }
        _dropBag(next);
        turn = DeliveryTimeline.turnAt(next);
      }
    }
    // A long frame (an item loading) never skips the clock moments.
    final step = math.min(dt, 0.1);
    final o = _out;
    if (o != null) {
      final next = o + step;
      _out = next;
      if (next >= HeadingOutTimeline.total(_clip)) {
        _finishHeadingOut();
      } else if (!HeadingOutTimeline.streetAt(o) &&
          HeadingOutTimeline.streetAt(next)) {
        _setShot(street: true);
      }
    }
    final i = _in;
    if (i != null) {
      final next = i + step;
      _in = next;
      if (next >= ComingHomeTimeline.total) _finishComingHome();
    }
    if (character == null) return;
    final face = _yawToward(home.avatarLookAt);
    final food = home.slots['takeout'];
    final toFood = food == null ? face : _yawToward(food.position);
    final sway = reducedMotion
        ? 0.0
        : 0.12 * math.sin(_time * 2 * math.pi / 12);
    var position = home.avatarPosition.clone();
    var yaw = _lerpAngle(face + sway * (1 - turn) + look, toFood, turn);
    var visible = !showingStreet && !_away;
    var bag = 0.0;
    var walking = false;
    final out = _out, back = _in;
    if (out != null) {
      visible = true;
      bag = HeadingOutTimeline.grabAt(out);
      if (!HeadingOutTimeline.streetAt(out)) {
        final w = HeadingOutTimeline.walkAt(out);
        position = home.avatarPosition + (_exit - home.avatarPosition) * w;
        yaw = _lerpAngle(
          face,
          _yawToward(_exit),
          HeadingOutTimeline.turnAt(out),
        );
        walking = w > 0 && w < 1;
      } else {
        final (from, to) = _streetPath;
        position =
            from + (to - from) * HeadingOutTimeline.streetWalkAt(out, _clip);
        yaw = _yawAlong(to - from);
        walking = true;
      }
    } else if (back != null) {
      visible = true;
      final w = ComingHomeTimeline.walkAt(back);
      position = _exit + (home.avatarPosition - _exit) * w;
      yaw = _lerpAngle(
        _yawAlong(home.avatarPosition - _exit),
        face,
        ComingHomeTimeline.turnAt(back),
      );
      bag = back < ComingHomeTimeline.setDown ? 1 : 0;
      walking = w < 1;
    }
    if (walking) {
      // No walk clip: a light step bob and sway while gliding.
      final step = _time * 2 * math.pi * 1.8;
      position.y += 0.035 * math.sin(step).abs();
      yaw += 0.06 * math.sin(step);
    }
    character.visible = visible;
    character.position = position;
    // Node rotations turn the other way in flutter_scene's mirrored space
    // (as with the slot yaws from Blender), so the computed yaw is negated.
    character.rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), -yaw);
    _shadow
      ?..visible = visible && !showingStreet
      ..position = vm.Vector3(
        position.x,
        home.avatarPosition.y + 0.004,
        position.z,
      );
    final b = _bag;
    if (b != null) {
      b.visible = visible && bag > 0;
      if (b.visible) {
        // Carried at hip height, on the side the camera sees.
        var side = vm.Vector3(math.cos(yaw), 0, -math.sin(yaw));
        final cam = (showingStreet ? home.street : home.room).camera.position;
        if ((position + side - cam).length > (position - side - cam).length) {
          side = -side;
        }
        b
          ..position =
              vm.Vector3(position.x, position.y + 0.55, position.z) +
              side * 0.28
          ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), -yaw)
          ..scale = vm.Vector3.all(0.62 * bag);
      }
    }
  }

  /// Yaw that turns the character (facing -Z) along [d].
  static double _yawAlong(vm.Vector3 d) => math.atan2(-d.x, -d.z);

  /// The bag drops a few centimetres onto the desk as the room shot opens.
  void _dropBag(double t) {
    for (final e in _items.entries) {
      if (e.key.item != 'takeout_bag') continue;
      final slot = home.slots[e.key.slot]!;
      final k = ((t - DeliveryTimeline.street) / DeliveryTimeline.bagDrop)
          .clamp(0.0, 1.0);
      e.value
        ..visible = t >= DeliveryTimeline.street
        ..position = slot.position + vm.Vector3(0, 0.12 * (1 - k) * (1 - k), 0);
    }
  }

  /// Yaw that turns the character (facing -Z) toward [target].
  double _yawToward(vm.Vector3 target) {
    final d = target - home.avatarPosition;
    return math.atan2(-d.x, -d.z);
  }

  static double _lerpAngle(double a, double b, double t) {
    var delta = (b - a) % (2 * math.pi);
    if (delta > math.pi) delta -= 2 * math.pi;
    if (delta < -math.pi) delta += 2 * math.pi;
    return a + delta * t;
  }

  /// Debug only: logs once what the stage holds (for memory notes).
  void debugDescribe() {
    if (kReleaseMode) return;
    debugPrint(
      'HomeStage ${home.id}: ${_items.length} items, tv ${_tv != null}, '
      'car ${_car != null}, mom ${_mom != null}',
    );
  }
}
