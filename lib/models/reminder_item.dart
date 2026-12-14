enum ReminderCategory {
  study,
  bill,
  fitness,
  personal,
}

class ReminderItem {
  const ReminderItem({
    required this.id,
    required this.notificationId,
    required this.title,
    required this.scheduledAt,
    this.notes = '',
    this.category = ReminderCategory.personal,
    this.amountLabel,
    this.isCompleted = false,
    this.snoozeCount = 0,
  });

  final String id;
  final int notificationId;
  final String title;
  final DateTime scheduledAt;
  final String notes;
  final ReminderCategory category;
  final String? amountLabel;
  final bool isCompleted;
  final int snoozeCount;

  ReminderItem copyWith({
    String? id,
    int? notificationId,
    String? title,
    DateTime? scheduledAt,
    String? notes,
    ReminderCategory? category,
    String? amountLabel,
    bool clearAmountLabel = false,
    bool? isCompleted,
    int? snoozeCount,
  }) {
    return ReminderItem(
      id: id ?? this.id,
      notificationId: notificationId ?? this.notificationId,
      title: title ?? this.title,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      notes: notes ?? this.notes,
      category: category ?? this.category,
      amountLabel: clearAmountLabel ? null : (amountLabel ?? this.amountLabel),
      isCompleted: isCompleted ?? this.isCompleted,
      snoozeCount: snoozeCount ?? this.snoozeCount,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'notificationId': notificationId,
      'title': title,
      'scheduledAt': scheduledAt.toIso8601String(),
      'notes': notes,
      'category': category.name,
      'amountLabel': amountLabel,
      'isCompleted': isCompleted,
      'snoozeCount': snoozeCount,
    };
  }

  factory ReminderItem.fromJson(Map<String, dynamic> json) {
    final categoryName = json['category'] as String? ?? 'personal';
    final category = ReminderCategory.values.firstWhere(
      (c) => c.name == categoryName,
      orElse: () => ReminderCategory.personal,
    );
    return ReminderItem(
      id: json['id'] as String,
      notificationId: json['notificationId'] as int,
      title: json['title'] as String,
      scheduledAt: DateTime.parse(json['scheduledAt'] as String),
      notes: json['notes'] as String? ?? '',
      category: category,
      amountLabel: json['amountLabel'] as String?,
      isCompleted: json['isCompleted'] as bool? ?? false,
      snoozeCount: json['snoozeCount'] as int? ?? 0,
    );
  }
}
