import '../core/utils/time_formatter.dart';
import '../models/monitored_notification.dart';
import '../models/notification_intelligence.dart';
import '../models/reminder_item.dart';
import 'claude_ai_service.dart';
import 'notification_filter_service.dart';

/// Orchestrates intelligent notification analysis:
/// 1. Privacy & noise pre-filtering (OTPs/financial data stay local; low-value social skipped)
/// 2. Structured Claude AI classification (with resilient offline/error fallback)
/// 3. Smart reminder suggestion, lead-time calculation (e.g. 30 min prior),
///    unclear date/time handling, and duplicate reminder detection.
class NotificationIntelligenceService {
  NotificationIntelligenceService({
    ClaudeAiService? claudeService,
  }) : _claudeService = claudeService ?? ClaudeAiService();

  final ClaudeAiService _claudeService;

  ClaudeAiService get claudeService => _claudeService;

  bool hasClaudeApiKey({String? runtimeApiKey}) =>
      _claudeService.hasApiKey(runtimeApiKey: runtimeApiKey);

  Future<NotificationIntelligence> analyse({
    required MonitoredNotification notification,
    required List<ReminderItem> existingReminders,
    required bool aiEnabled,
    required bool ignoreLowPrioritySocial,
    String? runtimeApiKey,
    DateTime? now,
  }) async {
    final reference = now ?? DateTime.now();

    // 1. Pre-filter for privacy (OTPs/passwords/cards) and low-priority social noise.
    final preDecision = NotificationFilterService.evaluate(
      notification: notification,
      ignoreLowPrioritySocial: ignoreLowPrioritySocial,
    );

    if (preDecision == PreFilterDecision.skipSensitive) {
      return NotificationFilterService.buildSensitiveResult(
        notification,
        now: reference,
      );
    }

    if (preDecision == PreFilterDecision.skipLowPrioritySocial) {
      return NotificationFilterService.buildLowPrioritySocialResult(
        notification,
        now: reference,
      );
    }

    // 2. Call Claude AI when enabled and API key is configured; otherwise safe fallback.
    NotificationIntelligence rawIntelligence;
    if (aiEnabled && _claudeService.hasApiKey(runtimeApiKey: runtimeApiKey)) {
      try {
        rawIntelligence = await _claudeService.classifyNotification(
          notification,
          runtimeApiKey: runtimeApiKey,
          now: reference,
        );
      } on ClaudeAiException catch (e) {
        rawIntelligence = NotificationFilterService.buildOfflineFallback(
          notification,
          now: reference,
          status: e.isNetworkError
              ? AiProcessingStatus.fallback
              : AiProcessingStatus.failed,
          errorMessage: e.message,
        );
      } catch (e) {
        rawIntelligence = NotificationFilterService.buildOfflineFallback(
          notification,
          now: reference,
          status: AiProcessingStatus.failed,
          errorMessage: 'Unexpected AI error: $e',
        );
      }
    } else {
      rawIntelligence = NotificationFilterService.buildOfflineFallback(
        notification,
        now: reference,
        status: AiProcessingStatus.fallback,
        errorMessage: aiEnabled
            ? 'Add your Claude API key in Settings for cloud AI analysis.'
            : 'AI classification disabled; used local analysis.',
      );
    }

    // 3. Enrich with reminder suggestion & duplicate reminder check.
    return enrichWithReminderSuggestion(
      notification: notification,
      intelligence: rawIntelligence,
      existingReminders: existingReminders,
      now: reference,
    );
  }

