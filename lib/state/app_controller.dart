import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/utils/command_parser.dart';
import '../core/utils/time_formatter.dart';
import '../models/app_settings.dart';
import '../models/chat_message.dart';
import '../models/flashcard.dart';
import '../models/monitored_notification.dart';
import '../models/notification_intelligence.dart';
import '../models/reminder_item.dart';
import '../models/voice_conversation_session.dart';
import '../services/claude_ai_service.dart';
import '../services/notification_intelligence_service.dart';
import '../services/notification_monitor_service.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import '../services/voice_action_orchestrator.dart';
import '../services/voice_announcement_policy.dart';
import '../services/voice_service.dart';
import 'seed_data.dart';

enum AssistantListeningState {
  listening,
  paused,
  processing,
  speaking,
}

class AppController extends ChangeNotifier {
  AppController({
    StorageService? storage,
    NotificationService? notifications,
    NotificationMonitorService? notificationMonitor,
    NotificationIntelligenceService? intelligenceService,
    VoiceService? voice,
  }) : _storage = storage ?? StorageService(),
       _notifications = notifications ?? NotificationService(),
       _notificationMonitor =
           notificationMonitor ?? NotificationMonitorService(),
       _intelligenceService =
           intelligenceService ?? NotificationIntelligenceService(),
       _voice = voice ?? VoiceService();

  static const int _maxStoredMonitoredNotifications = 100;
  static const Duration _duplicateContentWindow = Duration(seconds: 15);

  final StorageService _storage;
  final NotificationService _notifications;
  final NotificationMonitorService _notificationMonitor;
  final NotificationIntelligenceService _intelligenceService;
  final VoiceService _voice;

  StreamSubscription<MonitoredNotification>? _monitorSubscription;

  bool _isInitialized = false;
  int _selectedTabIndex = 0;
  AssistantListeningState _listeningState = AssistantListeningState.listening;
  String? _speakingMessageId;
  bool _notificationAccessGranted = false;
  bool _notificationListenerConnected = false;

  // Phase 2 Voice Notification Agent state
  VoiceConversationSession? _activeVoiceSession;
  bool _isMicListening = false;
  String _liveTranscript = '';
  String? _voiceErrorMessage;
  String? _lastAnnouncementText;
  String? _lastAnnouncementSkipReason;
  final Set<String> _announcedNotificationIds = <String>{};
  final Set<String> _announcedContentSignatures = <String>{};

  List<ReminderItem> _reminders = SeedData.initialReminders();
  List<ChatMessage> _messages = SeedData.initialMessages();
  List<StudyFlashcard> _flashcards = SeedData.pythonFlashcards();
  List<MonitoredNotification> _monitoredNotifications = const [];
  AppSettings _settings = const AppSettings();

  bool get isInitialized => _isInitialized;
  int get selectedTabIndex => _selectedTabIndex;
  AssistantListeningState get listeningState => _listeningState;
  String? get speakingMessageId => _speakingMessageId;
  bool get isSpeaking => _listeningState == AssistantListeningState.speaking;
  bool get isMicListening => _isMicListening;
  String get liveTranscript => _liveTranscript;
  String? get voiceErrorMessage => _voiceErrorMessage;
  String? get lastAnnouncementText => _lastAnnouncementText;
  String? get lastAnnouncementSkipReason => _lastAnnouncementSkipReason;
  VoiceConversationSession? get activeVoiceSession => _activeVoiceSession;
  bool get isNotificationMonitoringSupported =>
      _notificationMonitor.isSupported;
  bool get notificationAccessGranted => _notificationAccessGranted;
  bool get notificationListenerConnected => _notificationListenerConnected;
  bool get hasClaudeApiKey => _intelligenceService.hasClaudeApiKey(
    runtimeApiKey: _settings.claudeApiKey,
  );
  List<ReminderItem> get reminders => List.unmodifiable(_reminders);
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  List<StudyFlashcard> get flashcards => List.unmodifiable(_flashcards);
  List<MonitoredNotification> get monitoredNotifications =>
      List.unmodifiable(_monitoredNotifications);
  AppSettings get settings => _settings;

  int get activeReminderCount =>
      _reminders.where((item) => !item.isCompleted).length;

  int get unreadMonitoredCount =>
      _monitoredNotifications.where((item) => !item.isRead).length;

  int get importantMonitoredCount => _monitoredNotifications
      .where((item) => item.intelligence?.priority.isImportant ?? false)
      .length;

  int get pendingReminderSuggestionCount => _monitoredNotifications
      .where((item) => item.intelligence?.hasActionableReminderPrompt ?? false)
      .length;

  int get reviewedFlashcardsCount =>
      _flashcards.where((card) => card.isReviewed).length;

  String get listeningStatusText {
    if (_isMicListening) {
      return _liveTranscript.isNotEmpty
          ? 'Heard: "$_liveTranscript"'
          : 'Listening to you...';
    }
    switch (_listeningState) {
      case AssistantListeningState.listening:
        return _activeVoiceSession != null && _activeVoiceSession!.isActive
            ? 'Voice Chat Active · Tap Mic to Reply'
            : 'Bee is Listening......';
      case AssistantListeningState.paused:
        return 'Bee is Paused';
      case AssistantListeningState.processing:
        return 'Bee is Thinking...';
      case AssistantListeningState.speaking:
        return 'Bee is Speaking...';
    }
  }

