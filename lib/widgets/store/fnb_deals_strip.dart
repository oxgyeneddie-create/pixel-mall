// lib/widgets/store/fnb_deals_strip.dart
//
// "Deals" strip at the top of a Food & Beverages page: the dishes that have
// a running deal, side by side. A deal with an end time (a flash sale) shows
// how long is left. Tapping a card opens the dish.
//
// Draws nothing when no dish is on deal, so a centre without deals has no
// empty block.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../utils/deal_time.dart';
import 'fnb_price_text.dart';

class FnbDealsStrip extends StatelessWidget {
  const FnbDealsStrip({
    super.key,
    required this.items,
    required this.isDark,
    required this.onOpen,
    this.topPadding = 14,
  });

  /// The whole menu; the strip picks the dishes on deal itself.
  final List<MenuItem> items;
  final bool isDark;
  final ValueChanged<MenuItem> onOpen;
  final double topPadding;

  static const double _cardWidth = 148;
  static const double _photoHeight = 96;

  @override
  Widget build(BuildContext context) {
    final deals = [
      for (final item in items)
        if (item.isAvailable && item.hasDeal) item,
    ]..sort((a, b) {
        // Flash sales ending soonest first, then the rest by biggest saving.
        final left = a.dealTimeLeft;
        final other = b.dealTimeLeft;
        if (left != null && other != null) return left.compareTo(other);
        if (left != null) return -1;
        if (other != null) return 1;
        return b.discountPercent!.compareTo(a.discountPercent!);
      });
    if (deals.isEmpty) return const SizedBox.shrink();

    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, topPadding, 16, 10),
          child: Text(
            'Deals',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: textPrimary,
            ),
          ),
        ),
        SizedBox(
          height: 176,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: deals.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) => _DealCard(
              item: deals[i],
              isDark: isDark,
              onTap: () => onOpen(deals[i]),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _DealCard extends StatelessWidget {
  const _DealCard({
    required this.item,
    required this.isDark,
    required this.onTap,
  });

  final MenuItem item;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final left = item.dealTimeLeft;

    return Semantics(
      button: true,
      label: '${item.name}, ${item.discountPercent} percent off'
          '${left == null ? '' : ', ${dealEndsLabel(left)}'}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: FnbDealsStrip._cardWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: FnbDealsStrip._photoHeight,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (item.hasImage)
                        CachedNetworkImage(
                          imageUrl: item.imageUrl!,
                          fit: BoxFit.cover,
                          memCacheWidth: 360,
                          fadeInDuration: Duration.zero,
                          errorWidget: (_, __, ___) =>
                              ColoredBox(color: border),
                        )
                      else
                        ColoredBox(
                          color: border,
                          child: Icon(
                            Icons.restaurant_outlined,
                            size: 28,
                            color: textSecond,
                          ),
                        ),
                      Positioned(
                        left: 8,
                        top: 8,
                        child: DealBadge(percent: item.discountPercent!),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              FnbPriceText(
                item: item,
                isDark: isDark,
                fontSize: 13,
                showBadge: false,
              ),
              if (left != null) ...[
                const SizedBox(height: 2),
                Text(
                  dealEndsLabel(left),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: PixelColors.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
