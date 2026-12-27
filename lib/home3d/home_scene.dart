import 'dart:convert';
import 'dart:io' show File, Platform;

import 'package:flutter/foundation.dart' show debugPrint, kReleaseMode;
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:vector_math/vector_math.dart' as vm;

import '../prototype/shop_catalog.dart';

/// A fixed camera, in app (Y-up) coordinates.
class HomeCamera {
  const HomeCamera(this.position, this.target, this.fovYDegrees);
  final vm.Vector3 position;
  final vm.Vector3 target;
  final double fovYDegrees;

  factory HomeCamera.fromJson(Map<String, dynamic> m) => HomeCamera(
    _v3(m['position']),
    _v3(m['target']),
    (m['fovY'] as num).toDouble(),
  );
}

/// One pre-rendered view (the room, or the street outside): a still from
/// [camera] in [backdrop], and the light around it for 3D objects shown in
/// front of it.
class HomeSet {
  const HomeSet(this.backdrop, this.environment, this.camera);
  final String backdrop;
  final String environment;
  final HomeCamera camera;

  factory HomeSet.fromJson(Map<String, dynamic> m) => HomeSet(
    m['backdrop'] as String,
    m['environment'] as String,
    HomeCamera.fromJson(m['camera'] as Map<String, dynamic>),
  );
}

/// The room's front door (home.json `door`): a point just inside it and one
/// in the hall beyond, plus the room rendered with the door open.
class HomeDoor {
  const HomeDoor({
    required this.inside,
    required this.outside,
    this.openBackdrop,
  });
  final vm.Vector3 inside;
  final vm.Vector3 outside;

  /// The room still with the door swung open (null: the door is always
  /// open, as at Mom's place).
  final String? openBackdrop;

  static HomeDoor? fromJson(Object? m) => m is Map<String, dynamic>
      ? HomeDoor(
          inside: _v3(m['inside']),
          outside: _v3(m['outside']),
          openBackdrop: m['openBackdrop'] as String?,
        )
      : null;
}

/// Furniture the character walks around (a circle on the floor, app space).
class HomeObstacle {
  const HomeObstacle(this.center, this.radius);
  final vm.Vector3 center;
  final double radius;

  static List<HomeObstacle> listFromJson(Object? m) => [
    if (m is List)
      for (final o in m.cast<Map<String, dynamic>>())
        HomeObstacle(_v3(o['center']), (o['radius'] as num).toDouble()),
  ];
}

/// Where the character sits to work at home (the desk chair).
class HomeDesk {
  const HomeDesk(this.seat, this.lookAt);
  final vm.Vector3 seat;
  final vm.Vector3 lookAt;

  static HomeDesk? fromJson(Object? m) => m is Map<String, dynamic>
      ? HomeDesk(_v3(m['seat']), _v3(m['lookAt']))
      : null;
}

/// The way in and out on the street shot (home.json `street.route`): the
/// building's door, the walk from the pavement to it (pavement first),
/// the bus stop, where the bus pulls up (its centre), and the parked bike.
/// Vehicles drive along -X (kerb on the building side).
class StreetRoute {
  const StreetRoute({
    required this.door,
    required this.walkway,
    required this.stop,
    required this.bus,
    required this.bike,
  });
  final vm.Vector3 door;
  final List<vm.Vector3> walkway;
  final vm.Vector3 stop;
  final vm.Vector3 bus;
  final vm.Vector3 bike;

  static StreetRoute? fromJson(Object? m) => m is Map<String, dynamic>
      ? StreetRoute(
          door: _v3(m['door']),
          walkway: [for (final p in m['walkway'] as List) _v3(p)],
          stop: _v3(m['stop']),
          bus: _v3(m['bus']),
          bike: _v3(m['bike']),
        )
      : null;
}

/// Furniture from the room still that stands in front of the character
/// (home.json `occluders`): a cut-out of the still, drawn again [depth]
/// metres from the camera exactly over itself, so it covers what's behind
/// it. [rect] is left, top, width, height as fractions of the still.
class HomeOccluder {
  const HomeOccluder(this.image, this.rect, this.depth);
  final String image;
  final List<double> rect;
  final double depth;

