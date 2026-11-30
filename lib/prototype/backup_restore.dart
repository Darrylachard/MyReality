import 'dart:convert';

import 'story_state.dart';

/// A backup that cannot be restored. [message] is short, user-facing copy;
/// raw parser or type errors are never shown.
class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Every key [StoryState.toMap] writes (schema version 1).
const _requiredKeys = [
  'version',
  'start',
  'title',
  'why',
  'deliverable',
  'minutes',
  'goal',
  'reward',
  'done',
  'raise',
  'avatar',
  'arrears',
  'work',
  'stubs',
  'ledger',
  'owned',
  'legacyDays',
  'legacyStatement',
];

/// Validates pasted "Copy backup" text and returns the Story it holds.
///
/// Nothing is written here. Checks: valid JSON, a map with the exported
/// shape, supported schema version, a successful [StoryState.fromMap], and
/// that the Story can be settled at [now] (on a throwaway copy) so a restored
/// save cannot fail on its first load.
StoryState parseBackup(String text, DateTime now) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) {
    throw const BackupException('Paste your backup text first.');
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(trimmed);
  } on FormatException {
    throw const BackupException(
      'This backup is incomplete or damaged. Copy it again and paste all of it.',
    );
  }
  if (decoded is! Map || !decoded.containsKey('version')) {
    throw const BackupException('This isn’t a MyReality backup.');
  }
  if (decoded['version'] != 1) {
    throw const BackupException(
      'This backup is from a different app version and can’t be restored.',
    );
  }
  final map = decoded;
  if (_requiredKeys.any((k) => !map.containsKey(k))) {
    throw const BackupException(
      'This backup is incomplete. Copy it again and paste all of it.',
    );
  }
  try {
    final story = StoryState.fromMap(map);
    if (story.start != null) DateTime.parse(story.start!);
    if (story.targetMinutes <= 0 || story.goalCents <= 0) {
      throw const FormatException();
    }
    StoryState.fromMap(
      jsonDecode(jsonEncode(story.toMap())) as Map,
    ).settle(now);
    return story;
  } catch (_) {
    throw const BackupException(
      'This backup is damaged and can’t be restored.',
    );
  }
}