  /// Applies reminder suggestion logic to an already-classified intelligence
  /// object (including items pre-classified in the Android background worker).
  NotificationIntelligence enrichWithReminderSuggestion({
    required MonitoredNotification notification,
    required NotificationIntelligence intelligence,
    required List<ReminderItem> existingReminders,
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();

    // Preserve already confirmed/dismissed state.
    if (intelligence.reminderStatus == ReminderSuggestionStatus.confirmed ||
        intelligence.reminderStatus == ReminderSuggestionStatus.dismissed) {
      return intelligence;
    }

    final shouldSuggestReminder =
        intelligence.reminderRecommended ||
        intelligence.category == NotificationIntelligenceCategory.meetings ||
        intelligence.category == NotificationIntelligenceCategory.appointments ||
        intelligence.category ==
            NotificationIntelligenceCategory.assignmentDeadlines;

    if (!shouldSuggestReminder) {
      return intelligence.copyWith(
        reminderStatus: ReminderSuggestionStatus.none,
      );
    }

    final reminderTitle = _deriveReminderTitle(notification, intelligence);
    final parsedEventAt = _parseCombinedDateTime(
      intelligence.extractedDate,
      intelligence.extractedTime,
    );

    // Clear date + time -> suggest reminder 30 minutes before, unless duplicate.
    if (intelligence.isDateTimeClear && parsedEventAt != null) {
      const leadMinutes = 30;
      var reminderAt = parsedEventAt.subtract(
        const Duration(minutes: leadMinutes),
      );
      var effectiveLead = leadMinutes;
      if (!reminderAt.isAfter(reference) && parsedEventAt.isAfter(reference)) {
        reminderAt = parsedEventAt;
        effectiveLead = 0;
      }

      if (hasDuplicateReminder(
        title: reminderTitle,
        targetTime: reminderAt,
        eventTime: parsedEventAt,
        existingReminders: existingReminders,
      )) {
        return intelligence.copyWith(
          reminderStatus: ReminderSuggestionStatus.duplicateSkipped,
          suggestedEventAt: parsedEventAt,
          suggestedReminderAt: reminderAt,
          suggestedLeadMinutes: effectiveLead,
          suggestedReminderTitle: reminderTitle,
          suggestedAction: 'Already covered by an existing reminder',
        );
      }

      final dayText = TimeFormatter.formatRelativeDay(
        parsedEventAt,
        now: reference,
      ).toLowerCase();
      final eventTimeText = TimeFormatter.format12Hour(parsedEventAt);
      final reminderTimeText = TimeFormatter.format12Hour(reminderAt);

      final prompt = effectiveLead > 0
          ? 'You have $reminderTitle $dayText at $eventTimeText. Would you like me to remind you $effectiveLead minutes before ($reminderTimeText)?'
          : 'You have $reminderTitle $dayText at $eventTimeText. Would you like me to set a reminder for $eventTimeText?';

      return intelligence.copyWith(
        reminderRecommended: true,
        reminderStatus: ReminderSuggestionStatus.pendingConfirmation,
        suggestedEventAt: parsedEventAt,
        suggestedReminderAt: reminderAt,
        suggestedLeadMinutes: effectiveLead,
        suggestedReminderTitle: reminderTitle,
        confirmationPrompt: prompt,
        suggestedAction: effectiveLead > 0
            ? 'Remind ${effectiveLead}m before ($reminderTimeText)'
            : 'Remind at $eventTimeText',
      );
    }

    // Unclear or missing date/time -> ask user instead of guessing!
    final partialDate = _parseDateOnly(intelligence.extractedDate);
    final dateHint = partialDate != null
        ? ' on ${TimeFormatter.formatRelativeDay(partialDate, now: reference)}'
        : '';
    final clarifyPrompt =
        'I spotted "$reminderTitle"$dateHint from ${notification.appName}, but the exact time isn\'t clear. What time would you like me to remind you?';

    return intelligence.copyWith(
      reminderRecommended: true,
      isDateTimeClear: false,
      reminderStatus: ReminderSuggestionStatus.needsClarification,
      suggestedEventAt: partialDate,
      suggestedReminderTitle: reminderTitle,
      confirmationPrompt: clarifyPrompt,
      suggestedAction: 'Clarify date & time before setting reminder',
    );
  }

  static bool hasDuplicateReminder({
    required String title,
    required DateTime targetTime,
    DateTime? eventTime,
    required List<ReminderItem> existingReminders,
  }) {
    final normalizedTitle = _normalizeTitle(title);
    for (final existing in existingReminders) {
      if (existing.isCompleted) continue;
      final existingNorm = _normalizeTitle(existing.title);
      final titleMatches =
          existingNorm == normalizedTitle ||
          existingNorm.contains(normalizedTitle) ||
          normalizedTitle.contains(existingNorm);
      if (!titleMatches) continue;

      final diffTarget = existing.scheduledAt.difference(targetTime).inMinutes.abs();
      final diffEvent = eventTime != null
          ? existing.scheduledAt.difference(eventTime).inMinutes.abs()
          : 9999;
      if (diffTarget <= 60 || diffEvent <= 60) {
        return true;
      }
    }
    return false;
  }

  static ReminderCategory mapReminderCategory(
    NotificationIntelligenceCategory category,
  ) {
    switch (category) {
      case NotificationIntelligenceCategory.university:
      case NotificationIntelligenceCategory.assignmentDeadlines:
        return ReminderCategory.study;
      case NotificationIntelligenceCategory.paymentsAndBills:
        return ReminderCategory.bill;
      case NotificationIntelligenceCategory.meetings:
      case NotificationIntelligenceCategory.appointments:
      case NotificationIntelligenceCategory.work:
      case NotificationIntelligenceCategory.travel:
      case NotificationIntelligenceCategory.familyAndPersonal:
      case NotificationIntelligenceCategory.urgentMessages:
      case NotificationIntelligenceCategory.socialMedia:
      case NotificationIntelligenceCategory.generalNotifications:
        return ReminderCategory.personal;
    }
  }

  static String _deriveReminderTitle(
    MonitoredNotification notification,
    NotificationIntelligence intelligence,
  ) {
    final explicit = intelligence.suggestedReminderTitle?.trim() ?? '';
    if (explicit.isNotEmpty) return explicit;

    final bodyLower = notification.body.toLowerCase();
    if (intelligence.category == NotificationIntelligenceCategory.meetings) {
      if (bodyLower.contains('project meeting')) return 'Project Meeting';
      return notification.title.isNotEmpty
          ? 'Meeting · ${notification.title}'
          : 'Meeting';
    }
    if (intelligence.category ==
        NotificationIntelligenceCategory.assignmentDeadlines) {
      if (bodyLower.contains('assignment')) return 'Assignment Submission';
      return notification.title.isNotEmpty
          ? notification.title
          : 'Assignment Deadline';
    }
    if (intelligence.category == NotificationIntelligenceCategory.appointments) {
      return notification.title.isNotEmpty
          ? 'Appointment · ${notification.title}'
          : 'Appointment';
    }
    if (notification.title.isNotEmpty) return notification.title;
    return intelligence.shortSummary.isNotEmpty
        ? intelligence.shortSummary
        : intelligence.category.label;
  }

  static DateTime? _parseCombinedDateTime(String? dateStr, String? timeStr) {
    if (dateStr == null || timeStr == null) return null;
    final dateParts = dateStr.split('-');
    final timeParts = timeStr.split(':');
    if (dateParts.length != 3 || timeParts.length != 2) return null;
    final y = int.tryParse(dateParts[0]);
    final m = int.tryParse(dateParts[1]);
    final d = int.tryParse(dateParts[2]);
    final hh = int.tryParse(timeParts[0]);
    final mm = int.tryParse(timeParts[1]);
    if (y == null || m == null || d == null || hh == null || mm == null) {
      return null;
    }
    return DateTime(y, m, d, hh, mm);
  }

  static DateTime? _parseDateOnly(String? dateStr) {
    if (dateStr == null) return null;
    final dateParts = dateStr.split('-');
    if (dateParts.length != 3) return null;
    final y = int.tryParse(dateParts[0]);
    final m = int.tryParse(dateParts[1]);
    final d = int.tryParse(dateParts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d, 9, 0);
  }

  static String _normalizeTitle(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
