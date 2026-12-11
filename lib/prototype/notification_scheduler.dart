/// Hands a [ReminderPlanner] plan to the phone's own notification system.
/// Local only: no server, no account, nothing leaves the device.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'reminders.dart';

abstract class NotificationScheduler {
  /// Asks for permission (Android 13+). Only called after the user turns
  /// reminders on and has read why. Returns whether notifications can show.
  Future<bool> requestPermission();

  /// Replaces every scheduled notice with [notices].
  Future<void> replaceAll(List<PlannedNotice> notices);
}

/// Does nothing (tests, fixtures, platforms without notifications).
class NoNotifications implements NotificationScheduler {
  const NoNotifications();
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<void> replaceAll(List<PlannedNotice> notices) async {}
}

class LocalNotificationScheduler implements NotificationScheduler {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  Future<void> _init() => _ready ??= () async {
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
  }();

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> requestPermission() async {
    try {
      await _init();
      final android = _android;
      if (android == null) return false;
      return await android.requestNotificationsPermission() ??
          await android.areNotificationsEnabled() ??
          false;
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
      return false;
    }
  }

  /// Debug-only previews (fixture 'notify'): shows [notices] right away.
  Future<void> showNow(List<PlannedNotice> notices) async {
    await _init();
    for (final n in notices) {
      await _plugin.show(
        id: n.id,
        title: n.title,
        body: n.body,
        notificationDetails: _details(n),
      );
    }
  }

  static NotificationDetails _details(PlannedNotice n) => NotificationDetails(
    android: n.kind == NoticeKind.payday || n.kind == NoticeKind.pace
        ? const AndroidNotificationDetails(
            'good_news',
            'Good news',
            channelDescription: 'Payday, moving news and your weekly pace',
          )
        : const AndroidNotificationDetails(
            'daily',
            'Daily reminder',
            channelDescription: 'A gentle nudge if today’s not logged',
          ),
  );

  @override
  Future<void> replaceAll(List<PlannedNotice> notices) async {
    try {
      await _init();
      await _plugin.cancelAll();
      final now = DateTime.now();
      for (final n in notices) {
        if (!n.at.isAfter(now)) continue;
        await _plugin.zonedSchedule(
          id: n.id,
          // Local wall time → exact instant (DST handled by DateTime).
          scheduledDate: tz.TZDateTime.from(n.at.toUtc(), tz.UTC),
          title: n.title,
          body: n.body,
          notificationDetails: _details(n),
          // Inexact: no exact-alarm permission needed; a few minutes late
          // is fine for a reminder.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('Could not schedule reminders: $e');
    }
  }
}
