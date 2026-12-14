import '../core/utils/time_formatter.dart';
import '../models/monitored_notification.dart';
import '../models/notification_intelligence.dart';

enum PreFilterDecision {
  sendToAi,
  skipSensitive,
  skipLowPrioritySocial,
}

/// Fast local privacy & noise filter plus deterministic offline fallback so Bee
/// never leaks OTPs/passwords/card numbers to external AI and keeps working
/// safely even when offline or when Claude is unreachable.
abstract final class NotificationFilterService {
  static final RegExp _otpKeywordPattern = RegExp(
    r'\b(otp|one[- ]time\s*(?:password|passcode|code)|verification\s*code|security\s*code|2fa|two[- ]factor|auth(?:entication)?\s*code|login\s*code|passcode|cvv|cvc|pin\s*(?:code|is)|password\s*(?:reset|is|:))\b',
    caseSensitive: false,
  );

  static final RegExp _otpDigitsWithContextPattern = RegExp(
    r'\b(?:otp|pin|verification\s*code|security\s*code|auth(?:entication)?\s*code|login\s*code|passcode|one[- ]time\s*code)\b[^0-9]{0,20}\b\d{4,8}\b|\b\d{4,8}\b[^0-9]{0,20}\b(?:is your (?:otp|code|verification|passcode|pin)|verification code|security code|do not share)\b',
    caseSensitive: false,
  );

  static final RegExp _sensitiveFinancialPattern = RegExp(
    r'\b(?:\d{4}[-\s]?){3}\d{4}\b|\b(?:account\s*(?:number|no\.?)|routing\s*number|iban|swift\s*code|card\s*ending|bank\s*otp|wire\s*transfer\s*code|debit\s*card\s*pin)\b',
    caseSensitive: false,
  );

  static final RegExp _lowValueSocialPattern = RegExp(
    r'\b(liked your (?:photo|post|reel|video|comment|story)|started following you|followed you|reacted to your|poked you|suggested for you|sent a streak|viewed your story|added to their story|is live now|posted a (?:photo|reel|video))\b',
    caseSensitive: false,
  );

  static PreFilterDecision evaluate({
    required MonitoredNotification notification,
    required bool ignoreLowPrioritySocial,
  }) {
    final combined = '${notification.title} ${notification.body}'.trim();
    if (isSensitiveContent(combined)) {
      return PreFilterDecision.skipSensitive;
    }

    if (ignoreLowPrioritySocial &&
        isLowValueSocialNoise(
          notification.source,
          notification.title,
          notification.body,
        )) {
      return PreFilterDecision.skipLowPrioritySocial;
    }

    return PreFilterDecision.sendToAi;
  }

  static bool isSensitiveContent(String text) {
    if (text.trim().isEmpty) return false;
    return _otpKeywordPattern.hasMatch(text) ||
        _otpDigitsWithContextPattern.hasMatch(text) ||
        _sensitiveFinancialPattern.hasMatch(text);
  }

  static bool isLowValueSocialNoise(
    MonitoredAppSource source,
    String title,
    String body,
  ) {
    final isSocialApp =
        source == MonitoredAppSource.instagram ||
        source == MonitoredAppSource.facebook;
    if (!isSocialApp) return false;
    final combined = '$title $body'.trim();
    // Never suppress messages that mention meetings, deadlines, or urgency.
    if (RegExp(
      r'\b(meeting|deadline|assignment|urgent|emergency|appointment|tomorrow|invoice|bill)\b',
      caseSensitive: false,
    ).hasMatch(combined)) {
      return false;
    }
    return _lowValueSocialPattern.hasMatch(combined);
  }

  static NotificationIntelligence buildSensitiveResult(
    MonitoredNotification notification, {
    DateTime? now,
  }) {
    return NotificationIntelligence(
      category: NotificationIntelligenceCategory.generalNotifications,
      priority: NotificationPriority.medium,
      shortSummary:
          'Sensitive security or financial notification kept private on device.',
      originalText: _formatOriginal(notification),
      suggestedAction: 'Review privately (not sent to external AI)',
      reminderRecommended: false,
      voiceAnnouncementRecommended: false,
      confidenceScore: 1.0,
      processingStatus: AiProcessingStatus.skippedSensitive,
      reminderStatus: ReminderSuggestionStatus.none,
      analysedAt: now ?? DateTime.now(),
    );
  }

