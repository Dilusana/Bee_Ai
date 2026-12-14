import 'dart:convert';
import 'dart:io';

import 'package:bee_assistant/models/monitored_notification.dart';
import 'package:bee_assistant/models/notification_intelligence.dart';
import 'package:bee_assistant/models/voice_conversation_session.dart';
import 'package:bee_assistant/services/claude_ai_service.dart';
import 'package:bee_assistant/services/notification_intelligence_service.dart';
import 'package:bee_assistant/services/notification_monitor_service.dart';
import 'package:bee_assistant/services/voice_announcement_policy.dart';
import 'package:bee_assistant/services/voice_service.dart';
import 'package:bee_assistant/state/app_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeVoiceService extends VoiceService {
  final List<String> spokenTexts = [];
  final List<double> spokenVolumes = [];
  final List<double> spokenRates = [];
  int stopCallCount = 0;

  bool simulateSttFailure = false;
  String? scriptedTranscript;

  bool _speaking = false;
  bool _listening = false;
  VoidCallback? _completeCallback;

  @override
  bool get isSpeaking => _speaking;

  @override
  bool get isListening => _listening;

  @override
  Future<void> init({
    double speechRate = 0.5,
    double volume = 1.0,
    VoidCallback? onComplete,
  }) async {
    _completeCallback = onComplete;
  }

  @override
  Future<void> speak(
    String text, {
    double speechRate = 0.5,
    double volume = 1.0,
  }) async {
    _speaking = true;
    spokenTexts.add(text);
    spokenRates.add(speechRate);
    spokenVolumes.add(volume);
  }

  void finishSpeaking() {
    _speaking = false;
    _completeCallback?.call();
  }

  @override
  Future<void> stop() async {
    stopCallCount++;
    _speaking = false;
  }

  @override
  Future<bool> startListening({
    required ValueChanged<String> onPartialResult,
    required ValueChanged<String> onFinalResult,
    ValueChanged<String>? onError,
    VoidCallback? onDone,
  }) async {
    await stop();
    if (simulateSttFailure) {
      onError?.call('error_speech_timeout');
      return false;
    }
    _listening = true;
    if (scriptedTranscript != null) {
      final t = scriptedTranscript!;
      scriptedTranscript = null;
      onPartialResult(t);
      _listening = false;
      onFinalResult(t);
    }
    return true;
  }

  @override
  Future<void> stopListening() async {
    _listening = false;
  }
}

class _FakeBackgroundMonitorService extends NotificationMonitorService {
  _FakeBackgroundMonitorService({
    this.pendingQueue = const [],
    this.pendingTalkToBeeId,
    this.deviceState = const DeviceAudioAndLockState(),
  });

  final List<MonitoredNotification> pendingQueue;
  String? pendingTalkToBeeId;
  DeviceAudioAndLockState deviceState;
  bool _drained = false;

  @override
  bool get isSupported => true;

  @override
  Future<bool> isPermissionGranted() async => true;

  @override
  Future<bool> isServiceConnected() async => true;

  @override
  Future<List<MonitoredNotification>> drainPendingNotifications() async {
    if (_drained) return const [];
    _drained = true;
    return pendingQueue;
  }

  @override
  Future<DeviceAudioAndLockState> getDeviceAudioAndLockState() async =>
      deviceState;

  @override
  Future<String?> consumePendingTalkToBeeNotification() async {
    final id = pendingTalkToBeeId;
    pendingTalkToBeeId = null;
    return id;
  }

  @override
  Future<void> syncBackgroundConfig({
    required bool monitoringEnabled,
    required bool aiEnabled,
    required bool ignoreLowPrioritySocial,
    required List<String> monitoredSources,
    required String claudeApiKey,
  }) async {}

  @override
  void setTalkToBeeHandler(ValueChanged<String>? onNotificationTapped) {}
}