  Future<void> initialize() async {
    if (_isInitialized) return;
    await _notifications.init();

    final savedSettings = await _storage.loadSettings();
    final savedReminders = await _storage.loadReminders();
    final savedMessages = await _storage.loadMessages();
    final savedFlashcards = await _storage.loadFlashcards();
    final savedMonitored = await _storage.loadMonitoredNotifications();

    if (savedSettings != null) _settings = savedSettings;
    if (savedReminders != null && savedReminders.isNotEmpty) {
      _reminders = savedReminders;
    }
    if (savedMessages != null && savedMessages.isNotEmpty) {
      _messages = savedMessages;
    }
    if (savedFlashcards != null && savedFlashcards.isNotEmpty) {
      _flashcards = savedFlashcards;
    }
    if (savedMonitored != null) {
      _monitoredNotifications = savedMonitored;
    }

    await _voice.init(
      speechRate: _settings.ttsSpeechRate,
      volume: _settings.ttsVolume,
      onComplete: _handleSpeechFinished,
    );

    _listeningState = _settings.autoListenOnLaunch
        ? AssistantListeningState.listening
        : AssistantListeningState.paused;

    if (_settings.notificationsEnabled) {
      for (final item in _reminders) {
        if (!item.isCompleted) {
          await _notifications.scheduleReminder(item);
        }
      }
    }

    await _syncBackgroundConfig();
    _notificationMonitor.setTalkToBeeHandler(_handleTalkToBeeNotificationTap);
    _startNotificationMonitorStream();
    await refreshNotificationMonitorStatus(notify: false);

    final pendingTalkId =
        await _notificationMonitor.consumePendingTalkToBeeNotification();
    if (pendingTalkId != null) {
      await startVoiceConversationForNotification(pendingTalkId);
    }

    _isInitialized = true;
    notifyListeners();
  }

  Future<void> _handleTalkToBeeNotificationTap(String notificationId) async {
    await refreshNotificationMonitorStatus(notify: false);
    await startVoiceConversationForNotification(notificationId);
  }

  Future<void> _syncBackgroundConfig() {
    return _notificationMonitor.syncBackgroundConfig(
      monitoringEnabled: _settings.notificationMonitoringEnabled,
      aiEnabled: _settings.aiIntelligenceEnabled,
      ignoreLowPrioritySocial: _settings.ignoreLowPrioritySocial,
      monitoredSources: _settings.monitoredSources,
      claudeApiKey: _settings.claudeApiKey,
    );
  }

  void _startNotificationMonitorStream() {
    _monitorSubscription?.cancel();
    _monitorSubscription = _notificationMonitor.notificationStream.listen(
      (item) {
        handleIncomingNotification(item);
      },
    );
  }

  Future<void> refreshNotificationMonitorStatus({bool notify = true}) async {
    final granted = await _notificationMonitor.isPermissionGranted();
    final connected = granted
        ? await _notificationMonitor.isServiceConnected()
        : false;

    final statusChanged =
        granted != _notificationAccessGranted ||
        connected != _notificationListenerConnected;

    _notificationAccessGranted = granted;
    _notificationListenerConnected = connected;

    var addedItems = <MonitoredNotification>[];
    if (granted && _settings.notificationMonitoringEnabled) {
      final pending = await _notificationMonitor.drainPendingNotifications();
      if (pending.isNotEmpty) {
        addedItems = _ingestBatch(pending);
        if (addedItems.isNotEmpty) {
          await _storage.saveMonitoredNotifications(_monitoredNotifications);
        }
      }
    }

    if (notify && (statusChanged || addedItems.isNotEmpty)) {
      notifyListeners();
    }

    if (addedItems.isNotEmpty) {
      // Background-drained notifications do not burst-speak all at once unless
      // the user taps "Talk to Bee".
      await _processNotificationsIntelligence(
        addedItems,
        allowVoiceAnnouncement: false,
      );
    }
  }

  Future<bool> openNotificationAccessSettings() {
    return _notificationMonitor.openNotificationAccessSettings();
  }

  Future<int> syncActiveNotifications() async {
    await refreshNotificationMonitorStatus(notify: false);
    if (!_notificationAccessGranted ||
        !_settings.notificationMonitoringEnabled) {
      notifyListeners();
      return 0;
    }

    final active = await _notificationMonitor.getActiveNotifications();
    final addedItems = _ingestBatch(active);
    if (addedItems.isNotEmpty) {
      await _storage.saveMonitoredNotifications(_monitoredNotifications);
    }
    notifyListeners();

    if (addedItems.isNotEmpty) {
      await _processNotificationsIntelligence(
        addedItems,
        allowVoiceAnnouncement: false,
      );
    }
    return addedItems.length;
  }

  /// Evaluates an incoming Android notification against the user's monitoring
  /// toggle & selected app sources, deduplicates, stores, runs AI intelligence
  /// classification, and triggers a policy-gated voice announcement if eligible.
  Future<bool> handleIncomingNotification(
    MonitoredNotification item, {
    bool runAiAnalysis = true,
    bool allowVoiceAnnouncement = true,
    DeviceAudioAndLockState? deviceStateOverride,
    DateTime? now,
  }) async {
    if (!_settings.notificationMonitoringEnabled) return false;
    if (!_settings.isSourceMonitored(item.source)) return false;

    debugPrint(
      '[BeeNotifDiag] [Stage 4] Source filter passed source=${item.source.name} pkg=${item.packageName}',
    );

    final accepted = _ingestBatch([item]);
    if (accepted.isEmpty) return false;

    notifyListeners();
    await _storage.saveMonitoredNotifications(_monitoredNotifications);

    if (runAiAnalysis) {
      await _processNotificationsIntelligence(
        accepted,
        allowVoiceAnnouncement: allowVoiceAnnouncement,
        deviceStateOverride: deviceStateOverride,
        now: now,
      );
    }
    return true;
  }

