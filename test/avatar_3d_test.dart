// 3D avatar: old-save mapping, the 2D fallback when 3D is unavailable, and
// reduced motion. The test environment has no Flutter GPU, so Scene() throws
// here exactly as it would on a phone without it.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:projects/Avatar/avatar_3d_look.dart';
import 'package:projects/Avatar/avatar_3d_view.dart';
import 'package:projects/Avatar/avatar_creation_page.dart';
import 'package:projects/Avatar/avatar_model.dart';
import 'package:projects/Avatar/avatar_widget.dart';
import 'package:projects/Avatar/portrait_painter.dart';
import 'package:projects/prototype/life_scene.dart';

void main() {
  group('old saves map to sensible 3D looks', () {
    test('no saved avatar at all', () {
      final look = Avatar3dLook.of(AvatarModel.fromMap(null));
      expect(look.character, 'male');
      expect(look.skin, 'light');
      expect(look.hair, 'locs'); // default style "dreads" (Locs)
      expect(look.skinAsset, 'assets/avatar3d/male/skin_light.jpg');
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
      expect(
        Avatar3dLook.missingIn3d(model),
        containsAll([
          'Outfit "hoodie" (shows a T-shirt)',
          'Glasses',
          'Face shape',
        ]),
      );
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
    testWidgets('shows the 2D avatar, never a blank box or a crash', (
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
      expect(find.byType(AvatarWidget), findsOneWidget);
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
      // The big preview falls back to the 2D portrait.
      expect(
        find.descendant(
          of: find.byType(Avatar3dView),
          matching: find.byType(AvatarWidget),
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
          matching: find.byType(AvatarWidget),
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
      expect(find.byType(AvatarWidget), findsOneWidget);
    });
  });
}
