import 'dart:convert';
import 'dart:io';

import 'package:bee_assistant/app/bee_app.dart';
import 'package:bee_assistant/models/monitored_notification.dart';
import 'package:bee_assistant/models/notification_intelligence.dart';
import 'package:bee_assistant/services/claude_ai_service.dart';
import 'package:bee_assistant/services/notification_intelligence_service.dart';
import 'package:bee_assistant/services/notification_monitor_service.dart';
import 'package:bee_assistant/services/storage_service.dart';
import 'package:bee_assistant/state/app_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeMonitorService extends NotificationMonitorService {
  _FakeMonitorService({this.pendingQueue = const []});

  final List<MonitoredNotification> pendingQueue;
  bool drained = false;

  @override
  bool get isSupported => true;

  @override
  Future<bool> isPermissionGranted() async => true;

  @override
  Future<bool> isServiceConnected() async => true;

  @override
  Future<List<MonitoredNotification>> drainPendingNotifications() async {
    if (drained) return const [];
    drained = true;
    return pendingQueue;
  }

  @override
  Future<void> syncBackgroundConfig({
    required bool monitoringEnabled,
    required bool aiEnabled,
    required bool ignoreLowPrioritySocial,
    required List<String> monitoredSources,
    required String claudeApiKey,
  }) async {}
}

