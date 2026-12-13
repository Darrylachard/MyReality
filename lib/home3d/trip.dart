import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import '../Avatar/motions.dart' show CharacterMotion;
import 'commute.dart';
import 'home_scene.dart';
import 'place_scene.dart';

/// Which pre-rendered view is on screen.
enum TripShot { room, street, place }

/// One key of an actor's path. The motion and visibility of a key apply to
/// the stretch that ends at it.
class TripKey {
  const TripKey(
    this.t,
    this.position, {
    required this.yaw,
    this.motion = CharacterMotion.idle,
    this.visible = true,
  });
  final double t;
  final vm.Vector3 position;
  final double yaw;
  final CharacterMotion motion;
  final bool visible;
}

/// Where an actor is at one moment.
class TripPose {
  const TripPose(
    this.position,
    this.yaw,
    this.motion,
    this.visible,
    this.speed,
  );
  final vm.Vector3 position;
  final double yaw;
  final CharacterMotion motion;
  final bool visible;

  /// Metres per second along the path (sets the walk / pedal speed).
  final double speed;
}

/// A path of keys, interpolated in straight lines.
class TripTrack {
  TripTrack(this.keys) : assert(keys.isNotEmpty);
  final List<TripKey> keys;

  double get end => keys.last.t;

  TripPose at(double t) {
    if (t <= keys.first.t) {
      final k = keys.first;
      return TripPose(k.position.clone(), k.yaw, k.motion, k.visible, 0);
    }
    for (var i = 0; i + 1 < keys.length; i++) {
      final a = keys[i], b = keys[i + 1];
      if (t >= b.t) continue;
      final span = b.t - a.t;
      final f = span <= 0 ? 1.0 : (t - a.t) / span;
      final d = b.position - a.position;
      return TripPose(
        a.position + d * f,
        lerpAngle(a.yaw, b.yaw, f),
        b.motion,
        b.visible,
        span <= 0 ? 0 : d.length / span,
      );
    }
    final k = keys.last;
    return TripPose(k.position.clone(), k.yaw, k.motion, k.visible, 0);
  }

  /// Yaw that turns the character along [d] (for the stage, which turns
  /// the node by -yaw in flutter_scene's mirrored space).
  static double yawAlong(vm.Vector3 d) => math.atan2(d.x, -d.z);

  /// The idle stage's older yaw for "face [d]" (its x is mirrored, which
  /// hardly shows when facing the camera). Trips end on this so there is
  /// no turn when the idle stage takes over.
  static double roomYaw(vm.Vector3 d) => math.atan2(-d.x, -d.z);

  /// Facing down the street (the bus and bike travel along -X).
  static final west = yawAlong(vm.Vector3(-1, 0, 0));

  static double lerpAngle(double a, double b, double t) {
    var delta = (b - a) % (2 * math.pi);
    if (delta > math.pi) delta -= 2 * math.pi;
    if (delta < -math.pi) delta += 2 * math.pi;
    return a + delta * t;
  }
}

/// Builds a [TripTrack] step by step.
class _Path {
  _Path(this.t, vm.Vector3 p, this.yaw, {bool visible = true})
    : p = p.clone(),
      shown = visible {
    keys.add(TripKey(t, this.p, yaw: yaw, visible: visible));
  }

  double t;
  vm.Vector3 p;
  double yaw;

  /// Visibility carries on until changed (hide, or a jump that shows).
  bool shown;
  final keys = <TripKey>[];

  void _key(
    double at,
    vm.Vector3 to, {
    double? yaw,
    CharacterMotion motion = CharacterMotion.idle,
    bool? visible,
  }) {
    t = at;
    p = to.clone();
    this.yaw = yaw ?? this.yaw;
    shown = visible ?? shown;
    keys.add(TripKey(t, p, yaw: this.yaw, motion: motion, visible: shown));
  }

  void hold(double seconds, {CharacterMotion motion = CharacterMotion.idle}) =>
      _key(t + seconds, p, motion: motion);

  void turn(double toYaw, double seconds) =>
      _key(t + seconds, p, yaw: toYaw, motion: CharacterMotion.walk);

