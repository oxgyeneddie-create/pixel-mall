// lib/utils/stay_theme.dart
//
// Colours, type and date helpers for the Stays screens.
//
// Walnut brown + oat is the Stays palette (it is expected to become the
// whole app's brand later). It lives here, not in PMColors, so the rest of
// the app keeps its colours until that change is made on purpose. When it
// is, replace the two `accent` values below with the new brand colour.
//
// Contrast: white on Walnut is 9.7:1; Oat-dark text on Tan (dark mode) is
// 8:1, so button text passes in both modes.

import 'package:flutter/material.dart';

import '../models/stay_models.dart';
import 'service_type.dart';

class StayPalette {
  const StayPalette._({
    required this.bg,
    required this.surface,
    required this.border,
    required this.text,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.chip,
  });

  final Color bg;
  final Color surface;
  final Color border;
  final Color text;
  final Color muted;
  final Color accent;
  final Color onAccent;
  final Color chip;

  static const light = StayPalette._(
    bg: Color(0xFFF7F2EA),
    surface: Color(0xFFFFFCF7),
    border: Color(0xFFE6DCCD),
    text: Color(0xFF241812),
    muted: Color(0xFF6B5E55),
    accent: Color(0xFF6B4226), // Walnut
    onAccent: Color(0xFFFFFFFF),
    chip: Color(0xFFEDE4D8),
  );

  static const dark = StayPalette._(
    bg: Color(0xFF14100D),
    surface: Color(0xFF1F1915),
    border: Color(0xFF33291F),
    text: Color(0xFFF3EBE1),
    muted: Color(0xFFB5A697),
    accent: Color(0xFFD9B38C), // Tan: Walnut is too dark on a dark page
    onAccent: Color(0xFF241812),
    chip: Color(0xFF2A2119),
  );

  static StayPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  // ── Type (Inter, same family as the rest of Services) ─────────

  TextStyle get h1 => TextStyle(
        fontFamily: ServiceType.family,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: text,
      );

  TextStyle get h2 => TextStyle(
        fontFamily: ServiceType.family,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: text,
      );

  TextStyle get body => TextStyle(
        fontFamily: ServiceType.family,
        fontSize: 15,
        height: 1.4,
        color: text,
      );

  TextStyle get bodyBold => body.copyWith(fontWeight: FontWeight.w600);

  TextStyle get meta => TextStyle(
        fontFamily: ServiceType.family,
        fontSize: 13,
        height: 1.35,
        color: muted,
      );

  // ── Status pill colours ───────────────────────────────────────

  (Color bg, Color fg) statusColors(StayBookingStatus s, bool isDark) {
    switch (s) {
      case StayBookingStatus.pending:
        return isDark
            ? (const Color(0xFF3A2D12), const Color(0xFFF2CF8A))
            : (const Color(0xFFFBE9C6), const Color(0xFF7A4A00));
      case StayBookingStatus.confirmed:
        return isDark
            ? (const Color(0xFF173222), const Color(0xFF8FD9A4))
            : (const Color(0xFFDDF0DF), const Color(0xFF1E5B2C));
      case StayBookingStatus.declined:
      case StayBookingStatus.cancelled:
      case StayBookingStatus.expired:
        return isDark
            ? (const Color(0xFF2E2622), const Color(0xFFC9BDB1))
            : (const Color(0xFFE6E0D7), const Color(0xFF4A4036));
    }
  }
}

// ── Dates (no intl package in the app, so names are spelled out) ──

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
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
const _monthsLong = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "Sat, Dec 12"
String stayDay(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';

/// "Sat, Dec 12, 2026"
String stayDayYear(DateTime d) => '${stayDay(d)}, ${d.year}';

/// "December 2026"
String stayMonthTitle(DateTime d) => '${_monthsLong[d.month - 1]} ${d.year}';

/// "Sat, Dec 12 – Sun, Dec 13"
String stayRange(DateTime a, DateTime b) => '${stayDay(a)} – ${stayDay(b)}';

String stayNightsLabel(int n) => n == 1 ? '1 night' : '$n nights';
