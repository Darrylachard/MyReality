import 'dart:async';

import 'package:projects/prototype/home_details.dart';

/// Runs before every test file. Home's Details start open so the tests that
/// reach into them (plan rows, other clock-ins, history, the dream) can;
/// home_first_screen_test.dart checks the closed first screen.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  HomeDetails.openByDefault = true;
  await testMain();
}