  /// Walks to [to] at [speed] m/s, turning first if needed.
  void walkTo(vm.Vector3 to, double speed) {
    final d = to - p;
    final flat = vm.Vector3(d.x, 0, d.z);
    if (flat.length < 0.02) return;
    final dir = TripTrack.yawAlong(flat);
    final diff = (TripTrack.lerpAngle(yaw, dir, 1) - yaw).abs();
    if (diff > 0.35) turn(dir, math.min(0.35, 0.12 + diff * 0.12));
    _key(t + d.length / speed, to, yaw: dir, motion: CharacterMotion.walk);
  }

  void walkPath(List<vm.Vector3> points, double speed) {
    for (final q in points) {
      walkTo(q, speed);
    }
  }

  /// Moves along -X with an ease, sampled so the straight-line track
  /// follows the curve. [easeIn]: starts slow (pulling away); else ends slow.
  void drive(vm.Vector3 to, double seconds, {required bool easeIn}) {
    final from = p.clone(), start = t;
    const n = 8;
    for (var i = 1; i <= n; i++) {
      final x = i / n;
      final e = easeIn ? x * x : 1 - (1 - x) * (1 - x);
      _key(start + seconds * x, from + (to - from) * e);
    }
  }

  void jump(
    vm.Vector3 to, {
    double? yaw,
    CharacterMotion motion = CharacterMotion.idle,
    bool visible = true,
  }) => _key(t + 0.001, to, yaw: yaw, motion: motion, visible: visible);

  void hide() => _key(t + 0.001, p, visible: false);

  void wait(double until) {
    if (until > t) hold(until - t);
  }

  TripTrack build() => TripTrack(keys);
}

/// A clock-in or clock-out trip: which shot shows when, where the character
/// and the bus or bike are, and when doors open. Pure (tested without 3D).
class TripPlan {
  TripPlan._({
    required this.cuts,
    required this.me,
    required this.mode,
    required this.total,
    this.vehicle,
    this.roomDoorOpen,
    this.busDoorOpen,
    this.carry,
    this.caption,
  });

  /// (start time, shot), in order.
  final List<(double, TripShot)> cuts;
  final TripTrack me;
  final CommuteMode mode;

  /// The bus or the bike (null when walking).
  final TripTrack? vehicle;

  /// When the room's front door stands open.
  final (double, double)? roomDoorOpen;

  /// When the bus doors stand open (they slide over 0.25 s at each end).
  final (double, double)? busDoorOpen;

  /// When the bag is in hand.
  final (double, double)? carry;

  /// When the arrival caption shows ("Made it. Let’s work.").
  final (double, double)? caption;
  final double total;

  static const walkSpeed = 1.65;

  /// Brisk, in the room (on the way out and back in).
  static const roomSpeed = 1.9;
  static const busDoorX = -4.9; // the bus's front door, from its centre
  static const busHalfWidth = 1.28;

  /// Seated on the bike: the character's root relative to the bike.
  static final rideSeat = vm.Vector3(0.18, -0.03, 0);

  /// Seated at the desk: the root drops this far below the seat height.
  static const sitBelowSeat = 0.93;

  TripShot shotAt(double t) {
    var shot = cuts.first.$2;
    for (final (start, s) in cuts) {
      if (t >= start) shot = s;
    }
    return shot;
  }

  static bool _in((double, double)? w, double t) =>
      w != null && t >= w.$1 && t < w.$2;

  bool roomDoorOpenAt(double t) => _in(roomDoorOpen, t);
  bool carryingAt(double t) =>
      _in(carry, t) && me.at(t).motion != CharacterMotion.ride;
  bool captionAt(double t) => _in(caption, t);

  /// Bus doors 0 (shut) .. 1 (open).
  double busDoorAt(double t) {
    final w = busDoorOpen;
    if (w == null) return 0;
    const slide = 0.25;
    if (t <= w.$1 || t >= w.$2 + slide) return 0;
    if (t < w.$1 + slide) return (t - w.$1) / slide;
    if (t <= w.$2) return 1;
    return 1 - (t - w.$2) / slide;
  }

