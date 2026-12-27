import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:hive_flutter/hive_flutter.dart';

import 'feedback.dart';

/// Which graphics this phone gets: the live 3D character and rooms, or the
/// still pictures. Kept in `diagnostics` with the reason (never the Story's
/// box, no personal data), and shown at the bottom of About.
///
/// Android 9 and older always get the stills: Flutter's release engine only
/// turns on its new renderer (Impeller, which the 3D needs) from Android 10
/// (`kMinimumAndroidApiLevelForImpeller = 29` in the engine's
/// flutter_main.cc), and there is no release setting to change that.
abstract final class GraphicsInfo {
  static const key = 'graphics';

  static bool? _works;
  static String? _reason;

  /// Null until a 3D view has tried to start.
  static bool? get works3d => _works;
  static String? get reason => _reason;

  /// True for Flutter's new renderer, false for the older one (Skia).
  static bool get impeller => ui.ImageFilter.isShaderFilterSupported;

  static void ok() {
    // A failure earlier in this run stays: something did fall back.
    if (_works != null) return;
    _works = true;
    _save();
  }

  static void failed(Object error) {
    if (_works == false) return;
    _works = false;
    _reason = '$error'.split('\n').first;
    if (_reason!.length > 240) _reason = _reason!.substring(0, 240);
    _save();
  }

  static void _save() {
    if (!Hive.isBoxOpen(ErrorLog.box)) return;
    unawaited(
      Hive.box<dynamic>(ErrorLog.box).put(key, note).catchError((Object _) {}),
    );
  }

  /// The one plain line in About.
  static String get line => switch (_works) {
    true => 'Graphics: 3D',
    false => 'Graphics: simple (this phone can’t run the 3D)',
    null => 'Graphics: not checked yet',
  };

  /// For the feedback note: the same line plus what a developer needs.
  static String get note => [
    line,
    'renderer: ${impeller ? 'Impeller' : 'Skia'}',
    ?_reason,
  ].join(' · ');

  @visibleForTesting
  static void debugReset() {
    _works = null;
    _reason = null;
  }
}
