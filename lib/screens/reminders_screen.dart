import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../core/utils/time_formatter.dart';
import '../models/reminder_item.dart';
import '../state/app_controller.dart';
import 'sheets/add_reminder_sheet.dart';

enum _ReminderFilter { all, active, completed }

class RemindersScreen extends StatefulWidget {
  const RemindersScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  _ReminderFilter _filter = _ReminderFilter.all;

  void _openAddEditSheet({ReminderItem? existing}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceCard,
      builder: (_) => AddReminderSheet(
        controller: widget.controller,
        existing: existing,
      ),
    );
  }

  Future<void> _snooze(ReminderItem item) async {
    final mins = widget.controller.settings.defaultSnoozeMinutes;
    final updated = await widget.controller.snoozeReminder(
      item.id,
      minutes: mins,
    );
    if (!mounted || updated == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Snoozed "${updated.title}" to ${TimeFormatter.format12Hour(updated.scheduledAt)}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final all = [...widget.controller.reminders]
          ..sort((a, b) {
            if (a.isCompleted != b.isCompleted) {
              return a.isCompleted ? 1 : -1;
            }
            return a.scheduledAt.compareTo(b.scheduledAt);
          });

        final filtered = all.where((item) {
          switch (_filter) {
            case _ReminderFilter.all:
              return true;
            case _ReminderFilter.active:
              return !item.isCompleted;
            case _ReminderFilter.completed:
              return item.isCompleted;
          }
        }).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Reminders', style: AppTypography.screenHeading),
                        const SizedBox(height: 3),
                        Text(
                          '${widget.controller.activeReminderCount} scheduled · Synced with local alerts',
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  ),
                  Material(
                    color: AppColors.accentPeach,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      onTap: () => _openAddEditSheet(),
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.add_rounded,
                              size: 18,
                              color: AppColors.textOnPeach,
                            ),
                            const SizedBox(width: 4),
                            Text('New', style: AppTypography.buttonPrimary),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Filter row
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _FilterChip(
                    label: 'All (${all.length})',
                    selected: _filter == _ReminderFilter.all,
                    onTap: () => setState(() => _filter = _ReminderFilter.all),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Upcoming',
                    selected: _filter == _ReminderFilter.active,
                    onTap: () =>
                        setState(() => _filter = _ReminderFilter.active),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Done',
                    selected: _filter == _ReminderFilter.completed,
                    onTap: () =>
                        setState(() => _filter = _ReminderFilter.completed),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            Expanded(
              child: filtered.isEmpty
                  ? Center(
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
                                border: Border.all(
                                  color: AppColors.borderSubtle,
                                ),
                              ),
                              child: const Icon(
                                Icons.alarm_off_rounded,
                                color: AppColors.accentPeach,
                                size: 26,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'No reminders here',
                              style: AppTypography.sectionHeading,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Tap New above or ask Bee to schedule a task for you.',
                              textAlign: TextAlign.center,
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        return _ReminderCard(
                          item: item,
                          snoozeMinutes:
                              widget.controller.settings.defaultSnoozeMinutes,
                          onToggleDone: () =>
                              widget.controller.toggleReminderCompleted(item.id),
                          onSnooze: () => _snooze(item),
                          onEdit: () => _openAddEditSheet(existing: item),
                          onDelete: () =>
                              widget.controller.deleteReminder(item.id),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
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

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({
    required this.item,
    required this.snoozeMinutes,
    required this.onToggleDone,
    required this.onSnooze,
    required this.onEdit,
    required this.onDelete,
  });

  final ReminderItem item;
  final int snoozeMinutes;
  final VoidCallback onToggleDone;
  final VoidCallback onSnooze;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  IconData _iconForCategory(ReminderCategory category) {
    switch (category) {
      case ReminderCategory.study:
        return Icons.menu_book_outlined;
      case ReminderCategory.bill:
        return Icons.receipt_long_outlined;
      case ReminderCategory.fitness:
        return Icons.fitness_center_rounded;
      case ReminderCategory.personal:
        return Icons.notifications_active_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: item.isCompleted
                      ? AppColors.surfaceElevated
                      : AppColors.accentBrownFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _iconForCategory(item.category),
                  size: 20,
                  color: item.isCompleted
                      ? AppColors.textMuted
                      : AppColors.accentPeach,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: AppTypography.subCardTitle.copyWith(
                              fontSize: 14.5,
                              decoration: item.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: item.isCompleted
                                  ? AppColors.textMuted
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (item.amountLabel != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceRecessed,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: AppColors.borderSubtle),
                            ),
                            child: Text(
                              item.amountLabel!,
                              style: AppTypography.caption.copyWith(
                                color: AppColors.accentPeach,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      TimeFormatter.formatReminderSchedule(item.scheduledAt),
                      style: AppTypography.caption.copyWith(
                        color: item.isCompleted
                            ? AppColors.textMuted
                            : AppColors.accentWarm,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (item.notes.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.notes,
                        style: AppTypography.caption,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                onPressed: onToggleDone,
                tooltip: item.isCompleted ? 'Mark active' : 'Mark complete',
                icon: Icon(
                  item.isCompleted
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: item.isCompleted
                      ? AppColors.success
                      : AppColors.textSecondary,
                  size: 22,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (!item.isCompleted)
                _MiniActionButton(
                  label: 'Snooze ${snoozeMinutes}m',
                  icon: Icons.snooze_rounded,
                  onTap: onSnooze,
                ),
              const Spacer(),
              IconButton(
                onPressed: onEdit,
                tooltip: 'Edit reminder',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ),
              IconButton(
                onPressed: onDelete,
                tooltip: 'Delete reminder',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniActionButton extends StatelessWidget {
  const _MiniActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceButtonSecondary,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: AppColors.accentPeach),
              const SizedBox(width: 5),
              Text(label, style: AppTypography.buttonSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