  Future<void> _processNotificationsIntelligence(
    List<MonitoredNotification> items, {
    required bool allowVoiceAnnouncement,
    DeviceAudioAndLockState? deviceStateOverride,
    DateTime? now,
  }) async {
    var updatedAny = false;
    var addedChatAny = false;
    MonitoredNotification? latestAnnouncementCandidate;

    for (final item in items) {
      NotificationIntelligence analysed;
      final existingIntel = item.intelligence;
      if (existingIntel != null && existingIntel.processingStatus.isFinalized) {
        analysed = _intelligenceService.enrichWithReminderSuggestion(
          notification: item,
          intelligence: existingIntel,
          existingReminders: _reminders,
          now: now,
        );
      } else {
        analysed = await _intelligenceService.analyse(
          notification: item,
          existingReminders: _reminders,
          aiEnabled: _settings.aiIntelligenceEnabled,
          ignoreLowPrioritySocial: _settings.ignoreLowPrioritySocial,
          runtimeApiKey: _settings.claudeApiKey,
          now: now,
        );
      }

      MonitoredNotification updatedNotification = item.copyWith(
        intelligence: analysed,
      );
      final idx = _monitoredNotifications.indexWhere((n) => n.id == item.id);
      if (idx != -1) {
        final next = [..._monitoredNotifications];
        updatedNotification = next[idx].copyWith(intelligence: analysed);
        next[idx] = updatedNotification;
        _monitoredNotifications = next;
        updatedAny = true;
      }

      if (analysed.hasActionableReminderPrompt &&
          analysed.confirmationPrompt != null) {
        final appended = _appendReminderConfirmationChat(
          notification: updatedNotification,
          intelligence: analysed,
          now: now,
        );
        if (appended) addedChatAny = true;
      }

      if (allowVoiceAnnouncement) {
        latestAnnouncementCandidate = updatedNotification;
      }
    }

    if (updatedAny) {
      await _storage.saveMonitoredNotifications(_monitoredNotifications);
      debugPrint(
        '[BeeNotifDiag] [Stage 7] Result saved totalMonitored=${_monitoredNotifications.length}',
      );
    }
    if (addedChatAny) {
      await _storage.saveMessages(_messages);
    }
    if (updatedAny || addedChatAny) {
      notifyListeners();
    }

    if (latestAnnouncementCandidate != null &&
        (_isInitialized || deviceStateOverride != null)) {
      await _maybeAnnounceNotification(
        latestAnnouncementCandidate,
        deviceStateOverride: deviceStateOverride,
        now: now,
      );
    }
  }

  Future<VoiceAnnouncementDecision> _maybeAnnounceNotification(
    MonitoredNotification notification, {
    DeviceAudioAndLockState? deviceStateOverride,
    DateTime? now,
  }) async {
    final deviceState =
        deviceStateOverride ??
        (_notificationAccessGranted
            ? await _notificationMonitor.getDeviceAudioAndLockState()
            : const DeviceAudioAndLockState());

    final decision = VoiceAnnouncementPolicy.evaluate(
      notification: notification,
      settings: _settings,
      deviceState: deviceState,
      announcedIds: _announcedNotificationIds,
      announcedContentSignatures: _announcedContentSignatures,
      now: now,
    );

    if (!decision.shouldSpeak || decision.spokenText == null) {
      _lastAnnouncementSkipReason = decision.skipReason;
      notifyListeners();
      return decision;
    }

    _announcedNotificationIds.add(notification.id);
    _announcedContentSignatures.add(notification.contentSignature);
    _lastAnnouncementText = decision.spokenText;
    _lastAnnouncementSkipReason = null;

    // Only establish an interactive voice context if unlocked or explicitly allowed.
    if (!decision.isPrivacyMasked) {
      _activeVoiceSession = VoiceConversationSession.fromNotification(
        notification: notification,
        openingPrompt: decision.spokenText!,
        initialPendingAction: VoiceActionOrchestrator.buildInitialPendingAction(
          notification,
        ),
        now: now,
      );
    }

    await _speakInternal(decision.spokenText!);
    return decision;
  }

  /// Starts an isolated two-way voice conversation anchored to one specific
  /// notification (e.g. when tapping "Talk to Bee" from Live Feed or Android alert).
  Future<void> startVoiceConversationForNotification(
    String notificationId, {
    bool autoSpeak = true,
    DateTime? now,
  }) async {
    final match = _monitoredNotifications.where((n) => n.id == notificationId);
    if (match.isEmpty) return;

    final notification = match.first;
    final reference = now ?? DateTime.now();

    await stopSpeaking();
    await stopMicrophoneListening();
    _voiceErrorMessage = null;
    _liveTranscript = '';

    final openingPrompt = VoiceAnnouncementPolicy.buildNaturalAnnouncement(
      notification,
      now: reference,
    );
    final pendingAction = VoiceActionOrchestrator.buildInitialPendingAction(
      notification,
    );

    // Replace any prior session cleanly so Bee never mixes notifications.
    _activeVoiceSession = VoiceConversationSession.fromNotification(
      notification: notification,
      openingPrompt: openingPrompt,
      initialPendingAction: pendingAction,
      now: reference,
    );

    _selectedTabIndex = 0;

    final msg = ChatMessage(
      id: 'msg_voice_open_${notification.id}_${reference.millisecondsSinceEpoch}',
      sender: MessageSender.companion,
      text: openingPrompt,
      timestampLabel: TimeFormatter.format24Hour(reference),
      highlights: [notification.appName, notification.title],
    );
    _messages = [..._messages, msg];
    notifyListeners();
    await _storage.saveMessages(_messages);

    if (autoSpeak && _settings.ttsEnabled) {
      _lastAnnouncementText = openingPrompt;
      await _speakInternal(openingPrompt);
    }
  }

