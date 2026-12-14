import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/monitored_notification.dart';
import '../models/notification_intelligence.dart';
import '../models/voice_conversation_session.dart';

class ClaudeAiException implements Exception {
  const ClaudeAiException(this.message, {this.isNetworkError = false});

  final String message;
  final bool isNetworkError;

  @override
  String toString() => 'ClaudeAiException: $message';
}

/// Secure Anthropic Claude Messages API client for both structured notification
/// classification (Phase 1) and contextual two-way voice NLU (Phase 2).
/// Never hardcodes an API key: reads `--dart-define=CLAUDE_API_KEY` or the
/// user-provided key configured at runtime.
class ClaudeAiService {
  ClaudeAiService({
    http.Client? httpClient,
    String? apiKeyOverride,
    this.model = defaultModel,
    this.timeout = const Duration(seconds: 15),
  }) : _httpClient = httpClient ?? http.Client(),
       _apiKeyOverride = apiKeyOverride;

  static const String defaultModel = 'claude-haiku-4-5-20251001';
  static const String _envApiKey = String.fromEnvironment('CLAUDE_API_KEY');
  static final Uri _messagesEndpoint = Uri.parse(
    'https://api.anthropic.com/v1/messages',
  );

  final http.Client _httpClient;
  final String? _apiKeyOverride;
  final String model;
  final Duration timeout;

  String resolveApiKey({String? runtimeApiKey}) {
    final runtime = runtimeApiKey?.trim() ?? '';
    if (runtime.isNotEmpty) return runtime;
    final override = _apiKeyOverride?.trim() ?? '';
    if (override.isNotEmpty) return override;
    return _envApiKey.trim();
  }

  bool hasApiKey({String? runtimeApiKey}) =>
      resolveApiKey(runtimeApiKey: runtimeApiKey).isNotEmpty;

  Future<NotificationIntelligence> classifyNotification(
    MonitoredNotification notification, {
    String? runtimeApiKey,
    DateTime? now,
  }) async {
    final apiKey = resolveApiKey(runtimeApiKey: runtimeApiKey);
    if (apiKey.isEmpty) {
      throw const ClaudeAiException('Claude API key is not configured.');
    }

    final reference = now ?? DateTime.now();
    final originalText = notification.title.isNotEmpty &&
            notification.body.isNotEmpty
        ? '${notification.title}: ${notification.body}'
        : (notification.body.isNotEmpty
              ? notification.body
              : notification.title);

    debugPrint(
      '[BeeNotifDiag] [Stage 5] AI classify started source=${notification.source.name} titleLen=${notification.title.length} bodyLen=${notification.body.length}',
    );

    final responseBody = await _postMessages(
      apiKey: apiKey,
      systemPrompt: _classificationSystemPrompt,
      userContent: _buildClassificationPrompt(
        notification: notification,
        reference: reference,
      ),
      maxTokens: 600,
    );

    final result = parseClaudeResponse(
      responseBody: responseBody,
      originalText: originalText,
      analysedAt: reference,
    );
    debugPrint(
      '[BeeNotifDiag] [Stage 6] AI classify received source=${notification.source.name} category=${result.category.name} priority=${result.priority.name}',
    );
    return result;
  }

  /// Natural-language understanding for two-way voice conversations grounded in
  /// the active [VoiceConversationSession] context.
  Future<VoiceTurnAiResponse> understandVoiceTurn({
    required VoiceConversationSession session,
    required String userTranscript,
    String? runtimeApiKey,
    DateTime? now,
  }) async {
    final apiKey = resolveApiKey(runtimeApiKey: runtimeApiKey);
    if (apiKey.isEmpty) {
      throw const ClaudeAiException('Claude API key is not configured.');
    }

    final reference = now ?? DateTime.now();
    final responseBody = await _postMessages(
      apiKey: apiKey,
      systemPrompt: _voiceConversationSystemPrompt,
      userContent: _buildVoiceTurnPrompt(
        session: session,
        userTranscript: userTranscript,
        reference: reference,
      ),
      maxTokens: 500,
    );

    return parseVoiceTurnResponse(responseBody);
  }

