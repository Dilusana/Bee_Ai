import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/reminder_item.dart';

class NotificationService {
  NotificationService() : _plugin = FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const _channelId = 'bee_reminders_channel';
  static const _channelName = 'Bee Reminders';
  static const _channelDesc =
      'Scheduled reminders and snoozed alerts from Bee LifeMate Companion';

  Future<void> init() async {
    if (_initialized) return;
    try {
      tz_data.initializeTimeZones();

      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const windowsSettings = WindowsInitializationSettings(
        appName: 'Bee',
        appUserModelId: 'Com.Bee.Assistant',
        guid: 'b93f8d72-4c28-4d6e-9c9a-5d22e91f1e3a',
      );

      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
        windows: windowsSettings,
      );

      await _plugin.initialize(settings: settings);
      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService init skipped: $e');
    }
  }

  Future<bool> requestPermissions() async {
    await init();
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final granted = await androidPlugin?.requestNotificationsPermission();
        await androidPlugin?.requestExactAlarmsPermission();
        return granted ?? true;
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final granted = await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? true;
      }
      return true;
    } catch (e) {
      debugPrint('Notification permission request failed: $e');
      return false;
    }
  }

  NotificationDetails _details() {
    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.high,
      priority: Priority.high,
    );
    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    const windowsDetails = WindowsNotificationDetails();
    return const NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
      windows: windowsDetails,
    );
  }

  Future<void> scheduleReminder(ReminderItem item) async {
    await init();
    if (!_initialized || item.isCompleted) return;

    final now = DateTime.now();
    final delay = item.scheduledAt.difference(now);
    if (delay.isNegative || delay.inSeconds < 2) {
      return;
    }

    try {
      final scheduledTz = tz.TZDateTime.now(tz.local).add(delay);
      final body = item.amountLabel != null
          ? '${item.notes.isNotEmpty ? "${item.notes} • " : ""}${item.amountLabel}'
          : (item.notes.isNotEmpty
                ? item.notes
                : 'Scheduled reminder from LifeMate Companion');

      await _plugin.zonedSchedule(
        id: item.notificationId,
        title: 'Bee · ${item.title}',
        body: body,
        scheduledDate: scheduledTz,
        notificationDetails: _details(),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: item.id,
      );
    } catch (e) {
      debugPrint('Failed to schedule notification ${item.id}: $e');
    }
  }

  Future<void> showImmediateNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    await init();
    if (!_initialized) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _details(),
      );
    } catch (e) {
      debugPrint('Failed to display notification: $e');
    }
  }

  Future<void> cancelReminder(int notificationId) async {
    await init();
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: notificationId);
    } catch (e) {
      debugPrint('Failed to cancel notification $notificationId: $e');
    }
  }

  Future<void> cancelAll() async {
    await init();
    if (!_initialized) return;
    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('Failed to cancel all notifications: $e');
    }
  }
}