  /// Starts microphone speech recognition. Interrupts Bee immediately if she is
  /// currently speaking.
  Future<bool> startMicrophoneListening() async {
    if (_isMicListening) {
      await stopMicrophoneListening();
      return false;
    }

    // Interrupt TTS immediately when user initiates speaking.
    if (_listeningState == AssistantListeningState.speaking ||
        _voice.isSpeaking) {
      await stopSpeaking();
    }

    _voiceErrorMessage = null;
    _liveTranscript = '';
    _isMicListening = true;
    _listeningState = AssistantListeningState.listening;
    notifyListeners();

    final started = await _voice.startListening(
      onPartialResult: (partial) {
        _liveTranscript = partial;
        notifyListeners();
      },
      onFinalResult: (finalText) {
        _isMicListening = false;
        _liveTranscript = finalText;
        notifyListeners();
        handleVoiceUserResponse(finalText);
      },
      onError: (err) {
        _isMicListening = false;
        _voiceErrorMessage =
            'Speech recognition error ($err). Tap the mic to retry or type below.';
        _listeningState = AssistantListeningState.paused;
        notifyListeners();
      },
      onDone: () {
        if (_isMicListening) {
          _isMicListening = false;
          notifyListeners();
        }
      },
    );

    if (!started) {
      _isMicListening = false;
      _voiceErrorMessage ??=
          'Microphone speech recognition is unavailable. You can still type commands below.';
      _listeningState = AssistantListeningState.paused;
      notifyListeners();
      return false;
    }
    return true;
  }

  Future<void> stopMicrophoneListening() async {
    if (!_isMicListening) return;
    _isMicListening = false;
    await _voice.stopListening();
    notifyListeners();
  }

  Future<void> stopSpeaking() async {
    await _voice.stop();
    _speakingMessageId = null;
    if (_listeningState == AssistantListeningState.speaking) {
      _listeningState = AssistantListeningState.paused;
    }
    notifyListeners();
  }

  void endVoiceConversation() {
    _voice.stop();
    _voice.stopListening();
    _isMicListening = false;
    _liveTranscript = '';
    _voiceErrorMessage = null;
    _speakingMessageId = null;
    _activeVoiceSession = null;
    _listeningState = AssistantListeningState.listening;
    notifyListeners();
  }

  /// Handles a spoken (or typed during active voice session) user turn using
  /// Claude AI NLU with active notification session context and offline fallback.
  Future<void> handleVoiceUserResponse(
    String transcript, {
    bool speakReply = true,
    DateTime? now,
  }) async {
    final text = transcript.trim();
    if (text.isEmpty) return;

    final session = _activeVoiceSession;
    if (session == null || !session.isActive) {
      await submitCommand(text);
      return;
    }

    final reference = now ?? DateTime.now();
    await _voice.stop();
    _speakingMessageId = null;
    _isMicListening = false;
    _liveTranscript = '';
    _voiceErrorMessage = null;

    _messages = [
      ..._messages,
      ChatMessage(
        id: 'msg_vu_${reference.millisecondsSinceEpoch}',
        sender: MessageSender.user,
        text: text,
        timestampLabel: TimeFormatter.format24Hour(reference),
      ),
    ];
    _listeningState = AssistantListeningState.processing;
    notifyListeners();

    VoiceTurnAiResponse aiTurn;
    final claude = _intelligenceService.claudeService;
    if (_settings.aiIntelligenceEnabled &&
        claude.hasApiKey(runtimeApiKey: _settings.claudeApiKey)) {
      try {
        aiTurn = await claude.understandVoiceTurn(
          session: session,
          userTranscript: text,
          runtimeApiKey: _settings.claudeApiKey,
          now: reference,
        );
      } on ClaudeAiException {
        aiTurn = VoiceActionOrchestrator.understandOffline(
          session: session,
          userTranscript: text,
        );
      } catch (_) {
        aiTurn = VoiceActionOrchestrator.understandOffline(
          session: session,
          userTranscript: text,
        );
      }
    } else {
      aiTurn = VoiceActionOrchestrator.understandOffline(
        session: session,
        userTranscript: text,
      );
    }

    final outcome = VoiceActionOrchestrator.applyTurn(
      session: session,
      userTranscript: text,
      aiResponse: aiTurn,
      now: reference,
    );

    _activeVoiceSession = outcome.updatedSession.isActive
        ? outcome.updatedSession
        : null;

    if (outcome.shouldCreateLocalReminder &&
        outcome.reminderScheduledAt != null) {
      await confirmNotificationReminder(
        session.notificationId,
        customScheduledAt: outcome.reminderScheduledAt,
        customTitle: outcome.reminderTitle,
      );
    }

    if (outcome.shouldIgnoreNotification) {
      await markMonitoredNotificationRead(session.notificationId);
      await dismissNotificationReminder(session.notificationId);
    }

    final replyMsg = ChatMessage(
      id: 'msg_vc_${DateTime.now().millisecondsSinceEpoch}',
      sender: MessageSender.companion,
      text: outcome.spokenReply,
      timestampLabel: TimeFormatter.format24Hour(reference),
      highlights: [
        session.sender,
        if (outcome.preparedDraft?.draftMessage != null)
          outcome.preparedDraft!.draftMessage!,
      ],
    );
    _messages = [..._messages, replyMsg];
    _listeningState = AssistantListeningState.listening;
    notifyListeners();
    await _storage.saveMessages(_messages);

    if (speakReply && _settings.ttsEnabled) {
      await _speakInternal(outcome.spokenReply, messageId: replyMsg.id);
    }
  }

