// lib/widgets/store/fnb_menu_section.dart
//
// The Food & Beverages block on a service centre page (listed as
// ServiceSection.menu in utils/service_layout.dart). It shows what kind of
// service the place offers (dine-in / takeaway / delivery) and a single
// "Menu" entry. The dishes themselves stay hidden until a customer taps it,
// and are only downloaded then (see view/service/fnb_menu_screen.dart).
//
// A centre with no menu items shows no Menu entry at all.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../services/menu_service.dart';
import '../../view/service/fnb_menu_screen.dart';

class FnbMenuSection extends ConsumerWidget {
  const FnbMenuSection({
    super.key,
    required this.storeId,
    required this.isDark,
    this.storeName,
  });

  final String storeId;
  final bool isDark;
  final String? storeName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(fnbOptionsProvider(storeId)).valueOrNull;
    final hasMenu = ref.watch(fnbHasMenuProvider(storeId)).valueOrNull ?? false;
    final showOffers = options != null && options.hasAny;

    if (!showOffers && !hasMenu) return const SizedBox.shrink();

    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    Widget pill(IconData icon, String label) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: textPrimary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: textPrimary,
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showOffers)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (options.dineIn) pill(Icons.restaurant_outlined, 'Dine-in'),
                if (options.takeaway)
                  pill(Icons.shopping_bag_outlined, 'Takeaway'),
                if (options.delivery)
                  pill(Icons.delivery_dining_outlined, 'Delivery'),
              ],
            ),
          if (showOffers && hasMenu) const SizedBox(height: 14),
          if (hasMenu)
            Semantics(
              button: true,
              label: 'Open the menu',
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => FnbMenuScreen(
                      storeId: storeId,
                      storeName: storeName,
                    ),
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: PixelColors.primary.withAlpha(28),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.menu_book_outlined,
                          size: 22,
                          color: PixelColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Menu',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Dishes, drinks, prices and ingredients',
                              style: TextStyle(fontSize: 13, color: textSecond),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: textSecond),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
