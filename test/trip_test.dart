import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:projects/Avatar/motions.dart';
import 'package:projects/home3d/commute.dart';
import 'package:projects/home3d/home_scene.dart';
import 'package:projects/home3d/place_scene.dart';
import 'package:projects/home3d/trip.dart';
import 'package:projects/prototype/places.dart';
import 'package:vector_math/vector_math.dart' as vm;

HomeScene _home(String id) => HomeScene.fromJson(
  jsonDecode(File('assets/home3d/$id/home.json').readAsStringSync())
      as Map<String, dynamic>,
);

PlaceScene _place(Place p) => PlaceScene.fromJson(
  p,
  jsonDecode(File(PlaceScene.assetFor(p)).readAsStringSync())
      as Map<String, dynamic>,
);

/// Durations by home, place and commute, for the report.
final _durations = <String>[];

void main() {
  group('room walks step around furniture', () {
    double closest(TripPlan plan, vm.Vector3 c, double from, double to) {
      var best = double.infinity;
      for (var t = from; t <= to; t += 0.02) {
        final p = plan.me.at(t).position;
        final dx = p.x - c.x, dz = p.z - c.z;
        best = math.min(best, math.sqrt(dx * dx + dz * dz));
      }
      return best;
    }

    final home = _home(HomeScene.firstApartment);
    final table = home.obstacles.single;
    test('the first apartment knows its coffee table', () {
      expect(table.radius, greaterThan(0.3));
    });
    test('to and from the desk', () {
      for (final plan in [TripPlan.toDesk(home), TripPlan.fromDesk(home)]) {
        expect(
          closest(plan, table.center, 0, plan.total),
          greaterThan(table.radius + 0.2),
        );
      }
    });
    test("Mom stands clear of every walk at her place", () {
      final mom = _home(HomeScene.momsPlace);
      final at = mom.momPosition!;
      final place = _place(Place.library);
      for (final clip in CommuteClip.all) {
        final out = TripPlan.headingOut(home: mom, clip: clip, place: place);
        final back = TripPlan.comingHome(home: mom, clip: clip);
        expect(closest(out, at, 0, out.cuts[1].$1), greaterThan(0.5));
        expect(
          closest(back, at, back.cuts.last.$1, back.total),
          greaterThan(0.5),
        );
      }
      for (final plan in [TripPlan.toDesk(mom), TripPlan.fromDesk(mom)]) {
        expect(closest(plan, at, 0, plan.total), greaterThan(0.5));
      }
    });
    test('coming home from the door', () {
      for (final clip in CommuteClip.all) {
        final plan = TripPlan.comingHome(home: home, clip: clip);
        final room = plan.cuts.last.$1;
        expect(
          closest(plan, table.center, room, plan.total),
          greaterThan(table.radius + 0.2),
          reason: clip.id,
        );
      }
    });
  });

  group('door data (session 13)', () {
    for (final id in HomeScene.ids) {
      test('$id has a front door, a desk chair and a street route', () {
        final home = _home(id);
        final door = home.door;
        expect(door, isNotNull, reason: 'every home is left through a door');
        expect(home.desk, isNotNull);
        expect(home.route, isNotNull);
        // The door is further from the camera than the character's spot,
        // and the hall point is beyond it.
        final cam = home.room.camera.position;
        double dist(v) => (v - cam).length as double;
        expect(dist(door!.inside), greaterThan(dist(home.avatarPosition)));
        expect(dist(door.outside), greaterThan(dist(door.inside)));
        // Every home, Mom's place too since session 14, shows the door shut
        // and swings it open as you pass.
        final open = door.openBackdrop;
        expect(File(open!).existsSync(), isTrue, reason: open);
        // Seated: the root sits on the seat (session 14 clips), the chair
        // faces the desk.
        final d = home.desk!;
        expect(TripPlan.seated(d).y, closeTo(d.seat.y, 1e-6));
        expect((d.lookAt - d.seat).length, closeTo(1, 0.01));
        final r = home.route!;
        expect(
          TripPlan.busStopAt(r).x + TripPlan.busDoorX,
          closeTo(r.stop.x, 0.01),
          reason: 'the bus door stops at the stop',
        );
      });
    }
  });

  group('places (session 13)', () {
    test('every place out of home has an arrival shot', () {
      for (final p in Place.outside) {
        final scene = _place(p);
        expect(File(scene.set.backdrop).existsSync(), isTrue, reason: p.name);
        expect(File(scene.set.environment).existsSync(), isTrue);
        expect(scene.path.length, greaterThanOrEqualTo(2));
        expect(scene.throughDoor, p != Place.park);
      }
      expect(PlaceScene.load(Place.home), isNull, reason: 'no trip at home');
    });
  });

  group('trips', () {
    for (final id in HomeScene.ids) {
      for (final clip in CommuteClip.all) {
        test('$id by ${clip.id}: out through the door, arrive, come home', () {
          final home = _home(id);
          final place = _place(Place.library);
          final out = TripPlan.headingOut(home: home, clip: clip, place: place);
          expect(out.shotAt(0), TripShot.room);
          expect(out.shotAt(out.total - 0.01), TripShot.place);
          expect(out.cuts.map((c) => c.$2), [
            TripShot.room,
            TripShot.street,
            TripShot.place,
          ]);
          expect(out.me.at(0).visible, isTrue);
          expect(out.me.at(out.total).visible, isFalse);
          // Walks through the door: passes the inside point, then the hall,
          // while the door stands open.
          final door = home.door!;
          final passIn = _firstNear(out.me, door.inside);
          final passOut = _firstNear(
            out.me,
            door.inside + (door.outside - door.inside) * 0.6,
          );
          expect(passIn, isNotNull);
          expect(passOut, greaterThan(passIn!));
          if (door.openBackdrop != null) {
            expect(out.roomDoorOpenAt(passIn), isTrue);
            expect(out.roomDoorOpenAt(passOut! - 0.01), isTrue);
            expect(out.roomDoorOpenAt(0), isFalse);
          }
          expect(out.me.at(passIn).motion, CharacterMotion.walk);
          // Arrival caption over the place shot only.
          final arrive = out.cuts.last.$1;
          expect(out.captionAt(arrive + 0.1), isTrue);
          expect(out.captionAt(arrive - 0.1), isFalse);
          // Session 14: about 5–6 s out (Darryl's pick), 3–4 s back.
          expect(out.total, inInclusiveRange(4.0, 6.6));

          final back = TripPlan.comingHome(home: home, clip: clip);
          expect(back.shotAt(0), TripShot.street);
          expect(back.shotAt(back.total), TripShot.room);
          final end = back.me.at(back.total);
          expect(end.visible, isTrue);
          expect((end.position - home.avatarPosition).length, lessThan(0.01));
          final face = TripTrack.roomYaw(
            home.avatarLookAt - home.avatarPosition,
          );
          expect(_angle(end.yaw, face), lessThan(0.01));
          expect(back.carryingAt(back.total - 0.05), isFalse);
          expect(back.total, inInclusiveRange(2.0, 4.6));
          // Dips to dark at every cut, clear in between.
          for (final (at, _) in out.cuts.skip(1)) {
            expect(out.veilAt(at), closeTo(1, 1e-6));
            expect(out.veilAt(at + TripPlan.dip + 0.05), 0);
          }
          expect(out.veilAt(0), 1, reason: 'opens from dark');
          _durations.add(
            '$id ${clip.id}: out ${out.total.toStringAsFixed(1)} s, '
            'back ${back.total.toStringAsFixed(1)} s; cuts out ${out.cuts.map((c) => c.$1.toStringAsFixed(1)).join('/')} back ${back.cuts.map((c) => c.$1.toStringAsFixed(1)).join('/')}',
          );
        });
      }
    }

    test('bus: waits at the stop, doors open, boards, bus leaves', () {
      final home = _home(HomeScene.firstApartment);
      final r = home.route!;
      final plan = TripPlan.headingOut(home: home, clip: CommuteClip.bus);
      final bus = plan.vehicle!;
      final opened = plan.busDoorOpen!.$1 + 0.3;
      expect(plan.busDoorAt(opened), 1);
      final stopAt = TripPlan.busStopAt(r);
      expect((bus.at(opened).position - stopAt).length, lessThan(0.01));
      expect(plan.busKneelAt(opened), 1, reason: 'kneels while stopped');
      final street = plan.cuts[1].$1;
      expect(
        (plan.me.at(street + 0.05).position - r.stop).length,
        lessThan(0.01),
      );
      // Steps up into the bus (no fade), then rides along inside it.
      final steps = [
        for (var t = 0.0; t < plan.total; t += 0.02)
          if (plan.me.at(t).motion == CharacterMotion.board) t,
      ];
      expect(steps, isNotEmpty);
      expect(
        plan.me.at(steps.last).position.y,
        closeTo(r.stop.y + TripPaths.boardUp, 0.03),
      );
      final end = plan.total - 0.01;
      expect(plan.me.at(end).visible, isTrue, reason: 'seen through windows');
      final inBus = plan.me.at(end).position - bus.at(end).position;
      expect(inBus.z.abs(), lessThan(TripPlan.busHalfWidth));
      expect(bus.at(plan.total).position.x, lessThan(stopAt.x - 3));
      expect(plan.busDoorAt(end), 0, reason: 'doors shut before it leaves');
    });

    test('bike: walks to the bike, rides off along -X', () {
      final home = _home('house');
      final r = home.route!;
      final plan = TripPlan.headingOut(home: home, clip: CommuteClip.bike);
      final bike = plan.vehicle!;
      final end = plan.total;
      expect(plan.me.at(end).motion, CharacterMotion.ride);
      expect(bike.at(end).position.x, lessThan(r.bike.x - 2.5));
      // Gets on with the mount motion, ending on the saddle.
      final mounting = [
        for (var t = 0.0; t < end; t += 0.02)
          if (plan.me.at(t).motion == CharacterMotion.mount) t,
      ];
      expect(mounting, isNotEmpty);
      final seated = plan.me.at(mounting.last + 0.03).position;
      expect((seated - r.bike).length, lessThan(0.05));
      final rider = plan.me.at(end - 0.2).position;
      expect(
        (rider - (bike.at(end - 0.2).position + TripPlan.rideSeat)).length,
        lessThan(0.3),
      );
      expect(plan.carryingAt(end - 0.2), isFalse, reason: 'bag off on bike');
    });

    test('without an arrival shot the trip ends on the street', () {
      final home = _home('motel');
      final plan = TripPlan.headingOut(home: home, clip: CommuteClip.walk);
      expect(plan.shotAt(plan.total - 0.01), TripShot.street);
      expect(plan.caption, isNull);
    });

    test('working at home: to the desk and seated, then back', () {
      for (final id in HomeScene.ids) {
        final home = _home(id);
        final to = TripPlan.toDesk(home);
        final seated = to.me.at(to.total);
        expect(seated.motion, CharacterMotion.sit);
        expect(
          (seated.position - TripPlan.seated(home.desk!)).length,
          lessThan(0.01),
        );
        expect(to.total, lessThan(5));
        final back = TripPlan.fromDesk(home);
        expect(
          (back.me.at(back.total).position - home.avatarPosition).length,
          lessThan(0.01),
        );
      }
    });

    tearDownAll(() {
      // ignore: avoid_print
      if (_durations.isNotEmpty) print(_durations.join('\n'));
    });
  });

  test('motions: per-body loops and one-shots for every joint key', () {
    final raw = jsonDecode(
      File('assets/avatar3d/motions.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final body in ['female', 'male']) {
      final m = Motions.parse(raw, body: body);
      for (final motion in CharacterMotion.values.skip(1)) {
        final c = m.clips[motion]!;
        expect(c.joints, isNotEmpty, reason: '$body ${motion.name}');
        expect(c.loop, !motion.oneShot);
        for (final keys in c.joints.values) {
          expect(keys.length, c.keys);
          for (final q in keys) {
            expect(q.length, closeTo(1, 0.002));
          }
          // Loops: the last key repeats the first.
          if (c.loop) expect((keys.first - keys.last).length, lessThan(2e-3));
        }
      }
      expect(m.walkStride, inInclusiveRange(1.0, 1.6));
      expect(m.saddle, inInclusiveRange(0.7, 1.05));
      expect(m.sitRootAtSeat, isTrue);
      for (final shot in [
        CharacterMotion.board,
        CharacterMotion.mount,
        CharacterMotion.dismount,
      ]) {
        final path = m.rootPaths[shot]!;
        expect(path.seconds, closeTo(m.clips[shot]!.seconds, 0.01));
      }
      // The walk speed matches the stride: a 1.45 m/s walk plays the loop
      // at speed / stride, so the planted foot never slides.
      expect(
        m.rateFor(CharacterMotion.walk, 1.45),
        closeTo(1.45 / m.walkStride, 1e-9),
      );
    }
    final f = Motions.parse(raw, body: 'female');
    final male = Motions.parse(raw, body: 'male');
    expect(male.walkStride, greaterThan(f.walkStride), reason: 'longer legs');
    expect(male.saddle, greaterThan(f.saddle));
    // The built-in root paths match the file's.
    final board = f.rootPaths[CharacterMotion.board]!;
    final (bf, bu, _) = board.at(board.seconds);
    final (tf, tu, _) = TripPaths.board.at(TripPaths.board.seconds);
    expect(bf, closeTo(tf, 0.01));
    expect(bu, closeTo(tu, 0.01));
  });

  test('motions convert to the engine frame like the glTF importer', () {
    // A knee bend about +X in the file is a bend about -X once flutter_scene
    // has mirrored Z (the sit had its legs pointing backwards without this).
    final bend = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), 1.2);
    final n = Motions.native(bend);
    final expected = vm.Quaternion.axisAngle(vm.Vector3(-1, 0, 0), 1.2);
    expect((n - expected).length, lessThan(1e-6));
    // A turn about Y keeps its axis but reverses too; about Z is unchanged.
    final roll = vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), 0.4);
    expect((Motions.native(roll) - roll).length, lessThan(1e-6));
  });
}

double? _firstNear(TripTrack track, dynamic point) {
  for (var t = 0.0; t <= track.end; t += 0.01) {
    final p = track.at(t);
    if (p.visible && (p.position - point).length < 0.06) return t;
  }
  return null;
}

double _angle(double a, double b) {
  final d = (a - b) % (2 * math.pi);
  return math.min(d, 2 * math.pi - d);
}
