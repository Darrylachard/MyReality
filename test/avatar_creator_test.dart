import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projects/Avatar/avatar_creation_page.dart';
import 'package:projects/Avatar/avatar_model.dart';

void main() {
  testWidgets('phone editor saves a copy with the selected hair color', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final original = AvatarModel();
    AvatarModel? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                saved = await Navigator.of(context).push<AvatarModel>(
                  MaterialPageRoute(
                    builder: (_) => AvatarCreatorPage(initial: original),
                  ),
                );
              },
              child: const Text('Edit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    await tester.pumpAndSettle();
    final swatch = find
        .ancestor(of: find.text('Copper'), matching: find.byType(SizedBox))
        .first;
    final target = find.descendant(of: swatch, matching: find.byType(InkWell));
    await Scrollable.ensureVisible(tester.element(target), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(original.hairColor, 'natural');
    expect(tester.takeException(), isNull);
    await Scrollable.ensureVisible(
      tester.element(find.text('Clothing')),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clothing'));
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
      tester.element(find.text('Jacket')),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jacket'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save appearance'));
    await tester.pumpAndSettle();
    expect(saved?.hairColor, 'copper');
    expect(saved?.outfit, 'jacket');
    expect(original.outfit, 'sweater');
    expect(AvatarModel.fromMap(saved!.toMap()).outfit, 'jacket');
    expect(identical(saved, original), isFalse);
  });

  Future<AvatarModel?> openAndSave(
    WidgetTester tester,
    AvatarModel? original,
    Future<void> Function() edit,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    AvatarModel? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                saved = await Navigator.of(context).push<AvatarModel>(
                  MaterialPageRoute(
                    builder: (_) => AvatarCreatorPage(initial: original),
                  ),
                );
              },
              child: const Text('Edit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await edit();
    await tester.tap(find.text('Save appearance'));
    await tester.pumpAndSettle();
    return saved;
  }

  testWidgets('Male / Female sits under the preview on every tab', (
    tester,
  ) async {
    await openAndSave(tester, AvatarModel(), () async {
      for (final tab in ['Hair', 'Face & skin', 'Clothing', 'Details']) {
        final chip = find.widgetWithText(ChoiceChip, tab);
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(tester.widget<ChoiceChip>(chip).selected, isTrue, reason: tab);
        expect(find.text('Male'), findsOneWidget, reason: tab);
        expect(find.text('Female'), findsOneWidget, reason: tab);
      }
      // The old duplicate control is gone.
      expect(find.text('Silhouette'), findsNothing);
      expect(find.text('Feminine'), findsNothing);
    });
  });

  testWidgets('switching to Female keeps every other choice through Save', (
    tester,
  ) async {
    final original = AvatarModel(
      bodyType: 'M',
      skinTone: 'brown',
      hairStyle: 'curly',
      hairColor: 'honey',
      outfit: 'hoodie',
      outfitColor: 'navy',
      glasses: 'round',
      facialHair: 'stubble',
      faceShape: 'defined',
    );
    final saved = await openAndSave(tester, original, () async {
      await tester.tap(find.text('Female'));
      await tester.pumpAndSettle();
    });
    expect(saved!.bodyType, 'F');
    expect(original.bodyType, 'M');
    final expected = original.toMap()..['body'] = 'F';
    expect(saved.toMap(), expected);
    expect(AvatarModel.fromMap(saved.toMap()).bodyType, 'F');
  });

  testWidgets('each body starts with its own hair; a picked style stays', (
    tester,
  ) async {
    Future<void> tap(String label) async {
      final f = find.text(label);
      await tester.ensureVisible(f.first);
      await tester.pumpAndSettle();
      await tester.tap(f.first);
      await tester.pumpAndSettle();
    }

    final swapped = await openAndSave(tester, AvatarModel(), () async {
      await tap('Female');
    });
    expect(swapped!.hairStyle, 'long');
    final back = await openAndSave(tester, AvatarModel(), () async {
      await tap('Female');
      await tap('Male');
    });
    expect(back!.toMap(), AvatarModel().toMap());
    final picked = await openAndSave(tester, AvatarModel(), () async {
      await tap('Side swept');
      await tap('Female');
    });
    expect(picked!.hairStyle, 'short');
  });

  testWidgets('a ready-made face brings its tone, unless one was picked', (
    tester,
  ) async {
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    final face3 = find.bySemanticsLabel('Face 3');
    final saved = await openAndSave(tester, AvatarModel(), () async {
      await tap(find.text('Face & skin'));
      expect(find.bySemanticsLabel(RegExp(r'^Face \d$')), findsNWidgets(6));
      await tap(face3);
    });
    // Someone who already has a character keeps their own tone.
    expect(saved!.face, 3);
    expect(saved.skinTone, 'light');
    // Someone new gets the face's own tone, until they pick one.
    final fresh = await openAndSave(tester, null, () async {
      await tap(find.text('Face & skin'));
      await tap(face3);
    });
    expect(fresh!.skinTone, 'brown');
    final picked = await openAndSave(tester, null, () async {
      await tap(find.text('Face & skin'));
      // The circle above the name is the button.
      final tan = find.ancestor(
        of: find.text('Tan'),
        matching: find.byType(Column),
      );
      await tap(find.descendant(of: tan.first, matching: find.byType(InkWell)));
      await tap(face3);
    });
    expect(picked!.face, 3);
    expect(picked.skinTone, 'tan');
  });

  testWidgets('earrings, makeup and brows save on both bodies', (tester) async {
    Future<void> tap(String label) async {
      final f = find.widgetWithText(ChoiceChip, label);
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    for (final body in ['M', 'F']) {
      final saved = await openAndSave(
        tester,
        AvatarModel(bodyType: body),
        () async {
          await tap('Face & skin');
          await tap('Thick');
          await tap('Details');
          await tap('Hoops');
          await tap('Evening');
        },
      );
      expect(saved!.brows, 'thick', reason: body);
      expect(saved.earrings, 'hoops', reason: body);
      expect(saved.makeup, 'evening', reason: body);
      expect(saved.bodyType, body);
    }
  });

  testWidgets('an old female save opens as Female and stays Female', (
    tester,
  ) async {
    final old = AvatarModel.fromMap({'body': 'F', 'hair': 'long'});
    final saved = await openAndSave(tester, old, () async {
      final button = tester.widget<SegmentedButton<String>>(
        find.byType(SegmentedButton<String>),
      );
      expect(button.selected, {'F'});
    });
    expect(saved!.bodyType, 'F');
    expect(saved.hairStyle, 'long');
  });

  test('saves without a body keep the old male default', () {
    expect(AvatarModel.fromMap(null).bodyType, 'M');
    expect(AvatarModel.fromMap({'hair': 'short'}).bodyType, 'M');
    expect(AvatarModel.fromMap({'body': 'M'}).bodyType, 'M');
  });
}
