enum NotificationIntelligenceCategory {
  meetings,
  appointments,
  work,
  university,
  assignmentDeadlines,
  paymentsAndBills,
  travel,
  familyAndPersonal,
  urgentMessages,
  socialMedia,
  generalNotifications;

  String get label {
    switch (this) {
      case NotificationIntelligenceCategory.meetings:
        return 'Meetings';
      case NotificationIntelligenceCategory.appointments:
        return 'Appointments';
      case NotificationIntelligenceCategory.work:
        return 'Work';
      case NotificationIntelligenceCategory.university:
        return 'University';
      case NotificationIntelligenceCategory.assignmentDeadlines:
        return 'Assignment deadlines';
      case NotificationIntelligenceCategory.paymentsAndBills:
        return 'Payments and bills';
      case NotificationIntelligenceCategory.travel:
        return 'Travel';
      case NotificationIntelligenceCategory.familyAndPersonal:
        return 'Family and personal';
      case NotificationIntelligenceCategory.urgentMessages:
        return 'Urgent messages';
      case NotificationIntelligenceCategory.socialMedia:
        return 'Social media';
      case NotificationIntelligenceCategory.generalNotifications:
        return 'General notifications';
    }
  }

  static NotificationIntelligenceCategory fromRaw(String? raw) {
    final normalized = (raw ?? '')
        .trim()
        .toLowerCase()
        .replaceAll('_', ' ')
        .replaceAll('-', ' ');
    if (normalized.isEmpty) {
      return NotificationIntelligenceCategory.generalNotifications;
    }

    for (final value in NotificationIntelligenceCategory.values) {
      if (value.name.toLowerCase() == normalized.replaceAll(' ', '') ||
          value.label.toLowerCase() == normalized) {
        return value;
      }
    }

    if (normalized.contains('meeting')) {
      return NotificationIntelligenceCategory.meetings;
    }
    if (normalized.contains('appointment') || normalized.contains('doctor')) {
      return NotificationIntelligenceCategory.appointments;
    }
    if (normalized.contains('assignment') || normalized.contains('deadline')) {
      return NotificationIntelligenceCategory.assignmentDeadlines;
    }
    if (normalized.contains('university') ||
        normalized.contains('lecture') ||
        normalized.contains('campus') ||
        normalized.contains('exam')) {
      return NotificationIntelligenceCategory.university;
    }
    if (normalized.contains('payment') ||
        normalized.contains('bill') ||
        normalized.contains('invoice')) {
      return NotificationIntelligenceCategory.paymentsAndBills;
    }
    if (normalized.contains('travel') ||
        normalized.contains('flight') ||
        normalized.contains('train')) {
      return NotificationIntelligenceCategory.travel;
    }
    if (normalized.contains('urgent') || normalized.contains('emergency')) {
      return NotificationIntelligenceCategory.urgentMessages;
    }
    if (normalized.contains('work') || normalized.contains('office')) {
      return NotificationIntelligenceCategory.work;
    }
    if (normalized.contains('family') || normalized.contains('personal')) {
      return NotificationIntelligenceCategory.familyAndPersonal;
    }
    if (normalized.contains('social')) {
      return NotificationIntelligenceCategory.socialMedia;
    }
    return NotificationIntelligenceCategory.generalNotifications;
  }
}

enum NotificationPriority {
  critical,
  high,
  medium,
  low;

  String get label {
    switch (this) {
      case NotificationPriority.critical:
        return 'Critical';
      case NotificationPriority.high:
        return 'High';
      case NotificationPriority.medium:
        return 'Medium';
      case NotificationPriority.low:
        return 'Low';
    }
  }

  int get rank {
    switch (this) {
      case NotificationPriority.critical:
        return 4;
      case NotificationPriority.high:
        return 3;
      case NotificationPriority.medium:
        return 2;
      case NotificationPriority.low:
        return 1;
    }
  }

  bool get isImportant =>
      this == NotificationPriority.critical ||
      this == NotificationPriority.high;

  static NotificationPriority fromRaw(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    switch (normalized) {
      case 'critical':
        return NotificationPriority.critical;
      case 'high':
        return NotificationPriority.high;
      case 'medium':
        return NotificationPriority.medium;
      case 'low':
        return NotificationPriority.low;
      default:
        return NotificationPriority.medium;
    }
  }
}

enum AiProcessingStatus {
  pending,
  completed,
  fallback,
  skippedSensitive,
  skippedFiltered,
  failed;

