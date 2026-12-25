// lib/view/service/fnb_dish_screen.dart
//
// One dish, full page, opened when a customer taps a dish on the menu. It is
// laid out like the product page: back arrow, a big swipeable photo area,
// then name, price and details, with the action pinned to the bottom.
//
//   - Spice level (when the seller set choices): must be picked before the
//     dish can be added, so nobody gets "Hot" by default
//   - Quantity
//   - "Add to order" with the price for that quantity (deal price when the
//     dish is on a deal)
//   - Reviews of the dish, at the bottom (fnb_meal_reviews.dart)

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../services/fnb_basket.dart';
import '../../utils/currency_format.dart';
import '../../utils/deal_time.dart';
import '../../utils/photo_shape.dart';
import '../../widgets/product/product_image_carousel.dart';
import '../../widgets/store/fnb_meal_reviews.dart';
import '../../widgets/store/fnb_price_text.dart';
import '../../widgets/store/fnb_qty_stepper.dart';

class FnbDishScreen extends ConsumerStatefulWidget {
  const FnbDishScreen({super.key, required this.item, required this.storeId});

  final MenuItem item;
  final String storeId;

  @override
  ConsumerState<FnbDishScreen> createState() => _FnbDishScreenState();
}

class _FnbDishScreenState extends ConsumerState<FnbDishScreen> {
  int _quantity = 1;
  SpiceLevel? _spice;

  MenuItem get _item => widget.item;

  bool get _needsSpice => _item.hasSpiceChoice && _spice == null;

  void _add() {
    ref
        .read(fnbBasketProvider(widget.storeId).notifier)
        .add(_item, spice: _spice, quantity: _quantity);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg =
        isDark ? PixelColors.darkBackground : PixelColors.lightBackground;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;

    final String addLabel;
    if (!_item.isAvailable) {
      addLabel = 'Sold out';
    } else if (_needsSpice) {
      addLabel = 'Choose a spice level';
    } else {
      addLabel =
          'Add to order · ${formatUgx(_item.effectivePrice * _quantity)}';
    }

    Widget heading(String text) => Text(
          text,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        );

    return Scaffold(
      backgroundColor: bg,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: BoxDecoration(
            color: bg,
            border: Border(top: BorderSide(color: border)),
          ),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: (_item.isAvailable && !_needsSpice) ? _add : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: PixelColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: border,
                disabledForegroundColor: textSecond,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                addLabel,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            elevation: 0,
            scrolledUnderElevation: 0,
            backgroundColor: bg,
            leading: BackButton(color: textPrimary),
          ),
          if (_item.hasImage)
            SliverToBoxAdapter(
              child: AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ProductImageCarousel(
                      images: _item.imageUrls,
                      isDark: isDark,
                      fill: true,
                      dotsBottom: kPhotoRadius + 8,
                    ),
                    SheetLip(color: bg),
                  ],
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _item.name,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                  if (_item.hasReviews) ...[
                    const SizedBox(height: 6),
                    FnbRatingLine(item: _item, isDark: isDark, fontSize: 13),
                  ],
                  const SizedBox(height: 8),
                  if (_item.isAvailable && _item.hasDeal) ...[
                    FnbPriceText(item: _item, isDark: isDark, fontSize: 22),
                    if (_item.dealTimeLeft != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        dealEndsLabel(_item.dealTimeLeft!),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: PixelColors.error,
                        ),
                      ),
                    ],
                  ] else
                    Text(
                      _item.isAvailable
                          ? formatUgx(_item.price)
                          : '${formatUgx(_item.price)} · Sold out',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: _item.isAvailable
                            ? PixelColors.primary
                            : textSecond,
                      ),
                    ),
                  if (_item.description.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text(
                      _item.description,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.45,
                        color: textPrimary,
                      ),
                    ),
                  ],
                  if (_item.ingredients.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    heading('Ingredients'),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final ingredient in _item.ingredients)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: border),
                            ),
                            child: Text(
                              ingredient,
                              style: TextStyle(
                                fontSize: 13,
                                color: textPrimary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (_item.isAvailable && _item.hasSpiceChoice) ...[
                    const SizedBox(height: 24),
                    heading('Spice level'),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final level in _item.spiceLevels)
                          _SpiceChip(
                            level: level,
                            selected: _spice == level,
                            isDark: isDark,
                            onTap: () => setState(() => _spice = level),
                          ),
                      ],
                    ),
                  ],
                  if (_item.isAvailable) ...[
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        heading('Quantity'),
                        const Spacer(),
                        FnbQtyStepper(
                          value: _quantity,
                          isDark: isDark,
                          onChanged: (v) => setState(() => _quantity = v),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 28),
                  Divider(height: 1, thickness: 1, color: border),
                  const SizedBox(height: 20),
                  FnbMealReviews(item: _item, isDark: isDark),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpiceChip extends StatelessWidget {
  const _SpiceChip({
    required this.level,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final SpiceLevel level;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final text =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    return Semantics(
      button: true,
      selected: selected,
      label: '${level.label} spice',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? PixelColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? PixelColors.primary : border),
          ),
          child: Text(
            level.label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: selected ? Colors.white : text,
            ),
          ),
        ),
      ),
    );
  }
}
