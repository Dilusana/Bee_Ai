abstract final class TimeFormatter {
  static String format24Hour(DateTime dateTime) {
    final h = dateTime.hour.toString().padLeft(2, '0');
    final m = dateTime.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String format12Hour(DateTime dateTime) {
    final period = dateTime.hour >= 12 ? 'PM' : 'AM';
    var hour = dateTime.hour % 12;
    if (hour == 0) hour = 12;
    final minute = dateTime.minute.toString().padLeft(2, '0');
    return '$hour:$minute $period';
  }

  static String formatRelativeDay(DateTime dateTime, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    final today = DateTime(reference.year, reference.month, reference.day);
    final target = DateTime(dateTime.year, dateTime.month, dateTime.day);
    final diffDays = target.difference(today).inDays;

    if (diffDays == 0) return 'Today';
    if (diffDays == 1) return 'Tomorrow';
    if (diffDays == -1) return 'Yesterday';

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dateTime.month - 1]} ${dateTime.day}';
  }

  static String formatReminderSchedule(DateTime dateTime, {DateTime? now}) {
    final day = formatRelativeDay(dateTime, now: now);
    final time = format12Hour(dateTime);
    return '$day · $time';
  }
}