  Future<String> _postMessages({
    required String apiKey,
    required String systemPrompt,
    required String userContent,
    required int maxTokens,
  }) async {
    final bodyPayload = jsonEncode({
      'model': model,
      'max_tokens': maxTokens,
      'temperature': 0.0,
      'system': systemPrompt,
      'messages': [
        {'role': 'user', 'content': userContent},
      ],
    });

    http.Response response;
    try {
      response = await _httpClient
          .post(
            _messagesEndpoint,
            headers: {
              'x-api-key': apiKey,
              'anthropic-version': '2023-06-01',
              'content-type': 'application/json',
            },
            body: bodyPayload,
          )
          .timeout(timeout);
    } on SocketException catch (e) {
      throw ClaudeAiException(
        'Internet unavailable: ${e.message}',
        isNetworkError: true,
      );
    } on TimeoutException {
      throw const ClaudeAiException(
        'Claude API request timed out.',
        isNetworkError: true,
      );
    } on http.ClientException catch (e) {
      throw ClaudeAiException(
        'Network error reaching Claude API: ${e.message}',
        isNetworkError: true,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      debugPrint(
        '[BeeNotifDiag] [Stage 6] AI HTTP error status=${response.statusCode}',
      );
      throw ClaudeAiException(
        'Claude API returned HTTP ${response.statusCode}.',
      );
    }

    return response.body;
  }

  /// Parses and validates a Claude Messages API JSON body into
  /// [NotificationIntelligence]. Public for direct unit testing.
  NotificationIntelligence parseClaudeResponse({
    required String responseBody,
    required String originalText,
    required DateTime analysedAt,
  }) {
    try {
      final parsed = _decodeClaudeJsonObject(responseBody);

      final extractedDate = _validateIsoDate(parsed['extracted_date']);
      final extractedTime = _validateTime24(parsed['extracted_time']);
      final claimedClear = parsed['is_date_time_clear'] as bool? ?? false;
      final isClear =
          claimedClear && extractedDate != null && extractedTime != null;

      final summary = (parsed['short_summary'] as String? ?? '').trim();
      final action = (parsed['suggested_action'] as String? ?? '').trim();

      return NotificationIntelligence(
        category: NotificationIntelligenceCategory.fromRaw(
          parsed['category'] as String?,
        ),
        priority: NotificationPriority.fromRaw(parsed['priority'] as String?),
        shortSummary: summary.isNotEmpty ? summary : originalText,
        originalText: originalText,
        extractedDate: extractedDate,
        extractedTime: extractedTime,
        isDateTimeClear: isClear,
        suggestedAction:
            action.isNotEmpty ? action : 'Review notification when ready',
        reminderRecommended: parsed['reminder_recommended'] as bool? ?? false,
        voiceAnnouncementRecommended:
            parsed['voice_announcement_recommended'] as bool? ?? false,
        confidenceScore: ((parsed['confidence_score'] as num?)?.toDouble() ??
                0.75)
            .clamp(0.0, 1.0),
        processingStatus: AiProcessingStatus.completed,
        reminderStatus: ReminderSuggestionStatus.none,
        suggestedReminderTitle:
            (parsed['suggested_reminder_title'] as String?)?.trim(),
        analysedAt: analysedAt,
      );
    } on ClaudeAiException {
      rethrow;
    } catch (e) {
      throw ClaudeAiException('Invalid AI JSON response: $e');
    }
  }

  VoiceTurnAiResponse parseVoiceTurnResponse(String responseBody) {
    try {
      final parsed = _decodeClaudeJsonObject(responseBody);
      final reply = (parsed['assistant_reply'] as String? ?? '').trim();
      if (reply.isEmpty) {
        throw const ClaudeAiException('Voice reply text was empty.');
      }

      final params = parsed['action_parameters'];
      final paramMap = params is Map<String, dynamic>
          ? params
          : const <String, dynamic>{};

      return VoiceTurnAiResponse(
        assistantReply: reply,
        detectedIntent: VoiceActionType.fromRaw(
          parsed['detected_intent'] as String?,
        ),
        userConfirmed: parsed['user_confirmed'] as bool? ?? false,
        requiresConfirmation: parsed['requires_confirmation'] as bool? ?? true,
        actionTitle: _cleanOpt(paramMap['title'] ?? parsed['action_title']),
        actionDate: _validateIsoDate(
          paramMap['date'] ?? parsed['extracted_date'],
        ),
        actionTime: _validateTime24(
          paramMap['time'] ?? parsed['extracted_time'],
        ),
        recipient: _cleanOpt(paramMap['recipient'] ?? parsed['recipient']),
        draftMessage: _cleanOpt(
          paramMap['draft_message'] ?? parsed['draft_message'],
        ),
        followUpQuestion: _cleanOpt(parsed['follow_up_question']),
        endConversation: parsed['end_conversation'] as bool? ?? false,
        usedFallback: false,
      );
    } on ClaudeAiException {
      rethrow;
    } catch (e) {
      throw ClaudeAiException('Invalid voice AI JSON response: $e');
    }
  }

  Map<String, dynamic> _decodeClaudeJsonObject(String responseBody) {
    final outer = jsonDecode(responseBody);
    if (outer is! Map<String, dynamic>) {
      throw const ClaudeAiException('Unexpected Claude response shape.');
    }

    final contentList = outer['content'];
    if (contentList is! List || contentList.isEmpty) {
      throw const ClaudeAiException('Claude response contained no content.');
    }

    final textBuffer = StringBuffer();
    for (final block in contentList) {
      if (block is Map && block['type'] == 'text' && block['text'] is String) {
        textBuffer.write(block['text'] as String);
      }
    }

    final rawText = textBuffer.toString().trim();
    final jsonStr = _extractJsonObject(rawText);
    final parsed = jsonDecode(jsonStr);
    if (parsed is! Map<String, dynamic>) {
      throw const ClaudeAiException('AI output was not a JSON object.');
    }
    return parsed;
  }

  static String? _cleanOpt(Object? raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.isEmpty || s.toLowerCase() == 'null') return null;
    return s;
  }

