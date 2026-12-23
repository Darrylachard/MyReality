import 'dart:convert';

import 'package:hive/hive.dart';

import 'story_state.dart';

class StoryRepository {
  static const key = 'storyPrototypeV1';

  /// The save that was active before the most recent restore, stored raw
  /// (exactly as it was in the box, even if this version cannot read it).
  static const beforeRestoreKey = 'storyPrototypeV1.beforeRestore';
  final Box<dynamic> box;
  late StoryState state;
  bool _busy = false;
  StoryRepository(this.box) {
    final saved = box.get(key);
    state = saved == null
        ? StoryState.fromLegacy(box.get('progress') as Map?)
        : StoryState.fromMap(saved as Map);
  }

  Future<void> update(DateTime now, void Function(StoryState) command) async {
    if (_busy) throw StateError('A save is already in progress');
    _busy = true;
    try {
      final next = StoryState.fromMap(
        jsonDecode(jsonEncode(state.toMap())) as Map,
      );
      next.settle(now);
      command(next);
      await box.put(key, next.toMap());
      // A stopped emulator must not depend on an eventual buffered disk write.
      await box.flush();
      state = next;
    } finally {
      _busy = false;
    }
  }

  /// Replaces the active Story with [backup]. See [writeRestore].
  Future<void> restore(DateTime now, StoryState backup) async {
    if (_busy) throw StateError('A save is already in progress');
    _busy = true;
    try {
      state = await writeRestore(box, now, backup);
    } finally {
      _busy = false;
    }
  }

  /// Copies the current raw save to [beforeRestoreKey] (replacing any older
  /// copy) and writes [backup], settled at [now] like every other save, as
  /// the active Story. Both values go in one write, then flush. Works even
  /// when the current save is unreadable, so it is usable from the load-error
  /// screen. If anything fails, the box is put back as it was (best effort)
  /// and the error is rethrown; the caller must not report success.
  static Future<StoryState> writeRestore(
    Box<dynamic> box,
    DateTime now,
    StoryState backup,
  ) async {
    final next = StoryState.fromMap(
      jsonDecode(jsonEncode(backup.toMap())) as Map,
    );
    next.settle(now);
    // A restored backup never gets the one-time moving-in money.
    next.startGiftDone = true;
    final hadSave = box.containsKey(key);
    final original = box.get(key);
    final hadCopy = box.containsKey(beforeRestoreKey);
    final previousCopy = box.get(beforeRestoreKey);
    try {
      await box.putAll({
        // With no active save there is nothing to keep; an older copy stays.
        if (hadSave) beforeRestoreKey: original,
        key: next.toMap(),
      });
      await box.flush();
    } catch (_) {
      try {
        if (hadSave) {
          await box.put(key, original);
        } else {
          await box.delete(key);
        }
        if (hadCopy) {
          await box.put(beforeRestoreKey, previousCopy);
        } else {
          await box.delete(beforeRestoreKey);
        }
        await box.flush();
      } catch (_) {
        // The original error is the one to report.
      }
      rethrow;
    }
    return next;
  }
}