String _claudeEnvelope(Map<String, dynamic> payload) {
  return jsonEncode({
    'id': 'msg_test',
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
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 1 AI Notification Intelligence — 10 Required Scenarios', () {
    test(
      '1 & 10. WhatsApp meeting classified as Meetings/High, suggests 9:30 AM reminder, confirms & blocks duplicates',
      () async {
        var apiCalls = 0;
        final mockHttp = MockClient((request) async {
          apiCalls++;
          expect(request.headers['x-api-key'], 'test-key-not-hardcoded');
          return http.Response(
            _claudeEnvelope({
              'category': 'Meetings',
              'priority': 'High',
              'short_summary': 'Project meeting tomorrow at 10 AM',
              'original_text': 'We have a project meeting tomorrow at 10 AM.',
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

        final claude = ClaudeAiService(
          httpClient: mockHttp,
          apiKeyOverride: 'test-key-not-hardcoded',
        );
        final controller = AppController(
          intelligenceService: NotificationIntelligenceService(
            claudeService: claude,
          ),
        );
        await controller.initialize();

        final now = DateTime(2026, 12, 1, 9, 0);
        final accepted = await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'wa_meeting_1',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Project Group',
            body: 'We have a project meeting tomorrow at 10 AM.',
            receivedAt: now,
          ),
          now: now,
        );

        expect(accepted, isTrue);
        expect(apiCalls, 1);

        final stored = controller.monitoredNotifications.first;
        final intel = stored.intelligence!;
        expect(intel.category, NotificationIntelligenceCategory.meetings);
        expect(intel.priority, NotificationPriority.high);
        expect(intel.extractedDate, '2026-12-02');
        expect(intel.extractedTime, '10:00');
        expect(intel.isDateTimeClear, isTrue);
        expect(intel.reminderRecommended, isTrue);
        expect(intel.voiceAnnouncementRecommended, isTrue);
        expect(intel.confidenceScore, closeTo(0.96, 0.01));
        expect(intel.processingStatus, AiProcessingStatus.completed);
        expect(
          intel.reminderStatus,
          ReminderSuggestionStatus.pendingConfirmation,
        );
        expect(intel.suggestedReminderAt, DateTime(2026, 12, 2, 9, 30));
        expect(intel.confirmationPrompt, contains('30 minutes before'));

        // User has NOT confirmed yet -> reminder must not be auto-created.
        expect(
          controller.reminders.any((r) => r.title == 'Project Meeting'),
          isFalse,
        );

        // Scenario 10: User confirms reminder -> created at 9:30 AM!
        final created = await controller.confirmNotificationReminder(
          'wa_meeting_1',
        );
        expect(created, isNotNull);
        expect(created!.title, 'Project Meeting');
        expect(created.scheduledAt, DateTime(2026, 12, 2, 9, 30));
        expect(
          controller.monitoredNotifications.first.intelligence!.reminderStatus,
          ReminderSuggestionStatus.confirmed,
        );
        expect(
          controller
              .monitoredNotifications
              .first
              .intelligence!
              .createdReminderId,
          created.id,
        );

        // Confirming again or receiving another matching alert prevents duplicate reminder!
        final duplicateAttempt = await controller.confirmNotificationReminder(
          'wa_meeting_1',
        );
        expect(duplicateAttempt, isNull);
        expect(
          controller.reminders.where((r) => r.title == 'Project Meeting').length,
          1,
        );

        controller.dispose();
      },
    );

    test(
      '2. Gmail assignment deadline with missing time asks user instead of guessing',
      () async {
        final mockHttp = MockClient((_) async {
          return http.Response(
            _claudeEnvelope({
              'category': 'Assignment deadlines',
              'priority': 'High',
              'short_summary': 'Assignment submission deadline is Friday',
              'original_text': 'Your assignment submission deadline is Friday.',
              'extracted_date': '2026-12-04',
              'extracted_time': null,
              'is_date_time_clear': false,
              'suggested_action': 'Ask user for reminder time',
              'suggested_reminder_title': 'Assignment Submission',
              'reminder_recommended': true,
              'voice_announcement_recommended': true,
              'confidence_score': 0.93,
            }),
            200,
          );
        });

        final controller = AppController(
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(
              httpClient: mockHttp,
              apiKeyOverride: 'test-key',
            ),
          ),
        );
        await controller.initialize();

        final now = DateTime(2026, 12, 1, 9, 0);
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'gm_deadline_1',
            packageName: 'com.google.android.gm',
            appName: 'Gmail',
            source: MonitoredAppSource.gmail,
            title: 'University LMS',
            body: 'Your assignment submission deadline is Friday.',
            receivedAt: now,
          ),
          now: now,
        );

        final intel = controller.monitoredNotifications.first.intelligence!;
        expect(
          intel.category,
          NotificationIntelligenceCategory.assignmentDeadlines,
        );
        expect(intel.priority, NotificationPriority.high);
        expect(intel.extractedDate, '2026-12-04');
        expect(intel.extractedTime, isNull);
        expect(intel.isDateTimeClear, isFalse);
        expect(
          intel.reminderStatus,
          ReminderSuggestionStatus.needsClarification,
        );
        expect(intel.suggestedReminderAt, isNull);

        controller.dispose();
      },
    );

    test(
      '3. Instagram low-priority like notification is filtered locally without calling Claude',
      () async {
        var apiCalls = 0;
        final mockHttp = MockClient((_) async {
          apiCalls++;
          return http.Response('{}', 500);
        });

        final controller = AppController(
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(
              httpClient: mockHttp,
              apiKeyOverride: 'test-key',
            ),
          ),
        );
        await controller.initialize();

        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'ig_like_1',
            packageName: 'com.instagram.android',
            appName: 'Instagram',
            source: MonitoredAppSource.instagram,
            title: 'Instagram',
            body: 'Someone liked your photo.',
            receivedAt: DateTime(2026, 12, 1, 10, 0),
          ),
        );

        expect(apiCalls, 0);
        final intel = controller.monitoredNotifications.first.intelligence!;
        expect(intel.category, NotificationIntelligenceCategory.socialMedia);
        expect(intel.priority, NotificationPriority.low);
        expect(intel.processingStatus, AiProcessingStatus.skippedFiltered);
        expect(intel.reminderRecommended, isFalse);

        controller.dispose();
      },
    );

    test(
      '4. Ambiguous date notification never invents a date or time',
      () async {
        final controller = AppController(
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(apiKeyOverride: ''),
          ),
        );
        await controller.initialize();

        final now = DateTime(2026, 12, 1, 11, 0);
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'wa_ambiguous_1',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Sarah',
            body: 'Let us have a quick meeting sometime next week.',
            receivedAt: now,
          ),
          now: now,
        );

        final intel = controller.monitoredNotifications.first.intelligence!;
        expect(intel.extractedDate, isNull);
        expect(intel.extractedTime, isNull);
        expect(intel.isDateTimeClear, isFalse);
        expect(
          intel.reminderStatus,
          ReminderSuggestionStatus.needsClarification,
        );

        controller.dispose();
      },
    );

    test(
      '5. Duplicate notifications within window are ignored without extra AI calls',
      () async {
        var apiCalls = 0;
        final mockHttp = MockClient((_) async {
          apiCalls++;
          return http.Response(
            _claudeEnvelope({
              'category': 'Work',
              'priority': 'Medium',
              'short_summary': 'Sprint board updated',
              'original_text': 'Sprint board updated',
              'extracted_date': null,
              'extracted_time': null,
              'is_date_time_clear': false,
              'suggested_action': 'Review when free',
              'reminder_recommended': false,
              'voice_announcement_recommended': false,
              'confidence_score': 0.88,
            }),
            200,
          );
        });

        final controller = AppController(
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(
              httpClient: mockHttp,
              apiKeyOverride: 'test-key',
            ),
          ),
        );
        await controller.initialize();

        final t0 = DateTime(2026, 12, 1, 12, 0, 0);
        final first = await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'dup_1',
            packageName: 'com.google.android.gm',
            appName: 'Gmail',
            source: MonitoredAppSource.gmail,
            title: 'Jira',
            body: 'Sprint board updated',
            receivedAt: t0,
          ),
        );
        // Same content arriving 4 seconds later with a different Android key
        final second = await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'dup_2',
            packageName: 'com.google.android.gm',
            appName: 'Gmail',
            source: MonitoredAppSource.gmail,
            title: 'Jira',
            body: 'Sprint board updated',
            receivedAt: t0.add(const Duration(seconds: 4)),
          ),
        );

        expect(first, isTrue);
        expect(second, isFalse);
        expect(apiCalls, 1);
        expect(controller.monitoredNotifications.length, 1);

        controller.dispose();
      },
    );

    test(
      '6 & 7. Pre-analysed background notifications (closed app / locked phone) drain cleanly without re-calling Claude',
      () async {
        var apiCalls = 0;
        final mockHttp = MockClient((_) async {
          apiCalls++;
          return http.Response('{}', 500);
        });

        final bgItem = MonitoredNotification.fromNativeMap({
          'id': 'bg_wa_1',
          'packageName': 'com.whatsapp',
          'appName': 'WhatsApp',
          'title': 'Dr. Lee',
          'body': 'Project meeting tomorrow at 10 AM',
          'postTime': DateTime(2026, 12, 1, 8, 30).millisecondsSinceEpoch,
          'intelligence': {
            'category': 'Meetings',
            'priority': 'high',
            'shortSummary': 'Project meeting tomorrow at 10 AM',
            'originalText': 'Dr. Lee: Project meeting tomorrow at 10 AM',
            'extractedDate': '2026-12-02',
            'extractedTime': '10:00',
            'isDateTimeClear': true,
            'suggestedAction': 'Remind 30m before',
            'suggestedReminderTitle': 'Project Meeting',
            'reminderRecommended': true,
            'voiceAnnouncementRecommended': true,
            'confidenceScore': 0.94,
            'processingStatus': 'completed',
            'reminderStatus': 'none',
          },
        });

        final controller = AppController(
          notificationMonitor: _FakeMonitorService(pendingQueue: [bgItem]),
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(
              httpClient: mockHttp,
              apiKeyOverride: 'test-key',
            ),
          ),
        );
        await controller.initialize();

        expect(apiCalls, 0);
        expect(controller.monitoredNotifications.length, 1);
        final intel = controller.monitoredNotifications.first.intelligence!;
        expect(intel.processingStatus, AiProcessingStatus.completed);
        expect(
          intel.reminderStatus,
          ReminderSuggestionStatus.pendingConfirmation,
        );
        expect(intel.suggestedReminderAt, DateTime(2026, 12, 2, 9, 30));

        controller.dispose();
      },
    );

    test(
      '8. Claude API HTTP 500 / malformed JSON fails gracefully without crashing',
      () async {
        final mockHttp = MockClient((_) async {
          return http.Response('Internal Server Error', 500);
        });

        final controller = AppController(
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(
              httpClient: mockHttp,
              apiKeyOverride: 'test-key',
            ),
          ),
        );
        await controller.initialize();

        final now = DateTime(2026, 12, 1, 13, 0);
        final accepted = await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'err_1',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Boss',
            body: 'Urgent client meeting tomorrow at 10 AM',
            receivedAt: now,
          ),
          now: now,
        );

        expect(accepted, isTrue);
        final intel = controller.monitoredNotifications.first.intelligence!;
        expect(intel.processingStatus, AiProcessingStatus.failed);
        expect(intel.errorMessage, contains('HTTP 500'));
        // Fallback still catches urgency safely!
        expect(intel.priority.isImportant, isTrue);

        controller.dispose();
      },
    );

    test(
      '9. Internet unavailable (SocketException) falls back cleanly and preserves notification',
      () async {
        final mockHttp = MockClient((_) async {
          throw const SocketException('No route to host');
        });

        final controller = AppController(
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(
              httpClient: mockHttp,
              apiKeyOverride: 'test-key',
            ),
          ),
        );
        await controller.initialize();

        final now = DateTime(2026, 12, 1, 14, 0);
        final accepted = await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'offline_1',
            packageName: 'com.google.android.gm',
            appName: 'Gmail',
            source: MonitoredAppSource.gmail,
            title: 'Exam Office',
            body: 'Final assignment deadline tomorrow at 5 PM',
            receivedAt: now,
          ),
          now: now,
        );

        expect(accepted, isTrue);
        final intel = controller.monitoredNotifications.first.intelligence!;
        expect(intel.processingStatus, AiProcessingStatus.fallback);
        expect(
          intel.category,
          NotificationIntelligenceCategory.assignmentDeadlines,
        );
        expect(intel.priority, NotificationPriority.high);

        controller.dispose();
      },
    );

    test(
      'Privacy shield blocks OTPs and sensitive financial alerts from being sent to Claude',
      () async {
        var apiCalls = 0;
        final mockHttp = MockClient((_) async {
          apiCalls++;
          return http.Response('{}', 200);
        });

        final controller = AppController(
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(
              httpClient: mockHttp,
              apiKeyOverride: 'test-key',
            ),
          ),
        );
        await controller.initialize();

        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'otp_1',
            packageName: 'com.google.android.gm',
            appName: 'Gmail',
            source: MonitoredAppSource.gmail,
            title: 'Bank Security',
            body: 'Your OTP verification code is 849201. Do not share.',
            receivedAt: DateTime(2026, 12, 1, 15, 0),
          ),
        );

        expect(apiCalls, 0);
        final intel = controller.monitoredNotifications.first.intelligence!;
        expect(intel.processingStatus, AiProcessingStatus.skippedSensitive);

        controller.dispose();
      },
    );

    test(
      'StorageService persists AI metadata and preserves the 100-item history cap',
      () async {
        final storage = StorageService();
        final baseTime = DateTime(2026, 12, 1, 8, 0);
        final items = List.generate(115, (i) {
          return MonitoredNotification(
            id: 'n_$i',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Sender $i',
            body: 'Message $i',
            receivedAt: baseTime.add(Duration(minutes: i)),
            intelligence: NotificationIntelligence(
              category: NotificationIntelligenceCategory.meetings,
              priority: NotificationPriority.high,
              shortSummary: 'Summary $i',
              originalText: 'Message $i',
              extractedDate: '2026-12-02',
              extractedTime: '10:00',
              isDateTimeClear: true,
              suggestedAction: 'Remind 30m before',
              reminderRecommended: true,
              processingStatus: AiProcessingStatus.completed,
              reminderStatus: ReminderSuggestionStatus.pendingConfirmation,
            ),
          );
        });

        await storage.saveMonitoredNotifications(items);
        final loaded = await storage.loadMonitoredNotifications();
        expect(loaded, isNotNull);
        expect(loaded!.length, 100);
        expect(loaded.first.intelligence!.priority, NotificationPriority.high);
        expect(
          loaded.first.intelligence!.category,
          NotificationIntelligenceCategory.meetings,
        );
        expect(loaded.first.intelligence!.extractedTime, '10:00');
      },
    );

    testWidgets(
      'Live Notification Feed displays priority, category, and Confirm Reminder creates a real reminder',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = AppController(
          intelligenceService: NotificationIntelligenceService(
            claudeService: ClaudeAiService(apiKeyOverride: ''),
          ),
        );
        await tester.pumpWidget(BeeApp(controller: controller));
        await tester.pump(const Duration(milliseconds: 200));

        final now = DateTime(2026, 12, 1, 9, 0);
        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'ui_wa_1',
            packageName: 'com.whatsapp',
            appName: 'WhatsApp',
            source: MonitoredAppSource.whatsapp,
            title: 'Team Chat',
            body: 'We have a project meeting tomorrow at 10 AM.',
            receivedAt: now,
          ),
          now: now,
        );
        await tester.pump(const Duration(milliseconds: 200));

        // Open Live Notification Feed via Settings (preserving existing navigation)
        await tester.tap(find.text('Settings'));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.ensureVisible(find.text('Live Notification Feed'));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.text('Live Notification Feed'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('High'), findsOneWidget);
        expect(find.text('Meetings'), findsOneWidget);
        expect(find.text('Confirm Reminder'), findsOneWidget);

        await tester.tap(find.text('Confirm Reminder'));
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Reminder scheduled'), findsOneWidget);
        expect(
          controller.reminders.any((r) => r.title == 'Project Meeting'),
          isTrue,
        );
        expect(tester.takeException(), isNull);

        controller.dispose();
      },
    );
  });
}
