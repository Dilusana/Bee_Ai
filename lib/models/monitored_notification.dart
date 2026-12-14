import 'notification_intelligence.dart';

enum MonitoredAppSource {
  gmail,
  whatsapp,
  instagram,
  facebook,
  other;

  String get label {
    switch (this) {
      case MonitoredAppSource.gmail:
        return 'Gmail';
      case MonitoredAppSource.whatsapp:
        return 'WhatsApp';
      case MonitoredAppSource.instagram:
        return 'Instagram';
      case MonitoredAppSource.facebook:
        return 'Facebook';
      case MonitoredAppSource.other:
        return 'Other';
    }
  }

  static MonitoredAppSource fromPackageName(String packageName) {
    final pkg = packageName.trim().toLowerCase();
    if (pkg == 'com.google.android.gm' ||
        pkg == 'com.google.android.gm.lite') {
      return MonitoredAppSource.gmail;
    }
    if (pkg == 'com.whatsapp' || pkg == 'com.whatsapp.w4b') {
      return MonitoredAppSource.whatsapp;
    }
    if (pkg == 'com.instagram.android' || pkg == 'com.instagram.lite') {
      return MonitoredAppSource.instagram;
    }
    if (pkg == 'com.facebook.katana' ||
        pkg == 'com.facebook.lite' ||
        pkg == 'com.facebook.orca') {
      return MonitoredAppSource.facebook;
    }
    return MonitoredAppSource.other;
  }

  static MonitoredAppSource fromName(String raw) {
    return MonitoredAppSource.values.firstWhere(
      (s) => s.name == raw,
      orElse: () => MonitoredAppSource.other,
    );
  }
}

class MonitoredNotification {
  const MonitoredNotification({
    required this.id,
    required this.packageName,
    required this.appName,
    required this.source,
    required this.title,
    required this.body,
    required this.receivedAt,
    this.subText = '',
    this.category = '',
    this.isRead = false,
    this.intelligence,
  });

  final String id;
  final String packageName;
  final String appName;
  final MonitoredAppSource source;
  final String title;
  final String body;
  final DateTime receivedAt;
  final String subText;
  final String category;
  final bool isRead;
  final NotificationIntelligence? intelligence;

  /// Signature used to deduplicate re-emitted notifications with identical
  /// content arriving within the same second.
  String get dedupeKey =>
      '$packageName|$title|$body|${receivedAt.millisecondsSinceEpoch ~/ 1000}';

  /// Content-only signature used with a short rolling time window to catch
  /// Android duplicate posts that carry slightly different postTime stamps.
  String get contentSignature =>
      '${packageName.toLowerCase()}|${title.trim().toLowerCase()}|${body.trim().toLowerCase()}';

  MonitoredNotification copyWith({
    String? id,
    String? packageName,
    String? appName,
    MonitoredAppSource? source,
    String? title,
    String? body,
    DateTime? receivedAt,
    String? subText,
    String? category,
    bool? isRead,
    NotificationIntelligence? intelligence,
  }) {
    return MonitoredNotification(
      id: id ?? this.id,
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      source: source ?? this.source,
      title: title ?? this.title,
      body: body ?? this.body,
      receivedAt: receivedAt ?? this.receivedAt,
      subText: subText ?? this.subText,
      category: category ?? this.category,
      isRead: isRead ?? this.isRead,
      intelligence: intelligence ?? this.intelligence,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'packageName': packageName,
      'appName': appName,
      'source': source.name,
      'title': title,
      'body': body,
      'receivedAt': receivedAt.toIso8601String(),
      'subText': subText,
      'category': category,
      'isRead': isRead,
      if (intelligence != null) 'intelligence': intelligence!.toJson(),
    };
  }

  factory MonitoredNotification.fromJson(Map<String, dynamic> json) {
    final pkg = json['packageName'] as String? ?? '';
    final parsedSource = json['source'] != null
        ? MonitoredAppSource.fromName(json['source'] as String)
        : MonitoredAppSource.fromPackageName(pkg);

    final rawIntel = json['intelligence'];
    final intelligence = rawIntel is Map<String, dynamic>
        ? NotificationIntelligence.fromJson(rawIntel)
        : null;

    return MonitoredNotification(
      id: json['id'] as String? ?? '',
      packageName: pkg,
      appName: json['appName'] as String? ?? parsedSource.label,
      source: parsedSource,
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      receivedAt: DateTime.tryParse(json['receivedAt'] as String? ?? '') ??
          DateTime.now(),
      subText: json['subText'] as String? ?? '',
      category: json['category'] as String? ?? '',
      isRead: json['isRead'] as bool? ?? false,
      intelligence: intelligence,
    );
  }

  factory MonitoredNotification.fromNativeMap(Map<Object?, Object?> raw) {
    final pkg = (raw['packageName'] as String? ?? '').trim();
    final source = MonitoredAppSource.fromPackageName(pkg);
    final postTimeMs = (raw['postTime'] as num?)?.toInt();
    final timestamp = postTimeMs != null && postTimeMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(postTimeMs)
        : DateTime.now();

    final rawAppName = (raw['appName'] as String? ?? '').trim();
    final appName = rawAppName.isNotEmpty ? rawAppName : source.label;
    final id = (raw['id'] as String? ?? '').trim();

    NotificationIntelligence? intelligence;
    final rawIntel = raw['intelligence'];
    if (rawIntel is Map) {
      final casted = <String, dynamic>{};
      rawIntel.forEach((key, value) {
        if (key != null) casted[key.toString()] = value;
      });
      intelligence = NotificationIntelligence.fromJson(casted);
    }

    return MonitoredNotification(
      id: id.isNotEmpty
          ? id
          : '${pkg}_${timestamp.millisecondsSinceEpoch}',
      packageName: pkg,
      appName: appName,
      source: source,
      title: (raw['title'] as String? ?? '').trim(),
      body: (raw['body'] as String? ?? '').trim(),
      receivedAt: timestamp,
      subText: (raw['subText'] as String? ?? '').trim(),
      category: (raw['category'] as String? ?? '').trim(),
      isRead: false,
      intelligence: intelligence,
    );
  }
}