  static List<HomeOccluder> listFromJson(Object? m) => [
    if (m is List)
      for (final o in m.cast<Map<String, dynamic>>())
        HomeOccluder(o['image'] as String, [
          for (final v in o['rect'] as List) (v as num).toDouble(),
        ], (o['depth'] as num).toDouble()),
  ];
}

class HomeSlot {
  const HomeSlot(this.position, this.yaw);
  final vm.Vector3 position;
  final double yaw;
}

/// A home the character lives in: data only (`assets/home3d/<id>/home.json`,
/// written by the pipeline's `build_homes.py`). No rent and no moving: the
/// app shows [HomeScene.defaultId].
class HomeScene {
  const HomeScene({
    required this.id,
    required this.name,
    required this.room,
    required this.street,
    required this.avatarPosition,
    required this.avatarLookAt,
    required this.tvCenter,
    required this.tvWidth,
    required this.tvHeight,
    required this.slots,
    required this.carFrom,
    required this.carTo,
    this.momPosition,
    this.momLookAt,
    this.posterCenter,
    this.posterWidth = 0,
    this.posterHeight = 0,
    this.propSlots = const {},
    this.door,
    this.desk,
    this.route,
    this.obstacles = const [],
    this.occluders = const [],
  });

  /// Low furniture in the walking area (a coffee table): room walks go
  /// around it.
  final List<HomeObstacle> obstacles;

  /// Cut-outs of the still that cover the character (Mom's desk chair).
  final List<HomeOccluder> occluders;

  /// The front door the character walks out through (null: out of frame
  /// to the camera's right, for sets without one).
  final HomeDoor? door;

  /// The desk chair, for working at home.
  final HomeDesk? desk;

  /// The way in and out on the street shot.
  final StreetRoute? route;

  /// Spots for activity props, by kind (desk, floor, corner, …), best first.
  /// Each is also in [slots] as `prop.<kind>.<index>`.
  final Map<String, List<String>> propSlots;

  final String id;
  final String name;
  final HomeSet room;
  final HomeSet street;
  final vm.Vector3 avatarPosition;
  final vm.Vector3 avatarLookAt;
  final vm.Vector3 tvCenter;
  final double tvWidth;
  final double tvHeight;
  final Map<String, HomeSlot> slots;
  final vm.Vector3 carFrom;
  final vm.Vector3 carTo;

  /// Mom's place only: where Mom stands (a background figure, idle only).
  final vm.Vector3? momPosition;
  final vm.Vector3? momLookAt;

  /// The dream poster's spot on the back wall (null: no poster here).
  final vm.Vector3? posterCenter;
  final double posterWidth, posterHeight;

  static const firstApartment = 'first_apartment';
  static const momsPlace = 'moms_place';
  static const ids = [
    firstApartment,
    momsPlace,
    'motel',
    'studio',
    'one_bedroom',
    'house',
  ];

  /// The scene for the Story's home. Debug builds only:
  /// `--dart-define=MR_HOME=<id>` forces another home (for screenshots).
  static String resolve(String homeId) {
    const forced = String.fromEnvironment('MR_HOME');
    if (!kReleaseMode && ids.contains(forced)) return forced;
    final file = _debugHomeFile();
    if (file != null && ids.contains(file)) {
      debugPrint('HomeScene: mr_home file forces $file (debug only).');
      return file;
    }
    return ids.contains(homeId) ? homeId : firstApartment;
  }

  static String get defaultId => resolve(firstApartment);

  /// Debug builds only: a one-line file `mr_home` next to `mr_fixture`
  /// (written with `adb shell run-as` on the test emulator) forces a home
  /// without a rebuild. Release builds never read it.
  static String? _debugHomeFile() {
    if (kReleaseMode) return null;
    try {
      if (!Platform.isAndroid) return null;
      final f = File('/data/user/0/com.darryl.myreality/app_flutter/mr_home');
      return f.existsSync() ? f.readAsStringSync().trim() : null;
    } catch (_) {
      return null;
    }
  }

