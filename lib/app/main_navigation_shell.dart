import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../screens/assistant_screen.dart';
import '../screens/reminders_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/sheets/notifications_sheet.dart';
import '../screens/sheets/profile_sheet.dart';
import '../state/app_controller.dart';
import '../widgets/bee_bottom_nav_bar.dart';
import '../widgets/bee_top_bar.dart';

class MainNavigationShell extends StatelessWidget {
  const MainNavigationShell({
    super.key,
    required this.controller,
  });

  final AppController controller;

  void _openNotifications(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceCard,
      builder: (_) => NotificationsSheet(controller: controller),
    );
  }

  void _openProfile(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceCard,
      builder: (_) => ProfileSheet(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppColors.bgCanvas,
          body: Column(
            children: [
              BeeTopBar(
                hasUnreadAlerts:
                    controller.activeReminderCount > 0 ||
                    controller.unreadMonitoredCount > 0,
                onNotificationsTap: () => _openNotifications(context),
                onProfileTap: () => _openProfile(context),
              ),
              Expanded(
                child: IndexedStack(
                  index: controller.selectedTabIndex,
                  children: [
                    AssistantScreen(controller: controller),
                    RemindersScreen(controller: controller),
                    SettingsScreen(controller: controller),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: BeeBottomNavBar(
            currentIndex: controller.selectedTabIndex,
            onTap: controller.setTabIndex,
          ),
        );
      },
    );
  }
}