  static NotificationIntelligence buildLowPrioritySocialResult(
    MonitoredNotification notification, {
    DateTime? now,
  }) {
    final summary = notification.body.isNotEmpty
        ? notification.body
        : '${notification.appName} activity';
    return NotificationIntelligence(
      category: NotificationIntelligenceCategory.socialMedia,
      priority: NotificationPriority.low,
      shortSummary: _truncate(summary, 90),
      originalText: _formatOriginal(notification),
      suggestedAction: 'Low priority — no action needed',
      reminderRecommended: false,
      voiceAnnouncementRecommended: false,
      confidenceScore: 0.95,
      processingStatus: AiProcessingStatus.skippedFiltered,
      reminderStatus: ReminderSuggestionStatus.none,
      analysedAt: now ?? DateTime.now(),
    );
  }

  /// Deterministic on-device fallback classifier used when offline, when no
  /// Claude API key is configured, or if the Claude API returns an error.
  static NotificationIntelligence buildOfflineFallback(
    MonitoredNotification notification, {
    DateTime? now,
    AiProcessingStatus status = AiProcessingStatus.fallback,
    String? errorMessage,
  }) {
    final reference = now ?? DateTime.now();
    final combined = '${notification.title} ${notification.body}'.trim();
    final lower = combined.toLowerCase();

    var category = NotificationIntelligenceCategory.generalNotifications;
    var priority = NotificationPriority.medium;
    var reminderRecommended = false;
    var voiceRecommended = false;

    if (RegExp(
      r'\b(emergency|asap|urgent|immediately|call me right now|critical)\b',
    ).hasMatch(lower)) {
      category = NotificationIntelligenceCategory.urgentMessages;
      priority = NotificationPriority.critical;
      voiceRecommended = true;
    } else if (RegExp(
      r'\b(assignment|submission|homework|project due|deadline|thesis|quiz due)\b',
    ).hasMatch(lower)) {
      category = NotificationIntelligenceCategory.assignmentDeadlines;
      priority = NotificationPriority.high;
      reminderRecommended = true;
      voiceRecommended = true;
    } else if (RegExp(
      r'\b(meeting|standup|sync|call with|zoom|google meet|teams meeting)\b',
    ).hasMatch(lower)) {
      category = NotificationIntelligenceCategory.meetings;
      priority = NotificationPriority.high;
      reminderRecommended = true;
      voiceRecommended = true;
    } else if (RegExp(
      r'\b(appointment|dentist|doctor|clinic|checkup|interview)\b',
    ).hasMatch(lower)) {
      category = NotificationIntelligenceCategory.appointments;
      priority = NotificationPriority.high;
      reminderRecommended = true;
      voiceRecommended = true;
    } else if (RegExp(
      r'\b(university|lecture|semester|professor|exam|campus|class)\b',
    ).hasMatch(lower)) {
      category = NotificationIntelligenceCategory.university;
      priority = NotificationPriority.high;
      reminderRecommended = true;
    } else if (RegExp(
      r'\b(bill|payment|invoice|due date|rent|electricity|water bill|subscription renewal)\b',
    ).hasMatch(lower)) {
      category = NotificationIntelligenceCategory.paymentsAndBills;
      priority = NotificationPriority.high;
      reminderRecommended = true;
    } else if (RegExp(
      r'\b(flight|boarding|train|gate|hotel|check-in|itinerary)\b',
    ).hasMatch(lower)) {
      category = NotificationIntelligenceCategory.travel;
      priority = NotificationPriority.high;
      reminderRecommended = true;
    } else if (RegExp(
      r'\b(client|sprint|deploy|office|manager|report|work)\b',
    ).hasMatch(lower)) {
      category = NotificationIntelligenceCategory.work;
      priority = NotificationPriority.medium;
    } else if (notification.source == MonitoredAppSource.instagram ||
        notification.source == MonitoredAppSource.facebook) {
      category = NotificationIntelligenceCategory.socialMedia;
      priority = NotificationPriority.low;
    } else if (RegExp(
      r'\b(mom|dad|family|dinner|birthday|home)\b',
    ).hasMatch(lower)) {
      category = NotificationIntelligenceCategory.familyAndPersonal;
      priority = NotificationPriority.medium;
    }

    final extracted = extractDateAndTime(combined, now: reference);
    final isClear = extracted.date != null && extracted.time != null;

    String suggestedAction;
    if (reminderRecommended) {
      if (isClear) {
        suggestedAction =
            'Set a reminder 30 minutes before (${extracted.displayTime ?? extracted.time})';
      } else {
        suggestedAction = 'Ask user for preferred date and time to remind';
      }
    } else if (priority == NotificationPriority.critical) {
      suggestedAction = 'Check and respond immediately';
    } else if (priority == NotificationPriority.low) {
      suggestedAction = 'Low priority — review later';
    } else {
      suggestedAction = 'Review notification when convenient';
    }

    final summaryText = notification.body.isNotEmpty
        ? '${notification.title.isNotEmpty ? "${notification.title}: " : ""}${notification.body}'
        : notification.title;

    return NotificationIntelligence(
      category: category,
      priority: priority,
      shortSummary: _truncate(summaryText, 110),
      originalText: _formatOriginal(notification),
      extractedDate: extracted.date,
      extractedTime: extracted.time,
      isDateTimeClear: isClear,
      suggestedAction: suggestedAction,
      reminderRecommended: reminderRecommended,
      voiceAnnouncementRecommended: voiceRecommended,
      confidenceScore: 0.62,
      processingStatus: status,
      reminderStatus: ReminderSuggestionStatus.none,
      errorMessage: errorMessage,
      analysedAt: reference,
    );
  }

