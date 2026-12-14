import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../core/utils/time_formatter.dart';
import '../models/chat_message.dart';
import '../models/notification_intelligence.dart';
import 'flashcard_sub_card.dart';

class CompanionMessageCard extends StatelessWidget {
  const CompanionMessageCard({
    super.key,
    required this.message,
    required this.isSpeaking,
    required this.onSpeakTap,
    required this.onCopyTap,
    this.onSnoozeTap,
    this.onReviewSlidesTap,
    this.onConfirmReminderTap,
    this.onClarifyReminderTap,
    this.onDismissReminderTap,
  });

  final ChatMessage message;
  final bool isSpeaking;
  final VoidCallback onSpeakTap;
  final VoidCallback onCopyTap;
  final VoidCallback? onSnoozeTap;
  final VoidCallback? onReviewSlidesTap;
  final VoidCallback? onConfirmReminderTap;
  final VoidCallback? onClarifyReminderTap;
  final VoidCallback? onDismissReminderTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.borderSubtle,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: AppColors.accentPeach,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accentPeach.withValues(alpha: 0.45),
                      blurRadius: 5,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'LifeMate Companion',
                  style: AppTypography.senderLabel,
                ),
              ),
              _CardIconAction(
                icon: isSpeaking
                    ? Icons.graphic_eq_rounded
                    : Icons.volume_up_outlined,
                tooltip: isSpeaking ? 'Stop speaking' : 'Read aloud',
                color: isSpeaking ? AppColors.accentPeach : AppColors.iconMuted,
                onTap: onSpeakTap,
              ),
              const SizedBox(width: 6),
              _CardIconAction(
                icon: Icons.content_copy_outlined,
                tooltip: 'Copy response',
                color: AppColors.iconMuted,
                onTap: onCopyTap,
              ),
            ],
          ),
          const SizedBox(height: 12),
          RichText(
            text: TextSpan(
              children: _buildHighlightedSpans(
                message.text,
                message.highlights,
              ),
            ),
          ),
          if (message.flashcardAction != null) ...[
            const SizedBox(height: 14),
            FlashcardSubCard(
              payload: message.flashcardAction!,
              onSnoozeTap: onSnoozeTap ?? () {},
              onReviewSlidesTap: onReviewSlidesTap ?? () {},
            ),
          ],
          if (message.reminderConfirmation != null) ...[
            const SizedBox(height: 14),
            _ReminderConfirmationSubCard(
              payload: message.reminderConfirmation!,
              onConfirm: onConfirmReminderTap ?? () {},
              onClarify: onClarifyReminderTap ?? () {},
              onDismiss: onDismissReminderTap ?? () {},
            ),
          ],
        ],
      ),
    );
  }

  List<TextSpan> _buildHighlightedSpans(String text, List<String> highlights) {
    if (highlights.isEmpty) {
      return [TextSpan(text: text, style: AppTypography.messageBody)];
    }

    final validHighlights = highlights.where((h) => h.isNotEmpty).toList();
    if (validHighlights.isEmpty) {
      return [TextSpan(text: text, style: AppTypography.messageBody)];
    }

    final escaped = validHighlights.map(RegExp.escape).join('|');
    final pattern = RegExp(escaped);
    final spans = <TextSpan>[];
    var cursor = 0;

    for (final match in pattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: text.substring(cursor, match.start),
            style: AppTypography.messageBody,
          ),
        );
      }
      spans.add(
        TextSpan(
          text: match.group(0),
          style: AppTypography.messageHighlight,
        ),
      );
      cursor = match.end;
    }

    if (cursor < text.length) {
      spans.add(
        TextSpan(
          text: text.substring(cursor),
          style: AppTypography.messageBody,
        ),
      );
    }
    return spans;
  }
}

class _ReminderConfirmationSubCard extends StatelessWidget {
  const _ReminderConfirmationSubCard({
    required this.payload,
    required this.onConfirm,
    required this.onClarify,
    required this.onDismiss,
  });

  final ReminderConfirmationPayload payload;
  final VoidCallback onConfirm;
  final VoidCallback onClarify;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheduleText = payload.suggestedReminderAt != null
        ? TimeFormatter.formatReminderSchedule(payload.suggestedReminderAt!)
        : 'Time unclear — pick your preferred reminder time';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceRecessed,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderRecessed, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: payload.priority == NotificationPriority.critical
                      ? AppColors.danger.withValues(alpha: 0.2)
                      : AppColors.accentBrownFill,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  payload.priority.label,
                  style: AppTypography.timestamp.copyWith(
                    color: payload.priority == NotificationPriority.critical
                        ? AppColors.danger
                        : AppColors.accentPeach,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${payload.categoryLabel} · ${payload.sourceAppName}',
                  style: AppTypography.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            payload.title,
            style: AppTypography.subCardTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            scheduleText,
            style: AppTypography.subCardSubtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 10),
          if (payload.status == ReminderSuggestionStatus.confirmed)
            Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: AppColors.success,
                ),
                const SizedBox(width: 6),
                Text(
                  'Reminder scheduled',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.success,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            )
          else if (payload.status == ReminderSuggestionStatus.dismissed)
            Text('Dismissed', style: AppTypography.timestamp)
          else if (payload.status == ReminderSuggestionStatus.duplicateSkipped)
            Text('Already in Reminders', style: AppTypography.timestamp)
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: Material(
                    color: AppColors.surfaceButtonSecondary,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      onTap: onDismiss,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.borderElevated),
                        ),
                        child: Text(
                          'Dismiss',
                          style: AppTypography.buttonSecondary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Material(
                    color: AppColors.accentPeach,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      onTap: payload.isDateTimeClear ? onConfirm : onClarify,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Text(
                          payload.isDateTimeClear
                              ? 'Confirm Reminder'
                              : 'Pick Time',
                          style: AppTypography.buttonPrimary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _CardIconAction extends StatelessWidget {
  const _CardIconAction({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: 19, color: color),
        ),
      ),
    );
  }
}