  Future<void> _speakInternal(String text, {String? messageId}) async {
    _speakingMessageId = messageId ?? 'voice_agent_speech';
    _listeningState = AssistantListeningState.speaking;
    notifyListeners();
    await _voice.speak(
      text,
      speechRate: _settings.ttsSpeechRate,
      volume: _settings.ttsVolume,
    );
  }

  bool _appendReminderConfirmationChat({
    required MonitoredNotification notification,
    required NotificationIntelligence intelligence,
    DateTime? now,
  }) {
    final alreadyInChat = _messages.any(
      (m) => m.reminderConfirmation?.notificationId == notification.id,
    );
    if (alreadyInChat) return false;

    final timestamp = now ?? DateTime.now();
    final reminderTitle =
        intelligence.suggestedReminderTitle ?? notification.title;
    final highlights = <String>[
      reminderTitle,
      notification.appName,
      if (intelligence.suggestedReminderAt != null)
        TimeFormatter.format12Hour(intelligence.suggestedReminderAt!),
    ];

    final msg = ChatMessage(
      id: 'msg_notif_${notification.id}_${timestamp.millisecondsSinceEpoch}',
      sender: MessageSender.companion,
      text: intelligence.confirmationPrompt!,
      timestampLabel: TimeFormatter.format24Hour(timestamp),
      highlights: highlights,
      reminderConfirmation: ReminderConfirmationPayload(
        notificationId: notification.id,
        title: reminderTitle,
        sourceAppName: notification.appName,
        categoryLabel: intelligence.category.label,
        priority: intelligence.priority,
        isDateTimeClear: intelligence.isDateTimeClear,
        suggestedReminderAt: intelligence.suggestedReminderAt,
        suggestedEventAt: intelligence.suggestedEventAt,
        status: intelligence.reminderStatus,
      ),
    );

    _messages = [..._messages, msg];
    return true;
  }

  Future<ReminderItem?> confirmNotificationReminder(
    String notificationId, {
    DateTime? customScheduledAt,
    String? customTitle,
  }) async {
    final index = _monitoredNotifications.indexWhere(
      (n) => n.id == notificationId,
    );
    if (index == -1) return null;

    final item = _monitoredNotifications[index];
    final intel = item.intelligence;
    if (intel == null) return null;

    final targetTime = customScheduledAt ?? intel.suggestedReminderAt;
    if (targetTime == null) return null;

    final title = (customTitle?.trim().isNotEmpty == true)
        ? customTitle!.trim()
        : (intel.suggestedReminderTitle?.trim().isNotEmpty == true
              ? intel.suggestedReminderTitle!.trim()
              : (item.title.isNotEmpty ? item.title : intel.category.label));

    if (NotificationIntelligenceService.hasDuplicateReminder(
      title: title,
      targetTime: targetTime,
      eventTime: intel.suggestedEventAt,
      existingReminders: _reminders,
    )) {
      _updateNotificationReminderStatus(
        notificationId: notificationId,
        status: ReminderSuggestionStatus.duplicateSkipped,
      );
      await _storage.saveMonitoredNotifications(_monitoredNotifications);
      await _storage.saveMessages(_messages);
      notifyListeners();
      return null;
    }

    final reminderCategory =
        NotificationIntelligenceService.mapReminderCategory(intel.category);
    final notes =
        'From ${item.appName} (${intel.category.label}) · ${intel.shortSummary}';

    final created = await _createAndScheduleReminder(
      title: title,
      scheduledAt: targetTime,
      notes: notes,
      category: reminderCategory,
    );

    _updateNotificationReminderStatus(
      notificationId: notificationId,
      status: ReminderSuggestionStatus.confirmed,
      createdReminderId: created.id,
      confirmedAt: targetTime,
    );
    await _storage.saveMonitoredNotifications(_monitoredNotifications);
    await _storage.saveMessages(_messages);
    notifyListeners();
    return created;
  }

  Future<void> dismissNotificationReminder(String notificationId) async {
    _updateNotificationReminderStatus(
      notificationId: notificationId,
      status: ReminderSuggestionStatus.dismissed,
    );
    notifyListeners();
    await _storage.saveMonitoredNotifications(_monitoredNotifications);
    await _storage.saveMessages(_messages);
  }

  Future<void> reanalyseNotification(
    String notificationId, {
    DateTime? now,
  }) async {
    final index = _monitoredNotifications.indexWhere(
      (n) => n.id == notificationId,
    );
    if (index == -1) return;
    final target = _monitoredNotifications[index].copyWith(
      intelligence: const NotificationIntelligence(
        category: NotificationIntelligenceCategory.generalNotifications,
        priority: NotificationPriority.medium,
        shortSummary: 'Re-analysing...',
        originalText: '',
        processingStatus: AiProcessingStatus.pending,
      ),
    );
    final next = [..._monitoredNotifications];
    next[index] = target;
    _monitoredNotifications = next;
    notifyListeners();

    await _processNotificationsIntelligence(
      [target],
      allowVoiceAnnouncement: false,
      now: now,
    );
  }

