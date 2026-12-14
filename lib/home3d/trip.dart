import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import '../Avatar/motions.dart' show CharacterMotion, RootPath;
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

  /// Walks to [to], stepping around [obstacles] on the way.
  void walkAround(vm.Vector3 to, double speed, List<HomeObstacle> obstacles) =>
      walkPath([...TripPlan.detour(p, to, obstacles), to], speed);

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

  /// Plays a one-shot [motion] whose root follows [path] from here, facing
  /// [yaw] (forward / up / left are the character's own).
  void oneShot(CharacterMotion motion, RootPath path, double yaw) {
    final from = p.clone(), start = t;
    final fwd = vm.Vector3(math.sin(yaw), 0, -math.cos(yaw));
    final left = vm.Vector3(math.cos(yaw), 0, math.sin(yaw));
    final (f0, u0, l0) = path.at(0);
    for (final (st, f, u, l) in path.samples.skip(1)) {
      _key(
        start + st,
        from + fwd * (f - f0) + vm.Vector3(0, u - u0, 0) + left * (l - l0),
        yaw: yaw,
        motion: motion,
      );
    }
  }

  TripTrack build() => TripTrack(keys);
}

double _smooth(double x) {
  final c = x.clamp(0.0, 1.0);
  return c * c * (3 - 2 * c);
}

/// Built-in root paths matching `make_motions_s14.py` (used when the
/// motion file has none, and in tests).
abstract final class TripPaths {
  static const boardSeconds = 0.9, boardForward = 0.62, boardUp = 0.17;
  static const mountSeconds = 1.1, mountSide = 0.42, mountBack = 0.10;

  static final board = RootPath([
    for (var i = 0; i < 10; i++)
      (
        boardSeconds * i / 9,
        boardForward * _smooth((i / 9) / 0.92),
        boardUp * _smooth(((i / 9) - 0.18) / 0.5),
        0.0,
      ),
  ]);

  static final mount = RootPath([
    for (var i = 0; i < 10; i++)
      (
        mountSeconds * i / 9,
        -mountBack * (1 - _smooth(((i / 9) - 0.3) / 0.5)),
        0.0,
        mountSide * (1 - _smooth(((i / 9) - 0.3) / 0.5)),
      ),
  ]);

  static final dismount = RootPath([
    for (final s in mount.samples.reversed)
      (mountSeconds - s.$1, s.$2, s.$3, s.$4),
  ]);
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
    this.busKneel,
    this.fadeIn = false,
    this.fadeOut = false,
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

  /// When the bus kneels (lowers to the kerb) while stopped.
  final (double, double)? busKneel;

  /// Whether the trip opens from dark / closes to dark (heading out ends
  /// on the room with the character away).
  final bool fadeIn, fadeOut;

  /// Half the length of the dip to dark at each cut, in seconds.
  static const dip = 0.16;

  /// How dark the view is at [t] (0 clear .. 1 dark): a short dip at every
  /// cut between shots, and the fades at the start and end.
  double veilAt(double t) {
    var v = 0.0;
    for (final (start, _) in cuts.skip(1)) {
      v = math.max(v, 1 - (t - start).abs() / dip);
    }
    if (fadeIn) v = math.max(v, 1 - t / (dip * 1.4));
    if (fadeOut) v = math.max(v, 1 - (total - t) / dip);
    return v.clamp(0.0, 1.0);
  }

  /// Bus lowered 0 (ride height) .. 1 (kneeling), 0.3 s each way.
  double busKneelAt(double t) {
    final w = busKneel;
    if (w == null) return 0;
    const k = 0.3;
    if (t <= w.$1 || t >= w.$2 + k) return 0;
    if (t < w.$1 + k) return _smooth((t - w.$1) / k);
    if (t <= w.$2) return 1;
    return 1 - _smooth((t - w.$2) / k);
  }

  static const walkSpeed = 1.45;

  /// Brisk, in the room (on the way out and back in).
  static const roomSpeed = 1.6;
  static const busDoorX = -5.12; // the bus's front door, from its centre
  static const busHalfWidth = 1.275;

  /// Inside the bus: how far in from the kerb-side wall they stand.
  static const busAisle = 0.62;

  /// The longest room walk in a trip: a longer way starts part-way along
  /// (out: near the door; back: nearer the spot) so trips stay short.
  static const roomOut = 1.2, roomBack = 2.0;

  /// Seated on the bike: the character's root relative to the bike (the
  /// session-14 bike has its origin under the saddle nose).
  static final rideSeat = vm.Vector3(0, 0, 0);