  factory HomeScene.fromJson(Map<String, dynamic> m) {
    final tv = m['tv'] as Map<String, dynamic>;
    final street = m['street'] as Map<String, dynamic>;
    final avatar = m['avatar'] as Map<String, dynamic>;
    final mom = m['mom'] as Map<String, dynamic>?;
    final poster = m['poster'] as Map<String, dynamic>?;
    final slots = <String, HomeSlot>{
      for (final e in (m['slots'] as Map<String, dynamic>).entries)
        e.key: _slot(e.value as Map<String, dynamic>),
    };
    final propSlots = <String, List<String>>{};
    final props = (m['propSlots'] as Map<String, dynamic>?) ?? const {};
    for (final e in props.entries) {
      final list = e.value as List;
      propSlots[e.key] = [
        for (var i = 0; i < list.length; i++) 'prop.${e.key}.$i',
      ];
      for (var i = 0; i < list.length; i++) {
        slots['prop.${e.key}.$i'] = _slot(list[i] as Map<String, dynamic>);
      }
    }
    return HomeScene(
      id: m['id'] as String,
      name: m['name'] as String,
      room: HomeSet.fromJson(m['room'] as Map<String, dynamic>),
      street: HomeSet.fromJson(street),
      avatarPosition: _v3(avatar['position']),
      avatarLookAt: _v3(avatar['lookAt']),
      tvCenter: _v3(tv['center']),
      tvWidth: (tv['width'] as num).toDouble(),
      tvHeight: (tv['height'] as num).toDouble(),
      slots: slots,
      propSlots: propSlots,
      carFrom: _v3(street['carFrom']),
      carTo: _v3(street['carTo']),
      momPosition: mom == null ? null : _v3(mom['position']),
      momLookAt: mom == null ? null : _v3(mom['lookAt']),
      posterCenter: poster == null ? null : _v3(poster['center']),
      posterWidth: ((poster?['width'] ?? 0) as num).toDouble(),
      posterHeight: ((poster?['height'] ?? 0) as num).toDouble(),
      door: HomeDoor.fromJson(m['door']),
      desk: HomeDesk.fromJson(m['desk']),
      route: StreetRoute.fromJson(street['route']),
      obstacles: HomeObstacle.listFromJson(m['obstacles']),
      occluders: HomeOccluder.listFromJson(m['occluders']),
    );
  }

  static HomeSlot _slot(Map<String, dynamic> m) =>
      HomeSlot(_v3(m['position']), (m['yaw'] as num).toDouble());

  static final _cache = <String, Future<HomeScene>>{};
  static final _ready = <String, HomeScene>{};

  /// The home if it has been loaded before, without waiting a frame.
  static HomeScene? loaded(String id) => _ready[id];

  static Future<HomeScene> load(String id, {AssetBundle? bundle}) =>
      _cache[id] ??= (bundle ?? rootBundle)
          .loadString('assets/home3d/$id/home.json')
          .then(
            (s) => _ready[id] = HomeScene.fromJson(
              jsonDecode(s) as Map<String, dynamic>,
            ),
          )
          .catchError((Object e) {
            _cache.remove(id);
            throw e;
          });
}

/// home.json holds glTF coordinates (right-handed, Y up). flutter_scene's
/// importer bakes models into its native space by negating Z, so positions
/// are mirrored the same way here.
vm.Vector3 _v3(Object? list) => homeVector(list);

/// A home.json / place.json point in flutter_scene's space (Z mirrored).
vm.Vector3 homeVector(Object? list) {
  final l = (list as List).cast<num>();
  return vm.Vector3(l[0].toDouble(), l[1].toDouble(), -l[2].toDouble());
}

/// One item in the room: [item] is `assets/home3d/items/<item>.glb`, or
/// `assets/home3d/<item>.glb` when it has a folder (`props/guitar`).
class HomePlacement {
  const HomePlacement(this.item, this.slot);
  final String item;
  final String slot;

  @override
  bool operator ==(Object other) =>
      other is HomePlacement && other.item == item && other.slot == slot;
  @override
  int get hashCode => Object.hash(item, slot);
  @override
  String toString() => '$item@$slot';
}