  /// Where the character leaves the room in a set without a front door:
  /// out of frame to the camera's right.
  static vm.Vector3 legacyExit(HomeScene home) {
    final c = home.room.camera;
    final f = (c.target - c.position)
      ..y = 0
      ..normalize();
    // flutter_scene's space is mirrored, so up × forward is screen-right.
    final right = vm.Vector3(0, 1, 0).cross(f)..normalize();
    return home.avatarPosition + right * 2.0 - f * 0.3;
  }

  static double _faceYaw(HomeScene home) =>
      TripTrack.roomYaw(home.avatarLookAt - home.avatarPosition);

  /// The street points from the building door out to the pavement.
  static List<vm.Vector3> _outPath(StreetRoute r) => [...r.walkway.reversed];

  static vm.Vector3 _boardPoint(StreetRoute r) {
    final side = (r.stop.z - r.bus.z).sign;
    return vm.Vector3(
      r.bus.x + busDoorX,
      r.stop.y,
      r.bus.z + side * (busHalfWidth + 0.3),
    );
  }

  static vm.Vector3 _mountPoint(StreetRoute r) {
    final side = (r.door.z - r.bike.z).sign;
    return vm.Vector3(r.bike.x + 0.15, r.bike.y, r.bike.z + side * 0.45);
  }

  /// The tail of [path] that is [metres] long (the walk starts part-way
  /// along so the arrival shot stays short).
  static List<vm.Vector3> _tail(List<vm.Vector3> path, double metres) {
    var left = metres;
    final out = <vm.Vector3>[path.last.clone()];
    for (var i = path.length - 1; i > 0; i--) {
      final a = path[i - 1], b = path[i];
      final len = (b - a).length;
      if (len >= left) {
        out.insert(0, b + (a - b) * (left / len));
        return out;
      }
      left -= len;
      out.insert(0, a.clone());
    }
    return out;
  }

  /// The first [metres] of [path] (the street shot cuts away mid-walk).
  static List<vm.Vector3> _head(List<vm.Vector3> path, double metres) {
    var left = metres;
    final out = <vm.Vector3>[path.first.clone()];
    for (var i = 1; i < path.length; i++) {
      final a = path[i - 1], b = path[i];
      final len = (b - a).length;
      if (len >= left) {
        out.add(a + (b - a) * (left / math.max(len, 1e-6)));
        return out;
      }
      left -= len;
      out.add(b.clone());
    }
    return out;
  }

