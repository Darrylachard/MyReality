import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show kDebugMode, ValueNotifier, debugPrint, kReleaseMode;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../Avatar/avatar_3d_view.dart';
import '../prototype/places.dart';
import 'commute.dart';
import 'dream_poster.dart';
import 'home_scene.dart';
import 'place_scene.dart';
import 'trip.dart';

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

/// Home's 3D set: the pre-rendered room (and street) as camera-matched
/// backdrops, with the character, the owned and fresh items, the TV screen
/// and the delivery car as real 3D in front of them.
class HomeStage extends Avatar3dStage {
  HomeStage(
    this.home,
    HomeDressing dressing, {
    String initialDream = '',
    this.momSkin,
  }) : _dressing = dressing,
       _dream = initialDream;

  /// The user's skin tone (light, tan, brown, deep): Mom wears the matching
  /// skin so she looks related (task 17). Deep or null keeps her own
  /// (middle-aged, dark-skinned) texture.
  final String? momSkin;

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
  final _carWheels = <Node>[];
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

  // Clock in / clock out: the trip playing now.
  TripPlan? _trip;
  double _tripT = 0;
  bool _tripOut = true;
  TripShot _shot = TripShot.room;
  void Function()? _onTripDone;
  Node? _bag;
  String? _bagAsset;
  bool _away = false;
  final _placeRoot = Node(name: 'home.place');
  PlaceScene? _place;
  final _placeImages = <Place, Texture2D>{};
  final _placeLights = <Place, EnvironmentMap>{};
  Texture2D? _roomOpenImage;
  final _vehicles = <String, Node>{};
  Node? _busDoorA, _busDoorB, _busBody;
  vm.Vector3? _busDoorA0, _busDoorB0, _busBody0;
  final _busWheels = <Node>[];
  final _bikeWheels = <Node>[];
  Node? _bikeCrank, _bikePedalL, _bikePedalR, _bikeSeat;
  vm.Vector3? _pedalL0, _pedalR0, _crank0;
  Node? _busShadow;
  CharacterMotion _motion = CharacterMotion.idle;
  double _motionSpeed = 0;
  String _body = 'female';
  Motions? _motions;
  double _ridePhase = 0;

  /// How dark the view is during a trip's cuts (0..1); HomeRoom draws it.
  final tripVeil = ValueNotifier<double>(0);

  // Working at home: walking to the desk, or back.
  TripPlan? _deskTrip;
  double _deskT = 0;
  bool _seated = false;

  bool get headingOut => _trip != null && _tripOut;
  bool get comingHome => _trip != null && !_tripOut;

  /// The trip playing now (tests and tools).
  TripPlan? get trip => _trip;

  /// True while the arrival caption should show ("Made it. Let’s work.").
  bool get arriving => _trip?.captionAt(_tripT) ?? false;
  bool _arriving = false;

  @override
  CharacterMotion get motion => _motion;

  @override
  double get motionSpeed => _motionSpeed;

  @override
  void didAnimate({
    required String body,
    required Motions? motions,
    required double ridePhase,
  }) {
    _ridePhase = ridePhase;
    if (body != _body || !identical(motions, _motions)) {
      _body = body;
      _motions = motions;
      _placeSaddle();
    }
  }

  /// The saddle at this rider's height (the bike is shared by both bodies).
  void _placeSaddle() {
    final seat = _bikeSeat;
    final m = _motions;
    if (seat == null || m == null) return;
    seat.position = vm.Vector3(0, m.saddle - 0.82, 0);
  }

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
  bool _reducedMotion = false;
  set working(bool value) {
    if (value == _working) return;
    _working = value;
    final desk = home.desk;
    if (desk != null) {
      if (!_attachedOnce || _reducedMotion) {
        // Not on screen yet or no motion: simply seated (or standing).
        _deskTrip = null;
        _seated = value;
      } else if (value && !_seated) {
        _deskTrip = TripPlan.toDesk(home);
        _deskT = 0;
      } else if (!value && _seated) {
        _deskTrip = TripPlan.fromDesk(home);
        _deskT = 0;
        _seated = false;
      }
    }
    notifyListeners();
  }

