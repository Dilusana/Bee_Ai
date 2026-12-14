import '../../models/monitored_notification.dart';
import '../../models/reminder_item.dart';
import 'time_formatter.dart';

class ParsedCommandResult {
  const ParsedCommandResult({
    required this.replyText,
    this.highlights = const [],
    this.createdReminder,
    this.snoozeTargetId,
    this.snoozeMinutes,
    this.includeFlashcardAction = false,
  });

  final String replyText;
  final List<String> highlights;
  final ReminderItem? createdReminder;
  final String? snoozeTargetId;
  final int? snoozeMinutes;
  final bool includeFlashcardAction;
}

abstract final class CommandParser {
  static ParsedCommandResult process({
    required String rawInput,
    required List<ReminderItem> existingReminders,
    required int defaultSnoozeMinutes,
    required int nextNotificationId,
    List<MonitoredNotification> monitoredNotifications = const [],
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final trimmed = rawInput.trim();
    final lower = trimmed.toLowerCase();

    // 0. Query monitored Android notifications (Gmail, WhatsApp, Instagram, Facebook)
    final asksAboutNotifications =
        lower.contains('notification') ||
        lower.contains('whatsapp') ||
        lower.contains('gmail') ||
        lower.contains('email') ||
        lower.contains('instagram') ||
        lower.contains('facebook') ||
        lower.contains('unread message');

    if (asksAboutNotifications) {
      MonitoredAppSource? targetSource;
      if (lower.contains('whatsapp')) {
        targetSource = MonitoredAppSource.whatsapp;
      } else if (lower.contains('gmail') || lower.contains('email')) {
        targetSource = MonitoredAppSource.gmail;
      } else if (lower.contains('instagram')) {
        targetSource = MonitoredAppSource.instagram;
      } else if (lower.contains('facebook')) {
        targetSource = MonitoredAppSource.facebook;
      }

      final matching = targetSource == null
          ? monitoredNotifications
          : monitoredNotifications
              .where((n) => n.source == targetSource)
              .toList();

      if (matching.isEmpty) {
        final label = targetSource?.label ?? 'monitored apps';
        return ParsedCommandResult(
          replyText:
              'I haven\'t captured any recent notifications from $label yet. Enable Android Notification Access in Settings so I can monitor incoming alerts.',
          highlights: [label, 'Notification Access'],
        );
      }

      final latest = matching.first;
      final intel = latest.intelligence;
      final preview = latest.body.isNotEmpty
          ? '${latest.title}: ${latest.body}'
          : latest.title;
      final extra = matching.length > 1
          ? ' (${matching.length - 1} more in Live Feed)'
          : '';
      if (intel != null) {
        return ParsedCommandResult(
          replyText:
              'Latest ${latest.appName} alert [${intel.priority.label} · ${intel.category.label}] — $preview. Suggested: ${intel.suggestedAction}.$extra',
          highlights: [latest.appName, latest.title, intel.priority.label],
        );
      }
      return ParsedCommandResult(
        replyText:
            'Latest ${latest.appName} alert — $preview.$extra',
        highlights: [latest.appName, latest.title],
      );
    }

    // 1. Snooze command
    if (lower.contains('snooze')) {
      final minsMatch = RegExp(r'(\d+)\s*(m|min|mins|minute|minutes)').firstMatch(lower);
      final mins = minsMatch != null
          ? int.tryParse(minsMatch.group(1)!) ?? defaultSnoozeMinutes
          : defaultSnoozeMinutes;
      final upcoming = existingReminders.where((r) => !r.isCompleted).toList()
        ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

      if (upcoming.isEmpty) {
        return const ParsedCommandResult(
          replyText: 'You have no active reminders to snooze right now.',
        );
      }

      final target = upcoming.first;
      final newTime = target.scheduledAt.add(Duration(minutes: mins));
      final formattedTime = TimeFormatter.format12Hour(newTime);
      return ParsedCommandResult(
        replyText:
            'Snoozed ${target.title} by ${mins}m. Your next alert is now set for $formattedTime.',
        highlights: [target.title, formattedTime],
        snoozeTargetId: target.id,
        snoozeMinutes: mins,
      );
    }

    // 2. Schedule / remind / add reminder command
    final isCreateIntent =
        lower.startsWith('schedule ') ||
        lower.startsWith('remind ') ||
        lower.startsWith('add reminder') ||
        lower.startsWith('set reminder') ||
        lower.contains('workout at') ||
        lower.contains('remind me to');

    if (isCreateIntent) {
      final parsedTime = _extractTime(trimmed, current);
      final defaultEvening = DateTime(current.year, current.month, current.day, 18, 0);
      final fallbackTime = defaultEvening.isAfter(current)
          ? defaultEvening
          : current.add(const Duration(hours: 1));
      final finalTime = parsedTime ?? fallbackTime;
      final title = _extractTitle(trimmed);
      final category = _inferCategory(title);
      final amount = _extractAmount(trimmed);

      final item = ReminderItem(
        id: 'rem_${current.millisecondsSinceEpoch}',
        notificationId: nextNotificationId,
        title: title,
        scheduledAt: finalTime,
        notes: 'Scheduled via LifeMate Companion',
        category: category,
        amountLabel: amount,
      );

      final scheduleLabel = TimeFormatter.formatReminderSchedule(
        finalTime,
        now: current,
      );
      final timeOnly = TimeFormatter.format12Hour(finalTime);
      final dayLabel = TimeFormatter.formatRelativeDay(finalTime, now: current);

      return ParsedCommandResult(
        replyText:
            'Done — I scheduled $title for $dayLabel at $timeOnly ($scheduleLabel). I will send you a reminder alert on time.',
        highlights: [title, timeOnly],
        createdReminder: item,
      );
    }

    // 3. Flashcards / study deck request
    if (lower.contains('flashcard') ||
        lower.contains('study') ||
        lower.contains('slides') ||
        lower.contains('python')) {
      return const ParsedCommandResult(
        replyText:
            'Your Python Study Session deck is ready with 12 flashcards covering Decorators & Generators. Tap Review Slides below whenever you are ready to practice.',
        highlights: ['Python Study Session', '12 flashcards'],
        includeFlashcardAction: true,
      );
    }

    // 4. Query bills / payments
    if (lower.contains('bill') || lower.contains('payment') || lower.contains('pay')) {
      final bills = existingReminders
          .where((r) => !r.isCompleted && (r.category == ReminderCategory.bill || r.amountLabel != null))
          .toList();
      if (bills.isEmpty) {
        return const ParsedCommandResult(
          replyText: 'You have no pending bills queued at the moment.',
        );
      }
      final first = bills.first;
      final amountText = first.amountLabel ?? 'scheduled';
      final dayText = TimeFormatter.formatRelativeDay(first.scheduledAt, now: current);
      return ParsedCommandResult(
        replyText:
            'Your ${first.title} ($amountText) is queued for $dayText at ${TimeFormatter.format12Hour(first.scheduledAt)}.',
        highlights: [first.title, amountText],
      );
    }

    // 5. Query reminders / schedule / evening / today
    if (lower.contains('reminder') ||
        lower.contains('schedule') ||
        lower.contains('evening') ||
        lower.contains('today') ||
        lower.contains('tomorrow') ||
        lower.contains('plan')) {
      final active = existingReminders.where((r) => !r.isCompleted).toList()
        ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

      if (active.isEmpty) {
        return const ParsedCommandResult(
          replyText:
              'Your schedule is completely clear right now. Say "Schedule workout at 6 PM" to add a new reminder.',
        );
      }

      if (active.length == 1) {
        final item = active.first;
        final timeStr = TimeFormatter.format12Hour(item.scheduledAt);
        final dayStr = TimeFormatter.formatRelativeDay(item.scheduledAt, now: current);
        return ParsedCommandResult(
          replyText:
              'You have ${item.title} scheduled for $dayStr at $timeStr.',
          highlights: [item.title, timeStr],
        );
      }

      final first = active[0];
      final second = active[1];
      final firstTime = TimeFormatter.format12Hour(first.scheduledAt);
      final secondDay = TimeFormatter.formatRelativeDay(second.scheduledAt, now: current).toLowerCase();
      final secondExtra = second.amountLabel != null ? ' (${second.amountLabel})' : '';
      final moreCount = active.length > 2 ? ' Plus ${active.length - 2} more in Reminders.' : '';

      return ParsedCommandResult(
        replyText:
            'You have ${first.title} at $firstTime and ${second.title}$secondExtra queued for $secondDay.$moreCount',
        highlights: [
          first.title,
          if (second.amountLabel != null) second.amountLabel!,
        ],
        includeFlashcardAction: first.category == ReminderCategory.study,
      );
    }

    // 6. General helpful companion response
    return ParsedCommandResult(
      replyText:
          'Got it. I noted "$trimmed". You can ask about your evening reminders, schedule a task like "Schedule workout at 6 PM", or open your Python flashcards.',
      highlights: ['Schedule workout at 6 PM'],
    );
  }

  static DateTime? _extractTime(String input, DateTime now) {
    final lower = input.toLowerCase();
    final isTomorrow = lower.contains('tomorrow');
    final match = RegExp(
      r'\b(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b',
      caseSensitive: false,
    ).firstMatch(lower);

    int hour;
    int minute;

    if (match != null) {
      hour = int.parse(match.group(1)!);
      minute = match.group(2) != null ? int.parse(match.group(2)!) : 0;
      final period = match.group(3)!.toLowerCase();
      if (period == 'pm' && hour < 12) hour += 12;
      if (period == 'am' && hour == 12) hour = 0;
    } else {
      final match24 = RegExp(r'\b(\d{1,2}):(\d{2})\b').firstMatch(lower);
      if (match24 == null) {
        if (isTomorrow) {
          return DateTime(now.year, now.month, now.day + 1, 9, 0);
        }
        return null;
      }
      hour = int.parse(match24.group(1)!).clamp(0, 23);
      minute = int.parse(match24.group(2)!).clamp(0, 59);
    }

    var candidate = DateTime(
      now.year,
      now.month,
      now.day + (isTomorrow ? 1 : 0),
      hour,
      minute,
    );

    if (!isTomorrow && !candidate.isAfter(now)) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }

  static String _extractTitle(String input) {
    var cleaned = input.trim();
    cleaned = cleaned.replaceFirst(
      RegExp(
        r'^(schedule|remind me to|remind me|add reminder to|add reminder|set reminder to|set reminder)\s+',
        caseSensitive: false,
      ),
      '',
    );
    cleaned = cleaned.replaceAll(
      RegExp(
        r'\s*\b(for\s+)?(today|tomorrow)\b',
        caseSensitive: false,
      ),
      '',
    );
    cleaned = cleaned.replaceAll(
      RegExp(
        r'\s*\b(?:at\s+)?\d{1,2}(?::\d{2})?\s*(?:am|pm)\b',
        caseSensitive: false,
      ),
      '',
    );
    cleaned = cleaned.replaceAll(
      RegExp(r'\s*\bat\s+\d{1,2}:\d{2}\b', caseSensitive: false),
      '',
    );
    cleaned = cleaned.trim();
    if (cleaned.isEmpty) return 'New Reminder';
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }

  static ReminderCategory _inferCategory(String title) {
    final lower = title.toLowerCase();
    if (lower.contains('workout') ||
        lower.contains('gym') ||
        lower.contains('run') ||
        lower.contains('yoga')) {
      return ReminderCategory.fitness;
    }
    if (lower.contains('study') ||
        lower.contains('python') ||
        lower.contains('read') ||
        lower.contains('exam')) {
      return ReminderCategory.study;
    }
    if (lower.contains('bill') ||
        lower.contains('pay') ||
        lower.contains('rent') ||
        lower.contains('\$')) {
      return ReminderCategory.bill;
    }
    return ReminderCategory.personal;
  }

  static String? _extractAmount(String input) {
    final match = RegExp(r'\$\d+(?:\.\d{1,2})?').firstMatch(input);
    return match?.group(0);
  }
}
