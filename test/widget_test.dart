import 'package:bee_assistant/app/bee_app.dart';
import 'package:bee_assistant/core/utils/command_parser.dart';
import 'package:bee_assistant/models/monitored_notification.dart';
import 'package:bee_assistant/state/app_controller.dart';
import 'package:bee_assistant/state/seed_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  group('CommandParser unit tests', () {
    test('parses "Schedule workout at 6 PM" into a fitness reminder', () {
      final now = DateTime(2026, 11, 30, 14, 0);
      final result = CommandParser.process(
        rawInput: 'Schedule workout at 6 PM',
        existingReminders: SeedData.initialReminders(now: now),
        defaultSnoozeMinutes: 15,
        nextNotificationId: 200,
        now: now,
      );

      expect(result.createdReminder, isNotNull);
      expect(result.createdReminder!.title, 'Workout');
      expect(result.createdReminder!.scheduledAt.hour, 18);
      expect(result.createdReminder!.scheduledAt.minute, 0);
      expect(result.replyText, contains('Workout'));
    });

    test('parses snooze command for next reminder', () {
      final now = DateTime(2026, 11, 30, 18, 42);
      final result = CommandParser.process(
        rawInput: 'Snooze 15m',
        existingReminders: SeedData.initialReminders(now: now),
        defaultSnoozeMinutes: 15,
        nextNotificationId: 200,
        now: now,
      );

      expect(result.snoozeTargetId, SeedData.studyReminderId);
      expect(result.snoozeMinutes, 15);
    });
  });

  group('BeeApp UI and interactive flow tests', () {
    testWidgets('renders reference Assistant layout cleanly on tall phone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = AppController();
      await tester.pumpWidget(BeeApp(controller: controller));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Bee'), findsOneWidget);
      expect(find.text('Bee is Listening......'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(find.text('18:42'), findsOneWidget);
      expect(
        find.text('What reminders do I have scheduled for this evening?'),
        findsOneWidget,
      );
      expect(find.text('LifeMate Companion'), findsOneWidget);
      expect(find.text('Drafted 12 Flashcards'), findsOneWidget);
      expect(find.text('Topics: Decorators & Generators'), findsOneWidget);
      expect(find.text('Snooze 15m'), findsOneWidget);
      expect(find.text('Review Slides'), findsOneWidget);
      expect(find.text('Interrupt'), findsOneWidget);
      expect(find.text('New Topic'), findsOneWidget);
      expect(find.text('Schedule workout at 6 PM'), findsOneWidget);
      expect(find.text('Assistant'), findsOneWidget);
      expect(find.text('Reminders'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      controller.dispose();
    });

    testWidgets('renders without overflow on compact Android viewport', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = AppController();
      await tester.pumpWidget(BeeApp(controller: controller));
      await tester.pump(const Duration(milliseconds: 200));

      expect(tester.takeException(), isNull);
      expect(find.text('Bee'), findsOneWidget);

      controller.dispose();
    });

    testWidgets('notifications sheet scrolls on a compact viewport', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = AppController();
      await tester.pumpWidget(BeeApp(controller: controller));
      await tester.tap(find.byIcon(Icons.notifications_none_rounded));
      await tester.pump(const Duration(milliseconds: 500));

      expect(tester.takeException(), isNull);

      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 500));
      controller.dispose();
    });

    testWidgets(
      'Interrupt toggles pause state, Review Slides opens deck, and tabs switch',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = AppController();
        await tester.pumpWidget(BeeApp(controller: controller));
        await tester.pump(const Duration(milliseconds: 200));

        // 1. Interrupt toggles listening -> paused
        await tester.ensureVisible(find.text('Interrupt'));
        await tester.tap(find.text('Interrupt'));
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Bee is Paused'), findsOneWidget);
        expect(find.text('Resume'), findsOneWidget);

        // 2. Quick suggestion pill schedules a workout reminder
        await tester.tap(find.text('Schedule workout at 6 PM'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
        expect(controller.reminders.any((r) => r.title == 'Workout'), isTrue);

        // 3. Switch to Reminders tab and verify Workout appears
        await tester.tap(find.text('Reminders'));
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Workout'), findsOneWidget);
        expect(find.text('Python Study Session'), findsOneWidget);

        // 4. Switch to Settings tab
        await tester.tap(find.text('Settings'));
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Scheduled Reminder Alerts'), findsOneWidget);

        // 5. Switch back to Assistant and open Flashcards
        await tester.tap(find.text('Assistant'));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.ensureVisible(find.text('Review Slides'));
        await tester.tap(find.text('Review Slides'));
        await tester.pumpAndSettle();

        expect(find.text('Python Study Deck'), findsOneWidget);
        expect(find.text('Card 1 of 12'), findsOneWidget);

        controller.dispose();
      },
    );

    test(
      'identifies source apps and filters monitored notifications',
      () async {
        expect(
          MonitoredAppSource.fromPackageName('com.google.android.gm'),
          MonitoredAppSource.gmail,
        );
        expect(
          MonitoredAppSource.fromPackageName('com.whatsapp'),
          MonitoredAppSource.whatsapp,
        );
        expect(
          MonitoredAppSource.fromPackageName('com.instagram.android'),
          MonitoredAppSource.instagram,
        );
        expect(
          MonitoredAppSource.fromPackageName('com.facebook.orca'),
          MonitoredAppSource.facebook,
        );
        expect(
          MonitoredAppSource.fromPackageName('com.example.unknown'),
          MonitoredAppSource.other,
        );

        final controller = AppController();
        await controller.initialize();

        final whatsappAlert = MonitoredNotification.fromNativeMap({
          'id': 'wa_1',
          'packageName': 'com.whatsapp',
          'appName': 'WhatsApp',
          'title': 'Alex',
          'body': 'Are we still on for 7 PM?',
          'postTime': DateTime(2026, 11, 30, 19, 10).millisecondsSinceEpoch,
        });

        final unknownAlert = MonitoredNotification.fromNativeMap({
          'id': 'other_1',
          'packageName': 'com.example.game',
          'appName': 'Game',
          'title': 'Daily bonus',
          'body': 'Claim coins',
          'postTime': DateTime(2026, 11, 30, 19, 11).millisecondsSinceEpoch,
        });

        // WhatsApp is monitored by default; Other is filtered out by default.
        expect(
          await controller.handleIncomingNotification(whatsappAlert),
          isTrue,
        );
        expect(
          await controller.handleIncomingNotification(unknownAlert),
          isFalse,
        );
        // Duplicate is ignored.
        expect(
          await controller.handleIncomingNotification(whatsappAlert),
          isFalse,
        );
        expect(controller.monitoredNotifications.length, 1);
        expect(controller.unreadMonitoredCount, 1);

        // CommandParser answers notification queries using captured items.
        final reply = CommandParser.process(
          rawInput: 'Any WhatsApp messages?',
          existingReminders: controller.reminders,
          defaultSnoozeMinutes: 15,
          nextNotificationId: 300,
          monitoredNotifications: controller.monitoredNotifications,
        );
        expect(reply.replyText, contains('WhatsApp'));
        expect(reply.replyText, contains('Alex'));

        controller.dispose();
      },
    );

    testWidgets(
      'opens Live Notification Feed from Settings and displays captured alerts',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = AppController();
        await tester.pumpWidget(BeeApp(controller: controller));
        await tester.pump(const Duration(milliseconds: 200));

        await controller.handleIncomingNotification(
          MonitoredNotification(
            id: 'gm_1',
            packageName: 'com.google.android.gm',
            appName: 'Gmail',
            source: MonitoredAppSource.gmail,
            title: 'Flight Confirmation',
            body: 'Your boarding pass is ready.',
            receivedAt: DateTime.now(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        await tester.tap(find.text('Settings'));
        await tester.pump(const Duration(milliseconds: 200));

        await tester.ensureVisible(find.text('Live Notification Feed'));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.text('Live Notification Feed'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Flight Confirmation'), findsOneWidget);
        expect(find.text('Your boarding pass is ready.'), findsOneWidget);
        expect(tester.takeException(), isNull);

        controller.dispose();
      },
    );
  });
}