  /// Seated at the desk: the root sits this far below the seat height
  /// (session 14 clips put the root on the seat).
  static const sitBelowSeat = 0.0;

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

  /// Where the character starts the room walk: on the line from the spot
  /// toward [to], at most [most] metres from [to].
  static vm.Vector3 _near(vm.Vector3 from, vm.Vector3 to, double most) {
    final d = to - from
      ..y = 0;
    if (d.length <= most) return from.clone();
    return to - d.normalized() * most;
  }

  /// Where the bus stops: its front door level with the stop.
  static vm.Vector3 busStopAt(StreetRoute r) =>
      vm.Vector3(r.stop.x - busDoorX, r.bus.y, r.bus.z);

  /// Where the character stands (on the pavement) to step up into the bus.
  static vm.Vector3 _boardStart(StreetRoute r) {
    final side = (r.stop.z - r.bus.z).sign;
    return vm.Vector3(
      r.stop.x,
      r.stop.y,
      r.bus.z + side * (busHalfWidth + 0.3),
    );
  }

  /// Inside the bus, a little way down the aisle from the door.
  static vm.Vector3 _aisle(StreetRoute r, double back) {
    final side = (r.stop.z - r.bus.z).sign;
    return vm.Vector3(
      r.stop.x + back,
      r.stop.y + TripPaths.boardUp,
      r.bus.z + side * (busHalfWidth - busAisle),
    );
  }

  /// Facing from the kerb into the bus.
  static double _intoBus(StreetRoute r) =>
      TripTrack.yawAlong(vm.Vector3(0, 0, r.bus.z - r.stop.z));

  /// The rider's root beside the bike before getting on.
  static vm.Vector3 _mountStart(StreetRoute r, RootPath mount) {
    final yaw = TripTrack.west;
    final (f, _, l) = mount.at(0);
    final fwd = vm.Vector3(math.sin(yaw), 0, -math.cos(yaw));
    final left = vm.Vector3(math.cos(yaw), 0, math.sin(yaw));
    return r.bike + rideSeat + fwd * f + left * l;
  }