  /// Clock in for an activity away from home: grab the bag, walk out
  /// through the door, the street (walk, bus or bike), then arriving at
  /// [place] (null: no arrival shot).
  static TripPlan headingOut({
    required HomeScene home,
    required CommuteClip clip,
    PlaceScene? place,
  }) {
    final face = _faceYaw(home);
    final me = _Path(0, home.avatarPosition, face);
    final cuts = <(double, TripShot)>[(0, TripShot.room)];
    me.hold(0.1);
    final door = home.door;
    (double, double)? doorOpen;
    if (door != null) {
      me.walkTo(door.inside, roomSpeed);
      final opens = me.t - 0.35;
      // Through the doorway and a step into the hall, then out of sight.
      me.walkTo(
        door.inside + (door.outside - door.inside) * 0.6,
        roomSpeed * 0.85,
      );
      me.hide();
      doorOpen = (opens, me.t + 0.25);
      me.hold(0.2);
    } else {
      me.walkTo(legacyExit(home), roomSpeed);
      me.hide();
      me.hold(0.1);
    }
    final route = home.route;
    _Path? vehicle;
    (double, double)? busDoors;
    if (route != null) {
      final s = me.t;
      cuts.add((s, TripShot.street));
      switch (clip.mode) {
        case CommuteMode.walk:
          // Out of the building door and off along the pavement; the shot
          // cuts away after a few steps.
          final out = [route.door, ..._outPath(route)];
          out.add(out.last + vm.Vector3(-clip.streetMetres, 0, 0));
          final walk = _head(out, clip.streetMetres);
          me.jump(walk.first, yaw: TripTrack.yawAlong(walk[1] - walk.first));
          me.walkPath(walk.sublist(1), walkSpeed);
          me.hold(0.05, motion: CharacterMotion.walk);
        case CommuteMode.bus:
          // Already at the stop (a cut), the bus pulls up, the doors open,
          // they get on (the bus hides the kerb side) and it pulls away.
          final roadYaw = TripTrack.yawAlong(
            vm.Vector3(0, 0, route.bus.z - route.stop.z),
          );
          me.jump(route.stop, yaw: roadYaw);
          final bus = _Path(s, route.bus + vm.Vector3(26, 0, 0), 0);
          bus.drive(route.bus, 1.25, easeIn: false);
          final arrived = bus.t;
          me.wait(arrived + 0.15);
          me.walkTo(_boardPoint(route), 1.3);
          me.hide();
          busDoors = (arrived + 0.05, me.t + 0.1);
          bus.wait(me.t + 0.3);
          bus.drive(route.bus - vm.Vector3(30, 0, 0), 1.5, easeIn: true);
          me.wait(bus.t - 0.6);
          vehicle = bus;
        case CommuteMode.bike:
          // At the bike already (a cut): unlock, get on, ride off.
          me.jump(_mountPoint(route), yaw: TripTrack.west);
          me.hold(0.35);
          final bike = _Path(s, route.bike, 0);
          bike.wait(me.t + 0.15);
          me.jump(
            route.bike + rideSeat,
            yaw: TripTrack.west,
            motion: CharacterMotion.ride,
          );
          me.hold(0.15, motion: CharacterMotion.ride);
          final go = me.t;
          bike.wait(go);
          const ride = 1.8;
          final to = route.bike - vm.Vector3(clip.streetMetres, 0, 0);
          bike.drive(to, ride, easeIn: true);
          // The rider follows the bike key for key.
          for (final k in bike.keys.where((k) => k.t > go)) {
            me._key(
              k.t,
              k.position + rideSeat,
              yaw: TripTrack.west,
              motion: CharacterMotion.ride,
            );
          }
          vehicle = bike;
      }
    }
    (double, double)? caption;
    if (place != null && place.path.length >= 2) {
      final p = me.t;
      cuts.add((p, TripShot.place));
      final walk = _tail(place.path, place.throughDoor ? 2.2 : 3.0);
      me.jump(walk.first, yaw: TripTrack.yawAlong(walk[1] - walk.first));
      me.walkPath(walk.sublist(1), 1.4);
      me.hide();
      me.hold(0.4);
      caption = (p, me.t);
    }
    return TripPlan._(
      cuts: cuts,
      me: me.build(),
      mode: clip.mode,
      total: me.t,
      vehicle: vehicle?.build(),
      roomDoorOpen: doorOpen,
      busDoorOpen: busDoors,
      carry: (0.15, me.t),
      caption: caption,
    );
  }

