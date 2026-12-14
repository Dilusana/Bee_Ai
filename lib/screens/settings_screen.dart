import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../models/monitored_notification.dart';
import '../state/app_controller.dart';
import 'notification_monitor_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  Future<void> _editUserName(BuildContext context) async {
    final textCtrl = TextEditingController(text: controller.settings.userName);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text('Display Name', style: AppTypography.sectionHeading),
          content: TextField(
            controller: textCtrl,
            autofocus: true,
            style: AppTypography.inputText,
            cursorColor: AppColors.accentPeach,
            decoration: InputDecoration(
              hintText: 'Your name in chat',
              hintStyle: AppTypography.inputHint,
              filled: true,
              fillColor: AppColors.surfaceRecessed,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.borderSubtle),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.accentPeach),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Cancel',
                style: AppTypography.buttonSecondary,
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(textCtrl.text.trim()),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accentPeach,
                foregroundColor: AppColors.textOnPeach,
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    textCtrl.dispose();
    if (result != null && result.isNotEmpty) {
      await controller.updateSettings(
        controller.settings.copyWith(userName: result),
      );
    }
  }

  Future<void> _editClaudeApiKey(BuildContext context) async {
    final textCtrl = TextEditingController(
      text: controller.settings.claudeApiKey,
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text('Claude API Key', style: AppTypography.sectionHeading),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Stored privately on this device only and synced to Bee\'s background notification worker. Leave blank to use build-time --dart-define or offline fallback.',
                style: AppTypography.caption,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: textCtrl,
                autofocus: true,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                style: AppTypography.inputText,
                cursorColor: AppColors.accentPeach,
                decoration: InputDecoration(
                  hintText: 'sk-ant-...',
                  hintStyle: AppTypography.inputHint,
                  filled: true,
                  fillColor: AppColors.surfaceRecessed,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.borderSubtle),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.accentPeach),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Cancel', style: AppTypography.buttonSecondary),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(textCtrl.text.trim()),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accentPeach,
                foregroundColor: AppColors.textOnPeach,
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    textCtrl.dispose();
    if (result != null) {
      await controller.updateSettings(
        controller.settings.copyWith(claudeApiKey: result),
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.isEmpty
                  ? 'Cleared saved Claude API key'
                  : 'Claude API key saved privately on device',
            ),
          ),
        );
      }
    }
  }

  Future<void> _pickQuietHour(
    BuildContext context, {
    required bool isStart,
  }) async {
    final currentMins = isStart
        ? controller.settings.quietHoursStartMinutes
        : controller.settings.quietHoursEndMinutes;
    final initial = TimeOfDay(
      hour: (currentMins ~/ 60) % 24,
      minute: currentMins % 60,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked == null) return;
    final totalMins = picked.hour * 60 + picked.minute;
    await controller.updateSettings(
      isStart
          ? controller.settings.copyWith(quietHoursStartMinutes: totalMins)
          : controller.settings.copyWith(quietHoursEndMinutes: totalMins),
    );
  }

  String _formatMinutes(int totalMinutes) {
    final h = ((totalMinutes ~/ 60) % 24).toString().padLeft(2, '0');
    final m = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset Demo Data?', style: AppTypography.sectionHeading),
        content: Text(
          'This restores the default LifeMate Companion conversation, initial reminders, and 12 Python flashcards.',
          style: AppTypography.caption.copyWith(fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: AppTypography.buttonSecondary),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accentPeach,
              foregroundColor: AppColors.textOnPeach,
            ),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.resetDemoData();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Restored initial Bee assistant state')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final s = controller.settings;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          children: [
            Text('Settings', style: AppTypography.screenHeading),
            const SizedBox(height: 4),
            Text(
              'Configure LifeMate Companion, alerts, and voice readout',
              style: AppTypography.caption,
            ),
            const SizedBox(height: 20),

            _SettingsSection(
              title: 'Profile & Companion',
              children: [
                _SettingsActionTile(
                  icon: Icons.person_outline_rounded,
                  title: 'Chat Display Name',
                  subtitle: s.userName,
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary,
                  ),
                  onTap: () => _editUserName(context),
                ),
                const Divider(height: 1),
                _SettingsSwitchTile(
                  icon: Icons.graphic_eq_rounded,
                  title: 'Auto-Listen on Launch',
                  subtitle: 'Activate Bee listening orb when opening the app',
                  value: s.autoListenOnLaunch,
                  onChanged: (v) => controller.updateSettings(
                    s.copyWith(autoListenOnLaunch: v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            _SettingsSection(
              title: 'Notifications & Reminders',
              children: [
                _SettingsSwitchTile(
                  icon: Icons.notifications_active_outlined,
                  title: 'Scheduled Reminder Alerts',
                  subtitle: 'Trigger local notifications for upcoming reminders',
                  value: s.notificationsEnabled,
                  onChanged: (v) => controller.updateSettings(
                    s.copyWith(notificationsEnabled: v),
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Default Snooze Interval',
                        style: AppTypography.subCardTitle,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [5, 10, 15, 30].map((mins) {
                          final selected = s.defaultSnoozeMinutes == mins;
                          return ChoiceChip(
                            label: Text('${mins}m'),
                            selected: selected,
                            onSelected: (_) => controller.updateSettings(
                              s.copyWith(defaultSnoozeMinutes: mins),
                            ),
                            selectedColor: AppColors.accentPeach,
                            backgroundColor: AppColors.surfaceElevated,
                            side: BorderSide(
                              color: selected
                                  ? AppColors.accentPeach
                                  : AppColors.borderSubtle,
                            ),
                            labelStyle: AppTypography.caption.copyWith(
                              color: selected
                                  ? AppColors.textOnPeach
                                  : AppColors.textBody,
                              fontWeight: FontWeight.w600,
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                _SettingsActionTile(
                  icon: Icons.send_outlined,
                  title: 'Send Test Notification',
                  subtitle: 'Verify Android notification permissions immediately',
                  trailing: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 14,
                    color: AppColors.accentPeach,
                  ),
                  onTap: () async {
                    await controller.triggerTestNotification();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Test reminder notification dispatched'),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),

            _SettingsSection(
              title: 'Notification Monitoring (Android)',
              children: [
                _SettingsActionTile(
                  icon: Icons.security_rounded,
                  title: 'Android Notification Access',
                  subtitle: !controller.isNotificationMonitoringSupported
                      ? 'Available on Android devices'
                      : controller.notificationAccessGranted
                      ? (controller.notificationListenerConnected
                            ? 'Listening live for permitted app alerts'
                            : 'Access granted · Tap to review system settings')
                      : 'Tap to grant Notification Access in Android Settings',
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: controller.notificationAccessGranted
                          ? AppColors.success.withValues(alpha: 0.16)
                          : AppColors.accentBrownFill,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      !controller.isNotificationMonitoringSupported
                          ? 'Android'
                          : controller.notificationAccessGranted
                          ? 'Active'
                          : 'Enable',
                      style: AppTypography.caption.copyWith(
                        color: controller.notificationAccessGranted
                            ? AppColors.success
                            : AppColors.accentPeach,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  onTap: () async {
                    final opened =
                        await controller.openNotificationAccessSettings();
                    if (!opened && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Android Notification Access is only available on Android devices.',
                          ),
                        ),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                _SettingsSwitchTile(
                  icon: Icons.sensors_rounded,
                  title: 'Monitor Incoming Notifications',
                  subtitle:
                      'Capture permitted alerts from selected apps on this device',
                  value: s.notificationMonitoringEnabled,
                  onChanged: (v) => controller.updateSettings(
                    s.copyWith(notificationMonitoringEnabled: v),
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Monitored Apps',
                        style: AppTypography.subCardTitle,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Choose which app notifications LifeMate AI keeps in its feed',
                        style: AppTypography.caption,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: MonitoredAppSource.values.map((source) {
                          final selected = s.isSourceMonitored(source);
                          return FilterChip(
                            label: Text(source.label),
                            selected: selected,
                            showCheckmark: false,
                            onSelected: (_) =>
                                controller.toggleMonitoredSource(source),
                            selectedColor: AppColors.accentPeach,
                            backgroundColor: AppColors.surfaceElevated,
                            side: BorderSide(
                              color: selected
                                  ? AppColors.accentPeach
                                  : AppColors.borderSubtle,
                            ),
                            labelStyle: AppTypography.caption.copyWith(
                              color: selected
                                  ? AppColors.textOnPeach
                                  : AppColors.textBody,
                              fontWeight: FontWeight.w600,
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                _SettingsSwitchTile(
                  icon: Icons.auto_awesome_outlined,
                  title: 'AI Notification Intelligence',
                  subtitle:
                      'Classify notifications with Claude AI & suggest reminders',
                  value: s.aiIntelligenceEnabled,
                  onChanged: (v) => controller.updateSettings(
                    s.copyWith(aiIntelligenceEnabled: v),
                  ),
                ),
                const Divider(height: 1),
                _SettingsSwitchTile(
                  icon: Icons.filter_alt_outlined,
                  title: 'Ignore Low-Priority Social Alerts',
                  subtitle:
                      'Filter casual Instagram & Facebook likes locally without AI calls',
                  value: s.ignoreLowPrioritySocial,
                  onChanged: (v) => controller.updateSettings(
                    s.copyWith(ignoreLowPrioritySocial: v),
                  ),
                ),
                const Divider(height: 1),
                _SettingsActionTile(
                  icon: Icons.key_outlined,
                  title: 'Claude API Key',
                  subtitle: controller.hasClaudeApiKey
                      ? 'Configured · Protected on device (OTPs never sent)'
                      : 'Not set · Using offline smart fallback until configured',
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary,
                  ),
                  onTap: () => _editClaudeApiKey(context),
                ),
                const Divider(height: 1),
                _SettingsActionTile(
                  icon: Icons.inbox_outlined,
                  title: 'Live Notification Feed',
                  subtitle:
                      '${controller.monitoredNotifications.length} captured · ${controller.unreadMonitoredCount} unread',
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary,
                  ),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => NotificationMonitorScreen(
                          controller: controller,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),

            _SettingsSection(
              title: 'Voice Readout (TTS)',
              children: [
                _SettingsSwitchTile(
                  icon: Icons.volume_up_outlined,
                  title: 'Spoken Responses',
                  subtitle: 'Enable speaker button readout on companion cards',
                  value: s.ttsEnabled,
                  onChanged: (v) =>
                      controller.updateSettings(s.copyWith(ttsEnabled: v)),
                ),
                if (s.ttsEnabled) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Speech Rate',
                              style: AppTypography.subCardTitle,
                            ),
                            const Spacer(),
                            Text(
                              '${(s.ttsSpeechRate * 2).toStringAsFixed(1)}x',
                              style: AppTypography.caption.copyWith(
                                color: AppColors.accentPeach,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: s.ttsSpeechRate.clamp(0.25, 0.85),
                          min: 0.25,
                          max: 0.85,
                          activeColor: AppColors.accentPeach,
                          inactiveColor: AppColors.surfaceElevated,
                          onChanged: (v) => controller.updateSettings(
                            s.copyWith(ttsSpeechRate: v),
                          ),
                        ),
                        Row(
                          children: [
                            Text(
                              'Voice Volume',
                              style: AppTypography.subCardTitle,
                            ),
                            const Spacer(),
                            Text(
                              '${(s.ttsVolume * 100).round()}%',
                              style: AppTypography.caption.copyWith(
                                color: AppColors.accentPeach,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: s.ttsVolume.clamp(0.1, 1.0),
                          min: 0.1,
                          max: 1.0,
                          activeColor: AppColors.accentPeach,
                          inactiveColor: AppColors.surfaceElevated,
                          onChanged: (v) => controller.updateSettings(
                            s.copyWith(ttsVolume: v),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  _SettingsSwitchTile(
                    icon: Icons.record_voice_over_outlined,
                    title: 'Auto Voice Announcements',
                    subtitle:
                        'Speak Critical & High priority notifications aloud',
                    value: s.voiceAnnouncementsEnabled,
                    onChanged: (v) => controller.updateSettings(
                      s.copyWith(voiceAnnouncementsEnabled: v),
                    ),
                  ),
                  const Divider(height: 1),
                  _SettingsSwitchTile(
                    icon: Icons.do_not_disturb_on_outlined,
                    title: 'Respect Silent & Do Not Disturb',
                    subtitle:
                        'Avoid speaking automatically when phone is muted or in DND',
                    value: s.respectSilentAndDnd,
                    onChanged: (v) => controller.updateSettings(
                      s.copyWith(respectSilentAndDnd: v),
                    ),
                  ),
                  const Divider(height: 1),
                  _SettingsSwitchTile(
                    icon: Icons.bedtime_outlined,
                    title: 'Quiet Hours',
                    subtitle:
                        'Silence announcements from ${_formatMinutes(s.quietHoursStartMinutes)} to ${_formatMinutes(s.quietHoursEndMinutes)}',
                    value: s.quietHoursEnabled,
                    onChanged: (v) => controller.updateSettings(
                      s.copyWith(quietHoursEnabled: v),
                    ),
                  ),
                  if (s.quietHoursEnabled)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  _pickQuietHour(context, isStart: true),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                  color: AppColors.borderSubtle,
                                ),
                                foregroundColor: AppColors.textPrimary,
                              ),
                              child: Text(
                                'Start ${_formatMinutes(s.quietHoursStartMinutes)}',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  _pickQuietHour(context, isStart: false),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                  color: AppColors.borderSubtle,
                                ),
                                foregroundColor: AppColors.textPrimary,
                              ),
                              child: Text(
                                'End ${_formatMinutes(s.quietHoursEndMinutes)}',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const Divider(height: 1),
                  _SettingsSwitchTile(
                    icon: Icons.lock_outline_rounded,
                    title: 'Read Private Details When Locked',
                    subtitle:
                        'Keep off for Lock-Screen Privacy Mode (masks message content)',
                    value: s.allowSensitiveSpeechOnLockScreen,
                    onChanged: (v) => controller.updateSettings(
                      s.copyWith(allowSensitiveSpeechOnLockScreen: v),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),

            _SettingsSection(
              title: 'Data',
              children: [
                _SettingsActionTile(
                  icon: Icons.restart_alt_rounded,
                  title: 'Reset Sample Data',
                  subtitle: 'Restore initial conversation, reminders & flashcards',
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary,
                  ),
                  onTap: () => _confirmReset(context),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: AppTypography.caption.copyWith(
              color: AppColors.accentWarm,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _SettingsSwitchTile extends StatelessWidget {
  const _SettingsSwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.accentPeach),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.subCardTitle),
                const SizedBox(height: 2),
                Text(subtitle, style: AppTypography.caption),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _SettingsActionTile extends StatelessWidget {
  const _SettingsActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.accentPeach),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.subCardTitle),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppTypography.caption),
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}
