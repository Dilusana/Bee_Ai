import '../core/utils/time_formatter.dart';
import '../models/monitored_notification.dart';
import '../models/notification_intelligence.dart';
import '../models/voice_conversation_session.dart';

class VoiceOrchestrationOutcome {
  const VoiceOrchestrationOutcome({
    required this.updatedSession,
    required this.spokenReply,
    this.shouldCreateLocalReminder = false,
    this.reminderTitle,
    this.reminderScheduledAt,
    this.shouldIgnoreNotification = false,
    this.preparedDraft,
  });

  final VoiceConversationSession updatedSession;
  final String spokenReply;
  final bool shouldCreateLocalReminder;
  final String? reminderTitle;
  final DateTime? reminderScheduledAt;
  final bool shouldIgnoreNotification;
  final VoiceActionIntent? preparedDraft;
}

/// Orchestrates detected voice intents with strict explicit confirmation and
/// honest reporting (never claiming external Calendar or WhatsApp/Gmail sends
/// completed when those integrations are not built yet).
abstract final class VoiceActionOrchestrator {
  /// Builds the initial pending action when a voice conversation opens on a
  /// notification.
  static VoiceActionIntent? buildInitialPendingAction(
    MonitoredNotification notification,
  ) {
    final intel = notification.intelligence;
    if (intel == null) return null;

    if (intel.category == NotificationIntelligenceCategory.meetings ||
        intel.category == NotificationIntelligenceCategory.appointments ||
        intel.category == NotificationIntelligenceCategory.assignmentDeadlines ||
        intel.reminderRecommended) {
      return VoiceActionIntent(
        type: VoiceActionType.createReminder,
        status: VoiceActionStatus.awaitingConfirmation,
        title: intel.suggestedReminderTitle ?? notification.title,
        date: intel.extractedDate,
        time: intel.extractedTime,
        recipient: notification.title,
      );
    }
    return null;
  }

