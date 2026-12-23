import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:projects/prototype/feedback.dart';

void main() {
  test('About shows the version the APK is built with', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('\nversion: ${AppInfo.version}+'));
  });

  test('the feedback note carries version, phone and the last error', () {
    final note = FeedbackSender.note(
      device: 'Acme P7 · Android 15',
      error: 'Bad state',
    );
    expect(note, contains('MyReality 0.9.1 · Friend test'));
    expect(note, contains('Phone: Acme P7 · Android 15'));
    expect(note, contains('What happened:'));
    expect(note, contains('Bad state'));
    expect(FeedbackSender.note(device: 'x'), isNot(contains('Last error')));
  });

  test('the error log stays quiet before it opens', () {
    expect(ErrorLog.last, isNull);
    ErrorLog.record(StateError('nothing to keep yet')); // must not throw
  });
}
