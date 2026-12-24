// lib/widgets/store/fnb_announcement_banner.dart
//
// The owner's announcement, shown right under the header of a Food &
// Beverages page ("New menu this Friday", "Free delivery today"). Draws
// nothing when the centre has none, or while it loads, so the page never
// jumps for people who have nothing to read.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../services/fnb_announcement_service.dart';

class FnbAnnouncementBanner extends ConsumerWidget {
  const FnbAnnouncementBanner({
    super.key,
    required this.storeId,
    required this.isDark,
  });

  final String storeId;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final announcement =
        ref.watch(fnbAnnouncementProvider(storeId)).valueOrNull;
    if (announcement == null) return const SizedBox.shrink();

    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Semantics(
        container: true,
        label: 'Announcement: ${announcement.message}',
        child: ExcludeSemantics(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: PixelColors.primary.withAlpha(isDark ? 46 : 22),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.campaign_outlined,
                    size: 20,
                    color: PixelColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    announcement.message,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                      color: textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
