import 'monitored_notification.dart';
import 'notification_intelligence.dart';

enum VoiceActionType {
  createCalendarEvent,
  createReminder,
  prepareWhatsAppReply,
  prepareGmailReply,
  readNotificationDetails,
  ignoreNotification,
  clarify,
  none;

  String get label {
    switch (this) {
      case VoiceActionType.createCalendarEvent:
        return 'Create Calendar Event';
      case VoiceActionType.createReminder:
        return 'Create Reminder';
      case VoiceActionType.prepareWhatsAppReply:
        return 'Prepare WhatsApp Reply';
      case VoiceActionType.prepareGmailReply:
        return 'Prepare Gmail Reply';
      case VoiceActionType.readNotificationDetails:
        return 'Read Details';
      case VoiceActionType.ignoreNotification:
        return 'Ignore Notification';
      case VoiceActionType.clarify:
        return 'Clarify Details';
      case VoiceActionType.none:
        return 'No Action';
    }
  }

  static VoiceActionType fromRaw(String? raw) {
    final norm = (raw ?? '')
        .trim()
        .toLowerCase()
        .replaceAll('_', '')
        .replaceAll('-', '')
        .replaceAll(' ', '');
    switch (norm) {
      case 'createcalendarevent':
      case 'calendarevent':
      case 'addtocalendar':
        return VoiceActionType.createCalendarEvent;
      case 'createreminder':
      case 'setreminder':
      case 'reminder':
        return VoiceActionType.createReminder;
      case 'preparewhatsappreply':
      case 'whatsappreply':
      case 'replywhatsapp':
        return VoiceActionType.prepareWhatsAppReply;
      case 'preparegmailreply':
      case 'gmailreply':
      case 'replygmail':
      case 'prepareemailreply':
        return VoiceActionType.prepareGmailReply;
      case 'readnotificationdetails':
      case 'readdetails':
      case 'read':
        return VoiceActionType.readNotificationDetails;
      case 'ignorenotification':
      case 'ignore':
      case 'dismiss':
        return VoiceActionType.ignoreNotification;
      case 'clarify':
        return VoiceActionType.clarify;
      default:
        return VoiceActionType.none;
    }
  }
}

enum VoiceActionStatus {
  proposed,
  awaitingConfirmation,
  executedLocally,
  draftPrepared,
  declined,
}

class VoiceActionIntent {
  const VoiceActionIntent({
    required this.type,
    this.status = VoiceActionStatus.proposed,
    this.title,
    this.date,
    this.time,
    this.recipient,
    this.draftMessage,
    this.notes,
  });

  final VoiceActionType type;
  final VoiceActionStatus status;
  final String? title;
  final String? date;
  final String? time;
  final String? recipient;
  final String? draftMessage;
  final String? notes;

  VoiceActionIntent copyWith({
    VoiceActionType? type,
    VoiceActionStatus? status,
    String? title,
    String? date,
    String? time,
    String? recipient,
    String? draftMessage,
    String? notes,
  }) {
    return VoiceActionIntent(
      type: type ?? this.type,
      status: status ?? this.status,
      title: title ?? this.title,
      date: date ?? this.date,
      time: time ?? this.time,
      recipient: recipient ?? this.recipient,
      draftMessage: draftMessage ?? this.draftMessage,
      notes: notes ?? this.notes,
    );
  }
}

class VoiceTurn {
  const VoiceTurn({
    required this.isUser,
    required this.text,
    required this.timestamp,
  });

  final bool isUser;
  final String text;
  final DateTime timestamp;
}

class VoiceTurnAiResponse {
  const VoiceTurnAiResponse({
    required this.assistantReply,
    required this.detectedIntent,
    this.userConfirmed = false,
    this.requiresConfirmation = true,
    this.actionTitle,
    this.actionDate,
    this.actionTime,
    this.recipient,
    this.draftMessage,
    this.followUpQuestion,
    this.endConversation = false,
    this.usedFallback = false,
  });

