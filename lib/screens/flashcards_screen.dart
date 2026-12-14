import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../models/flashcard.dart';
import '../state/app_controller.dart';

class FlashcardsScreen extends StatefulWidget {
  const FlashcardsScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  State<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends State<FlashcardsScreen> {
  int _currentIndex = 0;
  bool _showAnswer = false;

  void _goToCard(int index, int total) {
    if (index < 0 || index >= total) return;
    setState(() {
      _currentIndex = index;
      _showAnswer = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final cards = widget.controller.flashcards;
        final total = cards.length;
        final safeIndex = _currentIndex.clamp(0, total - 1);
        final card = cards[safeIndex];
        final reviewedCount = widget.controller.reviewedFlashcardsCount;
        final progress = total == 0 ? 0.0 : reviewedCount / total;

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
                Text('Python Study Deck', style: AppTypography.sectionHeading),
                Text(
                  'Decorators & Generators',
                  style: AppTypography.caption,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: reviewedCount == 0
                    ? null
                    : () => widget.controller.resetFlashcardProgress(),
                child: Text(
                  'Reset',
                  style: AppTypography.caption.copyWith(
                    color: reviewedCount == 0
                        ? AppColors.textMuted
                        : AppColors.accentPeach,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: AppColors.borderBar),
            ),
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Progress header
                  Row(
                    children: [
                      Text(
                        'Card ${safeIndex + 1} of $total',
                        style: AppTypography.subCardTitle,
                      ),
                      const Spacer(),
                      Text(
                        '$reviewedCount/$total reviewed',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.accentWarm,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      backgroundColor: AppColors.surfaceElevated,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.accentPeach,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Interactive flashcard
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _showAnswer = !_showAnswer),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        transitionBuilder: (child, anim) {
                          return FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(
                              scale: Tween<double>(
                                begin: 0.97,
                                end: 1.0,
                              ).animate(anim),
                              child: child,
                            ),
                          );
                        },
                        child: _FlashcardSurface(
                          key: ValueKey('${card.id}_$_showAnswer'),
                          card: card,
                          showAnswer: _showAnswer,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Mark reviewed + Flip controls
                  Row(
                    children: [
                      Expanded(
                        child: _ActionPillButton(
                          label: _showAnswer ? 'Show Question' : 'Reveal Answer',
                          icon: Icons.flip_rounded,
                          isPrimary: false,
                          onTap: () =>
                              setState(() => _showAnswer = !_showAnswer),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ActionPillButton(
                          label: card.isReviewed ? 'Reviewed' : 'Mark Mastered',
                          icon: card.isReviewed
                              ? Icons.check_circle_rounded
                              : Icons.check_circle_outline_rounded,
                          isPrimary: !card.isReviewed,
                          onTap: () {
                            widget.controller.markFlashcardReviewed(
                              card.id,
                              reviewed: !card.isReviewed,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Previous / Next navigation
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _NavArrowButton(
                        label: 'Previous',
                        icon: Icons.arrow_back_rounded,
                        enabled: safeIndex > 0,
                        onTap: () => _goToCard(safeIndex - 1, total),
                      ),
                      Expanded(
                        child: Text(
                          'Tap card to flip',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.timestamp,
                        ),
                      ),
                      _NavArrowButton(
                        label: 'Next',
                        icon: Icons.arrow_forward_rounded,
                        iconAfter: true,
                        enabled: safeIndex < total - 1,
                        onTap: () => _goToCard(safeIndex + 1, total),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FlashcardSurface extends StatelessWidget {
  const _FlashcardSurface({
    super.key,
    required this.card,
    required this.showAnswer,
  });

  final StudyFlashcard card;
  final bool showAnswer;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: showAnswer
              ? AppColors.accentPeach.withValues(alpha: 0.45)
              : AppColors.borderSubtle,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.accentBrownFill,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  card.topic,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.accentPeach,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                showAnswer ? 'ANSWER' : 'QUESTION',
                style: AppTypography.timestamp.copyWith(
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w600,
                  color: showAnswer
                      ? AppColors.accentWarm
                      : AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    showAnswer ? card.answer : card.question,
                    style: showAnswer
                        ? AppTypography.messageBody.copyWith(fontSize: 15.5)
                        : AppTypography.screenHeading.copyWith(
                            fontSize: 19,
                            height: 1.4,
                          ),
                  ),
                  if (showAnswer && card.codeSnippet != null) ...[
                    const SizedBox(height: 18),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceRecessed,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Text(
                        card.codeSnippet!,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                          height: 1.5,
                          color: AppColors.accentPeachSoft,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (card.isReviewed) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: AppColors.success,
                ),
                const SizedBox(width: 6),
                Text(
                  'Marked as reviewed',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.success,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  const _ActionPillButton({
    required this.label,
    required this.icon,
    required this.isPrimary,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isPrimary
          ? AppColors.accentPeach
          : AppColors.surfaceButtonSecondary,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: isPrimary
                ? null
                : Border.all(color: AppColors.borderSubtle),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: isPrimary ? AppColors.textOnPeach : AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: isPrimary
                      ? AppTypography.buttonPrimary.copyWith(fontSize: 13.5)
                      : AppTypography.buttonSecondary.copyWith(fontSize: 13.5),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavArrowButton extends StatelessWidget {
  const _NavArrowButton({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onTap,
    this.iconAfter = false,
  });

  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  final bool iconAfter;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? AppColors.textPrimary : AppColors.textMuted;
    return TextButton(
      onPressed: enabled ? onTap : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!iconAfter) ...[
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: AppTypography.buttonSecondary.copyWith(color: color),
          ),
          if (iconAfter) ...[
            const SizedBox(width: 4),
            Icon(icon, size: 17, color: color),
          ],
        ],
      ),
    );
  }
}
