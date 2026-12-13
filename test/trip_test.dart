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
        final open = door.openBackdrop;
        if (id == HomeScene.momsPlace) {
          expect(open, isNull, reason: "Mom's hall door already stands open");
        } else {
          expect(File(open!).existsSync(), isTrue, reason: open);
        }
        // Seated: the root sits below the seat, the chair faces the desk.
        final d = home.desk!;
        expect(TripPlan.seated(d).y, lessThan(0));
        expect((d.lookAt - d.seat).length, closeTo(1, 0.01));
        final r = home.route!;
        expect(
          r.bus.x + TripPlan.busDoorX,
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
          expect(out.total, inInclusiveRange(4.5, 9.5));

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
          expect(back.total, inInclusiveRange(2.5, 8.5));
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
      expect((bus.at(opened).position - r.bus).length, lessThan(0.01));
      final street = plan.cuts[1].$1;
      expect(
        (plan.me.at(street + 0.05).position - r.stop).length,
        lessThan(0.01),
      );
      expect(plan.me.at(plan.total).visible, isFalse, reason: 'on the bus');
      expect(bus.at(plan.total).position.x, lessThan(r.bus.x - 5));
    });

    test('bike: walks to the bike, rides off along -X', () {
      final home = _home('house');
      final r = home.route!;
      final plan = TripPlan.headingOut(home: home, clip: CommuteClip.bike);
      final bike = plan.vehicle!;
      final end = plan.total;
      expect(plan.me.at(end).motion, CharacterMotion.ride);
      expect(bike.at(end).position.x, lessThan(r.bike.x - 5));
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

  test('motions: walk, sit and ride loops for every joint key', () {
    final m = Motions.parse(
      jsonDecode(File('assets/avatar3d/motions.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    for (final motion in [
      CharacterMotion.walk,
      CharacterMotion.sit,
      CharacterMotion.ride,
    ]) {
      final c = m.clips[motion]!;
      expect(c.joints, isNotEmpty);
      for (final keys in c.joints.values) {
        expect(keys.length, c.keys);
        for (final q in keys) {
          expect(q.length, closeTo(1, 0.001));
        }
      }
      // Loops: the last key repeats the first.
      for (final keys in c.joints.values) {
        expect((keys.first - keys.last).length, lessThan(1e-3));
      }
    }
    expect(m.walkStride, greaterThan(1));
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