  /// Clock out: back on the street (on foot, off the bus or on the bike),
  /// in through the building door, then into the room with the bag, set it
  /// down and turn to the camera.
  static TripPlan comingHome({
    required HomeScene home,
    required CommuteClip clip,
  }) {
    final cuts = <(double, TripShot)>[];
    final route = home.route;
    _Path? vehicle;
    (double, double)? busDoors;
    late _Path me;
    if (route != null) {
      cuts.add((0, TripShot.street));
      final inPath = [...route.walkway, route.door];
      switch (clip.mode) {
        case CommuteMode.walk:
          // The last few steps along the pavement and in through the door.
          final full = [inPath.first + vm.Vector3(3.0, 0, 0), ...inPath];
          final walk = _tail(full, 3.4);
          me = _Path(0, walk.first, TripTrack.yawAlong(walk[1] - walk.first));
          me.walkPath(walk.sublist(1), walkSpeed);
        case CommuteMode.bus:
          final bus = _Path(0, route.bus + vm.Vector3(12, 0, 0), 0);
          // The bus pulls in and away again; they're left walking home
          // (the shot cuts once the bus has gone).
          bus.drive(route.bus, 0.9, easeIn: false);
          final arrived = bus.t;
          final board = _boardPoint(route);
          me = _Path(0, board, 0, visible: false);
          me.wait(arrived + 0.3);
          me.jump(board, yaw: TripTrack.yawAlong(inPath.first - board));
          busDoors = (arrived + 0.05, arrived + 0.5);
          bus.wait(arrived + 0.7);
          bus.drive(route.bus - vm.Vector3(30, 0, 0), 1.3, easeIn: true);
          final walk = _head([
            board,
            ...inPath,
          ], walkSpeed * (bus.t + 0.4 - me.t));
          me.walkPath(walk.sublist(1), walkSpeed);
          vehicle = bus;
        case CommuteMode.bike:
          final bike = _Path(0, route.bike + vm.Vector3(9, 0, 0), 0);
          bike.drive(route.bike, 1.3, easeIn: false);
          me = _Path(0, bike.keys.first.position + rideSeat, TripTrack.west);
          for (final k in bike.keys.skip(1)) {
            me._key(
              k.t,
              k.position + rideSeat,
              yaw: TripTrack.west,
              motion: CharacterMotion.ride,
            );
          }
          me.hold(0.15, motion: CharacterMotion.ride);
          me.jump(_mountPoint(route), motion: CharacterMotion.idle);
          me.hold(0.35);
          vehicle = bike;
      }
      me.hide();
      me.hold(0.1);
    } else {
      me = _Path(0, home.avatarPosition, 0, visible: false);
    }
    final r = me.t;
    cuts.add((r, TripShot.room));
    final door = home.door;
    (double, double)? doorOpen;
    final from = door == null
        ? legacyExit(home)
        : door.inside + (door.outside - door.inside) * 0.6;
    me.jump(
      from,
      yaw: TripTrack.yawAlong((door?.inside ?? home.avatarPosition) - from),
    );
    if (door != null) {
      me.walkTo(door.inside, roomSpeed * 0.85);
      doorOpen = (r, me.t + 0.3);
    }
    me.walkTo(home.avatarPosition, roomSpeed);
    final setDown = me.t + 0.1;
    me.turn(_faceYaw(home), 0.45);
    me.hold(0.3);
    return TripPlan._(
      cuts: cuts,
      me: me.build(),
      mode: clip.mode,
      total: me.t,
      vehicle: vehicle?.build(),
      roomDoorOpen: doorOpen,
      busDoorOpen: busDoors,
      carry: (0, setDown),
    );
  }

  /// Clock in at home: walk to the desk chair and sit down to work.
  static TripPlan toDesk(HomeScene home) {
    final desk = home.desk!;
    final me = _Path(0, home.avatarPosition, _faceYaw(home));
    final seatYaw = TripTrack.yawAlong(desk.lookAt - desk.seat);
    // A step behind the chair (yawAlong faces (sin, 0, -cos)).
    final behind =
        vm.Vector3(desk.seat.x, 0, desk.seat.z) +
        vm.Vector3(-math.sin(seatYaw), 0, math.cos(seatYaw)) * 0.35;
    me.walkTo(behind, 1.3);
    me.turn(seatYaw, 0.3);
    me._key(
      me.t + 0.5,
      seated(desk),
      yaw: seatYaw,
      motion: CharacterMotion.sit,
    );
    return TripPlan._(
      cuts: const [(0, TripShot.room)],
      me: me.build(),
      mode: CommuteMode.walk,
      total: me.t,
    );
  }

  /// Clock out at home: stand up from the desk and step back to the spot.
  static TripPlan fromDesk(HomeScene home) {
    final desk = home.desk!;
    final seatYaw = TripTrack.yawAlong(desk.lookAt - desk.seat);
    final me = _Path(0, seated(desk), seatYaw);
    final up =
        vm.Vector3(desk.seat.x, 0, desk.seat.z) +
        vm.Vector3(-math.sin(seatYaw), 0, math.cos(seatYaw)) * 0.35;
    me._key(0.45, up, yaw: seatYaw);
    me.walkTo(home.avatarPosition, 1.3);
    me.turn(_faceYaw(home), 0.4);
    return TripPlan._(
      cuts: const [(0, TripShot.room)],
      me: me.build(),
      mode: CommuteMode.walk,
      total: me.t,
    );
  }

  /// The character's root while seated at [desk].
  static vm.Vector3 seated(HomeDesk desk) =>
      vm.Vector3(desk.seat.x, desk.seat.y - sitBelowSeat, desk.seat.z);
}
