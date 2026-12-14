import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../core/utils/time_formatter.dart';
import '../models/monitored_notification.dart';
import '../models/notification_intelligence.dart';
import '../services/notification_intelligence_service.dart';
import '../state/app_controller.dart';
import 'sheets/add_reminder_sheet.dart';

class NotificationMonitorScreen extends StatefulWidget {
  const NotificationMonitorScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  State<NotificationMonitorScreen> createState() =>
      _NotificationMonitorScreenState();
}

class _NotificationMonitorScreenState extends State<NotificationMonitorScreen> {
  MonitoredAppSource? _selectedSource;
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    widget.controller.refreshNotificationMonitorStatus();
  }

  Future<void> _syncNow() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    final added = await widget.controller.syncActiveNotifications();
    if (!mounted) return;
    setState(() => _isSyncing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          added > 0
              ? 'Captured $added active notification${added == 1 ? '' : 's'}'
              : 'Up to date — no new active notifications',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _confirmReminder(MonitoredNotification item) async {
    final created = await widget.controller.confirmNotificationReminder(
      item.id,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          created != null
              ? 'Reminder created for ${created.title} (${TimeFormatter.formatReminderSchedule(created.scheduledAt)})'
              : 'Reminder already exists or needs a clear time.',
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _pickTimeForReminder(MonitoredNotification item) {
    final intel = item.intelligence;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceCard,
      builder: (_) => AddReminderSheet(
        controller: widget.controller,
        initialTitle: intel?.suggestedReminderTitle ?? item.title,
        initialDateTime: intel?.suggestedEventAt,
        initialCategory: intel != null
            ? NotificationIntelligenceService.mapReminderCategory(
                intel.category,
              )
            : null,
        sourceNotificationId: item.id,
      ),
    );
  }

  void _startVoiceConversation(MonitoredNotification item) {
    Navigator.of(context).pop();
    widget.controller.startVoiceConversationForNotification(item.id);
  }

  Future<void> _openAccessSettings() async {
    final opened = await widget.controller.openNotificationAccessSettings();
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Notification Access settings are available on Android devices.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final all = ctrl.monitoredNotifications;
        final filtered = _selectedSource == null
            ? all
            : all.where((n) => n.source == _selectedSource).toList();

        return Scaffold(
          backgroundColor: AppColors.bgCanvas,
          appBar: AppBar(
            backgroundColor: AppColors.bgBar,
            surfaceTintColor: Colors.transparent,
            leading: IconButton(
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 19,
                color: AppColors.textPrimary,
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Live Notification Feed',
                  style: AppTypography.sectionHeading,
                ),
                Text(
                  '${all.length} captured · ${ctrl.unreadMonitoredCount} unread',
                  style: AppTypography.caption,
                ),
              ],
            ),
            actions: [
              if (ctrl.unreadMonitoredCount > 0)
                IconButton(
                  tooltip: 'Mark all read',
                  icon: const Icon(
                    Icons.done_all_rounded,
                    size: 20,
                    color: AppColors.accentPeach,
                  ),
                  onPressed: ctrl.markAllMonitoredNotificationsRead,
                ),
              if (all.isNotEmpty)
                IconButton(
                  tooltip: 'Clear feed',
                  icon: const Icon(
                    Icons.delete_sweep_outlined,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: ctrl.clearMonitoredNotifications,
                ),
            ],
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: AppColors.borderBar),
            ),
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: _MonitorStatusCard(
                  isSupported: ctrl.isNotificationMonitoringSupported,
                  isGranted: ctrl.notificationAccessGranted,
                  isConnected: ctrl.notificationListenerConnected,
                  isMonitoringEnabled:
                      ctrl.settings.notificationMonitoringEnabled,
                  isSyncing: _isSyncing,
                  onOpenSettings: _openAccessSettings,
                  onSync: _syncNow,
                ),
              ),

              // Source filter chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    _SourceFilterChip(
                      label: 'All (${all.length})',
                      selected: _selectedSource == null,
                      onTap: () => setState(() => _selectedSource = null),
                    ),
                    const SizedBox(width: 8),
                    ...MonitoredAppSource.values.map((source) {
                      final count =
                          all.where((n) => n.source == source).length;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _SourceFilterChip(
                          label: count > 0
                              ? '${source.label} ($count)'
                              : source.label,
                          selected: _selectedSource == source,
                          onTap: () =>
                              setState(() => _selectedSource = source),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              Expanded(
                child: filtered.isEmpty
                    ? _EmptyMonitorState(
                        isGranted: ctrl.notificationAccessGranted,
                        isSupported: ctrl.isNotificationMonitoringSupported,
                        selectedSource: _selectedSource,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          return _MonitoredNotificationCard(
                            item: item,
                            onTap: () =>
                                ctrl.markMonitoredNotificationRead(item.id),
                            onDelete: () =>
                                ctrl.deleteMonitoredNotification(item.id),
                            onConfirmReminder: () => _confirmReminder(item),
                            onPickTimeReminder: () =>
                                _pickTimeForReminder(item),
                            onDismissReminder: () =>
                                ctrl.dismissNotificationReminder(item.id),
                            onRetryAi: () =>
                                ctrl.reanalyseNotification(item.id),
                            onTalkToBee: () => _startVoiceConversation(item),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MonitorStatusCard extends StatelessWidget {
  const _MonitorStatusCard({
    required this.isSupported,
    required this.isGranted,
    required this.isConnected,
    required this.isMonitoringEnabled,
    required this.isSyncing,
    required this.onOpenSettings,
    required this.onSync,
  });

  final bool isSupported;
  final bool isGranted;
  final bool isConnected;
  final bool isMonitoringEnabled;
  final bool isSyncing;
  final VoidCallback onOpenSettings;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final statusColor = !isSupported
        ? AppColors.textMuted
        : !isGranted
        ? AppColors.accentPeach
        : !isMonitoringEnabled
        ? AppColors.textSecondary
        : isConnected
        ? AppColors.success
        : AppColors.accentWarm;

    final statusLabel = !isSupported
        ? 'Android Only'
        : !isGranted
        ? 'Permission Needed'
        : !isMonitoringEnabled
        ? 'Monitoring Paused'
        : isConnected
        ? 'Listening Live'
        : 'Access Granted';

    final description = !isSupported
        ? 'System notification monitoring captures permitted alerts from Gmail, WhatsApp, Instagram, and Facebook on Android devices.'
        : !isGranted
        ? 'Grant Android Notification Access so LifeMate AI can receive permitted alerts from Gmail, WhatsApp, Instagram, and Facebook.'
        : !isMonitoringEnabled
        ? 'Notification monitoring is turned off in Settings. Turn it back on to capture incoming alerts.'
        : 'Connected to Android Notification Access. New permitted alerts from your selected apps appear here automatically.';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isGranted && isMonitoringEnabled
              ? AppColors.borderSubtle
              : AppColors.accentPeach.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                statusLabel,
                style: AppTypography.subCardTitle.copyWith(color: statusColor),
              ),
              const Spacer(),
              if (isSupported && isGranted)
                TextButton.icon(
                  onPressed: isSyncing ? null : onSync,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: isSyncing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.accentPeach,
                          ),
                        )
                      : const Icon(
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
          const SizedBox(height: 6),
          Text(description, style: AppTypography.caption),
          if (isSupported && !isGranted) ...[
            const SizedBox(height: 6),
            Text(
              'Pixel / Android 13+ tip: if the switch is restricted on a sideloaded build, open App Info → ⋮ → Allow restricted settings first.',
              style: AppTypography.timestamp.copyWith(
                color: AppColors.textSecondary,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onOpenSettings,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentPeach,
                  foregroundColor: AppColors.textOnPeach,
                  minimumSize: const Size.fromHeight(42),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.notifications_active_outlined, size: 18),
                label: Text(
                  'Enable Notification Access',
                  style: AppTypography.buttonPrimary.copyWith(fontSize: 13.5),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SourceFilterChip extends StatelessWidget {
  const _SourceFilterChip({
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
      color: selected ? AppColors.accentPeach : AppColors.surfaceCard,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? AppColors.accentPeach : AppColors.borderSubtle,
            ),
          ),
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

class _MonitoredNotificationCard extends StatelessWidget {
  const _MonitoredNotificationCard({
    required this.item,
    required this.onTap,
    required this.onDelete,
    required this.onConfirmReminder,
    required this.onPickTimeReminder,
    required this.onDismissReminder,
    required this.onRetryAi,
    required this.onTalkToBee,
  });

  final MonitoredNotification item;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onConfirmReminder;
  final VoidCallback onPickTimeReminder;
  final VoidCallback onDismissReminder;
  final VoidCallback onRetryAi;
  final VoidCallback onTalkToBee;

  Color _priorityColor(NotificationPriority priority) {
    switch (priority) {
      case NotificationPriority.critical:
        return AppColors.danger;
      case NotificationPriority.high:
        return AppColors.accentPeach;
      case NotificationPriority.medium:
        return AppColors.accentWarm;
      case NotificationPriority.low:
        return AppColors.textMuted;
    }
  }

  IconData _iconForSource(MonitoredAppSource source) {
    switch (source) {
      case MonitoredAppSource.gmail:
        return Icons.mail_outline_rounded;
      case MonitoredAppSource.whatsapp:
        return Icons.chat_bubble_outline_rounded;
      case MonitoredAppSource.instagram:
        return Icons.camera_alt_outlined;
      case MonitoredAppSource.facebook:
        return Icons.public_rounded;
      case MonitoredAppSource.other:
        return Icons.notifications_none_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dayLabel = TimeFormatter.formatRelativeDay(item.receivedAt);
    final timeLabel = TimeFormatter.format12Hour(item.receivedAt);
    final timestamp = dayLabel == 'Today' ? timeLabel : '$dayLabel · $timeLabel';

    return Material(
      color: AppColors.surfaceCard,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: item.isRead
                  ? AppColors.borderSubtle
                  : AppColors.accentPeach.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.accentBrownFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _iconForSource(item.source),
                  size: 19,
                  color: AppColors.accentPeach,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (!item.isRead) ...[
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: AppColors.accentPeach,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            item.appName,
                            style: AppTypography.caption.copyWith(
                              color: AppColors.accentWarm,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(timestamp, style: AppTypography.timestamp),
                      ],
                    ),
                    if (item.title.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.title,
                        style: AppTypography.subCardTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (item.body.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        item.body,
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textBody,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (item.intelligence != null) ...[
                      const SizedBox(height: 8),
                      _buildIntelligenceStrip(item.intelligence!),
                    ],
                  ],
                ),
              ),
              IconButton(
                onPressed: onDelete,
                tooltip: 'Dismiss',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 17,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIntelligenceStrip(NotificationIntelligence intel) {
    final pColor = _priorityColor(intel.priority);
    final extractedBits = [
      if (intel.extractedDate != null) intel.extractedDate!,
      if (intel.extractedTime != null) intel.extractedTime!,
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
              decoration: BoxDecoration(
                color: pColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: pColor.withValues(alpha: 0.4)),
              ),
              child: Text(
                intel.priority.label,
                style: AppTypography.timestamp.copyWith(
                  color: pColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
              decoration: BoxDecoration(
                color: AppColors.surfaceRecessed,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Text(
                intel.category.label,
                style: AppTypography.timestamp.copyWith(
                  color: AppColors.textBody,
                ),
              ),
            ),
            if (extractedBits.isNotEmpty)
              Text(
                extractedBits,
                style: AppTypography.timestamp.copyWith(
                  color: AppColors.accentWarm,
                ),
              ),
          ],
        ),
        if (intel.suggestedAction.isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            intel.suggestedAction,
            style: AppTypography.timestamp.copyWith(
              color: AppColors.textSecondary,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        if (intel.reminderStatus == ReminderSuggestionStatus.pendingConfirmation)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _InlineActionChip(
                  label: 'Confirm Reminder',
                  isPrimary: true,
                  onTap: onConfirmReminder,
                ),
                _InlineActionChip(
                  label: 'Talk to Bee',
                  isPrimary: false,
                  onTap: onTalkToBee,
                ),
                _InlineActionChip(
                  label: 'Dismiss',
                  isPrimary: false,
                  onTap: onDismissReminder,
                ),
              ],
            ),
          )
        else if (intel.reminderStatus ==
            ReminderSuggestionStatus.needsClarification)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _InlineActionChip(
                  label: 'Pick Time & Remind',
                  isPrimary: true,
                  onTap: onPickTimeReminder,
                ),
                _InlineActionChip(
                  label: 'Talk to Bee',
                  isPrimary: false,
                  onTap: onTalkToBee,
                ),
                _InlineActionChip(
                  label: 'Dismiss',
                  isPrimary: false,
                  onTap: onDismissReminder,
                ),
              ],
            ),
          )
        else if (intel.reminderStatus == ReminderSuggestionStatus.confirmed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 14,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Reminder scheduled',
                      style: AppTypography.timestamp.copyWith(
                        color: AppColors.success,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                if (intel.priority.isImportant &&
                    intel.processingStatus !=
                        AiProcessingStatus.skippedSensitive)
                  _InlineActionChip(
                    label: 'Talk to Bee',
                    isPrimary: false,
                    onTap: onTalkToBee,
                  ),
              ],
            ),
          )
        else if (intel.priority.isImportant &&
            intel.processingStatus != AiProcessingStatus.skippedSensitive)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _InlineActionChip(
              label: 'Talk to Bee',
              isPrimary: false,
              onTap: onTalkToBee,
            ),
          )
        else if (intel.processingStatus == AiProcessingStatus.failed)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _InlineActionChip(
              label: 'Retry AI Analysis',
              isPrimary: false,
              onTap: onRetryAi,
            ),
          ),
      ],
    );
  }
}

class _InlineActionChip extends StatelessWidget {
  const _InlineActionChip({
    required this.label,
    required this.isPrimary,
    required this.onTap,
  });

  final String label;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isPrimary
          ? AppColors.accentPeach
          : AppColors.surfaceButtonSecondary,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: isPrimary
                ? null
                : Border.all(color: AppColors.borderSubtle),
          ),
          child: Text(
            label,
            style: AppTypography.timestamp.copyWith(
              color: isPrimary ? AppColors.textOnPeach : AppColors.textBody,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyMonitorState extends StatelessWidget {
  const _EmptyMonitorState({
    required this.isGranted,
    required this.isSupported,
    required this.selectedSource,
  });

  final bool isGranted;
  final bool isSupported;
  final MonitoredAppSource? selectedSource;

  @override
  Widget build(BuildContext context) {
    final heading = selectedSource != null
        ? 'No ${selectedSource!.label} alerts yet'
        : 'No notifications captured yet';
    final subtitle = !isSupported
        ? 'Run Bee on your Android device to capture live notifications.'
        : isGranted
        ? 'Incoming notifications from your selected apps will appear here automatically. You can also tap Sync above.'
        : 'Enable Android Notification Access above to begin monitoring permitted app notifications.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: const Icon(
                Icons.notifications_paused_outlined,
                color: AppColors.accentPeach,
                size: 26,
              ),
            ),
            const SizedBox(height: 14),
            Text(heading, style: AppTypography.sectionHeading),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: AppTypography.caption,
            ),
          ],
        ),
      ),
    );
  }
}
