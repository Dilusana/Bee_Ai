import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../core/utils/time_formatter.dart';
import '../models/chat_message.dart';
import '../state/app_controller.dart';
import '../widgets/command_input_bar.dart';
import '../widgets/companion_message_card.dart';
import '../widgets/listening_orb.dart';
import '../widgets/quick_suggestion_pill.dart';
import '../widgets/user_message_bubble.dart';
import '../widgets/voice_control_button.dart';
import '../widgets/voice_waveform.dart';
import 'flashcards_screen.dart';
import 'sheets/add_reminder_sheet.dart';

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  int _lastMessageCount = 0;

  @override
  void initState() {
    super.initState();
    _lastMessageCount = widget.controller.messages.length;
    widget.controller.addListener(_onControllerUpdated);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerUpdated);
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onControllerUpdated() {
    final newCount = widget.controller.messages.length;
    if (newCount > _lastMessageCount) {
      _lastMessageCount = newCount;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
        }
      });
    } else {
      _lastMessageCount = newCount;
    }
  }

  Future<void> _handleCopy(ChatMessage message) async {
    await Clipboard.setData(ClipboardData(text: message.text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Copied LifeMate response to clipboard'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _handleSnooze(FlashcardActionPayload payload) async {
    final updated = await widget.controller.snoozeReminder(
      payload.reminderId,
      minutes: payload.snoozeMinutes,
    );
    if (!mounted) return;
    if (updated != null) {
      final newTime = TimeFormatter.format12Hour(updated.scheduledAt);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Snoozed ${updated.title} by ${payload.snoozeMinutes}m → $newTime',
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _openFlashcards() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FlashcardsScreen(controller: widget.controller),
      ),
    );
  }

  Future<void> _handleConfirmNotificationReminder(
    ReminderConfirmationPayload payload,
  ) async {
    final created = await widget.controller.confirmNotificationReminder(
      payload.notificationId,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          created != null
              ? 'Reminder set for ${created.title} (${TimeFormatter.formatReminderSchedule(created.scheduledAt)})'
              : 'A matching reminder is already scheduled.',
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _handleClarifyNotificationReminder(ReminderConfirmationPayload payload) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceCard,
      builder: (_) => AddReminderSheet(
        controller: widget.controller,
        initialTitle: payload.title,
        initialDateTime: payload.suggestedEventAt,
        sourceNotificationId: payload.notificationId,
      ),
    );
  }

  Future<void> _handleSubmit(String text) async {
    await widget.controller.submitCommand(text);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final isPaused = ctrl.listeningState == AssistantListeningState.paused;

        return LayoutBuilder(
          builder: (context, constraints) {
            final orbDiameter = (constraints.maxWidth * 0.48).clamp(144.0, 186.0);

            return Stack(
              children: [
                // Subtle warm radial atmosphere at the top of the obsidian canvas
                Positioned(
                  top: -36,
                  left: 0,
                  right: 0,
                  height: orbDiameter + 170,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.1),
                          radius: 0.85,
                          colors: [
                            AppColors.accentGlow.withValues(alpha: 0.22),
                            AppColors.accentGlow.withValues(alpha: 0.06),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.55, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),

                Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Hero orb + waveform + status caption
                            Center(
                              child: ListeningOrb(
                                diameter: orbDiameter,
                                listeningState: ctrl.listeningState,
                                onTap: ctrl.toggleInterruptListening,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Center(
                              child: VoiceWaveform(
                                listeningState: ctrl.listeningState,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Center(
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                child: Text(
                                  ctrl.listeningStatusText,
                                  key: ValueKey(
                                    '${ctrl.listeningState}_${ctrl.isMicListening}_${ctrl.liveTranscript}',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: AppTypography.listeningStatus,
                                ),
                              ),
                            ),
                            if (ctrl.activeVoiceSession != null) ...[
                              const SizedBox(height: 10),
                              _ActiveVoiceContextBanner(
                                sourceApp: ctrl.activeVoiceSession!.sourceApp,
                                sender: ctrl.activeVoiceSession!.sender,
                                isSpeaking: ctrl.isSpeaking,
                                isMicListening: ctrl.isMicListening,
                                onStopSpeaking: ctrl.stopSpeaking,
                                onEndSession: ctrl.endVoiceConversation,
                              ),
                            ],
                            if (ctrl.voiceErrorMessage != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceCard,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppColors.danger.withValues(
                                      alpha: 0.45,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  ctrl.voiceErrorMessage!,
                                  style: AppTypography.caption.copyWith(
                                    color: AppColors.accentWarm,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),

                            // Conversation stream
                            ...ctrl.messages.map((msg) {
                              if (msg.sender == MessageSender.user) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: UserMessageBubble(
                                    message: msg,
                                    senderName: ctrl.settings.userName,
                                  ),
                                );
                              }
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: CompanionMessageCard(
                                  message: msg,
                                  isSpeaking: ctrl.speakingMessageId == msg.id,
                                  onSpeakTap: () => ctrl.toggleSpeakMessage(msg),
                                  onCopyTap: () => _handleCopy(msg),
                                  onSnoozeTap: msg.flashcardAction != null
                                      ? () => _handleSnooze(msg.flashcardAction!)
                                      : null,
                                  onReviewSlidesTap: _openFlashcards,
                                  onConfirmReminderTap:
                                      msg.reminderConfirmation != null
                                      ? () => _handleConfirmNotificationReminder(
                                          msg.reminderConfirmation!,
                                        )
                                      : null,
                                  onClarifyReminderTap:
                                      msg.reminderConfirmation != null
                                      ? () => _handleClarifyNotificationReminder(
                                          msg.reminderConfirmation!,
                                        )
                                      : null,
                                  onDismissReminderTap:
                                      msg.reminderConfirmation != null
                                      ? () => ctrl.dismissNotificationReminder(
                                          msg
                                              .reminderConfirmation!
                                              .notificationId,
                                        )
                                      : null,
                                ),
                              );
                            }),

                            const SizedBox(height: 6),

                            // Voice controls row (Talk, Interrupt/Stop Speaking, New Topic)
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 22,
                              runSpacing: 12,
                              children: [
                                VoiceControlButton(
                                  icon: ctrl.isMicListening
                                      ? Icons.mic_rounded
                                      : Icons.mic_none_rounded,
                                  label: ctrl.isMicListening
                                      ? 'Listening'
                                      : 'Talk',
                                  isHighlighted: ctrl.isMicListening,
                                  onTap: () {
                                    ctrl.startMicrophoneListening();
                                  },
                                ),
                                VoiceControlButton(
                                  icon: ctrl.isSpeaking
                                      ? Icons.stop_rounded
                                      : (isPaused
                                            ? Icons.play_arrow_rounded
                                            : Icons.pause_rounded),
                                  label: ctrl.isSpeaking
                                      ? 'Stop Speaking'
                                      : (isPaused ? 'Resume' : 'Interrupt'),
                                  isHighlighted: isPaused || ctrl.isSpeaking,
                                  onTap: ctrl.toggleInterruptListening,
                                ),
                                VoiceControlButton(
                                  icon: Icons.refresh_rounded,
                                  label: 'New Topic',
                                  onTap: () {
                                    ctrl.startNewTopic();
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                          ],
                        ),
                      ),
                    ),

                    // Bottom suggestion pill & command composer dock
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          QuickSuggestionPill(
                            label: 'Schedule workout at 6 PM',
                            onTap: () =>
                                _handleSubmit('Schedule workout at 6 PM'),
                          ),
                          const SizedBox(height: 10),
                          CommandInputBar(
                            controller: _inputController,
                            onSubmit: _handleSubmit,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ActiveVoiceContextBanner extends StatelessWidget {
  const _ActiveVoiceContextBanner({
    required this.sourceApp,
    required this.sender,
    required this.isSpeaking,
    required this.isMicListening,
    required this.onStopSpeaking,
    required this.onEndSession,
  });

  final String sourceApp;
  final String sender;
  final bool isSpeaking;
  final bool isMicListening;
  final VoidCallback onStopSpeaking;
  final VoidCallback onEndSession;

  @override
  Widget build(BuildContext context) {
    final badgeText = isMicListening
        ? 'Listening'
        : (isSpeaking ? 'Speaking' : 'Voice Active');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.accentPeach.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
            decoration: BoxDecoration(
              color: AppColors.accentBrownFill,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badgeText,
              style: AppTypography.timestamp.copyWith(
                color: AppColors.accentPeach,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$sourceApp · $sender',
              style: AppTypography.caption.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isSpeaking)
            TextButton(
              onPressed: onStopSpeaking,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(
                'Stop',
                style: AppTypography.timestamp.copyWith(
                  color: AppColors.accentPeach,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          IconButton(
            onPressed: onEndSession,
            tooltip: 'End voice conversation',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            icon: const Icon(
              Icons.close_rounded,
              size: 16,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
