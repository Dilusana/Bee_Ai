import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../models/chat_message.dart';

class FlashcardSubCard extends StatelessWidget {
  const FlashcardSubCard({
    super.key,
    required this.payload,
    required this.onSnoozeTap,
    required this.onReviewSlidesTap,
  });

  final FlashcardActionPayload payload;
  final VoidCallback onSnoozeTap;
  final VoidCallback onReviewSlidesTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceRecessed,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.borderRecessed,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.accentBrownFill,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Center(
                  child: Icon(
                    Icons.menu_book_outlined,
                    size: 20,
                    color: AppColors.accentPeach,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      payload.title,
                      style: AppTypography.subCardTitle,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      payload.snoozedUntilLabel != null
                          ? '${payload.subtitle} · Snoozed to ${payload.snoozedUntilLabel}'
                          : payload.subtitle,
                      style: AppTypography.subCardSubtitle,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: _SecondaryChipButton(
                  label: 'Snooze ${payload.snoozeMinutes}m',
                  onTap: onSnoozeTap,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: _PrimaryPeachButton(
                  label: 'Review Slides',
                  onTap: onReviewSlidesTap,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SecondaryChipButton extends StatelessWidget {
  const _SecondaryChipButton({
    required this.label,
    required this.onTap,
  });

  final String label;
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: AppColors.borderElevated,
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: AppTypography.buttonSecondary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

class _PrimaryPeachButton extends StatelessWidget {
  const _PrimaryPeachButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.accentPeach,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Text(
            label,
            style: AppTypography.buttonPrimary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
