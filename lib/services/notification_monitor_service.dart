import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/monitored_notification.dart';
import 'voice_announcement_policy.dart';

/// Platform bridge to Android's [LifeMateNotificationListenerService].
/// Gracefully no-ops on non-Android platforms and in widget test environments.
class NotificationMonitorService {
  NotificationMonitorService({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _methodChannel =
           methodChannel ??
           const MethodChannel(
             'com.bee.assistant/notification_monitor_methods',
           ),
       _eventChannel =
           eventChannel ??
           const EventChannel(
             'com.bee.assistant/notification_monitor_events',
           );

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  Stream<MonitoredNotification>? _cachedStream;
  bool _channelUnavailable = false;

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Stream<MonitoredNotification> get notificationStream {
    if (!isSupported) {
      return const Stream<MonitoredNotification>.empty();
    }
    return _cachedStream ??= _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map(
          (event) => MonitoredNotification.fromNativeMap(
            event as Map<Object?, Object?>,
          ),
        )
        .handleError((Object error) {
          debugPrint('NotificationMonitorService stream error: $error');
        });
  }

  Future<bool> isPermissionGranted() async {
    if (!isSupported || _channelUnavailable) return false;
    try {
      final result = await _methodChannel.invokeMethod<bool>(
        'isPermissionGranted',
      );
      return result ?? false;
    } on MissingPluginException {
      _channelUnavailable = true;
      return false;
    } on PlatformException catch (e) {
      debugPrint('isPermissionGranted error: $e');
      return false;
    }
  }

  Future<bool> isServiceConnected() async {
    if (!isSupported) return false;
    try {
      final result = await _methodChannel.invokeMethod<bool>(
        'isServiceConnected',
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      debugPrint('isServiceConnected error: $e');
      return false;
    }
  }

  Future<bool> openNotificationAccessSettings() async {
    if (!isSupported) return false;
    try {
      final result = await _methodChannel.invokeMethod<bool>(
        'openNotificationAccessSettings',
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      debugPrint('openNotificationAccessSettings error: $e');
      return false;
    }
  }

  Future<List<MonitoredNotification>> drainPendingNotifications() async {
    if (!isSupported) return const [];
    try {
      final rawList = await _methodChannel.invokeMethod<List<Object?>>(
        'getPendingNotifications',
      );
      return _parseList(rawList);
    } on MissingPluginException {
      return const [];
    } on PlatformException catch (e) {
      debugPrint('drainPendingNotifications error: $e');
      return const [];
    }
  }

  Future<List<MonitoredNotification>> getActiveNotifications() async {
    if (!isSupported) return const [];
    try {
      final rawList = await _methodChannel.invokeMethod<List<Object?>>(
        'getActiveNotifications',
      );
      return _parseList(rawList);
    } on MissingPluginException {
      return const [];
    } on PlatformException catch (e) {
      debugPrint('getActiveNotifications error: $e');
      return const [];
    }
  }

  Future<void> syncBackgroundConfig({
    required bool monitoringEnabled,
    required bool aiEnabled,
    required bool ignoreLowPrioritySocial,
    required List<String> monitoredSources,
    required String claudeApiKey,
  }) async {
    if (!isSupported || _channelUnavailable) return;
    try {
      await _methodChannel.invokeMethod<bool>('syncBackgroundConfig', {
        'monitoringEnabled': monitoringEnabled,
        'aiEnabled': aiEnabled,
        'ignoreLowPrioritySocial': ignoreLowPrioritySocial,
        'monitoredSources': monitoredSources,
        'claudeApiKey': claudeApiKey,
      });
    } on MissingPluginException {
      _channelUnavailable = true;
    } on PlatformException catch (e) {
      debugPrint('syncBackgroundConfig error: $e');
    }
  }

  Future<DeviceAudioAndLockState> getDeviceAudioAndLockState() async {
    if (!isSupported || _channelUnavailable) {
      return const DeviceAudioAndLockState();
    }
    try {
      final raw = await _methodChannel.invokeMethod<Map<Object?, Object?>>(
        'getDeviceAudioAndLockState',
      );
      return DeviceAudioAndLockState.fromMap(raw);
    } on MissingPluginException {
      _channelUnavailable = true;
      return const DeviceAudioAndLockState();
    } on PlatformException catch (e) {
      debugPrint('getDeviceAudioAndLockState error: $e');
      return const DeviceAudioAndLockState();
    }
  }

  Future<String?> consumePendingTalkToBeeNotification() async {
    if (!isSupported || _channelUnavailable) return null;
    try {
      final id = await _methodChannel.invokeMethod<String>(
        'consumePendingTalkToBeeNotification',
      );
      return (id?.trim().isNotEmpty ?? false) ? id!.trim() : null;
    } on MissingPluginException {
      _channelUnavailable = true;
      return null;
    } on PlatformException catch (e) {
      debugPrint('consumePendingTalkToBeeNotification error: $e');
      return null;
    }
  }

  void setTalkToBeeHandler(ValueChanged<String>? onNotificationTapped) {
    if (!isSupported) return;
    _methodChannel.setMethodCallHandler((call) async {
      if (call.method == 'onTalkToBeeNotificationTapped' &&
          onNotificationTapped != null) {
        final args = call.arguments;
        if (args is Map && args['notificationId'] is String) {
          final id = (args['notificationId'] as String).trim();
          if (id.isNotEmpty) {
            onNotificationTapped(id);
          }
        }
      }
    });
  }

  List<MonitoredNotification> _parseList(List<Object?>? rawList) {
    if (rawList == null || rawList.isEmpty) return const [];
    final items = <MonitoredNotification>[];
    for (final entry in rawList) {
      if (entry is Map<Object?, Object?>) {
        items.add(MonitoredNotification.fromNativeMap(entry));
      }
    }
    return items;
  }
}