  void _updateNotificationReminderStatus({
    required String notificationId,
    required ReminderSuggestionStatus status,
    String? createdReminderId,
    DateTime? confirmedAt,
  }) {
    _monitoredNotifications = _monitoredNotifications.map((n) {
      if (n.id != notificationId || n.intelligence == null) return n;
      return n.copyWith(
        intelligence: n.intelligence!.copyWith(
          reminderStatus: status,
          createdReminderId: createdReminderId,
          suggestedReminderAt: confirmedAt,
        ),
      );
    }).toList();

    _messages = _messages.map((m) {
      final conf = m.reminderConfirmation;
      if (conf == null || conf.notificationId != notificationId) return m;
      return m.copyWith(
        reminderConfirmation: conf.copyWith(
          status: status,
          suggestedReminderAt: confirmedAt ?? conf.suggestedReminderAt,
        ),
      );
    }).toList();
  }

  List<MonitoredNotification> _ingestBatch(
    List<MonitoredNotification> incoming,
  ) {
    if (incoming.isEmpty) return const [];

    final existingIds = _monitoredNotifications.map((e) => e.id).toSet();
    final existingSignatures = _monitoredNotifications
        .map((e) => e.dedupeKey)
        .toSet();

    final accepted = <MonitoredNotification>[];
    for (final item in incoming) {
      if (!_settings.isSourceMonitored(item.source)) continue;
      if (item.title.isEmpty && item.body.isEmpty) continue;
      if (existingIds.contains(item.id) ||
          existingSignatures.contains(item.dedupeKey)) {
        continue;
      }

      final isNearDuplicate =
          _monitoredNotifications.any(
            (existing) =>
                existing.contentSignature == item.contentSignature &&
                existing.receivedAt.difference(item.receivedAt).abs() <=
                    _duplicateContentWindow,
          ) ||
          accepted.any(
            (existing) =>
                existing.contentSignature == item.contentSignature &&
                existing.receivedAt.difference(item.receivedAt).abs() <=
                    _duplicateContentWindow,
          );
      if (isNearDuplicate) continue;

      existingIds.add(item.id);
      existingSignatures.add(item.dedupeKey);
      accepted.add(item);
    }

    if (accepted.isEmpty) return const [];

    final merged = [...accepted, ..._monitoredNotifications]
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    _monitoredNotifications = merged
        .take(_maxStoredMonitoredNotifications)
        .toList();
    return accepted;
  }

  Future<void> toggleMonitoredSource(MonitoredAppSource source) async {
    final current = [..._settings.monitoredSources];
    if (current.contains(source.name)) {
      current.remove(source.name);
    } else {
      current.add(source.name);
    }
    await updateSettings(_settings.copyWith(monitoredSources: current));
  }

  Future<void> markMonitoredNotificationRead(String id) async {
    var changed = false;
    _monitoredNotifications = _monitoredNotifications.map((n) {
      if (n.id == id && !n.isRead) {
        changed = true;
        return n.copyWith(isRead: true);
      }
      return n;
    }).toList();
    if (!changed) return;
    notifyListeners();
    await _storage.saveMonitoredNotifications(_monitoredNotifications);
  }

  Future<void> markAllMonitoredNotificationsRead() async {
    if (unreadMonitoredCount == 0) return;
    _monitoredNotifications = _monitoredNotifications
        .map((n) => n.isRead ? n : n.copyWith(isRead: true))
        .toList();
    notifyListeners();
    await _storage.saveMonitoredNotifications(_monitoredNotifications);
  }

  Future<void> deleteMonitoredNotification(String id) async {
    final next = _monitoredNotifications.where((n) => n.id != id).toList();
    if (next.length == _monitoredNotifications.length) return;
    _monitoredNotifications = next;
    notifyListeners();
    await _storage.saveMonitoredNotifications(_monitoredNotifications);
  }

  Future<void> clearMonitoredNotifications() async {
    if (_monitoredNotifications.isEmpty) return;
    _monitoredNotifications = const [];
    notifyListeners();
    await _storage.saveMonitoredNotifications(_monitoredNotifications);
  }

  void setTabIndex(int index) {
    if (index == _selectedTabIndex) return;
    _selectedTabIndex = index;
    notifyListeners();
  }

  void toggleInterruptListening() {
    if (_isMicListening) {
      _isMicListening = false;
      _voice.stopListening();
      _listeningState = AssistantListeningState.paused;
    } else if (_listeningState == AssistantListeningState.speaking) {
      _voice.stop();
      _speakingMessageId = null;
      _listeningState = AssistantListeningState.paused;
    } else if (_listeningState == AssistantListeningState.listening ||
        _listeningState == AssistantListeningState.processing) {
      _listeningState = AssistantListeningState.paused;
    } else {
      _listeningState = AssistantListeningState.listening;
    }
    notifyListeners();
  }