  static String _extractJsonObject(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned
          .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
          .replaceFirst(RegExp(r'\s*```$'), '')
          .trim();
    }
    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start == -1 || end == -1 || end <= start) {
      throw const ClaudeAiException('No JSON object found in Claude output.');
    }
    return cleaned.substring(start, end + 1);
  }

  static String? _validateIsoDate(Object? raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return s;
    return null;
  }

  static String? _validateTime24(Object? raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(s)) return s;
    return null;
  }

  static String _buildClassificationPrompt({
    required MonitoredNotification notification,
    required DateTime reference,
  }) {
    final isoDate =
        '${reference.year.toString().padLeft(4, '0')}-${reference.month.toString().padLeft(2, '0')}-${reference.day.toString().padLeft(2, '0')}';
    final isoTime =
        '${reference.hour.toString().padLeft(2, '0')}:${reference.minute.toString().padLeft(2, '0')}';
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final weekday = weekdays[reference.weekday - 1];

    // Cap overly long email bodies to prevent unnecessary token usage.
    final title = notification.title.length > 200
        ? notification.title.substring(0, 200)
        : notification.title;
    final body = notification.body.length > 1200
        ? notification.body.substring(0, 1200)
        : notification.body;

    return '''
Current local context: $weekday, $isoDate $isoTime
Source app: ${notification.appName} (${notification.packageName})
Title: $title
Body: $body

Return ONLY a valid JSON object matching the required schema.''';
  }

  static String _buildVoiceTurnPrompt({
    required VoiceConversationSession session,
    required String userTranscript,
    required DateTime reference,
  }) {
    final isoDate =
        '${reference.year.toString().padLeft(4, '0')}-${reference.month.toString().padLeft(2, '0')}-${reference.day.toString().padLeft(2, '0')}';
    final isoTime =
        '${reference.hour.toString().padLeft(2, '0')}:${reference.minute.toString().padLeft(2, '0')}';

    final recentHistory = session.turns
        .skip((session.turns.length - 6).clamp(0, session.turns.length))
        .map((t) => '${t.isUser ? "User" : "Bee"}: ${t.text}')
        .join('\n');

    return '''
Current local time: $isoDate $isoTime
Active Notification Context:
- App: ${session.sourceApp}
- Sender: ${session.sender}
- Category: ${session.category.label} (${session.priority.label})
- Summary: ${session.eventSummary}
- Extracted Date: ${session.extractedDate ?? "unknown"}
- Extracted Time: ${session.extractedTime ?? "unknown"}
- Last Question Asked By Bee: ${session.lastAssistantQuestion ?? "none"}
- Pending Action: ${session.pendingAction?.type.name ?? "none"}

Recent Conversation Turns:
$recentHistory

Latest User Spoken Response:
$userTranscript

Return ONLY a valid JSON object matching the voice turn schema.''';
  }

  static const String _classificationSystemPrompt = '''
You are Bee (LifeMate AI), an intelligent mobile notification analyst.
Classify the incoming notification and return ONLY a single valid JSON object with NO markdown fences and NO extra commentary.

Allowed "category" values (choose exactly one):
- "Meetings"
- "Appointments"
- "Work"
- "University"
- "Assignment deadlines"
- "Payments and bills"
- "Travel"
- "Family and personal"
- "Urgent messages"
- "Social media"
- "General notifications"

Allowed "priority" values: "Critical", "High", "Medium", "Low".

Required JSON keys:
{
  "category": string,
  "priority": "Critical" | "High" | "Medium" | "Low",
  "short_summary": string (concise, max 120 chars),
  "extracted_date": "YYYY-MM-DD" or null,
  "extracted_time": "HH:mm" (24-hour) or null,
  "is_date_time_clear": boolean,
  "suggested_action": string,
  "suggested_reminder_title": string or null,
  "reminder_recommended": boolean,
  "voice_announcement_recommended": boolean,
  "confidence_score": number between 0.0 and 1.0
}

Strict rules:
1. Do NOT echo the full email body in the JSON output.
2. NEVER invent missing dates or times. If the date is ambiguous (e.g. "sometime next week") or missing, set extracted_date to null.
3. If a day is mentioned without a clock time (e.g. "Friday"), set extracted_date to the resolved YYYY-MM-DD date, extracted_time to null, and is_date_time_clear to false.
4. Set is_date_time_clear to true ONLY when both extracted_date and extracted_time are explicitly supported by the message.
5. Give High or Critical priority to meetings, appointments, assignment deadlines, bills, travel alerts, and urgent messages.
6. Give Low priority to casual social media likes, follows, or generic promos.
''';

  static const String _voiceConversationSystemPrompt = '''
You are Bee (LifeMate AI), a warm, concise voice assistant helping the user act on ONE specific notification.
Return ONLY a single valid JSON object with NO markdown fences and NO extra commentary.

Allowed "detected_intent" values:
- "createCalendarEvent"
- "createReminder"
- "prepareWhatsAppReply"
- "prepareGmailReply"
- "readNotificationDetails"
- "ignoreNotification"
- "clarify"
- "none"

Required JSON keys:
{
  "assistant_reply": string (natural spoken reply, 1-2 short sentences),
  "detected_intent": string,
  "user_confirmed": boolean,
  "requires_confirmation": boolean,
  "action_parameters": {
    "title": string or null,
    "date": "YYYY-MM-DD" or null,
    "time": "HH:mm" or null,
    "recipient": string or null,
    "draft_message": string or null
  },
  "follow_up_question": string or null,
  "end_conversation": boolean
}

Strict rules:
1. NEVER claim that a Google Calendar event was created externally or that a WhatsApp/Gmail message was sent — only say a draft was prepared or a local Bee reminder was scheduled after explicit confirmation.
2. NEVER execute or confirm an action unless the user clearly agreed.
3. Stay focused ONLY on the active notification context provided.
''';
}
