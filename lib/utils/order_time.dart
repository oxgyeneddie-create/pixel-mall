// lib/utils/order_time.dart
//
// Short time labels for the owner's order list, without a date package.

const List<String> _months = [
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

String _clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// "Just now", "5 min ago", "3 h ago", then "Yesterday, 14:32" or "27 Nov".
String orderAgo(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final diff = current.difference(time);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24 && time.day == current.day) {
    return '${diff.inHours} h ago';
  }
  return orderDateTime(time, now: current);
}

/// "Today, 14:32", "Yesterday, 09:05" or "27 Nov, 14:32".
String orderDateTime(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final today = DateTime(current.year, current.month, current.day);
  final day = DateTime(time.year, time.month, time.day);
  final days = today.difference(day).inDays;
  if (days == 0) return 'Today, ${_clock(time)}';
  if (days == 1) return 'Yesterday, ${_clock(time)}';
  return '${time.day} ${_months[time.month - 1]}, ${_clock(time)}';
}