  Future<void> startNewTopic() async {
    await _voice.stop();
    await _voice.stopListening();
    _isMicListening = false;
    _liveTranscript = '';
    _voiceErrorMessage = null;
    _activeVoiceSession = null;
    _speakingMessageId = null;
    final nowLabel = TimeFormatter.format24Hour(DateTime.now());
    _messages = [
      ChatMessage(
        id: 'msg_topic_${DateTime.now().millisecondsSinceEpoch}',
        sender: MessageSender.companion,
        text:
            'Started a fresh topic. Ask about your scheduled reminders, queue a new task, or open your Python Study Session flashcards.',
        timestampLabel: nowLabel,
        highlights: const ['Python Study Session'],
      ),
    ];
    _listeningState = AssistantListeningState.listening;
    notifyListeners();
    await _storage.saveMessages(_messages);
  }

  Future<void> toggleSpeakMessage(ChatMessage message) async {
    if (!_settings.ttsEnabled) return;

    if (_speakingMessageId == message.id) {
      await _voice.stop();
      _speakingMessageId = null;
      _listeningState = AssistantListeningState.listening;
      notifyListeners();
      return;
    }

    await _speakInternal(message.text, messageId: message.id);
  }

  void _handleSpeechFinished() {
    if (_speakingMessageId != null ||
        _listeningState == AssistantListeningState.speaking) {
      _speakingMessageId = null;
      if (_listeningState == AssistantListeningState.speaking) {
        _listeningState = AssistantListeningState.listening;
      }
      notifyListeners();
    }
  }

  Future<void> submitCommand(String input) async {
    final text = input.trim();
    if (text.isEmpty) return;

    // If a contextual notification voice conversation is active, route through
    // the context-aware voice orchestrator so Bee remembers the notification!
    if (_activeVoiceSession != null && _activeVoiceSession!.isActive) {
      await handleVoiceUserResponse(text, speakReply: false);
      return;
    }

    await _voice.stop();
    _speakingMessageId = null;

    final now = DateTime.now();
    final timeLabel = TimeFormatter.format24Hour(now);

    final userMsg = ChatMessage(
      id: 'msg_u_${now.millisecondsSinceEpoch}',
      sender: MessageSender.user,
      text: text,
      timestampLabel: timeLabel,
    );

    _messages = [..._messages, userMsg];
    _listeningState = AssistantListeningState.processing;
    notifyListeners();

    await Future<void>.delayed(const Duration(milliseconds: 360));

    final nextNotifId = _nextNotificationId();
    final parsed = CommandParser.process(
      rawInput: text,
      existingReminders: _reminders,
      defaultSnoozeMinutes: _settings.defaultSnoozeMinutes,
      nextNotificationId: nextNotifId,
      monitoredNotifications: _monitoredNotifications,
      now: DateTime.now(),
    );

    if (parsed.createdReminder != null) {
      _reminders = [..._reminders, parsed.createdReminder!];
      await _storage.saveReminders(_reminders);
      if (_settings.notificationsEnabled) {
        await _notifications.scheduleReminder(parsed.createdReminder!);
      }
    }

    if (parsed.snoozeTargetId != null) {
      await snoozeReminder(
        parsed.snoozeTargetId!,
        minutes: parsed.snoozeMinutes ?? _settings.defaultSnoozeMinutes,
        silentMessageUpdate: true,
      );
    }

    final companionMsg = ChatMessage(
      id: 'msg_c_${DateTime.now().millisecondsSinceEpoch}',
      sender: MessageSender.companion,
      text: parsed.replyText,
      timestampLabel: TimeFormatter.format24Hour(DateTime.now()),
      highlights: parsed.highlights,
      flashcardAction: parsed.includeFlashcardAction
          ? FlashcardActionPayload(
              title: 'Drafted ${_flashcards.length} Flashcards',
              subtitle: 'Topics: Decorators & Generators',
              reminderId: SeedData.studyReminderId,
              snoozeMinutes: _settings.defaultSnoozeMinutes,
            )
          : null,
    );

    _messages = [..._messages, companionMsg];
    _listeningState = AssistantListeningState.listening;
    notifyListeners();
    await _storage.saveMessages(_messages);
  }

  Future<ReminderItem?> snoozeReminder(
    String reminderId, {
    int? minutes,
    bool silentMessageUpdate = false,
  }) async {
    final snoozeMins = minutes ?? _settings.defaultSnoozeMinutes;
    final index = _reminders.indexWhere((r) => r.id == reminderId);
    if (index == -1) return null;

    final existing = _reminders[index];
    final now = DateTime.now();
    final baseTime = existing.scheduledAt.isAfter(now)
        ? existing.scheduledAt
        : now;
    final updatedTime = baseTime.add(Duration(minutes: snoozeMins));
    final updated = existing.copyWith(
      scheduledAt: updatedTime,
      isCompleted: false,
      snoozeCount: existing.snoozeCount + 1,
    );

    final updatedList = [..._reminders];
    updatedList[index] = updated;
    _reminders = updatedList;

    if (!silentMessageUpdate) {
      final newTimeLabel = TimeFormatter.format12Hour(updatedTime);
      _messages = _messages.map((msg) {
        final payload = msg.flashcardAction;
        if (payload != null && payload.reminderId == reminderId) {
          return msg.copyWith(
            flashcardAction: payload.copyWith(snoozedUntilLabel: newTimeLabel),
          );
        }
        return msg;
      }).toList();
      await _storage.saveMessages(_messages);
    }

    notifyListeners();
    await _storage.saveReminders(_reminders);

    if (_settings.notificationsEnabled) {
      await _notifications.cancelReminder(updated.notificationId);
      await _notifications.scheduleReminder(updated);
    }
    return updated;
  }