/// What the room shows for the Story right now. Pure, so it is tested
/// without 3D: purchases stay, active (not paused) subscriptions show their
/// object, and food bought today is fresh on the desk.
class HomeDressing {
  const HomeDressing({
    required this.items,
    required this.tvOn,
    required this.awayNote,
  });

  final List<HomePlacement> items;

  /// The TV plays the streaming screen only while streaming is active.
  final bool tvOn;

  /// Dinner out today: nothing new in the room, just a note.
  final bool awayNote;

  static HomeDressing of({
    required Set<String> owned,
    required Set<String> activeSubscriptions,
    required Set<String> freshFood,
    HomeScene? home,
    List<PropRequest> props = const [],
  }) {
    final reward = owned.contains('reward');
    final items = <HomePlacement>[
      // The starter laptop moves to the bed once the big display arrives.
      HomePlacement('laptop', reward ? 'bed' : 'laptop'),
      if (reward) const HomePlacement('monitor', 'monitor'),
      if (owned.contains('workspace'))
        const HomePlacement('desk_lamp', 'desk_lamp'),
      if (owned.contains('plant')) const HomePlacement('plant', 'plant'),
      if (activeSubscriptions.contains('music'))
        const HomePlacement('speaker', 'speaker'),
      if (activeSubscriptions.contains('gym'))
        const HomePlacement('gym_bag', 'gym_bag'),
      if (activeSubscriptions.contains('gaming'))
        const HomePlacement('controller', 'controller'),
      for (final food in ShopCatalog.food)
        if (freshFood.contains(food.id) && foodItem[food.id] != null)
          HomePlacement(foodItem[food.id]!, foodSlot[food.id]!),
    ];
    if (home != null) items.addAll(placeProps(home, props).placed);
    return HomeDressing(
      items: items,
      tvOn: activeSubscriptions.contains('streaming'),
      awayNote: freshFood.contains('dinner_out'),
    );
  }

  /// Puts [props] (most important first) into [home]'s prop spots of their
  /// kind. What does not fit waits for a bigger home ([PropFit.waiting]).
  /// Small things (`table`) can also go on a desk; desk things (a monitor,
  /// a keyboard) never go on a coffee table or nightstand.
  static PropFit placeProps(HomeScene home, List<PropRequest> props) {
    final used = <String, int>{};
    final placed = <HomePlacement>[];
    final waiting = <PropRequest>[];
    for (final p in props) {
      String? spot;
      for (final kind
          in p.kind == 'table' ? const ['table', 'desk'] : [p.kind]) {
        final spots = home.propSlots[kind] ?? const [];
        final i = used[kind] ?? 0;
        if (i < spots.length) {
          spot = spots[i];
          used[kind] = i + 1;
          break;
        }
      }
      if (spot != null) {
        placed.add(HomePlacement(p.model, spot));
      } else {
        waiting.add(p);
      }
    }
    return PropFit(placed, waiting);
  }

  /// Food id -> item model. Dinner out has none: it happens elsewhere.
  static const foodItem = {
    'coffee': 'coffee',
    'snack': 'snack',
    'takeout': 'takeout_bag',
    'groceries': 'groceries',
  };
  static const foodSlot = {
    'coffee': 'coffee',
    'snack': 'snack',
    'takeout': 'takeout',
    'groceries': 'groceries',
  };

  /// Every item model the rooms can show (for tests and preloading).
  static const allItems = [
    'laptop',
    'monitor',
    'desk_lamp',
    'plant',
    'speaker',
    'gym_bag',
    'controller',
    'coffee',
    'snack',
    'takeout_bag',
    'groceries',
  ];
}

/// An activity prop to show: [model] under assets/home3d/, [kind] of spot.
class PropRequest {
  const PropRequest(this.id, this.model, this.kind);
  final String id;
  final String model;
  final String kind;

  @override
  String toString() => '$id@$kind';
}

class PropFit {
  const PropFit(this.placed, this.waiting);
  final List<HomePlacement> placed;
  final List<PropRequest> waiting;
}