  String get label {
    switch (this) {
      case AiProcessingStatus.pending:
        return 'Analysing';
      case AiProcessingStatus.completed:
        return 'AI Analysed';
      case AiProcessingStatus.fallback:
        return 'Offline Smart Analysis';
      case AiProcessingStatus.skippedSensitive:
        return 'Protected (Private)';
      case AiProcessingStatus.skippedFiltered:
        return 'Filtered Locally';
      case AiProcessingStatus.failed:
        return 'Analysis Unavailable';
    }
  }

  bool get isFinalized => this != AiProcessingStatus.pending;

  static AiProcessingStatus fromRaw(String? raw) {
    final normalized = (raw ?? '').trim();
    return AiProcessingStatus.values.firstWhere(
      (s) => s.name == normalized,
      orElse: () => AiProcessingStatus.pending,
    );
  }
}

enum ReminderSuggestionStatus {
  none,
  pendingConfirmation,
  needsClarification,
  confirmed,
  dismissed,
  duplicateSkipped;

  static ReminderSuggestionStatus fromRaw(String? raw) {
    final normalized = (raw ?? '').trim();
    return ReminderSuggestionStatus.values.firstWhere(
      (s) => s.name == normalized,
      orElse: () => ReminderSuggestionStatus.none,
    );
  }
}

class NotificationIntelligence {
  const NotificationIntelligence({
    required this.category,
    required this.priority,
    required this.shortSummary,
    required this.originalText,
    this.extractedDate,
    this.extractedTime,
    this.isDateTimeClear = false,
    this.suggestedAction = 'No action needed',
    this.reminderRecommended = false,
    this.voiceAnnouncementRecommended = false,
    this.confidenceScore = 0.0,
    this.processingStatus = AiProcessingStatus.completed,
    this.reminderStatus = ReminderSuggestionStatus.none,
    this.suggestedEventAt,
    this.suggestedReminderAt,
    this.suggestedLeadMinutes = 30,
    this.suggestedReminderTitle,
    this.confirmationPrompt,
    this.createdReminderId,
    this.errorMessage,
    this.analysedAt,
  });

  final NotificationIntelligenceCategory category;
  final NotificationPriority priority;
  final String shortSummary;
  final String originalText;
  final String? extractedDate;
  final String? extractedTime;
  final bool isDateTimeClear;
  final String suggestedAction;
  final bool reminderRecommended;
  final bool voiceAnnouncementRecommended;
  final double confidenceScore;
  final AiProcessingStatus processingStatus;
  final ReminderSuggestionStatus reminderStatus;
  final DateTime? suggestedEventAt;
  final DateTime? suggestedReminderAt;
  final int suggestedLeadMinutes;
  final String? suggestedReminderTitle;
  final String? confirmationPrompt;
  final String? createdReminderId;
  final String? errorMessage;
  final DateTime? analysedAt;

  bool get hasActionableReminderPrompt =>
      reminderStatus == ReminderSuggestionStatus.pendingConfirmation ||
      reminderStatus == ReminderSuggestionStatus.needsClarification;

  NotificationIntelligence copyWith({
    NotificationIntelligenceCategory? category,
    NotificationPriority? priority,
    String? shortSummary,
    String? originalText,
    String? extractedDate,
    bool clearExtractedDate = false,
    String? extractedTime,
    bool clearExtractedTime = false,
    bool? isDateTimeClear,
    String? suggestedAction,
    bool? reminderRecommended,
    bool? voiceAnnouncementRecommended,
    double? confidenceScore,
    AiProcessingStatus? processingStatus,
    ReminderSuggestionStatus? reminderStatus,
    DateTime? suggestedEventAt,
    DateTime? suggestedReminderAt,
    int? suggestedLeadMinutes,
    String? suggestedReminderTitle,
    String? confirmationPrompt,
    String? createdReminderId,
    String? errorMessage,
    DateTime? analysedAt,
  }) {
    return NotificationIntelligence(
      category: category ?? this.category,
      priority: priority ?? this.priority,
      shortSummary: shortSummary ?? this.shortSummary,
      originalText: originalText ?? this.originalText,
      extractedDate: clearExtractedDate
          ? null
          : (extractedDate ?? this.extractedDate),
      extractedTime: clearExtractedTime
          ? null
          : (extractedTime ?? this.extractedTime),
      isDateTimeClear: isDateTimeClear ?? this.isDateTimeClear,
      suggestedAction: suggestedAction ?? this.suggestedAction,
      reminderRecommended: reminderRecommended ?? this.reminderRecommended,
      voiceAnnouncementRecommended:
          voiceAnnouncementRecommended ?? this.voiceAnnouncementRecommended,
      confidenceScore: (confidenceScore ?? this.confidenceScore).clamp(0.0, 1.0),
      processingStatus: processingStatus ?? this.processingStatus,
      reminderStatus: reminderStatus ?? this.reminderStatus,
      suggestedEventAt: suggestedEventAt ?? this.suggestedEventAt,
      suggestedReminderAt: suggestedReminderAt ?? this.suggestedReminderAt,
      suggestedLeadMinutes: suggestedLeadMinutes ?? this.suggestedLeadMinutes,
      suggestedReminderTitle:
          suggestedReminderTitle ?? this.suggestedReminderTitle,
      confirmationPrompt: confirmationPrompt ?? this.confirmationPrompt,
      createdReminderId: createdReminderId ?? this.createdReminderId,
      errorMessage: errorMessage ?? this.errorMessage,
      analysedAt: analysedAt ?? this.analysedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'category': category.name,
      'priority': priority.name,
      'shortSummary': shortSummary,
      'originalText': originalText,
      'extractedDate': extractedDate,
      'extractedTime': extractedTime,
      'isDateTimeClear': isDateTimeClear,
      'suggestedAction': suggestedAction,
      'reminderRecommended': reminderRecommended,
      'voiceAnnouncementRecommended': voiceAnnouncementRecommended,
      'confidenceScore': confidenceScore,
      'processingStatus': processingStatus.name,
      'reminderStatus': reminderStatus.name,
      'suggestedEventAt': suggestedEventAt?.toIso8601String(),
      'suggestedReminderAt': suggestedReminderAt?.toIso8601String(),
      'suggestedLeadMinutes': suggestedLeadMinutes,
      'suggestedReminderTitle': suggestedReminderTitle,
      'confirmationPrompt': confirmationPrompt,
      'createdReminderId': createdReminderId,
      'errorMessage': errorMessage,
      'analysedAt': analysedAt?.toIso8601String(),
    };
  }

