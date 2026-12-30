// What a phone without 3D shows: the layered still character, the room
// pictures, calm trips, and the one plain graphics line.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/Avatar/avatar_model.dart';
import 'package:projects/Avatar/avatar_still_index.g.dart';
import 'package:projects/Avatar/avatar_still_layers.dart';
import 'package:projects/Avatar/avatar_widget.dart';
import 'package:projects/home3d/home_room.dart';
import 'package:projects/home3d/home_scene.dart';
import 'package:projects/home3d/home_still.dart';
import 'package:projects/home3d/home_still_index.g.dart';
import 'package:projects/home3d/place_scene.dart';
import 'package:projects/prototype/feedback.dart';
import 'package:projects/prototype/graphics_info.dart';
import 'package:projects/prototype/places.dart';
import 'package:vector_math/vector_math.dart' as vm;

Widget _room({
  String? headingOut,
  String? comingHome,
  bool delivery = false,
  bool reduced = false,
  VoidCallback? onOut,
  VoidCallback? onHome,
  VoidCallback? onDelivery,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Scaffold(
      body: SingleChildScrollView(
        child: HomeRoom(
          avatar: AvatarModel(),
          owned: const {},
          activeSubscriptions: const {},
          freshFood: const {},
          onEdit: null,
          place: Place.gym,
          headingOut: headingOut,
          onHeadingOutShown: onOut,
          comingHome: comingHome,
          onComingHomeShown: onHome,
          arrival: 'Made it.',
          playDelivery: delivery,
          onDeliveryShown: onDelivery,
        ),
      ),
    ),
  ),
);

Future<void> _settleIn(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump();
  }
}

