import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:projects/home3d/home_scene.dart';
import 'package:projects/home3d/place_scene.dart';
import 'package:projects/prototype/home_details.dart';
import 'package:projects/prototype/places.dart';

/// Runs before every test file. Home's Details start open so the tests that
/// reach into them (plan rows, other clock-ins, history, the dream) can;
/// home_first_screen_test.dart checks the closed first screen.
///
/// Room and place data is read from real files, which test time never waits
/// for: load it up front so Home's room is ready at once, as on a phone.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  HomeDetails.openByDefault = true;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Future.wait([
      for (final id in HomeScene.ids) HomeScene.load(id),
      for (final p in Place.values) ?PlaceScene.load(p),
    ]);
  });
  await testMain();
}