  /// Deterministic offline/fallback NLU used when internet is unavailable or
  /// Claude API cannot be reached during a voice conversation.
  static VoiceTurnAiResponse understandOffline({
    required VoiceConversationSession session,
    required String userTranscript,
  }) {
    final lower = userTranscript.trim().toLowerCase();
    final isAffirmative = RegExp(
      r'^(yes|yeah|yep|sure|ok|okay|please|do it|go ahead|sounds good|confirm)\b',
    ).hasMatch(lower);
    final isNegative = RegExp(
      r'^(no|nope|nah|cancel|skip|never mind|not now|stop)\b',
    ).hasMatch(lower);

    // 1. Ignore / dismiss notification
    if (lower.contains('ignore') ||
        lower.contains('dismiss') ||
        lower.contains('forget it')) {
      return const VoiceTurnAiResponse(
        assistantReply:
            'Okay, I will mark this notification as ignored and end our voice session.',
        detectedIntent: VoiceActionType.ignoreNotification,
        userConfirmed: true,
        requiresConfirmation: false,
        endConversation: true,
        usedFallback: true,
      );
    }

    // 2. Read notification details aloud
    if (lower.contains('read') ||
        lower.contains('details') ||
        lower.contains('what did') ||
        lower.contains('say again')) {
      return VoiceTurnAiResponse(
        assistantReply:
            'From ${session.sender} on ${session.sourceApp}: ${session.originalBody}. Would you like me to set a reminder or draft a reply?',
        detectedIntent: VoiceActionType.readNotificationDetails,
        userConfirmed: true,
        requiresConfirmation: false,
        usedFallback: true,
      );
    }

    // 3. Explicit reply preparation ("Tell him I'll attend", "reply ...", "prepare message")
    final wantsReply =
        lower.contains('reply') ||
        lower.contains('tell him') ||
        lower.contains('tell her') ||
        lower.contains('tell them') ||
        lower.contains('confirmation message') ||
        lower.contains('send a message') ||
        lower.contains('email back');

    if (wantsReply ||
        (isAffirmative &&
            (session.pendingAction?.type ==
                    VoiceActionType.prepareWhatsAppReply ||
                session.pendingAction?.type ==
                    VoiceActionType.prepareGmailReply))) {
      final isGmail = session.source == MonitoredAppSource.gmail;
      final intentType = isGmail
          ? VoiceActionType.prepareGmailReply
          : VoiceActionType.prepareWhatsAppReply;
      final draft = _extractDraftMessage(userTranscript);

      if (draft != null) {
        final channelName = isGmail ? 'Gmail' : 'WhatsApp';
        return VoiceTurnAiResponse(
          assistantReply:
              'I prepared a $channelName reply draft to ${session.sender}: "$draft". Sending is not enabled yet, so nothing has been sent automatically.',
          detectedIntent: intentType,
          userConfirmed: true,
          requiresConfirmation: false,
          recipient: session.sender,
          draftMessage: draft,
          endConversation: false,
          usedFallback: true,
        );
      }

      return VoiceTurnAiResponse(
        assistantReply:
            'Sure — what message would you like me to draft for ${session.sender}?',
        detectedIntent: intentType,
        userConfirmed: false,
        requiresConfirmation: true,
        recipient: session.sender,
        followUpQuestion:
            'What message would you like me to draft for ${session.sender}?',
        usedFallback: true,
      );
    }

    // 4. Calendar intent
    if (lower.contains('calendar') ||
        (isAffirmative &&
            session.pendingAction?.type ==
                VoiceActionType.createCalendarEvent)) {
      return VoiceTurnAiResponse(
        assistantReply:
            'Got it. I have prepared the calendar event details for ${session.eventSummary}. Google Calendar sync is not connected yet, so no calendar event was created externally — would you also like me to prepare a confirmation reply?',
        detectedIntent: VoiceActionType.createCalendarEvent,
        userConfirmed: isAffirmative || lower.contains('add'),
        requiresConfirmation: !isAffirmative,
        actionTitle: session.pendingAction?.title ?? session.sender,
        actionDate: session.extractedDate,
        actionTime: session.extractedTime,
        followUpQuestion:
            'Would you also like me to prepare a confirmation message?',
        usedFallback: true,
      );
    }

    // 5. Reminder confirmation or request
    if (lower.contains('remind') ||
        (isAffirmative &&
            session.pendingAction?.type == VoiceActionType.createReminder)) {
      if (session.suggestedReminderAt != null) {
        final formatted = TimeFormatter.format12Hour(
          session.suggestedReminderAt!,
        );
        return VoiceTurnAiResponse(
          assistantReply:
              'Confirmed! I am setting a local reminder for $formatted. Would you also like me to prepare a confirmation message?',
          detectedIntent: VoiceActionType.createReminder,
          userConfirmed: true,
          requiresConfirmation: false,
          actionTitle: session.pendingAction?.title ?? session.sender,
          actionDate: session.extractedDate,
          actionTime: session.extractedTime,
          followUpQuestion:
              'Would you also like me to prepare a confirmation message?',
          usedFallback: true,
        );
      }
      return const VoiceTurnAiResponse(
        assistantReply:
            'I would be glad to set a reminder, but the exact time is not clear yet. Please pick your preferred time in Bee.',
        detectedIntent: VoiceActionType.clarify,
        userConfirmed: false,
        requiresConfirmation: true,
        usedFallback: true,
      );
    }

    // 6. Negative reply to pending question
    if (isNegative) {
      return const VoiceTurnAiResponse(
        assistantReply:
            'No problem, I will not create or send anything. Let me know if you need anything else.',
        detectedIntent: VoiceActionType.none,
        userConfirmed: false,
        requiresConfirmation: false,
        endConversation: true,
        usedFallback: true,
      );
    }

    // 7. Generic follow-up keeping notification context
    return VoiceTurnAiResponse(
      assistantReply:
          'I heard "$userTranscript" regarding ${session.sender}\'s ${session.sourceApp} notification. Would you like me to create a reminder, prepare a reply draft, or ignore it?',
      detectedIntent: VoiceActionType.clarify,
      userConfirmed: false,
      requiresConfirmation: true,
      usedFallback: true,
    );
  }