  factory NotificationIntelligence.fromJson(Map<String, dynamic> json) {
    final dateRaw = _cleanNullableString(
      json['extractedDate'] ?? json['extracted_date'],
    );
    final timeRaw = _cleanNullableString(
      json['extractedTime'] ?? json['extracted_time'],
    );

    return NotificationIntelligence(
      category: NotificationIntelligenceCategory.fromRaw(
        json['category'] as String?,
      ),
      priority: NotificationPriority.fromRaw(json['priority'] as String?),
      shortSummary:
          (json['shortSummary'] ?? json['short_summary'] ?? '') as String,
      originalText:
          (json['originalText'] ?? json['original_text'] ?? '') as String,
      extractedDate: dateRaw,
      extractedTime: timeRaw,
      isDateTimeClear:
          (json['isDateTimeClear'] ?? json['is_date_time_clear']) as bool? ??
          false,
      suggestedAction:
          (json['suggestedAction'] ??
                  json['suggested_action'] ??
                  'No action needed')
              as String,
      reminderRecommended:
          (json['reminderRecommended'] ?? json['reminder_recommended'])
              as bool? ??
          false,
      voiceAnnouncementRecommended:
          (json['voiceAnnouncementRecommended'] ??
                  json['voice_announcement_recommended'])
              as bool? ??
          false,
      confidenceScore:
          ((json['confidenceScore'] ?? json['confidence_score']) as num?)
              ?.toDouble()
              .clamp(0.0, 1.0) ??
          0.0,
      processingStatus: AiProcessingStatus.fromRaw(
        (json['processingStatus'] ?? json['processing_status']) as String?,
      ),
      reminderStatus: ReminderSuggestionStatus.fromRaw(
        (json['reminderStatus'] ?? json['reminder_status']) as String?,
      ),
      suggestedEventAt: _parseDateTime(json['suggestedEventAt']),
      suggestedReminderAt: _parseDateTime(json['suggestedReminderAt']),
      suggestedLeadMinutes: (json['suggestedLeadMinutes'] as num?)?.toInt() ?? 30,
      suggestedReminderTitle: _cleanNullableString(
        json['suggestedReminderTitle'],
      ),
      confirmationPrompt: _cleanNullableString(json['confirmationPrompt']),
      createdReminderId: _cleanNullableString(json['createdReminderId']),
      errorMessage: _cleanNullableString(json['errorMessage']),
      analysedAt: _parseDateTime(json['analysedAt']),
    );
  }

  static String? _cleanNullableString(Object? value) {
    if (value == null) return null;
    final s = value.toString().trim();
    if (s.isEmpty || s.toLowerCase() == 'null' || s.toLowerCase() == 'none') {
      return null;
    }
    return s;
  }

  static DateTime? _parseDateTime(Object? raw) {
    if (raw is String && raw.isNotEmpty) {
      return DateTime.tryParse(raw);
    }
    return null;
  }
}
