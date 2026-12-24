// lib/models/working_hours.dart
//
// Opening hours for a store, stored as jsonb in stores.working_hours
// (see sql/005_working_hours.sql). One open/close time per day, with an
// optional lunch break. A day that is null is closed.
//
// Times are minutes since midnight, in the device's local time (Pixel
// Mall is Uganda-only, one time zone). Closing must be later than
// opening on the same day — overnight shifts are not supported.

const List<String> kDayKeys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

const Map<String, String> kDayNames = {
  'mon': 'Monday',
  'tue': 'Tuesday',
  'wed': 'Wednesday',
  'thu': 'Thursday',
  'fri': 'Friday',
  'sat': 'Saturday',
  'sun': 'Sunday',
};

/// 480 -> "8 AM", 810 -> "1:30 PM".
String formatMinutes(int minutes) {
  final h24 = (minutes ~/ 60) % 24;
  final m = minutes % 60;
  final suffix = h24 >= 12 ? 'PM' : 'AM';
  final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
  return m == 0
      ? '$h12 $suffix'
      : '$h12:${m.toString().padLeft(2, '0')} $suffix';
}

int? _parseHm(dynamic v) {
  if (v is! String) return null;
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(v.trim());
  if (match == null) return null;
  final h = int.parse(match.group(1)!);
  final m = int.parse(match.group(2)!);
  if (h > 23 || m > 59) return null;
  return h * 60 + m;
}

String _toHm(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

class DaySchedule {
  final int open;
  final int close;
  final int? breakStart;
  final int? breakEnd;

  const DaySchedule({
    required this.open,
    required this.close,
    this.breakStart,
    this.breakEnd,
  });

  bool get hasBreak => breakStart != null && breakEnd != null;

  static DaySchedule? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final open = _parseHm(raw['open']);
    final close = _parseHm(raw['close']);
    if (open == null || close == null || close <= open) return null;
    final bs = _parseHm(raw['break_start']);
    final be = _parseHm(raw['break_end']);
    final validBreak =
        bs != null && be != null && bs >= open && be <= close && bs < be;
    return DaySchedule(
      open: open,
      close: close,
      breakStart: validBreak ? bs : null,
      breakEnd: validBreak ? be : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'open': _toHm(open),
        'close': _toHm(close),
        if (hasBreak) 'break_start': _toHm(breakStart!),
        if (hasBreak) 'break_end': _toHm(breakEnd!),
      };

  String get rangeLabel => '${formatMinutes(open)} – ${formatMinutes(close)}';
  String? get breakLabel => hasBreak
      ? 'Break ${formatMinutes(breakStart!)} – ${formatMinutes(breakEnd!)}'
      : null;
}

class WorkingHours {
  /// Keyed by kDayKeys. Null value = closed that day.
  final Map<String, DaySchedule?> days;

  const WorkingHours(this.days);

  /// Returns null when [raw] is not a usable hours object.
  static WorkingHours? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    return WorkingHours({
      for (final k in kDayKeys) k: DaySchedule.tryParse(raw[k]),
    });
  }

  Map<String, dynamic> toJson() => {
        for (final k in kDayKeys) k: days[k]?.toJson(),
      };

  DaySchedule? scheduleFor(DateTime date) => days[kDayKeys[date.weekday - 1]];

  static int _minutesOf(DateTime d) => d.hour * 60 + d.minute;

  bool isOpenAt(DateTime now) {
    final s = scheduleFor(now);
    if (s == null) return false;
    final m = _minutesOf(now);
    if (m < s.open || m >= s.close) return false;
    if (s.hasBreak && m >= s.breakStart! && m < s.breakEnd!) return false;
    return true;
  }

  /// Short label for the dashboard row: "8 AM – 6 PM" or "Closed today".
  String todayLabel(DateTime now) {
    final s = scheduleFor(now);
    return s == null ? 'Closed today' : s.rangeLabel;
  }

  /// Longer status for buyers: "Open · closes 6 PM", "On break · back 2 PM",
  /// "Opens 8 AM", "Closed · opens Tue 8 AM".
  String statusLabel(DateTime now) {
    final s = scheduleFor(now);
    final m = _minutesOf(now);
    if (s != null) {
      if (m < s.open) return 'Opens ${formatMinutes(s.open)}';
      if (m < s.close) {
        if (s.hasBreak && m >= s.breakStart! && m < s.breakEnd!) {
          return 'On break · back ${formatMinutes(s.breakEnd!)}';
        }
        if (s.hasBreak && m < s.breakStart!) {
          return 'Open · break at ${formatMinutes(s.breakStart!)}';
        }
        return 'Open · closes ${formatMinutes(s.close)}';
      }
    }
    for (var i = 1; i <= 7; i++) {
      final next = now.add(Duration(days: i));
      final ns = scheduleFor(next);
      if (ns != null) {
        final when = i == 1
            ? 'tomorrow'
            : kDayNames[kDayKeys[next.weekday - 1]]!.substring(0, 3);
        return 'Closed · opens $when ${formatMinutes(ns.open)}';
      }
    }
    return 'Closed';
  }
}