  /// Applies an AI (or fallback) turn response to the active session, ensuring
  /// strict confirmation rules and honest reporting for unimplemented external
  /// integrations.
  static VoiceOrchestrationOutcome applyTurn({
    required VoiceConversationSession session,
    required String userTranscript,
    required VoiceTurnAiResponse aiResponse,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final updatedTurns = [
      ...session.turns,
      VoiceTurn(isUser: true, text: userTranscript, timestamp: ts),
    ];

    var reply = aiResponse.assistantReply.trim();
    var shouldCreateReminder = false;
    DateTime? reminderAt;
    String? reminderTitle;
    var shouldIgnore = false;
    VoiceActionIntent? preparedDraft;
    VoiceActionIntent? nextPending = session.pendingAction;
    final approved = [...session.approvedActions];

    switch (aiResponse.detectedIntent) {
      case VoiceActionType.createReminder:
        if (aiResponse.userConfirmed) {
          reminderAt = session.suggestedReminderAt;
          reminderTitle =
              aiResponse.actionTitle ??
              session.pendingAction?.title ??
              session.sender;
          if (reminderAt != null) {
            shouldCreateReminder = true;
            approved.add(
              VoiceActionIntent(
                type: VoiceActionType.createReminder,
                status: VoiceActionStatus.executedLocally,
                title: reminderTitle,
                date: aiResponse.actionDate ?? session.extractedDate,
                time: aiResponse.actionTime ?? session.extractedTime,
              ),
            );
            nextPending = _nextFollowUpAction(
              session: session,
              followUpQuestion: aiResponse.followUpQuestion,
            );
          } else {
            reply =
                'I need a clear date and time before creating that reminder. Tap Pick Time to choose when you want to be alerted.';
          }
        } else {
          nextPending = VoiceActionIntent(
            type: VoiceActionType.createReminder,
            status: VoiceActionStatus.awaitingConfirmation,
            title: aiResponse.actionTitle ?? session.sender,
            date: aiResponse.actionDate ?? session.extractedDate,
            time: aiResponse.actionTime ?? session.extractedTime,
          );
        }

      case VoiceActionType.createCalendarEvent:
        if (aiResponse.userConfirmed) {
          preparedDraft = VoiceActionIntent(
            type: VoiceActionType.createCalendarEvent,
            status: VoiceActionStatus.draftPrepared,
            title:
                aiResponse.actionTitle ??
                session.pendingAction?.title ??
                session.eventSummary,
            date: aiResponse.actionDate ?? session.extractedDate,
            time: aiResponse.actionTime ?? session.extractedTime,
            notes:
                'Prepared calendar event draft (Google Calendar integration coming in the next phase).',
          );
          approved.add(preparedDraft);
          if (!reply.toLowerCase().contains('not connected') &&
              !reply.toLowerCase().contains('draft') &&
              !reply.toLowerCase().contains('prepared')) {
            reply =
                '$reply (Saved as a calendar draft — Google Calendar sync is not connected yet.)';
          }
          nextPending = _nextFollowUpAction(
            session: session,
            followUpQuestion: aiResponse.followUpQuestion,
          );
        } else {
          nextPending = VoiceActionIntent(
            type: VoiceActionType.createCalendarEvent,
            status: VoiceActionStatus.awaitingConfirmation,
            title: aiResponse.actionTitle ?? session.eventSummary,
            date: aiResponse.actionDate ?? session.extractedDate,
            time: aiResponse.actionTime ?? session.extractedTime,
          );
        }

      case VoiceActionType.prepareWhatsAppReply:
      case VoiceActionType.prepareGmailReply:
        final isGmail =
            aiResponse.detectedIntent == VoiceActionType.prepareGmailReply;
        final draftText = aiResponse.draftMessage?.trim() ?? '';
        if (aiResponse.userConfirmed && draftText.isNotEmpty) {
          preparedDraft = VoiceActionIntent(
            type: aiResponse.detectedIntent,
            status: VoiceActionStatus.draftPrepared,
            recipient: aiResponse.recipient ?? session.sender,
            draftMessage: draftText,
            notes:
                'Draft only — ${isGmail ? "Gmail" : "WhatsApp"} sending is not enabled yet.',
          );
          approved.add(preparedDraft);
          if (!reply.toLowerCase().contains('draft') &&
              !reply.toLowerCase().contains('not sent') &&
              !reply.toLowerCase().contains('prepared')) {
            reply =
                '$reply (Prepared as a draft only — not sent automatically.)';
          }
          nextPending = null;
        } else {
          nextPending = VoiceActionIntent(
            type: aiResponse.detectedIntent,
            status: VoiceActionStatus.awaitingConfirmation,
            recipient: aiResponse.recipient ?? session.sender,
            draftMessage: draftText.isEmpty ? null : draftText,
          );
        }

      case VoiceActionType.readNotificationDetails:
        // Keep current pending action intact after reading details aloud.
        break;

      case VoiceActionType.ignoreNotification:
        shouldIgnore = true;
        nextPending = null;
        approved.add(
          const VoiceActionIntent(
            type: VoiceActionType.ignoreNotification,
            status: VoiceActionStatus.executedLocally,
          ),
        );

      case VoiceActionType.clarify:
      case VoiceActionType.none:
        if (aiResponse.endConversation) {
          nextPending = null;
        }
    }

    final finalTurns = [
      ...updatedTurns,
      VoiceTurn(isUser: false, text: reply, timestamp: ts),
    ];

    final updatedSession = session.copyWith(
      lastAssistantQuestion: aiResponse.followUpQuestion ?? reply,
      turns: finalTurns,
      pendingAction: nextPending,
      clearPendingAction: nextPending == null,
      approvedActions: approved,
      isActive: !aiResponse.endConversation && !shouldIgnore,
    );

    return VoiceOrchestrationOutcome(
      updatedSession: updatedSession,
      spokenReply: reply,
      shouldCreateLocalReminder: shouldCreateReminder,
      reminderTitle: reminderTitle,
      reminderScheduledAt: reminderAt,
      shouldIgnoreNotification: shouldIgnore,
      preparedDraft: preparedDraft,
    );
  }

  static VoiceActionIntent? _nextFollowUpAction({
    required VoiceConversationSession session,
    required String? followUpQuestion,
  }) {
    final q = (followUpQuestion ?? '').toLowerCase();
    if (q.contains('message') || q.contains('reply') || q.contains('confirm')) {
      return VoiceActionIntent(
        type: session.source == MonitoredAppSource.gmail
            ? VoiceActionType.prepareGmailReply
            : VoiceActionType.prepareWhatsAppReply,
        status: VoiceActionStatus.awaitingConfirmation,
        recipient: session.sender,
      );
    }
    return null;
  }

  static String? _extractDraftMessage(String input) {
    final patterns = [
      RegExp(
        r"(?:tell\s+(?:him|her|them)|say|reply(?:\s+with)?|write)\s+(?:that\s+)?(.+)$",
        caseSensitive: false,
      ),
    ];
    for (final p in patterns) {
      final match = p.firstMatch(input.trim());
      if (match != null) {
        final extracted = match.group(1)?.trim() ?? '';
        if (extracted.isNotEmpty) {
          return extracted[0].toUpperCase() + extracted.substring(1);
        }
      }
    }
    return null;
  }
}
