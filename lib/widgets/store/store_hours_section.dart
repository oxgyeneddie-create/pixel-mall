// lib/widgets/store/store_hours_section.dart
//
// Buyer-facing opening hours on the store page: one tappable line
// ("Open · closes 6 PM"), tap to see the whole week. Shows nothing when
// the store hasn't set hours or the fetch fails — hours are optional,
// so they never block the rest of the page.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../models/working_hours.dart';
import '../../services/working_hours_service.dart';

class StoreHoursSection extends ConsumerWidget {
  const StoreHoursSection({
    super.key,
    required this.storeId,
    required this.isDark,
  });

  final String storeId;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(storeHoursProvider(storeId));
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (e, _) {
        debugPrint('STORE HOURS LOAD ERROR: $e');
        return const SizedBox.shrink();
      },
      data: (hours) {
        if (hours == null) return const SizedBox.shrink();
        final now = DateTime.now();
        final open = hours.isOpenAt(now);
        final textSecond =
            isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => showWeekHoursSheet(context, hours, isDark),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(Icons.schedule_outlined, size: 18, color: textSecond),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      hours.statusLabel(now),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: open ? PixelColors.success : textSecond,
                      ),
                    ),
                  ),
                  Icon(Icons.keyboard_arrow_down, size: 20, color: textSecond),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Bottom sheet with the whole week's opening hours.
void showWeekHoursSheet(BuildContext context, WorkingHours hours, bool isDark) {
  final textPrimary =
      isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
  final textSecond =
      isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
  final todayKey = kDayKeys[DateTime.now().weekday - 1];

  showModalBottomSheet<void>(
    context: context,
    backgroundColor:
        isDark ? PixelColors.darkSurface : PixelColors.lightSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Opening hours',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: textPrimary)),
            const SizedBox(height: 12),
            for (final k in kDayKeys)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 100,
                      child: Text(
                        kDayNames[k]!,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              k == todayKey ? FontWeight.w700 : FontWeight.w400,
                          color: k == todayKey ? textPrimary : textSecond,
                        ),
                      ),
                    ),
                    Expanded(
                      child: hours.days[k] == null
                          ? Text('Closed',
                              style:
                                  TextStyle(fontSize: 14, color: textSecond))
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  hours.days[k]!.rangeLabel,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: k == todayKey
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: textPrimary,
                                  ),
                                ),
                                if (hours.days[k]!.breakLabel != null)
                                  Text(
                                    hours.days[k]!.breakLabel!,
                                    style: TextStyle(
                                        fontSize: 12, color: textSecond),
                                  ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}


/// Two-line opening status for the header, right-aligned:
///
///     Closed
///     Opens 8 AM
///
/// Tap opens the week sheet. Draws nothing when the centre has set no hours
/// (hours are optional, they never block the page).
class StoreHoursStatus extends ConsumerWidget {
  const StoreHoursStatus({
    super.key,
    required this.storeId,
    required this.isDark,
  });

  final String storeId;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hours = ref.watch(storeHoursProvider(storeId)).valueOrNull;
    if (hours == null) return const SizedBox.shrink();

    final now = DateTime.now();
    final open = hours.isOpenAt(now);
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    // statusLabel is "Open · closes 6 PM", "Closed · opens tomorrow 8 AM" or
    // just "Opens 8 AM" (before opening time today): split it into a state
    // word and the detail.
    final label = hours.statusLabel(now);
    final parts = label.split(' · ');
    final String head;
    final String? detail;
    if (parts.length > 1) {
      head = parts.first;
      detail = _capitalise(parts.sublist(1).join(' · '));
    } else if (label.startsWith('Opens')) {
      head = 'Closed';
      detail = label;
    } else {
      head = label;
      detail = null;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => showWeekHoursSheet(context, hours, isDark),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              head,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: open ? PixelColors.success : textSecond,
              ),
            ),
            if (detail != null)
              Text(
                detail,
                style: TextStyle(fontSize: 12, color: textSecond),
              ),
          ],
        ),
      ),
    );
  }

  static String _capitalise(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// One centred line for under a contact button:
///
///     ● Open · closes 5 PM        (green)
///     ○ Closed · opens tomorrow 8 AM   (grey)
///
/// Tap opens the week sheet. Draws nothing when the centre has set no hours.
class StoreHoursLine extends ConsumerWidget {
  const StoreHoursLine({
    super.key,
    required this.storeId,
    required this.isDark,
  });

  final String storeId;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hours = ref.watch(storeHoursProvider(storeId)).valueOrNull;
    if (hours == null) return const SizedBox.shrink();

    final now = DateTime.now();
    final open = hours.isOpenAt(now);
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final color = open ? PixelColors.success : textSecond;

    var label = hours.statusLabel(now);
    // Before opening time the label is just "Opens 8 AM".
    if (label.startsWith('Opens')) label = 'Closed · ${label.toLowerCase()}';

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => showWeekHoursSheet(context, hours, isDark),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: open ? color : Colors.transparent,
                  border: Border.all(color: color, width: 1.5),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.keyboard_arrow_down, size: 18, color: textSecond),
            ],
          ),
        ),
      ),
    );
  }
}
