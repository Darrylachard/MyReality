// 3D avatar: old-save mapping, the 2D fallback when 3D is unavailable, and
// reduced motion. The test environment has no Flutter GPU, so Scene() throws
// here exactly as it would on a phone without it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/Avatar/avatar_3d_look.dart';
import 'package:projects/Avatar/avatar_3d_view.dart';
import 'package:projects/Avatar/avatar_creation_page.dart';
import 'package:projects/Avatar/avatar_model.dart';
import 'package:projects/Avatar/avatar_still.dart';
import 'package:projects/Avatar/avatar_widget.dart';
import 'package:projects/Avatar/portrait_painter.dart';
import 'package:projects/prototype/life_scene.dart';

void main() {
  group('old saves map to sensible 3D looks', () {
    test('no saved avatar at all', () {
      final look = Avatar3dLook.of(AvatarModel.fromMap(null));
      expect(look.character, 'male');
      expect(look.skin, 'light');
      // A new user starts with short hair (task 17).
      expect(look.hair, 'short');
      expect(look.skinAsset, 'assets/avatar3d/male/skin_light.jpg');
    });

    test('a saved avatar without hair keeps the Locs it always showed', () {
      final model = AvatarModel.fromMap({'body': 'M', 'skin': 'tan'});
      expect(model.hairStyle, 'dreads');
      expect(Avatar3dLook.of(model).hair, 'locs');
      // A full save keeps its own hair.
      expect(AvatarModel.fromMap({'hair': 'dreads'}).hairStyle, 'dreads');
      expect(AvatarModel().hairStyle, 'short');
    });

    test('a full save from the 2D editor', () {
      final saved = {
        'body': 'F',
        'skin': 'dark',
        'hair': 'ponytail',
        'hairColor': 'silver',
        'outfit': 'hoodie',
        'outfitColor': 'navy',
        'glasses': 'round',
        'facialHair': 'none',
        'faceShape': 'defined',
      };
      final model = AvatarModel.fromMap(saved);
      final look = Avatar3dLook.of(model);
      expect(look.character, 'female');
      expect(look.skin, 'deep');
      expect(look.hair, 'ponytail');
      expect(
        look.asset('hair_ponytail'),
        'assets/avatar3d/female/female_hair_ponytail.glb',
      );
      // The save itself is untouched: same keys and values round-trip.
      expect(model.toMap(), saved);
      // Hoodie, glasses and face shape now all have a 3D version.
      expect(look.outfit, 'hoodie');
      expect(look.glasses, isTrue);
      expect(look.jaw, 1);
      expect(look.stubble, isFalse);
      expect(Avatar3dLook.missingIn3d(model), isEmpty);
    });

    test('outfits, glasses, stubble and face shape map to 3D', () {
      for (final o in ['sweater', 'hoodie', 'jacket']) {
        final look = Avatar3dLook.of(AvatarModel(outfit: o, bodyType: 'F'));
        expect(look.outfit, o);
        expect(
          look.asset('top_$o'),
          'assets/avatar3d/female/female_top_$o.glb',
        );
        expect(
          Avatar3dLook.missingIn3d(AvatarModel(outfit: o, hairStyle: 'short')),
          isEmpty,
        );
      }
      final plain = Avatar3dLook.of(AvatarModel(hairStyle: 'short'));
      expect(plain.glasses, isFalse);
      expect(plain.stubble, isFalse);
      expect(plain.jaw, 0);
      expect(plain.skinAsset, 'assets/avatar3d/male/skin_light.jpg');
      final detailed = Avatar3dLook.of(
        AvatarModel(
          hairStyle: 'short',
          skinTone: 'dark',
          glasses: 'round',
          facialHair: 'stubble',
          faceShape: 'defined',
        ),
      );
      expect(detailed.glasses, isTrue);
      expect(detailed.jaw, 1);
      expect(detailed.skinAsset, 'assets/avatar3d/male/skin_deep_stubble.jpg');
      // Each detail changes the look, so the 3D view updates live.
      expect(detailed, isNot(plain));
      for (final change in <AvatarModel>[
        AvatarModel(hairStyle: 'short', outfit: 'jacket'),
        AvatarModel(hairStyle: 'short', glasses: 'round'),
        AvatarModel(hairStyle: 'short', facialHair: 'stubble'),
        AvatarModel(hairStyle: 'short', faceShape: 'defined'),
      ]) {
        expect(Avatar3dLook.of(change), isNot(plain));
      }
    });

    test('every 3D file the mapping can ask for ships with the app', () {
      // Old and new saves alike must never point at a missing model.
      for (final body in ['M', 'F']) {
        for (final skin in ['light', 'tan', 'brown', 'dark']) {
          for (final beard in ['none', 'stubble']) {
            final look = Avatar3dLook.of(
              AvatarModel(bodyType: body, skinTone: skin, facialHair: beard),
            );
            expect(
              File(look.skinAsset).existsSync(),
              isTrue,
              reason: look.skinAsset,
            );
          }
        }
        final look = Avatar3dLook.of(AvatarModel(bodyType: body));
        for (final part in [
          'body',
          'pants',
          'shoes',
          'glasses',
          for (final o in Avatar3dLook.outfits) 'top_$o',
          for (final h in Avatar3dLook.hairStyles) 'hair_$h',
        ]) {
          expect(
            File(look.asset(part)).existsSync(),
            isTrue,
            reason: look.asset(part),
          );
        }
      }
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(File(Avatar3dLook.hairTexture).existsSync(), isTrue);
      expect(pubspec, contains(Avatar3dLook.hairTexture));
      expect(Avatar3dLook.sharesHairTexture('hair_long'), isTrue);
      expect(Avatar3dLook.sharesHairTexture('hair_buzz'), isFalse);
      expect(Avatar3dLook.sharesHairTexture('top_hoodie'), isFalse);
      for (final c in ['male', 'female']) {
        for (final t in ['light', 'tan', 'brown', 'deep']) {
          expect(pubspec, contains('assets/avatar3d/$c/skin_${t}_stubble.jpg'));
        }
      }
    });

    test('the studio light and ground shadow assets ship', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final a in [
        'assets/avatar3d/studio_env.png',
        'assets/avatar3d/shadow_blob.png',
      ]) {
        expect(File(a).existsSync(), isTrue, reason: a);
        expect(pubspec, contains(a));
      }
    });

    test('unknown outfit or details fall back to the sweater, no extras', () {
      final look = Avatar3dLook.of(
        AvatarModel.fromMap({'outfit': 'cape', 'faceShape': 'heart'}),
      );
      expect(look.outfit, 'sweater');
      expect(look.jaw, 0);
      expect(look.glasses, isFalse);
    });

    test('every editor hairstyle has a 3D look, clean shave has no hair', () {
      for (final style in [
        'buzz',
        'short',
        'curly',
        'dreads',
        'long',
        'ponytail',
      ]) {
        final hair = Avatar3dLook.of(AvatarModel(hairStyle: style)).hair;
        expect(Avatar3dLook.hairStyles, contains(hair), reason: style);
      }
      expect(Avatar3dLook.of(AvatarModel(hairStyle: 'no_hair')).hair, isNull);
    });

    test('every skin tone, hair colour and fabric has a 3D value', () {
      for (final skin in ['light', 'tan', 'brown', 'dark']) {
        expect([
          'light',
          'tan',
          'brown',
          'deep',
        ], contains(Avatar3dLook.of(AvatarModel(skinTone: skin)).skin));
      }
      for (final c in AvatarWidget.hairColors.keys) {
        final rgba = Avatar3dLook.of(AvatarModel(hairColor: c)).hairColor;
        expect(rgba.every((v) => v >= 0 && v <= 1), isTrue, reason: c);
      }
      for (final c in PortraitPainter.clothes.keys) {
        final rgba = Avatar3dLook.of(AvatarModel(outfitColor: c)).topColor;
        expect(rgba.every((v) => v >= 0 && v <= 1), isTrue, reason: c);
      }
      // Different choices give different looks (so the 3D view updates).
      expect(
        Avatar3dLook.of(AvatarModel(hairColor: 'honey')),
        isNot(Avatar3dLook.of(AvatarModel(hairColor: 'black'))),
      );
    });

    test('unknown or damaged values fall back instead of failing', () {
      final model = AvatarModel.fromMap({
        'body': 'X',
        'skin': 'purple',
        'hair': 'mohawk',
        'hairColor': 'green',
        'outfitColor': 'pink',
      });
      final look = Avatar3dLook.of(model);
      expect(look.character, 'male');
      expect(look.skin, 'light');
      expect(look.hair, 'short');
      expect(look, Avatar3dLook.of(AvatarModel(hairStyle: 'short')));
    });
  });

  group('fallback when 3D is unavailable', () {
    testWidgets('shows the rendered still, never the cartoon or a blank box', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: Avatar3dView(
              avatar: AvatarModel(bodyType: 'F'),
              width: 200,
              height: 240,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      expect(find.byType(AvatarStill), findsOneWidget);
      expect(find.byType(AvatarWidget), findsNothing);
      expect(find.bySemanticsLabel('Your character'), findsOneWidget);
      expect(tester.getSize(find.byType(Avatar3dView)), const Size(200, 240));
    });

    testWidgets('uses the given fallback widget (forced off too)', (
      tester,
    ) async {
      Avatar3dView.debugDisable3d = true;
      addTearDown(() => Avatar3dView.debugDisable3d = false);
      await tester.pumpWidget(
        MaterialApp(
          home: Avatar3dView(
            avatar: AvatarModel(),
            width: 64,
            height: 80,
            fallback: const Text('2D here'),
          ),
        ),
      );
      expect(find.text('2D here'), findsOneWidget);
    });

    testWidgets('editor and Home card still work with the 2D fallback', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final avatar = AvatarModel();
      await tester.pumpWidget(
        MaterialApp(home: AvatarCreatorPage(initial: avatar)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(Avatar3dView), findsOneWidget);
      // Opens on the face; Clothing shows the whole person; the switch
      // goes back.
      Avatar3dFraming framing() =>
          tester.widget<Avatar3dView>(find.byType(Avatar3dView)).framing;
      expect(framing(), Avatar3dFraming.bust);
      await tester.ensureVisible(find.text('Clothing'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clothing'));
      await tester.pumpAndSettle();
      expect(framing(), Avatar3dFraming.fullBody);
      await tester.tap(find.byTooltip('Face'));
      await tester.pumpAndSettle();
      expect(framing(), Avatar3dFraming.bust);
      await tester.tap(find.byTooltip('Full body'));
      await tester.pumpAndSettle();
      expect(framing(), Avatar3dFraming.fullBody);
      // The big preview falls back to the rendered still.
      expect(
        find.descendant(
          of: find.byType(Avatar3dView),
          matching: find.byType(AvatarStill),
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LifeScene(
              compact: true,
              avatar: avatar,
              owned: const {},
              onEdit: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(
        find.descendant(
          of: find.byType(Avatar3dView),
          matching: find.byType(AvatarStill),
        ),
        findsOneWidget,
      );
    });
  });

  group('reduced motion', () {
    test('idle animation and idle turn stop; drag still turns', () {
      expect(Avatar3dView.playsIdle(reducedMotion: false), isTrue);
      expect(Avatar3dView.playsIdle(reducedMotion: true), isFalse);
      for (final t in [0.0, 1.5, 3.0, 7.25, 600.0]) {
        expect(
          Avatar3dView.yawAt(
            seconds: t,
            dragYaw: 0,
            idleTurn: true,
            reducedMotion: true,
          ),
          0,
        );
        expect(
          Avatar3dView.yawAt(
            seconds: t,
            dragYaw: 0.5,
            idleTurn: true,
            reducedMotion: true,
          ),
          0.5,
        );
      }
      // With motion allowed, Home sways slowly and stays within +-16 degrees.
      final sway = Avatar3dView.yawAt(
        seconds: 3,
        dragYaw: 0,
        idleTurn: true,
        reducedMotion: false,
      );
      expect(sway, closeTo(0.28, 1e-9));
      expect(
        Avatar3dView.yawAt(
          seconds: 3,
          dragYaw: 0,
          idleTurn: false,
          reducedMotion: false,
        ),
        0,
      );
    });

    testWidgets('fallback with reduced motion lays out without errors', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Center(
              child: Avatar3dView(
                avatar: AvatarModel(),
                width: 64,
                height: 80,
                framing: Avatar3dFraming.bust,
                idleTurn: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      expect(find.byType(AvatarStill), findsOneWidget);
      expect(find.byType(AvatarWidget), findsNothing);
    });
  });
}
