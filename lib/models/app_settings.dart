import 'monitored_notification.dart';

class AppSettings {
  static const List<String> defaultMonitoredSources = [
    'gmail',
    'whatsapp',
    'instagram',
    'facebook',
  ];

  const AppSettings({
    this.userName = 'You',
    this.notificationsEnabled = true,
    this.autoListenOnLaunch = true,
    this.ttsEnabled = true,
    this.ttsSpeechRate = 0.5,
    this.ttsVolume = 1.0,
    this.defaultSnoozeMinutes = 15,
    this.notificationMonitoringEnabled = true,
    this.monitoredSources = defaultMonitoredSources,
    this.aiIntelligenceEnabled = true,
    this.ignoreLowPrioritySocial = true,
    this.claudeApiKey = '',
    this.voiceAnnouncementsEnabled = true,
    this.quietHoursEnabled = false,
    this.quietHoursStartMinutes = 22 * 60,
    this.quietHoursEndMinutes = 7 * 60,
    this.respectSilentAndDnd = true,
    this.allowSensitiveSpeechOnLockScreen = false,
  });

  final String userName;
  final bool notificationsEnabled;
  final bool autoListenOnLaunch;
  final bool ttsEnabled;
  final double ttsSpeechRate;
  final double ttsVolume;
  final int defaultSnoozeMinutes;
  final bool notificationMonitoringEnabled;
  final List<String> monitoredSources;
  final bool aiIntelligenceEnabled;
  final bool ignoreLowPrioritySocial;

  /// Optional user-configured Claude API key persisted privately on device.
  /// Never hardcoded in source code.
  final String claudeApiKey;

  /// Phase 2 Voice Notification Agent preferences.
  final bool voiceAnnouncementsEnabled;
  final bool quietHoursEnabled;
  final int quietHoursStartMinutes;
  final int quietHoursEndMinutes;
  final bool respectSilentAndDnd;
  final bool allowSensitiveSpeechOnLockScreen;

  bool isSourceMonitored(MonitoredAppSource source) {
    return monitoredSources.contains(source.name);
  }

  AppSettings copyWith({
    String? userName,
    bool? notificationsEnabled,
    bool? autoListenOnLaunch,
    bool? ttsEnabled,
    double? ttsSpeechRate,
    double? ttsVolume,
    int? defaultSnoozeMinutes,
    bool? notificationMonitoringEnabled,
    List<String>? monitoredSources,
    bool? aiIntelligenceEnabled,
    bool? ignoreLowPrioritySocial,
    String? claudeApiKey,
    bool? voiceAnnouncementsEnabled,
    bool? quietHoursEnabled,
    int? quietHoursStartMinutes,
    int? quietHoursEndMinutes,
    bool? respectSilentAndDnd,
    bool? allowSensitiveSpeechOnLockScreen,
  }) {
    return AppSettings(
      userName: userName ?? this.userName,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      autoListenOnLaunch: autoListenOnLaunch ?? this.autoListenOnLaunch,
      ttsEnabled: ttsEnabled ?? this.ttsEnabled,
      ttsSpeechRate: ttsSpeechRate ?? this.ttsSpeechRate,
      ttsVolume: ttsVolume ?? this.ttsVolume,
      defaultSnoozeMinutes: defaultSnoozeMinutes ?? this.defaultSnoozeMinutes,
      notificationMonitoringEnabled:
          notificationMonitoringEnabled ?? this.notificationMonitoringEnabled,
      monitoredSources: monitoredSources ?? this.monitoredSources,
      aiIntelligenceEnabled:
          aiIntelligenceEnabled ?? this.aiIntelligenceEnabled,
      ignoreLowPrioritySocial:
          ignoreLowPrioritySocial ?? this.ignoreLowPrioritySocial,
      claudeApiKey: claudeApiKey ?? this.claudeApiKey,
      voiceAnnouncementsEnabled:
          voiceAnnouncementsEnabled ?? this.voiceAnnouncementsEnabled,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietHoursStartMinutes:
          quietHoursStartMinutes ?? this.quietHoursStartMinutes,
      quietHoursEndMinutes: quietHoursEndMinutes ?? this.quietHoursEndMinutes,
      respectSilentAndDnd: respectSilentAndDnd ?? this.respectSilentAndDnd,
      allowSensitiveSpeechOnLockScreen:
          allowSensitiveSpeechOnLockScreen ??
          this.allowSensitiveSpeechOnLockScreen,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'userName': userName,
      'notificationsEnabled': notificationsEnabled,
      'autoListenOnLaunch': autoListenOnLaunch,
      'ttsEnabled': ttsEnabled,
      'ttsSpeechRate': ttsSpeechRate,
      'ttsVolume': ttsVolume,
      'defaultSnoozeMinutes': defaultSnoozeMinutes,
      'notificationMonitoringEnabled': notificationMonitoringEnabled,
      'monitoredSources': monitoredSources,
      'aiIntelligenceEnabled': aiIntelligenceEnabled,
      'ignoreLowPrioritySocial': ignoreLowPrioritySocial,
      'claudeApiKey': claudeApiKey,
      'voiceAnnouncementsEnabled': voiceAnnouncementsEnabled,
      'quietHoursEnabled': quietHoursEnabled,
      'quietHoursStartMinutes': quietHoursStartMinutes,
      'quietHoursEndMinutes': quietHoursEndMinutes,
      'respectSilentAndDnd': respectSilentAndDnd,
      'allowSensitiveSpeechOnLockScreen': allowSensitiveSpeechOnLockScreen,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final rawSources = json['monitoredSources'];
    final sources = rawSources is List
        ? rawSources.whereType<String>().toList()
        : defaultMonitoredSources;

    return AppSettings(
      userName: json['userName'] as String? ?? 'You',
      notificationsEnabled: json['notificationsEnabled'] as bool? ?? true,
      autoListenOnLaunch: json['autoListenOnLaunch'] as bool? ?? true,
      ttsEnabled: json['ttsEnabled'] as bool? ?? true,
      ttsSpeechRate: (json['ttsSpeechRate'] as num?)?.toDouble() ?? 0.5,
      ttsVolume: (json['ttsVolume'] as num?)?.toDouble() ?? 1.0,
      defaultSnoozeMinutes: json['defaultSnoozeMinutes'] as int? ?? 15,
      notificationMonitoringEnabled:
          json['notificationMonitoringEnabled'] as bool? ?? true,
      monitoredSources: sources,
      aiIntelligenceEnabled: json['aiIntelligenceEnabled'] as bool? ?? true,
      ignoreLowPrioritySocial: json['ignoreLowPrioritySocial'] as bool? ?? true,
      claudeApiKey: json['claudeApiKey'] as String? ?? '',
      voiceAnnouncementsEnabled:
          json['voiceAnnouncementsEnabled'] as bool? ?? true,
      quietHoursEnabled: json['quietHoursEnabled'] as bool? ?? false,
      quietHoursStartMinutes:
          (json['quietHoursStartMinutes'] as num?)?.toInt() ?? 22 * 60,
      quietHoursEndMinutes:
          (json['quietHoursEndMinutes'] as num?)?.toInt() ?? 7 * 60,
      respectSilentAndDnd: json['respectSilentAndDnd'] as bool? ?? true,
      allowSensitiveSpeechOnLockScreen:
          json['allowSensitiveSpeechOnLockScreen'] as bool? ?? false,
    );
  }
}