  static ExtractedDateTime extractDateAndTime(
    String text, {
    required DateTime now,
  }) {
    final lower = text.toLowerCase();

    // Ambiguous phrases -> never guess!
    final hasAmbiguousDate = RegExp(
      r'\b(sometime|later this week|next week|soon|one of these days|whenever)\b',
    ).hasMatch(lower);

    String? isoDate;
    if (!hasAmbiguousDate) {
      final explicitIso = RegExp(r'\b(20\d{2}-\d{2}-\d{2})\b').firstMatch(lower);
      if (explicitIso != null) {
        isoDate = explicitIso.group(1);
      } else if (RegExp(r'\btoday\b|\btonight\b|\bthis evening\b').hasMatch(lower)) {
        isoDate = _toIsoDate(now);
      } else if (RegExp(r'\btomorrow\b').hasMatch(lower)) {
        isoDate = _toIsoDate(now.add(const Duration(days: 1)));
      } else {
        final weekday = _matchNextWeekday(lower, now);
        if (weekday != null) {
          isoDate = _toIsoDate(weekday);
        }
      }
    }

    String? time24;
    String? displayTime;
    final amPmMatch = RegExp(
      r'\b(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b',
      caseSensitive: false,
    ).firstMatch(lower);
    if (amPmMatch != null) {
      var hour = int.tryParse(amPmMatch.group(1)!) ?? -1;
      final minute = int.tryParse(amPmMatch.group(2) ?? '0') ?? 0;
      final period = amPmMatch.group(3)!.toLowerCase();
      if (hour >= 1 && hour <= 12 && minute >= 0 && minute <= 59) {
        if (period == 'pm' && hour < 12) hour += 12;
        if (period == 'am' && hour == 12) hour = 0;
        time24 =
            '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
        displayTime = TimeFormatter.format12Hour(
          DateTime(now.year, now.month, now.day, hour, minute),
        );
      }
    } else {
      final h24Match = RegExp(r'\b(?:at\s+)(\d{1,2}):(\d{2})\b').firstMatch(lower);
      if (h24Match != null) {
        final hour = int.tryParse(h24Match.group(1)!) ?? -1;
        final minute = int.tryParse(h24Match.group(2)!) ?? -1;
        if (hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59) {
          time24 =
              '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
          displayTime = TimeFormatter.format12Hour(
            DateTime(now.year, now.month, now.day, hour, minute),
          );
        }
      }
    }

    return ExtractedDateTime(
      date: isoDate,
      time: time24,
      displayTime: displayTime,
    );
  }

  static DateTime? _matchNextWeekday(String lower, DateTime now) {
    const weekdays = {
      'monday': DateTime.monday,
      'tuesday': DateTime.tuesday,
      'wednesday': DateTime.wednesday,
      'thursday': DateTime.thursday,
      'friday': DateTime.friday,
      'saturday': DateTime.saturday,
      'sunday': DateTime.sunday,
    };

    for (final entry in weekdays.entries) {
      if (RegExp('\\b${entry.key}\\b').hasMatch(lower)) {
        var delta = (entry.value - now.weekday) % 7;
        if (delta <= 0) delta += 7;
        return DateTime(now.year, now.month, now.day).add(Duration(days: delta));
      }
    }
    return null;
  }

  static String _toIsoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _formatOriginal(MonitoredNotification n) {
    if (n.title.isNotEmpty && n.body.isNotEmpty) {
      return '${n.title}: ${n.body}';
    }
    return n.body.isNotEmpty ? n.body : n.title;
  }

  static String _truncate(String value, int maxLen) {
    final clean = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= maxLen) return clean;
    return '${clean.substring(0, maxLen - 1)}…';
  }
}

class ExtractedDateTime {
  const ExtractedDateTime({
    this.date,
    this.time,
    this.displayTime,
  });

  final String? date;
  final String? time;
  final String? displayTime;
}
