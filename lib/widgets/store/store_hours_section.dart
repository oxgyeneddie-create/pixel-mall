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
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _showWeek(context, hours),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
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

  void _showWeek(BuildContext context, WorkingHours hours) {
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
} 