void main() {
  group('layers', () {
    test('every picture in the index is in the app, and no others', () {
      final files = {
        for (final sex in ['male', 'female'])
          for (final f in Directory(
            'assets/avatar3d/stills/$sex',
          ).listSync().whereType<File>())
            '$sex/${f.uri.pathSegments.last.replaceAll('.webp', '')}',
      };
      expect(files, stillIndex.keys.toSet());
    });

    test('every saved choice gives a dressed person on both bodies', () {
      expect(StillLayers.complete, isTrue);
      for (final body in ['M', 'F']) {
        for (final framing in StillFraming.values) {
          for (final skin in StillLayers.skinFor.keys) {
            for (final hair in StillLayers.hairFor.keys) {
              for (final outfit in ['tee', 'sweater', 'hoodie', 'jacket']) {
                final names = [
                  for (final l in StillLayers.of(
                    AvatarModel(
                      bodyType: body,
                      skinTone: skin,
                      hairStyle: hair,
                      outfit: outfit,
                      glasses: 'round',
                      facialHair: 'stubble',
                    ),
                    framing,
                  ))
                    l.asset,
                ];
                String why = '$body $framing $skin $hair $outfit: $names';
                bool has(String s) => names.any((n) => n.contains('_$s'));
                expect(
                  has('body_${StillLayers.skinFor[skin]}'),
                  isTrue,
                  reason: why,
                );
                expect(
                  has('head1_${StillLayers.skinFor[skin]}'),
                  isTrue,
                  reason: why,
                );
                expect(has('top_'), isTrue, reason: why);
                // The real thing, not the nearest look. (The old tee has
                // always shown the sweater.)
                expect(
                  has('top_${outfit == 'tee' ? 'sweater' : outfit}'),
                  isTrue,
                  reason: why,
                );
                expect(
                  has('under_'),
                  outfit == 'hoodie' || outfit == 'jacket',
                  reason: why,
                );
                expect(has('hair_'), hair != 'no_hair', reason: why);
                if (hair != 'no_hair') {
                  final own = hair == 'dreads' ? 'locs' : hair;
                  expect(has('hair_$own'), isTrue, reason: why);
                }
                expect(has('glasses') && has('stubble'), isTrue, reason: why);
                if (framing == StillFraming.full) {
                  expect(has('pants') && has('shoes'), isTrue, reason: why);
                }
              }
            }
          }
        }
      }
    });

    test('every face, brow, earring and makeup has its own picture', () {
      for (final body in ['M', 'F']) {
        for (final framing in StillFraming.values) {
          for (var face = 1; face <= AvatarModel.faceCount; face++) {
            for (final skin in StillLayers.skinFor.keys) {
              for (final shape in ['oval', 'defined']) {
                for (final (brows, makeup, earrings) in [
                  ('thin', 'natural', 'studs'),
                  ('natural', 'none', 'none'),
                  ('thick', 'evening', 'hoops'),
                ]) {
                  final names = [
                    for (final l in StillLayers.of(
                      AvatarModel(
                        bodyType: body,
                        skinTone: skin,
                        face: face,
                        faceShape: shape,
                        brows: brows,
                        makeup: makeup,
                        earrings: earrings,
                        facialHair: 'stubble',
                      ),
                      framing,
                    ))
                      l.asset.split('/').last,
                  ];
                  final f = framing.name;
                  final d = shape == 'defined' ? 'd' : '';
                  expect(
                    names,
                    containsAll([
                      '${f}_head$face${d}_${StillLayers.skinFor[skin]}.webp',
                      '${f}_brows${face}_$brows.webp',
                      '${f}_stubble$face.webp',
                      if (makeup != 'none') '${f}_makeup${face}_$makeup.webp',
                      if (earrings != 'none') '${f}_earrings_$earrings.webp',
                    ]),
                  );
                }
              }
            }
          }
        }
      }
    });

    test('the shade hair throws is skin-warm on every hair colour', () {
      for (final body in ['M', 'F']) {
        for (final framing in StillFraming.values) {
          for (final hair in StillLayers.hairFor.keys) {
            final layers = StillLayers.of(
              AvatarModel(bodyType: body, hairStyle: hair, hairColor: 'silver'),
              framing,
            );
            int at(String part) => layers.indexWhere(
              (l) => l.asset.contains('/${framing.name}_${part}_'),
            );
            final why = '$body $framing $hair';
            if (hair == 'no_hair') {
              expect(at('hairshade'), -1, reason: why);
              continue;
            }
            // Over the face and top, under the hair, never tinted.
            expect(at('hairshade'), greaterThan(at('top')), reason: why);
            expect(at('hairshade'), lessThan(at('hair')), reason: why);
            expect(layers[at('hairshade')].filter, isNull, reason: why);
          }
        }
      }
    });

    test('hair colours differ; the picture itself stays the same', () {
      final a = StillLayers.of(AvatarModel(hairColor: 'black'), .bust);
      final b = StillLayers.of(AvatarModel(hairColor: 'honey'), .bust);
      expect([for (final l in a) l.asset], [for (final l in b) l.asset]);
      expect(a, isNot(b));
      expect(AvatarWidget.hairColors.keys, StillLayers.hairShades.keys);
    });
  });

  group('room', () {
    for (final id in HomeScene.ids) {
      test('$id: the character stands fully in the picture', () {
        final home = HomeScene.loaded(id)!;
        final s = StillStand.at(home.room.camera, home.avatarPosition);
        expect(s.feet.dx, inInclusiveRange(.1, .9));
        expect(s.feet.dy, inInclusiveRange(.6, .96));
        // The head (about 1.95 m with tall hair) is in the picture too.
        expect(s.feet.dy - s.metre * 1.95, greaterThan(0));
      });
    }

    test(
      'the character is in the picture on every street and at every place',
      () {
        void inFrame(HomeCamera c, vm.Vector3 at, String why) {
          final p = StillProjection(c);
          for (final q in [p(at), p(at + vm.Vector3(0, 1.8, 0))]) {
            expect(q.dx, inInclusiveRange(.05, .95), reason: why);
            expect(q.dy, inInclusiveRange(.05, .95), reason: why);
          }
        }

        for (final id in HomeScene.ids) {
          final s = HomeScene.loaded(id)!;
          inFrame(s.street.camera, s.route!.walkway.first, id);
        }
        for (final p in Place.values.where((p) => p.out)) {
          final s = PlaceScene.loaded(p)!;
          inFrame(s.set.camera, s.path[1], p.name);
        }
      },
    );

    test('every rendered thing in the index has its picture', () {
      for (final k in homeStillIndex.keys) {
        final [home, name] = k.split('/');
        expect(
          File('assets/home3d/$home/things/$name.webp').existsSync(),
          isTrue,
          reason: k,
        );
      }
    });
  });

  group('calm trips', () {
    test('shots follow each other and the caption changes on arrival', () {
      final t = CalmTrip(const [
        CalmShot.room(1),
        CalmShot('street', 2),
        CalmShot('place', 2),
      ], arrival: true);
      expect(t.seconds, 5);
      expect(t.at(0).$1, 0);
      expect(t.at(1.5).$1, 1);
      expect(t.at(99).$1, 2);
      expect(t.arrivedAt(2.9), isFalse);
      expect(t.arrivedAt(3.1), isFalse, reason: 'still fading in');
      expect(t.arrivedAt(3.6), isTrue);
    });

    testWidgets('heading out plays, arrives, and is reported once', (
      tester,
    ) async {
      var shown = 0;
      await tester.pumpWidget(
        _room(headingOut: 'Off to the gym.', onOut: () => shown++),
      );
      await _settleIn(tester);
      expect(find.text('Off to the gym.'), findsOneWidget);
      expect(find.byKey(const ValueKey('calmTrip')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 3600));
      expect(find.text('Made it.'), findsOneWidget);
      expect(shown, 0);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(shown, 1);
      expect(find.byKey(const ValueKey('calmTrip')), findsNothing);
    });

    testWidgets('clocking out on the way there still brings them home', (
      tester,
    ) async {
      var out = 0, back = 0;
      await tester.pumpWidget(
        _room(headingOut: 'Off to the gym.', onOut: () => out++),
      );
      await _settleIn(tester);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(
        _room(
          headingOut: 'Off to the gym.',
          comingHome: 'Back home.',
          onOut: () => out++,
          onHome: () => back++,
        ),
      );
      await tester.pump(const Duration(seconds: 6));
      await _settleIn(tester);
      expect(out, 1);
      expect(find.text('Back home.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await _settleIn(tester);
      expect((out, back), (1, 1));
    });

    testWidgets('coming home can be skipped', (tester) async {
      var shown = 0;
      await tester.pumpWidget(
        _room(comingHome: 'Back home.', onHome: () => shown++),
      );
      await _settleIn(tester);
      await tester.tap(find.byKey(const ValueKey('skipClockMoment')));
      await tester.pump();
      expect(shown, 1);
      expect(find.byKey(const ValueKey('clockMoment')), findsNothing);
      await tester.pump(const Duration(seconds: 9));
      expect(shown, 1);
    });

    testWidgets('a delivery shows the street, then the room', (tester) async {
      var shown = 0;
      await tester.pumpWidget(_room(delivery: true, onDelivery: () => shown++));
      await _settleIn(tester);
      expect(find.text('Dinner’s on the way.'), findsOneWidget);
      expect(find.byKey(const ValueKey('skipDelivery')), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(shown, 1);
      expect(find.byKey(const ValueKey('skipDelivery')), findsNothing);
    });

    testWidgets('reduced motion goes straight to the end', (tester) async {
      var out = 0, food = 0;
      await tester.pumpWidget(
        _room(
          headingOut: 'Off to the gym.',
          delivery: true,
          reduced: true,
          onOut: () => out++,
          onDelivery: () => food++,
        ),
      );
      await _settleIn(tester);
      expect((out, food), (1, 1));
      expect(find.byKey(const ValueKey('calmTrip')), findsNothing);
    });
  });

  group('graphics line', () {
    setUp(GraphicsInfo.debugReset);
    tearDown(GraphicsInfo.debugReset);

    test('says 3D only once a 3D view really ran', () {
      expect(GraphicsInfo.line, 'Graphics: not checked yet');
      GraphicsInfo.ok();
      expect(GraphicsInfo.line, 'Graphics: 3D');
    });

    test('a failure wins, with its reason in the feedback note only', () {
      GraphicsInfo.ok();
      GraphicsInfo.failed(StateError('no Impeller\nsecond line'));
      expect(
        GraphicsInfo.line,
        'Graphics: simple (this phone can’t run the 3D)',
      );
      final note = FeedbackSender.note(
        device: 'x',
        graphics: GraphicsInfo.note,
      );
      expect(note, contains('no Impeller'));
      expect(note, isNot(contains('second line')));
      expect(note, contains('renderer: '));
    });
  });
}