  final String assistantReply;
  final VoiceActionType detectedIntent;
  final bool userConfirmed;
  final bool requiresConfirmation;
  final String? actionTitle;
  final String? actionDate;
  final String? actionTime;
  final String? recipient;
  final String? draftMessage;
  final String? followUpQuestion;
  final bool endConversation;
  final bool usedFallback;
}

/// Isolated conversation context tied to a single monitored notification so Bee
/// never mixes up senders, events, questions, or approvals across notifications.
class VoiceConversationSession {
  const VoiceConversationSession({
    required this.sessionId,
    required this.notificationId,
    required this.sourceApp,
    required this.source,
    required this.sender,
    required this.originalTitle,
    required this.originalBody,
    required this.category,
    required this.priority,
    required this.eventSummary,
    this.extractedDate,
    this.extractedTime,
    this.suggestedReminderAt,
    this.lastAssistantQuestion,
    this.turns = const [],
    this.pendingAction,
    this.approvedActions = const [],
    this.isActive = true,
  });

  final String sessionId;
  final String notificationId;
  final String sourceApp;
  final MonitoredAppSource source;
  final String sender;
  final String originalTitle;
  final String originalBody;
  final NotificationIntelligenceCategory category;
  final NotificationPriority priority;
  final String eventSummary;
  final String? extractedDate;
  final String? extractedTime;
  final DateTime? suggestedReminderAt;
  final String? lastAssistantQuestion;
  final List<VoiceTurn> turns;
  final VoiceActionIntent? pendingAction;
  final List<VoiceActionIntent> approvedActions;
  final bool isActive;

  factory VoiceConversationSession.fromNotification({
    required MonitoredNotification notification,
    required String openingPrompt,
    required VoiceActionIntent? initialPendingAction,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final intel = notification.intelligence;
    final sender = notification.title.isNotEmpty
        ? notification.title
        : notification.appName;

    return VoiceConversationSession(
      sessionId: 'vs_${notification.id}_${ts.millisecondsSinceEpoch}',
      notificationId: notification.id,
      sourceApp: notification.appName,
      source: notification.source,
      sender: sender,
      originalTitle: notification.title,
      originalBody: notification.body,
      category:
          intel?.category ??
          NotificationIntelligenceCategory.generalNotifications,
      priority: intel?.priority ?? NotificationPriority.high,
      eventSummary: intel?.shortSummary ?? notification.body,
      extractedDate: intel?.extractedDate,
      extractedTime: intel?.extractedTime,
      suggestedReminderAt: intel?.suggestedReminderAt,
      lastAssistantQuestion: openingPrompt,
      turns: [
        VoiceTurn(isUser: false, text: openingPrompt, timestamp: ts),
      ],
      pendingAction: initialPendingAction,
      approvedActions: const [],
      isActive: true,
    );
  }

  VoiceConversationSession copyWith({
    String? lastAssistantQuestion,
    List<VoiceTurn>? turns,
    VoiceActionIntent? pendingAction,
    bool clearPendingAction = false,
    List<VoiceActionIntent>? approvedActions,
    bool? isActive,
  }) {
    return VoiceConversationSession(
      sessionId: sessionId,
      notificationId: notificationId,
      sourceApp: sourceApp,
      source: source,
      sender: sender,
      originalTitle: originalTitle,
      originalBody: originalBody,
      category: category,
      priority: priority,
      eventSummary: eventSummary,
      extractedDate: extractedDate,
      extractedTime: extractedTime,
      suggestedReminderAt: suggestedReminderAt,
      lastAssistantQuestion:
          lastAssistantQuestion ?? this.lastAssistantQuestion,
      turns: turns ?? this.turns,
      pendingAction: clearPendingAction
          ? null
          : (pendingAction ?? this.pendingAction),
      approvedActions: approvedActions ?? this.approvedActions,
      isActive: isActive ?? this.isActive,
    );
  }
}
