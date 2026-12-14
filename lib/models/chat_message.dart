import 'notification_intelligence.dart';

enum MessageSender { user, companion }

class FlashcardActionPayload {
  const FlashcardActionPayload({
    required this.title,
    required this.subtitle,
    required this.reminderId,
    this.snoozeMinutes = 15,
    this.snoozedUntilLabel,
  });

  final String title;
  final String subtitle;
  final String reminderId;
  final int snoozeMinutes;
  final String? snoozedUntilLabel;

  FlashcardActionPayload copyWith({
    String? title,
    String? subtitle,
    String? reminderId,
    int? snoozeMinutes,
    String? snoozedUntilLabel,
  }) {
    return FlashcardActionPayload(
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      reminderId: reminderId ?? this.reminderId,
      snoozeMinutes: snoozeMinutes ?? this.snoozeMinutes,
      snoozedUntilLabel: snoozedUntilLabel ?? this.snoozedUntilLabel,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'subtitle': subtitle,
      'reminderId': reminderId,
      'snoozeMinutes': snoozeMinutes,
      'snoozedUntilLabel': snoozedUntilLabel,
    };
  }

  factory FlashcardActionPayload.fromJson(Map<String, dynamic> json) {
    return FlashcardActionPayload(
      title: json['title'] as String,
      subtitle: json['subtitle'] as String,
      reminderId: json['reminderId'] as String,
      snoozeMinutes: json['snoozeMinutes'] as int? ?? 15,
      snoozedUntilLabel: json['snoozedUntilLabel'] as String?,
    );
  }
}

class ReminderConfirmationPayload {
  const ReminderConfirmationPayload({
    required this.notificationId,
    required this.title,
    required this.sourceAppName,
    required this.categoryLabel,
    required this.priority,
    required this.isDateTimeClear,
    this.suggestedReminderAt,
    this.suggestedEventAt,
    this.status = ReminderSuggestionStatus.pendingConfirmation,
  });

  final String notificationId;
  final String title;
  final String sourceAppName;
  final String categoryLabel;
  final NotificationPriority priority;
  final bool isDateTimeClear;
  final DateTime? suggestedReminderAt;
  final DateTime? suggestedEventAt;
  final ReminderSuggestionStatus status;

  ReminderConfirmationPayload copyWith({
    String? notificationId,
    String? title,
    String? sourceAppName,
    String? categoryLabel,
    NotificationPriority? priority,
    bool? isDateTimeClear,
    DateTime? suggestedReminderAt,
    DateTime? suggestedEventAt,
    ReminderSuggestionStatus? status,
  }) {
    return ReminderConfirmationPayload(
      notificationId: notificationId ?? this.notificationId,
      title: title ?? this.title,
      sourceAppName: sourceAppName ?? this.sourceAppName,
      categoryLabel: categoryLabel ?? this.categoryLabel,
      priority: priority ?? this.priority,
      isDateTimeClear: isDateTimeClear ?? this.isDateTimeClear,
      suggestedReminderAt: suggestedReminderAt ?? this.suggestedReminderAt,
      suggestedEventAt: suggestedEventAt ?? this.suggestedEventAt,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'notificationId': notificationId,
      'title': title,
      'sourceAppName': sourceAppName,
      'categoryLabel': categoryLabel,
      'priority': priority.name,
      'isDateTimeClear': isDateTimeClear,
      'suggestedReminderAt': suggestedReminderAt?.toIso8601String(),
      'suggestedEventAt': suggestedEventAt?.toIso8601String(),
      'status': status.name,
    };
  }

  factory ReminderConfirmationPayload.fromJson(Map<String, dynamic> json) {
    return ReminderConfirmationPayload(
      notificationId: json['notificationId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      sourceAppName: json['sourceAppName'] as String? ?? '',
      categoryLabel: json['categoryLabel'] as String? ?? '',
      priority: NotificationPriority.fromRaw(json['priority'] as String?),
      isDateTimeClear: json['isDateTimeClear'] as bool? ?? false,
      suggestedReminderAt: json['suggestedReminderAt'] is String
          ? DateTime.tryParse(json['suggestedReminderAt'] as String)
          : null,
      suggestedEventAt: json['suggestedEventAt'] is String
          ? DateTime.tryParse(json['suggestedEventAt'] as String)
          : null,
      status: ReminderSuggestionStatus.fromRaw(json['status'] as String?),
    );
  }
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.sender,
    required this.text,
    required this.timestampLabel,
    this.highlights = const [],
    this.flashcardAction,
    this.reminderConfirmation,
  });

  final String id;
  final MessageSender sender;
  final String text;
  final String timestampLabel;
  final List<String> highlights;
  final FlashcardActionPayload? flashcardAction;
  final ReminderConfirmationPayload? reminderConfirmation;

  ChatMessage copyWith({
    String? id,
    MessageSender? sender,
    String? text,
    String? timestampLabel,
    List<String>? highlights,
    FlashcardActionPayload? flashcardAction,
    ReminderConfirmationPayload? reminderConfirmation,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      sender: sender ?? this.sender,
      text: text ?? this.text,
      timestampLabel: timestampLabel ?? this.timestampLabel,
      highlights: highlights ?? this.highlights,
      flashcardAction: flashcardAction ?? this.flashcardAction,
      reminderConfirmation: reminderConfirmation ?? this.reminderConfirmation,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sender': sender.name,
      'text': text,
      'timestampLabel': timestampLabel,
      'highlights': highlights,
      'flashcardAction': flashcardAction?.toJson(),
      if (reminderConfirmation != null)
        'reminderConfirmation': reminderConfirmation!.toJson(),
    };
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final senderName = json['sender'] as String? ?? 'companion';
    return ChatMessage(
      id: json['id'] as String,
      sender: senderName == 'user'
          ? MessageSender.user
          : MessageSender.companion,
      text: json['text'] as String,
      timestampLabel: json['timestampLabel'] as String? ?? '',
      highlights: (json['highlights'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      flashcardAction: json['flashcardAction'] is Map<String, dynamic>
          ? FlashcardActionPayload.fromJson(
              json['flashcardAction'] as Map<String, dynamic>,
            )
          : null,
      reminderConfirmation: json['reminderConfirmation'] is Map<String, dynamic>
          ? ReminderConfirmationPayload.fromJson(
              json['reminderConfirmation'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}