  /// Clock in for an activity away from home: a few steps to the front
  /// door with the bag, the street (walk, bus or bike), then arriving at
  /// [place] (null: no arrival shot). About 5–6 s.
  static TripPlan headingOut({
    required HomeScene home,
    required CommuteClip clip,
    PlaceScene? place,
    RootPath? board,
    RootPath? mount,
  }) {
    final boardPath = board ?? TripPaths.board;
    final mountPath = mount ?? TripPaths.mount;
    final cuts = <(double, TripShot)>[(0, TripShot.room)];
    final door = home.door;
    final exit = door?.inside ?? legacyExit(home);
    final start = _near(home.avatarPosition, exit, roomOut);
    final me = _Path(0, start, TripTrack.yawAlong(exit - start));
    (double, double)? doorOpen;
    if (door != null) {
      me.walkAround(door.inside, roomSpeed, home.obstacles);
      final opens = math.max(0.0, me.t - 0.35);
      me.walkTo(
        door.inside + (door.outside - door.inside) * 0.6,
        roomSpeed * 0.85,
      );
      me.hide();
      doorOpen = (opens, me.t + 0.25);
      me.hold(0.12);
    } else {
      me.walkAround(exit, roomSpeed, home.obstacles);
      me.hide();
      me.hold(0.1);
    }
    final route = home.route;
    _Path? vehicle;
    (double, double)? busDoors, kneel;
    if (route != null) {
      final s = me.t;
      cuts.add((s, TripShot.street));
      switch (clip.mode) {
        case CommuteMode.walk:
          // Out of the building door and off along the pavement.
          final out = [route.door, ..._outPath(route)];
          out.add(out.last + vm.Vector3(-clip.streetMetres, 0, 0));
          final walk = _head(out, clip.streetMetres);
          me.jump(walk.first, yaw: TripTrack.yawAlong(walk[1] - walk.first));
          me.walkPath(walk.sublist(1), walkSpeed);
          me.hold(0.05, motion: CharacterMotion.walk);
        case CommuteMode.bus:
          // The bus is pulling in as the shot opens; it kneels, the doors
          // open, they step up and in, walk down the aisle, the doors
          // close and it pulls away with them on board.
          final into = _intoBus(route);
          me.jump(route.stop, yaw: into);
          final stopAt = busStopAt(route);
          final bus = _Path(s, stopAt + vm.Vector3(11, 0, 0), 0);
          bus.drive(stopAt, 0.8, easeIn: false);
          final arrived = bus.t;
          final boardAt = _boardStart(route);
          me.wait(arrived - 0.45);
          me.walkTo(boardAt, 1.25);
          me.turn(into, 0.15);
          final doorsOpen = arrived + 0.12;
          me.wait(doorsOpen + 0.15);
          me.oneShot(CharacterMotion.board, boardPath, into);
          final aboard = me.t;
          // Down the aisle toward the back, then stand.
          me.walkTo(_aisle(route, 0.6), 1.2);
          me.hold(0.05);
          busDoors = (doorsOpen, aboard + 0.1);
          kneel = (arrived - 0.1, aboard + 0.25);
          final go = aboard + 0.35;
          bus.wait(go);
          me.wait(go);
          final inside = me.p - stopAt;
          final yawIn = me.yaw;
          bus.drive(stopAt - vm.Vector3(30, 0, 0), 1.3, easeIn: true);
          // They ride along inside.
          for (final k in bus.keys.where((k) => k.t > go)) {
            if (k.t > go + 0.8) break;
            me._key(k.t, k.position + inside, yaw: yawIn);
          }
          vehicle = bus;
        case CommuteMode.bike:
          // Beside the bike (a cut): get on, pedal off.
          final bike = _Path(s, route.bike, 0);
          me.jump(_mountStart(route, mountPath), yaw: TripTrack.west);
          me.hold(0.1);
          me.oneShot(CharacterMotion.mount, mountPath, TripTrack.west);
          me.hold(0.05, motion: CharacterMotion.ride);
          final go = me.t;
          bike.wait(go);
          final to = route.bike - vm.Vector3(clip.streetMetres, 0, 0);
          bike.drive(to, 1.9, easeIn: true);
          for (final k in bike.keys.where((k) => k.t > go)) {
            if (k.t > go + 1.35) break;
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
      final walk = _tail(place.path, place.throughDoor ? 1.5 : 2.0);
      me.jump(walk.first, yaw: TripTrack.yawAlong(walk[1] - walk.first));
      me.walkPath(walk.sublist(1), 1.4);
      me.hide();
      me.hold(0.3);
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
      busKneel: kneel,
      carry: (0, me.t),
      caption: caption,
      fadeIn: true,
      fadeOut: true,
    );
  }

  /// Clock out: back on the street (on foot, off the bus or off the bike),
  /// then in through the front door with the bag, set it down and turn to
  /// the camera. About 3–4 s.
  static TripPlan comingHome({
    required HomeScene home,
    required CommuteClip clip,
    RootPath? dismount,
  }) {
    final off = dismount ?? TripPaths.dismount;
    final cuts = <(double, TripShot)>[];
    final route = home.route;
    _Path? vehicle;
    (double, double)? busDoors, kneel;
    late _Path me;
    if (route != null) {
      cuts.add((0, TripShot.street));
      final inPath = [...route.walkway, route.door];
      switch (clip.mode) {
        case CommuteMode.walk:
          final full = [inPath.first + vm.Vector3(3.0, 0, 0), ...inPath];
          final walk = _tail(full, 1.9);
          me = _Path(0, walk.first, TripTrack.yawAlong(walk[1] - walk.first));
          me.walkPath(walk.sublist(1), walkSpeed);
        case CommuteMode.bus:
          // Stopped at the kerb, kneeling, doors open: they step down and
          // off, and the bus pulls away behind them.
          final stopAt = busStopAt(route);
          final bus = _Path(0, stopAt, 0);
          final inside = _aisle(route, 0.1);
          final down = _boardStart(route);
          final outYaw = TripTrack.yawAlong(down - inside);
          me = _Path(0, inside, outYaw);
          me.hold(0.1, motion: CharacterMotion.walk);
          me._key(
            me.t + 0.55,
            vm.Vector3(down.x, down.y, down.z),
            yaw: outYaw,
            motion: CharacterMotion.walk,
          );
          final offAt = me.t;
          final walk = _head([down, ...inPath], walkSpeed * 1.1);
          me.walkPath(walk.sublist(1), walkSpeed);
          busDoors = (-1, offAt + 0.05);
          kneel = (-1, offAt + 0.2);
          bus.wait(offAt + 0.5);
          bus.drive(stopAt - vm.Vector3(30, 0, 0), 1.3, easeIn: true);
          me.wait(math.min(bus.t, offAt + 1.3));
          vehicle = bus;
        case CommuteMode.bike:
          final bike = _Path(0, route.bike + vm.Vector3(4, 0, 0), 0);
          bike.drive(route.bike, 0.75, easeIn: false);
          me = _Path(0, bike.keys.first.position + rideSeat, TripTrack.west);
          for (final k in bike.keys.skip(1)) {
            me._key(
              k.t,
              k.position + rideSeat,
              yaw: TripTrack.west,
              motion: CharacterMotion.ride,
            );
          }
          me.oneShot(CharacterMotion.dismount, off, TripTrack.west);
          me.hold(0.1);
          vehicle = bike;
      }
      me.hide();
      me.hold(0.05);
    } else {
      me = _Path(0, home.avatarPosition, 0, visible: false);
    }
    final r = me.t;
    cuts.add((r, TripShot.room));
    final door = home.door;
    (double, double)? doorOpen;
    final threshold = door?.inside ?? legacyExit(home);
    // The last [roomBack] metres of the way in (around any furniture).
    final way = [
      threshold,
      ...detour(threshold, home.avatarPosition, home.obstacles),
      home.avatarPosition,
    ];
    final (from, rest) = _lastStretch(way, roomBack);
    final atDoor = (from - threshold).length < 0.05;
    me.jump(from, yaw: TripTrack.yawAlong(rest.first - from));
    if (door != null && atDoor) doorOpen = (r, r + 0.45);
    me.walkPath(rest, roomSpeed);
    final setDown = me.t;
    me.turn(_faceYaw(home), 0.35);
    me.hold(0.15);
    return TripPlan._(
      cuts: cuts,
      me: me.build(),
      mode: clip.mode,
      total: me.t,
      vehicle: vehicle?.build(),
      roomDoorOpen: doorOpen,
      busDoorOpen: busDoors,
      busKneel: kneel,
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
    me.walkAround(behind, 1.3, home.obstacles);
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
    me.walkAround(home.avatarPosition, 1.3, home.obstacles);
    me.turn(_faceYaw(home), 0.4);
    return TripPlan._(
      cuts: const [(0, TripShot.room)],
      me: me.build(),
      mode: CommuteMode.walk,
      total: me.t,
    );
  }

  /// The point [most] metres before the end of polyline [way] (or its
  /// start, if shorter) and the corners left to walk from there.
  static (vm.Vector3, List<vm.Vector3>) _lastStretch(
    List<vm.Vector3> way,
    double most,
  ) {
    var left = most;
    for (var i = way.length - 1; i > 0; i--) {
      final seg = way[i] - way[i - 1];
      final len = vm.Vector3(seg.x, 0, seg.z).length;
      if (len >= left) {
        return (way[i] - seg * (left / len), way.sublist(i));
      }
      left -= len;
    }
    return (way.first, way.sublist(1));
  }

  /// Clearance kept between the character's root and furniture.
  static const clearance = 0.32;

  /// Waypoints (not including [to]) that keep a straight walk from [from]
  /// to [to] [clearance] clear of each obstacle, stepping out to the side
  /// the line already passes on.
  static List<vm.Vector3> detour(
    vm.Vector3 from,
    vm.Vector3 to,
    List<HomeObstacle> obstacles,
  ) {
    final out = <vm.Vector3>[];
    final a = vm.Vector3(from.x, 0, from.z), b = vm.Vector3(to.x, 0, to.z);
    final ab = b - a;
    final len2 = ab.length2;
    if (len2 < 1e-6) return out;
    for (final o in obstacles) {
      final c = vm.Vector3(o.center.x, 0, o.center.z);
      final k = ((c - a).dot(ab) / len2).clamp(0.0, 1.0);
      if (k <= 0.02 || k >= 0.98) continue;
      final near = a + ab * k;
      final need = o.radius + clearance;
      if ((near - c).length >= need) continue;
      var side = near - c;
      if (side.length < 1e-3) side = vm.Vector3(-ab.z, 0, ab.x);
      side.normalize();
      // Two steps, before and after it, so the bend is gentle.
      final along = ab.normalized();
      final len = math.sqrt(len2);
      for (final f in const [-0.7, 0.7]) {
        final w = c + side * (need + 0.08) + along * (need * f);
        // Never a step back behind the start or past the end.
        final at = (w - a).dot(along);
        if (at <= 0.05 || at >= len - 0.05) continue;
        out.add(vm.Vector3(w.x, from.y, w.z));
      }
    }
    return out;
  }

  /// The character's root while seated at [desk].
  static vm.Vector3 seated(HomeDesk desk) =>
      vm.Vector3(desk.seat.x, desk.seat.y - sitBelowSeat, desk.seat.z);
}
