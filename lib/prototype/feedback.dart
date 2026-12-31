import 'dart:async';

import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../design/reality_theme.dart';
import 'graphics_info.dart';

/// The build friends test (session 14).
class AppInfo {
  static const version = '0.9.2';
  static const label = 'Friend test';
  static String get line => '$version · $label';
}

/// The last error, kept on the phone in its own box (never the Story's).
class ErrorLog {
  static const box = 'diagnostics';
  static const key = 'lastError';

  static Future<void> open() async {
    try {
      await Hive.openBox<dynamic>(box);
    } catch (_) {
      // A broken log must never stop the app.
    }
  }

  static void record(Object error, [StackTrace? stack]) {
    if (!Hive.isBoxOpen(box)) return;
    final top = (stack?.toString() ?? '').split('\n').take(8).join('\n');
    final text = '${DateTime.now().toIso8601String()}\n$error\n$top';
    unawaited(Hive.box<dynamic>(box).put(key, text).catchError((Object _) {}));
  }

  static String? get last =>
      Hive.isBoxOpen(box) ? Hive.box<dynamic>(box).get(key) as String? : null;
}

/// "Send feedback": a filled-in note through the phone's share sheet.
class FeedbackSender {
  static const _channel = MethodChannel('myreality/feedback');

  static Future<String> device() async {
    try {
      return await _channel.invokeMethod<String>('device') ?? 'Unknown phone';
    } catch (_) {
      return 'Unknown phone';
    }
  }

  static String note({
    required String device,
    String? error,
    String? graphics,
  }) => [
    'MyReality ${AppInfo.line}',
    'Phone: $device',
    ?graphics,
    '',
    'What happened:',
    '',
    'What you expected:',
    '',
    if (error != null) ...['Last error (from the app):', error],
  ].join('\n');

  /// Opens the share sheet. Returns false when it can't (no share sheet).
  static Future<bool> send({String? error}) async {
    final text = note(
      device: await device(),
      error: error ?? ErrorLog.last,
      graphics: GraphicsInfo.note,
    );
    try {
      await _channel.invokeMethod<bool>('share', {
        'subject': 'MyReality feedback (${AppInfo.version})',
        'text': text,
      });
      return true;
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      return false;
    }
  }
}

/// Shown in place of a screen that failed to build: calm words, the Story
/// is safe, and a way to tell Darryl.
class FriendlyError extends StatelessWidget {
  const FriendlyError({super.key, this.details});
  final String? details;

  @override
  Widget build(BuildContext context) => Material(
    color: RealityTheme.background,
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sentiment_neutral, color: RealityTheme.accent),
            const SizedBox(height: 12),
            const Text(
              'Something went wrong here.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'Your Story is saved. Try another tab, or tell us what happened.',
              textAlign: TextAlign.center,
              style: TextStyle(color: RealityTheme.muted),
            ),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: () => FeedbackSender.send(error: details),
              child: const Text('Send feedback'),
            ),
          ],
        ),
      ),
    ),
  );
}
