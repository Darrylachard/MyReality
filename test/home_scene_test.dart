import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:projects/home3d/home_scene.dart';
import 'package:projects/home3d/home_stage.dart';

HomeDressing dress({
  Set<String> owned = const {},
  Set<String> subs = const {},
  Set<String> food = const {},
}) => HomeDressing.of(owned: owned, activeSubscriptions: subs, freshFood: food);

void main() {
  group('HomeDressing', () {
    test('empty Story: starter laptop on the desk, TV off', () {
      final d = dress();
      expect(d.items, [const HomePlacement('laptop', 'laptop')]);
      expect(d.tvOn, isFalse);
      expect(d.awayNote, isFalse);
    });

    test('home purchases stay in the room', () {
      final d = dress(owned: {'plant', 'workspace', 'reward'});
      expect(
        d.items,
        containsAll(const [
          HomePlacement('plant', 'plant'),
          HomePlacement('desk_lamp', 'desk_lamp'),
          HomePlacement('monitor', 'monitor'),
          // The laptop makes room for the earned display.
          HomePlacement('laptop', 'bed'),
        ]),
      );
    });

    test('each active subscription shows its object', () {
      final d = dress(subs: {'streaming', 'music', 'gym', 'gaming'});
      expect(d.tvOn, isTrue);
      expect(
        d.items.map((p) => p.item),
        containsAll(['speaker', 'gym_bag', 'controller']),
      );
    });

    test('paused subscriptions are not passed in: TV off, objects gone', () {
      // The page passes only subscriptions that are not paused.
      final d = dress(subs: {});
      expect(d.tvOn, isFalse);
      expect(d.items.map((p) => p.item), isNot(contains('speaker')));
    });

    test('fresh food appears; dinner out only leaves a note', () {
      final d = dress(food: {'coffee', 'snack', 'takeout', 'groceries'});
      expect(
        d.items.map((p) => p.item),
        containsAll(['coffee', 'snack', 'takeout_bag', 'groceries']),
      );
      final away = dress(food: {'dinner_out'});
      expect(away.awayNote, isTrue);
      expect(away.items, [const HomePlacement('laptop', 'laptop')]);
    });
  });

  group('home.json', () {
    for (final id in HomeScene.ids) {
      final file = File('assets/home3d/$id/home.json');
      test('$id parses and has every slot and asset', () {
        if (!file.existsSync()) {
          markTestSkipped('$id not built yet');
          return;
        }
        final home = HomeScene.fromJson(
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
        );
        expect(home.id, id);
        final everything = dress(
          owned: {'plant', 'workspace', 'reward'},
          subs: {'streaming', 'music', 'gym', 'gaming'},
          food: {'coffee', 'snack', 'takeout', 'groceries'},
        );
        for (final p in [
          ...everything.items,
          const HomePlacement('laptop', 'laptop'),
        ]) {
          expect(home.slots, contains(p.slot), reason: p.toString());
        }
        for (final path in [
          home.room.backdrop,
          home.room.environment,
          home.street.backdrop,
          home.street.environment,
        ]) {
          expect(File(path).existsSync(), isTrue, reason: path);
        }
        for (final item in [...HomeDressing.allItems, 'car']) {
          expect(
            File('assets/home3d/items/$item.glb').existsSync(),
            isTrue,
            reason: item,
          );
        }
        // The car drives in and stops; the character stands on the floor.
        expect(home.carFrom.distanceTo(home.carTo), greaterThan(5));
        expect(home.avatarPosition.y, closeTo(0, 0.01));
      });
    }

    test("Mom's place: the door is in clear view and the chair back covers "
        'whoever sits in it', () {
      final home = HomeScene.fromJson(
        jsonDecode(
          File('assets/home3d/moms_place/home.json').readAsStringSync(),
        ) as Map<String, dynamic>,
      );
      final cam = home.room.camera;
      // Screen x per metre of depth, from the room camera.
      double across(double x, double z) =>
          (x - cam.position.x) / (z - cam.position.z);
      final door = home.door!.inside, mom = home.momPosition!;
      expect(
        across(door.x, door.z) - across(mom.x, mom.z),
        greaterThan(0.25),
        reason: 'Mom is well left of the door',
      );
      final chair = home.occluders.single;
      expect(File(chair.image).existsSync(), isTrue);
      final f = (cam.target - cam.position).normalized();
      final seat = (home.desk!.seat - cam.position).dot(f);
      expect(chair.depth, inInclusiveRange(seat - 0.4, seat - 0.1));
    });

    test('Mom stands at Mom\'s place only, on the floor', () {
      for (final id in HomeScene.ids) {
        final file = File('assets/home3d/$id/home.json');
        if (!file.existsSync()) continue;
        final home = HomeScene.fromJson(
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
        );
        if (id == HomeScene.momsPlace) {
          expect(home.momPosition, isNotNull);
          expect(home.momPosition!.y, closeTo(0, 0.01));
          // In the background: further from the camera than the character.
          final cam = home.room.camera.position;
          expect(
            home.momPosition!.distanceTo(cam),
            greaterThan(home.avatarPosition.distanceTo(cam) + 1),
          );
        } else {
          expect(home.momPosition, isNull, reason: id);
        }
      }
      expect(File('assets/home3d/people/mom.glb').existsSync(), isTrue);
      expect(File('assets/home3d/items/moving_box.glb').existsSync(), isTrue);
    });

    test('unknown homes fall back to the first apartment', () {
      expect(HomeScene.resolve('castle'), HomeScene.firstApartment);
      expect(HomeScene.resolve('house'), 'house');
    });

    test('the default home is the first apartment', () {
      expect(HomeScene.defaultId, HomeScene.firstApartment);
    });
  });

  group('DeliveryTimeline', () {
    test('street, then room; 4-6 seconds in all', () {
      expect(DeliveryTimeline.total, inInclusiveRange(4, 6));
      expect(DeliveryTimeline.streetAt(0), isTrue);
      expect(
        DeliveryTimeline.streetAt(DeliveryTimeline.street + 0.01),
        isFalse,
      );
    });

    test('the car eases to a stop and stays stopped', () {
      expect(DeliveryTimeline.carAt(0), 0);
      expect(DeliveryTimeline.carAt(DeliveryTimeline.carDrive), 1);
      expect(DeliveryTimeline.carAt(DeliveryTimeline.street), 1);
      final early = DeliveryTimeline.carAt(0.5);
      final late = DeliveryTimeline.carAt(2.0) - DeliveryTimeline.carAt(1.5);
      expect(early, greaterThan(late));
    });

    test('the character turns to the food in the room, then back', () {
      expect(DeliveryTimeline.turnAt(1.0), 0);
      expect(DeliveryTimeline.turnAt(DeliveryTimeline.street + 1.0), 1);
      expect(DeliveryTimeline.turnAt(DeliveryTimeline.total), closeTo(0, 1e-9));
    });
  });

  group('MoveInTimeline', () {
    test('about four seconds: dark, reveal, look around, unpack', () {
      expect(MoveInTimeline.total, inInclusiveRange(3.5, 4.5));
      expect(MoveInTimeline.veilAt(0), 1);
      expect(MoveInTimeline.veilAt(MoveInTimeline.reveal), 0);
      expect(MoveInTimeline.veilAt(MoveInTimeline.total), 0);
    });

    test('the look-around turns both ways and ends facing front', () {
      final turns = [
        for (var t = 0.0; t <= MoveInTimeline.total; t += 0.05)
          MoveInTimeline.lookAt(t),
      ];
      expect(turns.reduce((a, b) => a > b ? a : b), greaterThan(0.2));
      expect(turns.reduce((a, b) => a < b ? a : b), lessThan(-0.2));
      expect(MoveInTimeline.lookAt(0), 0);
      expect(MoveInTimeline.lookAt(MoveInTimeline.total), 0);
    });

    test('boxes stay until the end, then are unpacked', () {
      expect(MoveInTimeline.unpackAt(1.0), 0);
      expect(MoveInTimeline.unpackAt(MoveInTimeline.unpack), 0);
      expect(MoveInTimeline.unpackAt(MoveInTimeline.total - 0.2), 1);
    });
  });
}
