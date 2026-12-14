import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/time_formatter.dart';
import '../../models/monitored_notification.dart';
import '../../models/notification_intelligence.dart';
import '../../state/app_controller.dart';
import '../notification_monitor_screen.dart';

enum _SheetTab { reminders, liveFeed }

class NotificationsSheet extends StatefulWidget {
  const NotificationsSheet({super.key, required this.controller});

  final AppController controller;

  @override
  State<NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends State<NotificationsSheet> {
  _SheetTab _tab = _SheetTab.reminders;

  @override
  void initState() {
    super.initState();
    widget.controller.refreshNotificationMonitorStatus();
  }

  void _openFullFeed() {
    final nav = Navigator.of(context);
    nav.pop();
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            NotificationMonitorScreen(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final upcoming =
            controller.reminders.where((r) => !r.isCompleted).toList()
              ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
        final captured = controller.monitoredNotifications;

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.borderSubtle,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 4,
                  children: [
                    Text(
                      _tab == _SheetTab.reminders
                          ? 'Upcoming Alerts'
                          : 'Live Feed',
                      style: AppTypography.screenHeading.copyWith(fontSize: 19),
                    ),
                    if (_tab == _SheetTab.reminders)
                      TextButton.icon(
                        onPressed: () async {
                          await controller.triggerTestNotification();
                          if (context.mounted) {
                            Navigator.of(context).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Sent test Bee alert notification',
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(
                          Icons.notifications_active_outlined,
                          size: 16,
                          color: AppColors.accentPeach,
                        ),
                        label: Text(
                          'Test Alert',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.accentPeach,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      TextButton.icon(
                        onPressed: () => controller.syncActiveNotifications(),
                        icon: const Icon(
                          Icons.sync_rounded,
                          size: 16,
                          color: AppColors.accentPeach,
                        ),
                        label: Text(
                          'Sync',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.accentPeach,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _SheetTabButton(
                        label: 'Reminders (${upcoming.length})',
                        selected: _tab == _SheetTab.reminders,
                        onTap: () => setState(() => _tab = _SheetTab.reminders),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _SheetTabButton(
                        label: 'Live Feed (${captured.length})',
                        selected: _tab == _SheetTab.liveFeed,
                        onTap: () => setState(() => _tab = _SheetTab.liveFeed),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_tab == _SheetTab.reminders) ...[
                  if (upcoming.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          'All caught up — no pending reminder alerts.',
                          style: AppTypography.caption,
                        ),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: upcoming.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = upcoming[index];
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceRecessed,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.borderSubtle),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.alarm_rounded,
                                  size: 19,
                                  color: AppColors.accentPeach,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        style: AppTypography.subCardTitle,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        TimeFormatter.formatReminderSchedule(
                                          item.scheduledAt,
                                        ),
                                        style: AppTypography.caption.copyWith(
                                          color: AppColors.accentWarm,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => controller.snoozeReminder(
                                    item.id,
                                    minutes: controller
                                        .settings
                                        .defaultSnoozeMinutes,
                                  ),
                                  child: Text(
                                    '+${controller.settings.defaultSnoozeMinutes}m',
                                    style: AppTypography.caption.copyWith(
                                      color: AppColors.accentPeach,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      controller.setTabIndex(1);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.surfaceElevated,
                      foregroundColor: AppColors.textPrimary,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: AppColors.borderSubtle),
                      ),
                    ),
                    child: const Text('Manage All Reminders'),
                  ),
                ] else ...[
                  if (captured.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Column(
                        children: [
                          Text(
                            controller.notificationAccessGranted
                                ? 'Listening for Gmail, WhatsApp, Instagram & Facebook notifications.'
                                : 'Grant Android Notification Access to capture live alerts here.',
                            textAlign: TextAlign.center,
                            style: AppTypography.caption,
                          ),
                          if (controller.isNotificationMonitoringSupported &&
                              !controller.notificationAccessGranted) ...[
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () =>
                                  controller.openNotificationAccessSettings(),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.accentPeach,
                                foregroundColor: AppColors.textOnPeach,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: const Text('Enable Notification Access'),
                            ),
                          ],
                        ],
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: captured.take(8).length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = captured[index];
                          return _MiniCapturedTile(
                            item: item,
                            onTap: () => controller
                                .markMonitoredNotificationRead(item.id),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _openFullFeed,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.surfaceElevated,
                      foregroundColor: AppColors.textPrimary,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: AppColors.borderSubtle),
                      ),
                    ),
                    child: const Text('Open Full Notification Feed'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SheetTabButton extends StatelessWidget {
  const _SheetTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accentPeach : AppColors.surfaceRecessed,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? AppColors.accentPeach : AppColors.borderSubtle,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppTypography.caption.copyWith(
              color: selected ? AppColors.textOnPeach : AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniCapturedTile extends StatelessWidget {
  const _MiniCapturedTile({required this.item, required this.onTap});

  final MonitoredNotification item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: AppColors.surfaceRecessed,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: item.isRead
                ? AppColors.borderSubtle
                : AppColors.accentPeach.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  item.appName,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.accentWarm,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (item.intelligence != null) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: item.intelligence!.priority ==
                                NotificationPriority.critical
                            ? AppColors.danger.withValues(alpha: 0.18)
                            : AppColors.accentBrownFill,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        '${item.intelligence!.priority.label} · ${item.intelligence!.category.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.timestamp.copyWith(
                          fontSize: 10,
                          color: item.intelligence!.priority ==
                                  NotificationPriority.critical
                              ? AppColors.danger
                              : AppColors.accentPeach,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Text(
                  TimeFormatter.format12Hour(item.receivedAt),
                  style: AppTypography.timestamp,
                ),
              ],
            ),
            if (item.title.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                item.title,
                style: AppTypography.subCardTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (item.body.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                item.body,
                style: AppTypography.caption,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