String _claudeJson(Map<String, dynamic> payload) {
  return jsonEncode({
    'id': 'msg_phase2',
    'type': 'message',
    'role': 'assistant',
    'content': [
      {'type': 'text', 'text': jsonEncode(payload)},
    ],
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 2 Intelligent Voice Notification Agent — All 12 Scenarios', () {
    test(
      '1 & 4. High-priority WhatsApp notification announces aloud with configured rate & volume',
      () async {
        final fakeVoice = _FakeVoiceService();
        final mockHttp = MockClient((_) async {
          return http.Response(
            _claudeJson({
              'category': 'Meetings',
              'priority': 'High',
              'short_summary': 'Project meeting tomorrow at 10 AM',
              'extracted_date': '2026-12-02',
              'extracted_time': '10:00',
              'is_date_time_clear': true,
              'suggested_action': 'Remind 30 minutes before',
              'suggested_reminder_title': 'Project Meeting',
              'reminder_recommended': true,
              'voice_announcement_recommended': true,
              'confidence_score': 0.96,
            }),
            200,
          );
        });

        final controller = AppController(
          voice: fakeVoice,
          notificationMonitor: _FakeBackgroundMonitorService(),
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(
              httpClient: mockHttp,
              apiKeyOverride: 'test-key',
            ),
          ),
        );
        await controller.initialize();
        await controller.updateSettings(
          controller.settings.copyWith(ttsSpeechRate: 0.65, ttsVolume: 0.8),
        );

        final now = DateTime(2026, 12, 1, 14, 0);
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'wa_voice_1',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Manager',
            body: 'We have a project meeting tomorrow at 10 AM.',
            receivedAt: now,
          ),
          now: now,
        );

        expect(fakeVoice.spokenTexts.length, 1);
        expect(fakeVoice.spokenTexts.first, contains('Manager'));
        expect(fakeVoice.spokenTexts.first, contains('WhatsApp'));
        expect(fakeVoice.spokenRates.first, closeTo(0.65, 0.01));
        expect(fakeVoice.spokenVolumes.first, closeTo(0.8, 0.01));
        expect(controller.activeVoiceSession, isNotNull);
        expect(controller.activeVoiceSession!.notificationId, 'wa_voice_1');

        controller.dispose();
      },
    );

    test(
      '2. High-priority Gmail notification (long body + course code/year) classifies accurately & announces',
      () async {
        final fakeVoice = _FakeVoiceService();
        final mockHttp = MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          // Verify max_tokens was raised to prevent long Gmail truncation.
          expect(body['max_tokens'], greaterThanOrEqualTo(600));
          return http.Response(
            _claudeJson({
              'category': 'Assignment deadlines',
              'priority': 'High',
              'short_summary': 'CS 2045 assignment deadline is Friday at 5 PM',
              'extracted_date': '2026-12-04',
              'extracted_time': '17:00',
              'is_date_time_clear': true,
              'suggested_action': 'Remind 30 minutes before',
              'suggested_reminder_title': 'CS 2045 Assignment',
              'reminder_recommended': true,
              'voice_announcement_recommended': true,
              'confidence_score': 0.95,
            }),
            200,
          );
        });

        final controller = AppController(
          voice: fakeVoice,
          notificationMonitor: _FakeBackgroundMonitorService(),
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(
              httpClient: mockHttp,
              apiKeyOverride: 'test-key',
            ),
          ),
        );
        await controller.initialize();

        final longEmailBody =
            'Course code CS 2045 — Verify your final assignment submission deadline is Friday at 5 PM for Fall 2026. '
            '${List.filled(18, 'Please ensure all diagrams and source files are attached cleanly.').join(' ')}';

        final now = DateTime(2026, 12, 1, 15, 0);
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'gm_voice_1',
            packageName: 'com.google.android.gm',
            appName: 'Gmail',
            source: MonitoredAppSource.gmail,
            title: 'University LMS',
            body: longEmailBody,
            receivedAt: now,
          ),
          now: now,
        );

        final intel = controller.monitoredNotifications.first.intelligence!;
        expect(intel.processingStatus, AiProcessingStatus.completed);
        expect(
          intel.category,
          NotificationIntelligenceCategory.assignmentDeadlines,
        );
        expect(intel.priority, NotificationPriority.high);
        expect(fakeVoice.spokenTexts.length, 1);
        expect(fakeVoice.spokenTexts.first, contains('Gmail'));

        controller.dispose();
      },
    );

    test(
      '3. Low-priority Instagram notification is NEVER spoken aloud',
      () async {
        final fakeVoice = _FakeVoiceService();
        final controller = AppController(
          voice: fakeVoice,
          notificationMonitor: _FakeBackgroundMonitorService(),
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(apiKeyOverride: ''),
          ),
        );
        await controller.initialize();

        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'ig_low_1',
            packageName: 'com.instagram.android',
            appName: 'Instagram',
            source: MonitoredAppSource.instagram,
            title: 'Instagram',
            body: 'Someone liked your photo.',
            receivedAt: DateTime(2026, 12, 1, 15, 10),
          ),
        );

        expect(fakeVoice.spokenTexts, isEmpty);
        expect(controller.activeVoiceSession, isNull);

        controller.dispose();
      },
    );

    test(
      '5. Background notification with "Talk to Bee" tap opens contextual voice session without auto-bursting',
      () async {
        final fakeVoice = _FakeVoiceService();
        final bgNotif = MonitoredNotification.fromNativeMap({
          'id': 'bg_talk_1',
          'packageName': 'com.whatsapp',
          'appName': 'WhatsApp',
          'title': 'Manager',
          'body': 'Project meeting tomorrow at 10 AM.',
          'postTime': DateTime(2026, 12, 1, 13, 0).millisecondsSinceEpoch,
          'intelligence': {
            'category': 'Meetings',
            'priority': 'high',
            'shortSummary': 'Project meeting tomorrow at 10 AM',
            'originalText': 'Manager: Project meeting tomorrow at 10 AM.',
            'extractedDate': '2026-12-02',
            'extractedTime': '10:00',
            'isDateTimeClear': true,
            'suggestedAction': 'Remind 30m before',
            'suggestedReminderTitle': 'Project Meeting',
            'reminderRecommended': true,
            'voiceAnnouncementRecommended': true,
            'confidenceScore': 0.95,
            'processingStatus': 'completed',
          },
        });

        final fakeMonitor = _FakeBackgroundMonitorService(
          pendingQueue: [bgNotif],
          pendingTalkToBeeId: 'bg_talk_1',
        );

        final controller = AppController(
          voice: fakeVoice,
          notificationMonitor: fakeMonitor,
        );
        await controller.initialize();

        expect(controller.selectedTabIndex, 0);
        expect(controller.activeVoiceSession, isNotNull);
        expect(controller.activeVoiceSession!.notificationId, 'bg_talk_1');
        expect(fakeVoice.spokenTexts.length, 1);
        expect(fakeVoice.spokenTexts.first, contains('Manager'));

        controller.dispose();
      },
    );

    test(
      '6. Locked phone uses Lock-Screen Privacy Mode (masks private details unless opted in)',
      () async {
        final fakeVoice = _FakeVoiceService();
        final lockedMonitor = _FakeBackgroundMonitorService(
          deviceState: const DeviceAudioAndLockState(isDeviceLocked: true),
        );

        final controller = AppController(
          voice: fakeVoice,
          notificationMonitor: lockedMonitor,
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(apiKeyOverride: ''),
          ),
        );
        await controller.initialize();

        final now = DateTime(2026, 12, 1, 16, 0);
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'wa_locked_1',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Dr. Patel',
            body: 'Urgent medical appointment tomorrow at 10 AM.',
            receivedAt: now,
          ),
          now: now,
        );

        expect(fakeVoice.spokenTexts.length, 1);
        // Must NOT leak private sender or body while locked!
        expect(fakeVoice.spokenTexts.first, isNot(contains('Dr. Patel')));
        expect(fakeVoice.spokenTexts.first, isNot(contains('medical')));
        expect(fakeVoice.spokenTexts.first, contains('Unlock your phone'));

        controller.dispose();
      },
    );

    test(
      '7. Two-way microphone conversation maintains context across turns & prepares drafts honestly',
      () async {
        final fakeVoice = _FakeVoiceService();
        var turnNum = 0;
        final mockHttp = MockClient((request) async {
          turnNum++;
          if (turnNum == 1) {
            // Turn 1: User says "Yes, please." -> calendar event draft + follow-up question
            return http.Response(
              _claudeJson({
                'assistant_reply':
                    'I prepared the calendar event draft for tomorrow at 10 AM. Would you also like me to prepare a confirmation message?',
                'detected_intent': 'createCalendarEvent',
                'user_confirmed': true,
                'requires_confirmation': false,
                'action_parameters': {
                  'title': 'Project Meeting',
                  'date': '2026-12-02',
                  'time': '10:00',
                },
                'follow_up_question':
                    'Would you also like me to prepare a confirmation message?',
                'end_conversation': false,
              }),
              200,
            );
          }
          // Turn 2: User says "Yes. Tell him I'll attend." -> WhatsApp reply draft
          return http.Response(
            _claudeJson({
              'assistant_reply':
                  'I prepared a WhatsApp reply draft to Manager: "I\'ll attend." Nothing has been sent yet.',
              'detected_intent': 'prepareWhatsAppReply',
              'user_confirmed': true,
              'requires_confirmation': false,
              'action_parameters': {
                'recipient': 'Manager',
                'draft_message': "I'll attend.",
              },
              'follow_up_question': null,
              'end_conversation': false,
            }),
            200,
          );
        });

        final controller = AppController(
          voice: fakeVoice,
          notificationMonitor: _FakeBackgroundMonitorService(),
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(
              httpClient: mockHttp,
              apiKeyOverride: 'test-key',
            ),
          ),
        );
        await controller.initialize();

        final now = DateTime(2026, 12, 1, 14, 0);
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'wa_conv_1',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Manager',
            body: 'Project meeting tomorrow at 10 AM.',
            receivedAt: now,
            intelligence: const NotificationIntelligence(
              category: NotificationIntelligenceCategory.meetings,
              priority: NotificationPriority.high,
              shortSummary: 'Project meeting tomorrow at 10 AM',
              originalText: 'Manager: Project meeting tomorrow at 10 AM.',
              extractedDate: '2026-12-02',
              extractedTime: '10:00',
              isDateTimeClear: true,
              reminderRecommended: true,
              processingStatus: AiProcessingStatus.completed,
            ),
          ),
          now: now,
        );

        // User taps mic and responds "Yes, please."
        fakeVoice.scriptedTranscript = 'Yes, please.';
        await controller.startMicrophoneListening();
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(controller.activeVoiceSession, isNotNull);
        expect(controller.activeVoiceSession!.approvedActions.length, 1);
        expect(
          controller.activeVoiceSession!.approvedActions.first.type,
          VoiceActionType.createCalendarEvent,
        );
        expect(
          controller.activeVoiceSession!.approvedActions.first.status,
          VoiceActionStatus.draftPrepared,
        );

        // User taps mic again and says "Yes. Tell him I'll attend."
        fakeVoice.scriptedTranscript = "Yes. Tell him I'll attend.";
        await controller.startMicrophoneListening();
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(controller.activeVoiceSession!.approvedActions.length, 2);
        final replyAction = controller.activeVoiceSession!.approvedActions.last;
        expect(replyAction.type, VoiceActionType.prepareWhatsAppReply);
        expect(replyAction.draftMessage, "I'll attend.");
        expect(replyAction.status, VoiceActionStatus.draftPrepared);

        controller.dispose();
      },
    );

    test(
      '8. User interrupts Bee while speaking -> TTS stops immediately',
      () async {
        final fakeVoice = _FakeVoiceService();
        final controller = AppController(
          voice: fakeVoice,
          notificationMonitor: _FakeBackgroundMonitorService(),
        );
        await controller.initialize();

        await controller.toggleSpeakMessage(controller.messages.last);
        expect(controller.isSpeaking, isTrue);

        controller.toggleInterruptListening();
        expect(controller.isSpeaking, isFalse);
        expect(fakeVoice.stopCallCount, greaterThanOrEqualTo(1));
        expect(controller.listeningState, AssistantListeningState.paused);

        controller.dispose();
      },
    );

    test(
      '9. Speech recognition failure handled gracefully with user feedback',
      () async {
        final fakeVoice = _FakeVoiceService()..simulateSttFailure = true;
        final controller = AppController(
          voice: fakeVoice,
          notificationMonitor: _FakeBackgroundMonitorService(),
        );
        await controller.initialize();

        final started = await controller.startMicrophoneListening();
        expect(started, isFalse);
        expect(controller.isMicListening, isFalse);
        expect(controller.voiceErrorMessage, isNotNull);
        expect(controller.voiceErrorMessage, contains('error_speech_timeout'));

        controller.dispose();
      },
    );

    test(
      '10. Internet unavailable falls back to offline voice understanding and creates local reminder on confirmation',
      () async {
        final fakeVoice = _FakeVoiceService();
        final offlineHttp = MockClient((_) async {
          throw const SocketException('No internet');
        });

        final controller = AppController(
          voice: fakeVoice,
          notificationMonitor: _FakeBackgroundMonitorService(),
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(
              httpClient: offlineHttp,
              apiKeyOverride: 'test-key',
            ),
          ),
        );
        await controller.initialize();

        final now = DateTime(2026, 12, 1, 14, 0);
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'wa_offline_voice',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Team',
            body: 'We have a project meeting tomorrow at 10 AM.',
            receivedAt: now,
          ),
          now: now,
        );

        await controller.handleVoiceUserResponse('Yes, please.', now: now);

        expect(
          controller.reminders.any((r) => r.title == 'Project Meeting'),
          isTrue,
        );
        expect(fakeVoice.spokenTexts.last, contains('local reminder'));

        controller.dispose();
      },
    );

    test(
      '11. Duplicate notification announcements are prevented',
      () async {
        final fakeVoice = _FakeVoiceService();
        final controller = AppController(
          voice: fakeVoice,
          notificationMonitor: _FakeBackgroundMonitorService(),
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(apiKeyOverride: ''),
          ),
        );
        await controller.initialize();

        final t1 = DateTime(2026, 12, 1, 14, 0, 0);
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'dup_voice_1',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Manager',
            body: 'Project meeting tomorrow at 10 AM.',
            receivedAt: t1,
          ),
          now: t1,
        );

        // Even 2 minutes later (outside the 15s ingest dedupe window), same
        // notification content must NOT be re-announced aloud!
        final t2 = t1.add(const Duration(minutes: 2));
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'dup_voice_2',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Manager',
            body: 'Project meeting tomorrow at 10 AM.',
            receivedAt: t2,
          ),
          now: t2,
        );

        expect(fakeVoice.spokenTexts.length, 1);
        expect(
          controller.lastAnnouncementSkipReason,
          contains('Duplicate'),
        );

        controller.dispose();
      },
    );

    test(
      '12. Quiet hours (overnight 22:00-07:00) and Silent/DND suppress automatic announcements',
      () async {
        final fakeVoice = _FakeVoiceService();
        final controller = AppController(
          voice: fakeVoice,
          notificationMonitor: _FakeBackgroundMonitorService(),
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(apiKeyOverride: ''),
          ),
        );
        await controller.initialize();

        await controller.updateSettings(
          controller.settings.copyWith(
            quietHoursEnabled: true,
            quietHoursStartMinutes: 22 * 60,
            quietHoursEndMinutes: 7 * 60,
          ),
        );

        // 23:30 is inside overnight quiet hours -> suppressed!
        final lateNight = DateTime(2026, 12, 1, 23, 30);
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'quiet_1',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Manager',
            body: 'Project meeting tomorrow at 10 AM.',
            receivedAt: lateNight,
          ),
          now: lateNight,
        );

        expect(fakeVoice.spokenTexts, isEmpty);
        expect(controller.lastAnnouncementSkipReason, contains('quiet hours'));

        // Turn off quiet hours, enable Silent/DND -> suppressed!
        await controller.updateSettings(
          controller.settings.copyWith(quietHoursEnabled: false),
        );
        final daytime = DateTime(2026, 12, 2, 11, 0);
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'dnd_1',
            packageName: 'com.google.android.gm',
            appName: 'Gmail',
            source: MonitoredAppSource.gmail,
            title: 'University',
            body: 'Assignment deadline tomorrow at 4 PM.',
            receivedAt: daytime,
          ),
          deviceStateOverride: const DeviceAudioAndLockState(
            isDoNotDisturbActive: true,
          ),
          now: daytime,
        );

        expect(fakeVoice.spokenTexts, isEmpty);
        expect(
          controller.lastAnnouncementSkipReason,
          contains('Do Not Disturb'),
        );

        controller.dispose();
      },
    );

    test(
      'Session context isolates different notifications so Bee never confuses them',
      () async {
        final fakeVoice = _FakeVoiceService();
        final controller = AppController(
          voice: fakeVoice,
          notificationMonitor: _FakeBackgroundMonitorService(),
        );
        await controller.initialize();

        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'iso_1',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Alice',
            body: 'Project meeting tomorrow at 10 AM.',
            receivedAt: DateTime(2026, 12, 1, 10, 0),
          ),
          allowVoiceAnnouncement: false,
        );
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'iso_2',
            packageName: 'com.google.android.gm',
            appName: 'Gmail',
            source: MonitoredAppSource.gmail,
            title: 'Professor',
            body: 'Assignment deadline Friday.',
            receivedAt: DateTime(2026, 12, 1, 10, 5),
          ),
          allowVoiceAnnouncement: false,
        );

        await controller.startVoiceConversationForNotification(
          'iso_1',
          autoSpeak: false,
        );
        expect(controller.activeVoiceSession!.sender, 'Alice');

        // Switching to notification 2 cleanly replaces session context
        await controller.startVoiceConversationForNotification(
          'iso_2',
          autoSpeak: false,
        );
        expect(controller.activeVoiceSession!.notificationId, 'iso_2');
        expect(controller.activeVoiceSession!.sender, 'Professor');
        expect(controller.activeVoiceSession!.sourceApp, 'Gmail');
        expect(controller.activeVoiceSession!.turns.length, 1);

        controller.dispose();
      },
    );
  });
}
