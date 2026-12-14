import '../core/utils/time_formatter.dart';
import '../models/app_settings.dart';
import '../models/monitored_notification.dart';
import '../models/notification_intelligence.dart';

class DeviceAudioAndLockState {
  const DeviceAudioAndLockState({
    this.isDeviceLocked = false,
    this.isSilentOrVibrate = false,
    this.isDoNotDisturbActive = false,
  });

  final bool isDeviceLocked;
  final bool isSilentOrVibrate;
  final bool isDoNotDisturbActive;

  factory DeviceAudioAndLockState.fromMap(Map<Object?, Object?>? raw) {
    if (raw == null) return const DeviceAudioAndLockState();
    return DeviceAudioAndLockState(
      isDeviceLocked: raw['isDeviceLocked'] as bool? ?? false,
      isSilentOrVibrate: raw['isSilentOrVibrate'] as bool? ?? false,
      isDoNotDisturbActive: raw['isDoNotDisturbActive'] as bool? ?? false,
    );
  }
}

class VoiceAnnouncementDecision {
  const VoiceAnnouncementDecision({
    required this.shouldSpeak,
    this.spokenText,
    this.skipReason,
    this.isPrivacyMasked = false,
  });

  final bool shouldSpeak;
  final String? spokenText;
  final String? skipReason;
  final bool isPrivacyMasked;
}

/// Evaluates whether Bee should automatically speak an incoming notification,
/// enforcing priority gating, quiet hours, Silent/DND, locked-phone privacy,
/// and duplicate announcement protection.
abstract final class VoiceAnnouncementPolicy {
  static VoiceAnnouncementDecision evaluate({
    required MonitoredNotification notification,
    required AppSettings settings,
    required DeviceAudioAndLockState deviceState,
    required Set<String> announcedIds,
    required Set<String> announcedContentSignatures,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();

    if (!settings.ttsEnabled || !settings.voiceAnnouncementsEnabled) {
      return const VoiceAnnouncementDecision(
        shouldSpeak: false,
        skipReason: 'Voice announcements disabled in Settings.',
      );
    }

    final intel = notification.intelligence;
    if (intel == null) {
      return const VoiceAnnouncementDecision(
        shouldSpeak: false,
        skipReason: 'Notification has not been classified yet.',
      );
    }

    // Never speak sensitive OTP/password/financial notifications aloud automatically.
    if (intel.processingStatus == AiProcessingStatus.skippedSensitive) {
      return const VoiceAnnouncementDecision(
        shouldSpeak: false,
        skipReason: 'Sensitive security/financial alert suppressed for privacy.',
      );
    }

    // Never speak low-priority social media or medium/low alerts.
    if (intel.category == NotificationIntelligenceCategory.socialMedia &&
        !intel.priority.isImportant) {
      return const VoiceAnnouncementDecision(
        shouldSpeak: false,
        skipReason: 'Low-priority social media notification skipped.',
      );
    }

    if (!intel.priority.isImportant) {
      return VoiceAnnouncementDecision(
        shouldSpeak: false,
        skipReason:
            'Only Critical and High priority alerts are spoken automatically (${intel.priority.label}).',
      );
    }

    // Prevent repeated announcements for duplicate notifications.
    if (announcedIds.contains(notification.id) ||
        announcedContentSignatures.contains(notification.contentSignature)) {
      return const VoiceAnnouncementDecision(
        shouldSpeak: false,
        skipReason: 'Duplicate notification announcement prevented.',
      );
    }

    // Respect Quiet Hours (supports overnight spans like 22:00 -> 07:00).
    if (settings.quietHoursEnabled &&
        isWithinQuietHours(
          current,
          startMinutes: settings.quietHoursStartMinutes,
          endMinutes: settings.quietHoursEndMinutes,
        )) {
      return const VoiceAnnouncementDecision(
        shouldSpeak: false,
        skipReason: 'Suppressed during configured quiet hours.',
      );
    }

    // Respect Android Silent / Vibrate and Do Not Disturb settings.
    if (settings.respectSilentAndDnd &&
        (deviceState.isSilentOrVibrate || deviceState.isDoNotDisturbActive)) {
      return VoiceAnnouncementDecision(
        shouldSpeak: false,
        skipReason: deviceState.isDoNotDisturbActive
            ? 'Suppressed while Do Not Disturb is active.'
            : 'Suppressed while phone is in Silent or Vibrate mode.',
      );
    }

    // Locked-phone privacy mode: never read sensitive/private details aloud
    // while locked unless the user explicitly enabled lock-screen details.
    if (deviceState.isDeviceLocked &&
        !settings.allowSensitiveSpeechOnLockScreen) {
      final safeText =
          'Hey! You have a ${intel.priority.label.toLowerCase()} priority ${notification.appName} alert. Unlock your phone to hear the details or talk to Bee.';
      return VoiceAnnouncementDecision(
        shouldSpeak: true,
        spokenText: safeText,
        isPrivacyMasked: true,
      );
    }

    return VoiceAnnouncementDecision(
      shouldSpeak: true,
      spokenText: buildNaturalAnnouncement(notification, now: current),
      isPrivacyMasked: false,
    );
  }

  static bool isWithinQuietHours(
    DateTime time, {
    required int startMinutes,
    required int endMinutes,
  }) {
    final nowMinutes = time.hour * 60 + time.minute;
    if (startMinutes == endMinutes) return false;
    if (startMinutes < endMinutes) {
      return nowMinutes >= startMinutes && nowMinutes < endMinutes;
    }
    // Overnight span (e.g., 22:00 [1320] to 07:00 [420])
    return nowMinutes >= startMinutes || nowMinutes < endMinutes;
  }

  static String buildNaturalAnnouncement(
    MonitoredNotification notification, {
    DateTime? now,
  }) {
    final intel = notification.intelligence;
    final sender = notification.title.isNotEmpty
        ? notification.title
        : notification.appName;
    final summary = (intel?.shortSummary.isNotEmpty == true)
        ? intel!.shortSummary
        : notification.body;

    final baseLead =
        'Hey! You have an important ${notification.appName} message from $sender. $summary.';

    if (intel == null) return baseLead;

    if (intel.reminderStatus == ReminderSuggestionStatus.pendingConfirmation &&
        intel.suggestedReminderAt != null) {
      final reminderTime = TimeFormatter.format12Hour(
        intel.suggestedReminderAt!,
      );
      return '$baseLead Would you like me to set a reminder for $reminderTime?';
    }

    if (intel.reminderStatus == ReminderSuggestionStatus.needsClarification) {
      return '$baseLead Would you like to choose a reminder time?';
    }

    if (intel.category == NotificationIntelligenceCategory.meetings ||
        intel.category == NotificationIntelligenceCategory.appointments) {
      return '$baseLead Would you like me to prepare a reminder or reply?';
    }

    return '$baseLead Tap Talk to Bee if you want to reply or take action.';
  }
}