  Future<void> addReminder({
    required String title,
    required DateTime scheduledAt,
    String notes = '',
    ReminderCategory category = ReminderCategory.personal,
    String? amountLabel,
  }) async {
    await _createAndScheduleReminder(
      title: title,
      scheduledAt: scheduledAt,
      notes: notes,
      category: category,
      amountLabel: amountLabel,
    );
    notifyListeners();
  }

  Future<ReminderItem> _createAndScheduleReminder({
    required String title,
    required DateTime scheduledAt,
    String notes = '',
    ReminderCategory category = ReminderCategory.personal,
    String? amountLabel,
  }) async {
    final item = ReminderItem(
      id: 'rem_${DateTime.now().millisecondsSinceEpoch}_${_reminders.length}',
      notificationId: _nextNotificationId(),
      title: title.trim(),
      scheduledAt: scheduledAt,
      notes: notes.trim(),
      category: category,
      amountLabel: (amountLabel?.trim().isEmpty ?? true)
          ? null
          : amountLabel!.trim(),
    );

    _reminders = [..._reminders, item];
    await _storage.saveReminders(_reminders);

    if (_settings.notificationsEnabled) {
      await _notifications.scheduleReminder(item);
    }
    return item;
  }

  Future<void> updateReminder(ReminderItem updated) async {
    final index = _reminders.indexWhere((r) => r.id == updated.id);
    if (index == -1) return;
    final next = [..._reminders];
    next[index] = updated;
    _reminders = next;
    notifyListeners();
    await _storage.saveReminders(_reminders);

    await _notifications.cancelReminder(updated.notificationId);
    if (_settings.notificationsEnabled && !updated.isCompleted) {
      await _notifications.scheduleReminder(updated);
    }
  }

  Future<void> toggleReminderCompleted(String reminderId) async {
    final index = _reminders.indexWhere((r) => r.id == reminderId);
    if (index == -1) return;
    final current = _reminders[index];
    final updated = current.copyWith(isCompleted: !current.isCompleted);
    await updateReminder(updated);
  }

  Future<void> deleteReminder(String reminderId) async {
    final index = _reminders.indexWhere((r) => r.id == reminderId);
    if (index == -1) return;
    final removed = _reminders[index];
    _reminders = _reminders.where((r) => r.id != reminderId).toList();
    notifyListeners();
    await _storage.saveReminders(_reminders);
    await _notifications.cancelReminder(removed.notificationId);
  }

  Future<void> markFlashcardReviewed(
    String cardId, {
    bool reviewed = true,
  }) async {
    _flashcards = _flashcards
        .map((c) => c.id == cardId ? c.copyWith(isReviewed: reviewed) : c)
        .toList();
    notifyListeners();
    await _storage.saveFlashcards(_flashcards);
  }

  Future<void> resetFlashcardProgress() async {
    _flashcards = _flashcards
        .map((c) => c.copyWith(isReviewed: false))
        .toList();
    notifyListeners();
    await _storage.saveFlashcards(_flashcards);
  }

  Future<void> updateSettings(AppSettings updated) async {
    final notifChanged =
        updated.notificationsEnabled != _settings.notificationsEnabled;
    final rateChanged = updated.ttsSpeechRate != _settings.ttsSpeechRate;
    final volumeChanged = updated.ttsVolume != _settings.ttsVolume;

    _settings = updated;
    notifyListeners();
    await _storage.saveSettings(updated);
    await _syncBackgroundConfig();

    if (rateChanged) {
      await _voice.setSpeechRate(updated.ttsSpeechRate);
    }
    if (volumeChanged) {
      await _voice.setVolume(updated.ttsVolume);
    }
    if (notifChanged) {
      if (updated.notificationsEnabled) {
        await _notifications.requestPermissions();
        for (final item in _reminders) {
          if (!item.isCompleted) {
            await _notifications.scheduleReminder(item);
          }
        }
      } else {
        await _notifications.cancelAll();
      }
    }
  }

  Future<bool> requestNotificationPermission() {
    return _notifications.requestPermissions();
  }

  Future<void> triggerTestNotification() async {
    await _notifications.requestPermissions();
    await _notifications.showImmediateNotification(
      id: 9999,
      title: 'Bee · LifeMate Companion',
      body: 'Python Study Session reminder notifications are active.',
    );
  }

  Future<void> resetDemoData() async {
    await _voice.stop();
    await _voice.stopListening();
    await _notifications.cancelAll();
    await _storage.clearAll();
    _speakingMessageId = null;
    _isMicListening = false;
    _liveTranscript = '';
    _voiceErrorMessage = null;
    _activeVoiceSession = null;
    _announcedNotificationIds.clear();
    _announcedContentSignatures.clear();
    _reminders = SeedData.initialReminders();
    _messages = SeedData.initialMessages();
    _flashcards = SeedData.pythonFlashcards();
    _monitoredNotifications = const [];
    _settings = const AppSettings();
    _listeningState = AssistantListeningState.listening;
    notifyListeners();
    await _syncBackgroundConfig();

    for (final item in _reminders) {
      await _notifications.scheduleReminder(item);
    }
  }

  int _nextNotificationId() {
    if (_reminders.isEmpty) return 101;
    final maxId = _reminders
        .map((r) => r.notificationId)
        .reduce((a, b) => a > b ? a : b);
    return maxId + 1;
  }

  @override
  void dispose() {
    _monitorSubscription?.cancel();
    _notificationMonitor.setTalkToBeeHandler(null);
    _voice.stop();
    _voice.stopListening();
    super.dispose();
  }
}