  bool _attachedOnce = false;

  bool get delivering => _delivery != null;

  /// For tests and tools: true while the street shot is on screen.
  bool get showingStreet =>
      (_delivery != null && DeliveryTimeline.streetAt(_delivery!)) ||
      (_trip != null && _shot == TripShot.street);

  /// For tests and tools: the shot on screen.
  TripShot get shot =>
      _delivery != null && DeliveryTimeline.streetAt(_delivery!)
      ? TripShot.street
      : _shot;

  static const _backdropDistance = 40.0;

  /// Debug builds only: `--dart-define=MR_TRIP_SPEED=0.25` slows the clock
  /// moments so screenshots can catch single frames.
  static double get _debugTripSpeed {
    if (kReleaseMode) return 1;
    const v = String.fromEnvironment('MR_TRIP_SPEED');
    return double.tryParse(v) ?? 1;
  }

  @override
  Camera get camera {
    final c = switch (shot) {
      TripShot.street => home.street.camera,
      TripShot.place => _place?.set.camera ?? home.room.camera,
      TripShot.room => home.room.camera,
    };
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
    scene.add(_placeRoot..visible = false);
    // The bag may have loaded (and been added) while the backdrops loaded.
    if (_bag case final b? when b.parent == null) scene.add(b);
    _attachedOnce = true;
    final open = home.door?.openBackdrop;
    if (open != null) {
      unawaited(
        Texture2D.fromAsset(open)
            .then((t) => _roomOpenImage = t)
            .catchError((Object e) {
              debugPrint('HomeStage: no open-door still. $e');
              return Texture2D.fromAsset(home.room.backdrop);
            }),
      );
    }
    // Light for the character and items; the default stays if it fails.
    unawaited(_loadLight());
    unawaited(_loadTv());
    unawaited(_loadPoster());
    unawaited(_loadShadows());
    unawaited(_loadOccluders());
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
      final blob = _blob = await Texture2D.fromAsset(
        'assets/avatar3d/shadow_blob.png',
      );
      for (final e in _items.entries) {
        _addContactShadow(e.value, home.slots[e.key.slot]);
      }
      Node shadow(String name, double w, double d, double alpha) => Node(
        name: name,
        mesh: Mesh(
          PlaneGeometry(width: w, depth: d),
          UnlitMaterial(colorTexture: blob)
            ..alphaMode = AlphaMode.blend
            ..baseColorFactor = vm.Vector4(0, 0, 0, alpha),
        ),
      );
      // Darker and tighter than before so the feet read as standing on
      // the floor rather than pasted on.
      _shadow = shadow('home.shadow', 0.75, 0.5, 0.62)
        ..position = home.avatarPosition + vm.Vector3(0, 0.006, 0);
      _scene?.add(_shadow!);
      _carShadow = shadow('home.car.shadow', 4.8, 2.3, 0.75);
      _streetRoot.add(_carShadow!);
      _busShadow = shadow('home.bus.shadow', 13.2, 3.4, 0.8)..visible = false;
      _streetRoot.add(_busShadow!);
    } catch (e) {
      debugPrint('HomeStage: no contact shadows. $e');
    }
  }

  Texture2D? _blob;

  /// A soft shadow under a prop standing on the floor, so it sits on the
  /// floor instead of hovering over it. Props on desks and shelves get none.
  void _addContactShadow(Node node, HomeSlot? slot) {
    final blob = _blob;
    if (blob == null || slot == null || slot.position.y > 0.01) return;
    if (node.getChildByName('prop.shadow') != null) return;
    node.add(
      Node(
        name: 'prop.shadow',
        mesh: Mesh(
          PlaneGeometry(width: 0.7, depth: 0.5),
          UnlitMaterial(colorTexture: blob)
            ..alphaMode = AlphaMode.blend
            ..baseColorFactor = vm.Vector4(0, 0, 0, 0.45),
        ),
      )..position = vm.Vector3(0, 0.005, 0),
    );
  }

  /// Cut-outs of the room still in front of the character (a chair back).
  Future<void> _loadOccluders() async {
    final c = home.room.camera;
    final f = (c.target - c.position).normalized();
    // Screen right is -(f x up) in flutter_scene's mirrored space.
    final right = vm.Vector3(0, 1, 0).cross(f).normalized();
    final up = f.cross(right).normalized();
    for (final o in home.occluders) {
      try {
        final size =
            2 * o.depth * math.tan(c.fovYDegrees * vm.degrees2Radians / 2);
        final [left, top, width, height] = o.rect;
        final node =
            Node(
                name: 'home.occluder',
                mesh: Mesh(
                  PlaneGeometry(width: size * width, depth: size * height),
                  UnlitMaterial(
                      colorTexture: await Texture2D.fromAsset(o.image),
                    )
                    ..baseColorTextureTransform = _unmirror
                    ..alphaMode = AlphaMode.mask,
                ),
              )
              ..rotation = _facing(f)
              ..position =
                  c.position +
                  f * o.depth +
                  right * ((left + width / 2 - 0.5) * size) +
                  up * ((0.5 - top - height / 2) * size);
        _roomRoot.add(node);
      } catch (e) {
        debugPrint('HomeStage: no ${o.image}. $e');
      }
    }
  }

  /// Same body layout as the female character, so her skin textures fit.
  /// Any failure keeps Mom's own skin.
  Future<void> _matchMomSkin(Node mom) async {
    final tone = momSkin;
    if (tone == null || tone == 'deep') return;
    try {
      final skin = await Texture2D.fromAsset(
        'assets/avatar3d/female/skin_$tone.jpg',
      );
      void visit(Node n) {
        if (n.name == 'mom.body' && n.mesh != null) {
          for (final p in n.mesh!.primitives) {
            final m = p.material;
            if (m is PhysicallyBasedMaterial) m.baseColorTexture = skin;
          }
        }
        n.children.forEach(visit);
      }

      visit(mom);
    } catch (e) {
      debugPrint('HomeStage: Mom keeps her own skin. $e');
    }
  }

  /// Mom stands between the desk and the TV at Mom's place: a background figure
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
          -TripTrack.yawAlong(d),
        );
      final idle = mom.findAnimationByName('idle');
      if (idle != null) _momIdle = mom.createAnimationClip(idle)..loop = true;
      await _matchMomSkin(mom);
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
      _addContactShadow(node, slot);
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
      if (_car == null) {
        final car = _car = await loadScene('assets/home3d/items/car.glb');
        _carWheels.addAll([
          for (final n in ['fl', 'fr', 'rl', 'rr'])
            ?car.getChildByName('car_wheel_$n'),
        ]);
      }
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

  /// Loads a vehicle (bus, bike, bus stop) once, into the street set.
  Future<Node?> _vehicle(String asset) async {
    final have = _vehicles[asset];
    if (have != null) return have;
    try {
      final node = await loadScene('assets/home3d/$asset.glb');
      node.visible = false;
      _vehicles[asset] = node;
      _streetRoot.add(node);
      if (asset == 'vehicles/bus') {
        _busDoorA = node.getChildByName('bus_door_a');
        _busDoorB = node.getChildByName('bus_door_b');
        _busBody = node.getChildByName('bus_body');
        _busDoorA0 = _busDoorA?.position.clone();
        _busDoorB0 = _busDoorB?.position.clone();
        _busBody0 = _busBody?.position.clone();
        _busWheels
          ..clear()
          ..addAll([
            for (final n in ['fl', 'fr', 'rl', 'rr'])
              ?node.getChildByName('bus_wheel_$n'),
          ]);
      } else if (asset == 'vehicles/bike') {
        _bikeWheels
          ..clear()
          ..addAll([
            ?node.getChildByName('bike_wheel_f'),
            ?node.getChildByName('bike_wheel_r'),
          ]);
        _bikeCrank = node.getChildByName('bike_crank');
        _bikePedalL = node.getChildByName('bike_pedal_l');
        _bikePedalR = node.getChildByName('bike_pedal_r');
        _bikeSeat = node.getChildByName('bike_seat');
        _crank0 = _bikeCrank?.position.clone();
        _pedalL0 = _bikePedalL?.position.clone();
        _pedalR0 = _bikePedalR?.position.clone();
        _placeSaddle();
      }
      return node;
    } catch (e) {
      debugPrint('HomeStage: no $asset. $e');
      return null;
    }
  }

  Future<PlaceScene?> _loadPlace(Place place) async {
    final load = PlaceScene.load(place);
    if (load == null) return null;
    try {
      final scene = await load;
      _placeImages[place] ??= await Texture2D.fromAsset(scene.set.backdrop);
      if (!_placeLights.containsKey(place)) {
        try {
          _placeLights[place] = await EnvironmentMap.fromEquirectImageAsset(
            assetPath: scene.set.environment,
          );
        } catch (e) {
          debugPrint('HomeStage: default light at ${place.name}. $e');
        }
      }
      return scene;
    } catch (e) {
      debugPrint('HomeStage: no arrival shot for ${place.name}. $e');
      return null;
    }
  }

  /// Loads what the next trip needs (bag, vehicle, stop, the place's
  /// backdrop and light) while the clock-in card is showing, so the first
  /// trip doesn't stutter.
  Future<void> preloadTrip({
    CommuteClip clip = CommuteClip.walk,
    String bag = 'items/gym_bag',
    Place? place,
  }) async {
    await Future.wait([
      _loadBag(bag),
      if (clip.vehicle != null) _vehicle(clip.vehicle!),
      if (clip.mode == CommuteMode.bus) _vehicle('vehicles/bus_stop'),
      if (place != null) _loadPlace(place),
    ]);
    _warmUp();
  }

  /// Frames left in the warm-up (session 14).
  int _warming = 0;

  /// Draws the street set (bus, bike, stop, shadows) once, shrunk to far
  /// below a pixel in front of the room camera, so the GPU prepares it while
  /// the clock-in card shows. Without this the first street frame stalled
  /// 0.8-1.4 s on the emulator, holding the dip to dark.
  void _warmUp() {
    if (_scene == null || _trip != null || _warming > 0) return;
    final cam = home.room.camera;
    final ahead = cam.position + (cam.target - cam.position).normalized() * 0.6;
    _streetRoot
      ..localTransform = (vm.Matrix4.translation(ahead)
        ..scaleByDouble(1e-5, 1e-5, 1e-5, 1))
      ..visible = true;
    // Vehicles wait hidden until their trip: show each for the warm-up.
    for (final n in _streetRoot.children) {
      _warmHidden[n] = n.visible;
      n.visible = true;
    }
    // The backdrops the trip cuts to, sampled once by a speck of a plane.
    for (final image in [_streetImage, ..._placeImages.values]) {
      final speck =
          Node(
              name: 'home.warm',
              mesh: Mesh(
                PlaneGeometry(width: 1, depth: 1),
                UnlitMaterial(colorTexture: image),
              ),
            )
            ..localTransform = (vm.Matrix4.translation(ahead)
              ..scaleByDouble(1e-4, 1e-4, 1e-4, 1));
      _warmSpecks.add(speck);
      _scene!.add(speck);
    }
    _warming = 3;
  }

  final _warmSpecks = <Node>[];
  final _warmHidden = <Node, bool>{};

  void _endWarmUp() {
    _warming = 0;
    for (final n in _warmSpecks) {
      _scene?.remove(n);
    }
    _warmSpecks.clear();
    _warmHidden.forEach((n, was) => n.visible = was);
    _warmHidden.clear();
    _streetRoot
      ..localTransform = vm.Matrix4.identity()
      ..visible = _shot == TripShot.street;
  }

  /// Plays heading out: grab the bag, out through the front door, the
  /// street (walk, bus or bike), then arriving at [place]. Call only when
  /// motion is allowed; afterwards the room shows the character away.
  Future<void> playHeadingOut({
    CommuteClip clip = CommuteClip.walk,
    String bag = 'items/gym_bag',
    Place place = Place.gym,
    void Function()? onDone,
  }) async {
    _onTripDone = onDone;
    _tripOut = true;
    await Future.wait([
      _loadBag(bag),
      if (clip.vehicle != null) _vehicle(clip.vehicle!),
      if (clip.mode == CommuteMode.bus) _vehicle('vehicles/bus_stop'),
    ]);
    _place = await _loadPlace(place);
    _startTrip(
      TripPlan.headingOut(
        home: home,
        clip: clip,
        place: _place,
        board: _motions?.rootPaths[CharacterMotion.board],
        mount: _motions?.rootPaths[CharacterMotion.mount],
      ),
    );
  }

  /// Plays coming home: the street, in through the door with the bag, set
  /// it down. Call only when motion is allowed.
  Future<void> playComingHome({
    CommuteClip clip = CommuteClip.walk,
    String bag = 'items/gym_bag',
    void Function()? onDone,
  }) async {
    _onTripDone = onDone;
    _tripOut = false;
    _away = false;
    await Future.wait([
      _loadBag(bag),
      if (clip.vehicle != null) _vehicle(clip.vehicle!),
      if (clip.mode == CommuteMode.bus) _vehicle('vehicles/bus_stop'),
    ]);
    _startTrip(
      TripPlan.comingHome(
        home: home,
        clip: clip,
        dismount: _motions?.rootPaths[CharacterMotion.dismount],
      ),
    );
  }

  void _startTrip(TripPlan plan) {
    _trip = plan;
    _tripT = 0;
    _deskTrip = null;
    _seated = false;
    final route = home.route;
    final stop = _vehicles['vehicles/bus_stop'];
    if (stop != null && route != null) {
      // The shelter stands just behind the waiting spot, open to the road.
      final toRoad = route.bus.z > route.stop.z ? 1.0 : -1.0;
      stop
        ..position = route.stop + vm.Vector3(-0.6, 0, -toRoad * 0.7)
        ..rotation = vm.Quaternion.axisAngle(
          vm.Vector3(0, 1, 0),
          toRoad > 0 ? math.pi : 0,
        )
        ..visible = plan.mode == CommuteMode.bus;
    }
    _showShot(plan.shotAt(0));
    notifyListeners();
  }

  void skipHeadingOut() {
    if (headingOut) _finishTrip();
  }

  void skipComingHome() {
    if (comingHome) _finishTrip();
  }

  void _finishTrip() {
    final out = _tripOut;
    _trip = null;
    tripVeil.value = 0;
    _away = out;
    _arriving = false;
    _bag?.visible = false;
    for (final v in _vehicles.values) {
      v.visible = false;
    }
    _busShadow?.visible = false;
    _showShot(TripShot.room);
    final done = _onTripDone;
    _onTripDone = null;
    notifyListeners();
    done?.call();
  }

  void _setShot({required bool street}) =>
      _showShot(street ? TripShot.street : TripShot.room);

  void _showShot(TripShot shot) {
    _shot = shot;
    if (_warming > 0) _endWarmUp();
    if (_scene == null) return;
    _streetRoot.visible = shot == TripShot.street;
    _roomRoot.visible = shot == TripShot.room;
    _placeRoot.visible = shot == TripShot.place;
    final place = _place;
    final (image, cam, light) = switch (shot) {
      TripShot.street => (_streetImage, home.street.camera, _streetLight),
      TripShot.place when place != null => (
        _placeImages[place.place] ?? _roomImage,
        place.set.camera,
        _placeLights[place.place] ?? _streetLight,
      ),
      _ => (_roomImage, home.room.camera, _roomLight),
    };
    _backdropMaterial.baseColorTexture = image;
    _doorShownOpen = false;
    _placeBackdrop(cam);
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
          // Wheels roll with the distance (radius 0.31 m).
          for (final w in _carWheels) {
            w.rotation = vm.Quaternion.axisAngle(
              vm.Vector3(0, 0, 1),
              -car.position.x / 0.31,
            );
          }
        }
        _dropBag(next);
        turn = DeliveryTimeline.turnAt(next);
      }
    }
    if (_warming > 0 && --_warming == 0) _endWarmUp();
    // A long frame (an item loading) never skips the clock moments.
    final step = math.min(dt, 0.1);
    _reducedMotion = reducedMotion;
    final trip = _trip;
    TripPose? pose;
    var carry = false;
    if (trip != null) {
      if (kDebugMode && dt > 0.07) {
        debugPrint(
          'HomeStage: long frame ${(dt * 1000).round()} ms at '
          't=${_tripT.toStringAsFixed(2)} ${trip.shotAt(_tripT).name}',
        );
      }
      _tripT += step * _debugTripSpeed;
      if (_tripT >= trip.total) {
        _finishTrip();
      } else {
        final shot = trip.shotAt(_tripT);
        if (shot != _shot) _showShot(shot);
        pose = trip.me.at(_tripT);
        carry = trip.carryingAt(_tripT);
        _poseVehicles(trip);
        final arriving = trip.captionAt(_tripT);
        if (arriving != _arriving) {
          _arriving = arriving;
          notifyListeners();
        }
        _setRoomDoor(shot == TripShot.room && trip.roomDoorOpenAt(_tripT));
        tripVeil.value = trip.veilAt(_tripT);
      }
    }
    final desk = _deskTrip;
    if (pose == null && desk != null) {
      // Reduced motion: straight to the end (seated, or back on the spot).
      _deskT += reducedMotion ? desk.total : step;
      pose = desk.me.at(_deskT);
      if (_deskT >= desk.total) {
        _deskTrip = null;
        _seated = _working;
      }
    }
    if (pose == null && _seated && home.desk != null) {
      final d = home.desk!;
      pose = TripPose(
        TripPlan.seated(d),
        TripTrack.yawAlong(d.lookAt - d.seat),
        CharacterMotion.sit,
        true,
        0,
      );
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
    var motion = CharacterMotion.idle;
    var speed = 0.0;
    if (pose != null) {
      position = pose.position;
      yaw = pose.yaw;
      visible = pose.visible;
      motion = pose.motion;
      speed = pose.speed;
    }
    _motion = motion;
    _motionSpeed = speed;
    character.visible = visible;
    character.position = position;
    // Node rotations turn the other way in flutter_scene's mirrored space
    // (as with the slot yaws from Blender), so the computed yaw is negated.
    character.rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), -yaw);
    // The contact shadow follows the character in every shot (it lives in
    // the scene root so it shows on the street and at the place too), on
    // the ground under the feet; it fades out while riding or seated.
    final shadow = _shadow;
    if (shadow != null) {
      final ground = switch (shot) {
        TripShot.room => home.avatarPosition.y,
        _ => position.y,
      };
      shadow
        ..visible =
            visible &&
            motion != CharacterMotion.sit &&
            motion != CharacterMotion.ride &&
            !(trip?.mode == CommuteMode.bus &&
                (trip?.busDoorAt(_tripT) ?? 0) < 1 &&
                _insideBus(position))
        ..position = vm.Vector3(position.x, ground + 0.006, position.z);
    }
    final b = _bag;
    if (b != null) {
      b.visible = visible && carry;
      if (b.visible) {
        // Carried at hip height, on the side the camera sees.
        var side = vm.Vector3(math.cos(yaw), 0, -math.sin(yaw));
        final cam = camera.position;
        if ((position + side - cam).length > (position - side - cam).length) {
          side = -side;
        }
        final grab = trip == null ? 1.0 : (_tripT / 0.35).clamp(0.0, 1.0);
        b
          ..position =
              vm.Vector3(position.x, position.y + 0.55, position.z) +
              side * 0.28
          ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), -yaw)
          ..scale = vm.Vector3.all(0.62 * (_tripOut ? grab : 1.0));
      }
    }
  }

  /// The room still with the front door open, or shut.
  bool _doorShownOpen = false;
  void _setRoomDoor(bool open) {
    if (open == _doorShownOpen) return;
    final img = _roomOpenImage;
    if (open && img == null) return;
    _doorShownOpen = open;
    _backdropMaterial.baseColorTexture = open ? img! : _roomImage;
  }

  /// True when [p] is inside the bus's footprint (on board).
  bool _insideBus(vm.Vector3 p) {
    final bus = _vehicles['vehicles/bus'];
    if (bus == null || !bus.visible) return false;
    final d = p - bus.position;
    return d.x.abs() < 6.1 && d.z.abs() < TripPlan.busHalfWidth;
  }

  void _poseVehicles(TripPlan trip) {
    final track = trip.vehicle;
    final asset = switch (trip.mode) {
      CommuteMode.bus => 'vehicles/bus',
      CommuteMode.bike => 'vehicles/bike',
      CommuteMode.walk => null,
    };
    final node = asset == null ? null : _vehicles[asset];
    if (node == null || track == null) return;
    final t = _tripT;
    final onStreet = trip.shotAt(t) == TripShot.street;
    final inside = t >= track.keys.first.t && t <= track.end + 0.01;
    node.visible = onStreet && (inside || trip.mode == CommuteMode.bike);
    final at = track.at(t).position;
    node.position = at;
    if (trip.mode == CommuteMode.bus) {
      _busShadow
        ?..visible = node.visible
        ..position = vm.Vector3(at.x, at.y + 0.008, at.z);
      // Wheels roll with the distance driven (radius 0.5 m): driving
      // toward -X turns the tops toward -X, a positive turn about +Z.
      for (final w in _busWheels) {
        w.rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), -at.x / 0.5);
      }
      // Kneeling: the body drops toward the kerb while stopped.
      final kneel = trip.busKneelAt(t);
      final down = vm.Vector3(0, -0.06 * kneel, 0);
      final b0 = _busBody0;
      if (b0 != null) _busBody?.position = b0 + down;
      // Plug doors: out a few centimetres, then slide apart.
      final open = trip.busDoorAt(t);
      final out = (open / 0.3).clamp(0.0, 1.0);
      final slide = ((open - 0.2) / 0.8).clamp(0.0, 1.0);
      final a0 = _busDoorA0, b0d = _busDoorB0;
      if (a0 != null) {
        final dir = a0.z.sign;
        _busDoorA?.position =
            a0 + down + vm.Vector3(-0.5 * slide, 0, dir * 0.07 * out);
      }
      if (b0d != null) {
        final dir = b0d.z.sign;
        _busDoorB?.position =
            b0d + down + vm.Vector3(0.5 * slide, 0, dir * 0.07 * out);
      }
    } else if (trip.mode == CommuteMode.bike) {
      // Wheels roll (radius 0.34 m); the crank follows the rider's legs.
      for (final w in _bikeWheels) {
        w.rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), -at.x / 0.34);
      }
      final riding = trip.me.at(t).motion == CharacterMotion.ride;
      // Pedalling forward turns the crank the same way as the wheels.
      final angle = riding
          ? 2 * math.pi * _ridePhase + _crankOffset
          : _crankOffset;
      _bikeCrank?.rotation = vm.Quaternion.axisAngle(
        vm.Vector3(0, 0, 1),
        angle,
      );
      final c0 = _crank0;
      if (c0 != null) {
        for (final (pedal, p0) in [
          (_bikePedalL, _pedalL0),
          (_bikePedalR, _pedalR0),
        ]) {
          if (pedal == null || p0 == null) continue;
          final arm = vm.Vector3(p0.x - c0.x, p0.y - c0.y, 0);
          final turned = vm.Quaternion.axisAngle(
            vm.Vector3(0, 0, 1),
            angle,
          ).rotated(arm);
          pedal.position = vm.Vector3(c0.x + turned.x, c0.y + turned.y, p0.z);
        }
      }
    }
  }

  /// Lines the crank up with the rider's feet: the clip's left foot is at
  /// the bottom at phase 0, and the model's bike_pedal_l sits on the
  /// rider's right, so the crank starts half a turn round. Debug builds can
  /// flip it with MR_CRANK_FLIP.
  static double get _crankOffset {
    const flip = bool.fromEnvironment('MR_CRANK_FLIP');
    return flip && !kReleaseMode ? 0 : math.pi;
  }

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
