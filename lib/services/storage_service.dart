import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_settings.dart';
import '../models/chat_message.dart';
import '../models/flashcard.dart';
import '../models/monitored_notification.dart';
import '../models/reminder_item.dart';

class StorageService {
  static const _keyReminders = 'bee_reminders_v1';
  static const _keyMessages = 'bee_messages_v1';
  static const _keyFlashcards = 'bee_flashcards_v1';
  static const _keySettings = 'bee_settings_v1';
  static const _keyMonitoredNotifications = 'bee_monitored_notifications_v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _getPrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<List<ReminderItem>?> loadReminders() async {
    try {
      final prefs = await _getPrefs();
      final raw = prefs.getString(_keyReminders);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ReminderItem.fromJson)
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveReminders(List<ReminderItem> items) async {
    try {
      final prefs = await _getPrefs();
      final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
      await prefs.setString(_keyReminders, encoded);
    } catch (_) {
      // Ignore persistence failures on restricted environments.
    }
  }

  Future<List<ChatMessage>?> loadMessages() async {
    try {
      final prefs = await _getPrefs();
      final raw = prefs.getString(_keyMessages);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveMessages(List<ChatMessage> messages) async {
    try {
      final prefs = await _getPrefs();
      final encoded = jsonEncode(messages.map((e) => e.toJson()).toList());
      await prefs.setString(_keyMessages, encoded);
    } catch (_) {}
  }

  Future<List<StudyFlashcard>?> loadFlashcards() async {
    try {
      final prefs = await _getPrefs();
      final raw = prefs.getString(_keyFlashcards);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(StudyFlashcard.fromJson)
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveFlashcards(List<StudyFlashcard> cards) async {
    try {
      final prefs = await _getPrefs();
      final encoded = jsonEncode(cards.map((e) => e.toJson()).toList());
      await prefs.setString(_keyFlashcards, encoded);
    } catch (_) {}
  }

  Future<AppSettings?> loadSettings() async {
    try {
      final prefs = await _getPrefs();
      final raw = prefs.getString(_keySettings);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return AppSettings.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    try {
      final prefs = await _getPrefs();
      await prefs.setString(_keySettings, jsonEncode(settings.toJson()));
    } catch (_) {}
  }

  Future<List<MonitoredNotification>?> loadMonitoredNotifications() async {
    try {
      final prefs = await _getPrefs();
      final raw = prefs.getString(_keyMonitoredNotifications);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(MonitoredNotification.fromJson)
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveMonitoredNotifications(
    List<MonitoredNotification> items,
  ) async {
    try {
      final prefs = await _getPrefs();
      final capped = items.length > 100 ? items.take(100).toList() : items;
      final encoded = jsonEncode(capped.map((e) => e.toJson()).toList());
      await prefs.setString(_keyMonitoredNotifications, encoded);
    } catch (_) {}
  }

  Future<void> clearAll() async {
    try {
      final prefs = await _getPrefs();
      await prefs.remove(_keyReminders);
      await prefs.remove(_keyMessages);
      await prefs.remove(_keyFlashcards);
      await prefs.remove(_keySettings);
      await prefs.remove(_keyMonitoredNotifications);
    } catch (_) {}
  }
}
