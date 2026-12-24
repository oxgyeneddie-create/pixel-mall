// lib/widgets/store/fnb_price_text.dart
//
// One dish's price, shared by the meal row, the deals strip and the dish
// page so a deal always reads the same: the price to pay, the old price
// struck through, and the percent off.

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../utils/currency_format.dart';

class FnbPriceText extends StatelessWidget {
  const FnbPriceText({
    super.key,
    required this.item,
    required this.isDark,
    this.fontSize = 14,
    this.showBadge = true,
  });

  final MenuItem item;
  final bool isDark;
  final double fontSize;

  /// The "-20%" tag. The compact strip leaves it to its own corner badge.
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    // A sold-out dish shows its normal price, greyed.
    if (!item.isAvailable || !item.hasDeal) {
      return Text(
        formatUgx(item.price),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: item.isAvailable ? textPrimary : textSecond,
        ),
      );
    }

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        Text(
          formatUgx(item.effectivePrice),
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: PixelColors.primary,
          ),
        ),
        Text(
          formatUgx(item.price),
          style: TextStyle(
            fontSize: fontSize - 2,
            color: textSecond,
            decoration: TextDecoration.lineThrough,
            decorationColor: textSecond,
          ),
        ),
        if (showBadge) DealBadge(percent: item.discountPercent!),
      ],
    );
  }
}

/// "-20%" tag.
class DealBadge extends StatelessWidget {
  const DealBadge({super.key, required this.percent});

  final int percent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: PixelColors.error,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '-$percent%',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Small "★ 4.6 (12)" line. Draws nothing for a dish with no reviews.
class FnbRatingLine extends StatelessWidget {
  const FnbRatingLine({
    super.key,
    required this.item,
    required this.isDark,
    this.fontSize = 12,
  });

  final MenuItem item;
  final bool isDark;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    if (!item.hasReviews) return const SizedBox.shrink();
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    return Semantics(
      label: '${item.avgRating.toStringAsFixed(1)} stars, '
          '${item.reviewCount} reviews',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star_rounded, size: fontSize + 3, color: Colors.amber),
            const SizedBox(width: 2),
            Text(
              '${item.avgRating.toStringAsFixed(1)} (${item.reviewCount})',
              style: TextStyle(fontSize: fontSize, color: textSecond),
            ),
          ],
        ),
      ),
    );
  }
}
