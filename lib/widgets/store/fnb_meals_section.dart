// lib/widgets/store/fnb_meals_section.dart
//
// The meals of a Food & Beverages centre, shown directly on its page (there
// is no separate Menu screen any more).
//
//   - category chips (the seller's own sections: Food, Soup, Drinks, Veg ...)
//     with one category open at a time, so only that category's photos load
//   - a vertical list: small photo on the left, then name, short description
//     and price, with a "+" button on the right
//   - tap a row: the dish opens on its own page (fnb_dish_screen.dart) with
//     photos, ingredients, spice level and quantity
//   - "+" adds one straight away; dishes that need a spice level open the dish
//     page instead, so nobody gets a spice level by default
//
// FnbOrderPill is the small button that appears once something is in the
// order and opens the order sheet (fnb_order_sheet.dart).

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../services/fnb_basket.dart';
import '../../services/menu_service.dart';
import '../../utils/currency_format.dart';
import '../../view/service/fnb_dish_screen.dart';

class FnbMealsSection extends ConsumerStatefulWidget {
  const FnbMealsSection({
    super.key,
    required this.storeId,
    required this.isDark,
    this.canOrder = true,
    this.topPadding = 28,
  });

  final String storeId;
  final bool isDark;

  /// Space above the block's title. Pages that separate blocks with a
  /// divider pass a smaller value.
  final double topPadding;

  /// False for the centre's own owner: they see the menu, without "+".
  final bool canOrder;

  @override
  ConsumerState<FnbMealsSection> createState() => _FnbMealsSectionState();
}

class _FnbMealsSectionState extends ConsumerState<FnbMealsSection> {
  String? _selected;

  bool get isDark => widget.isDark;

  void _openDish(MenuItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FnbDishScreen(item: item, storeId: widget.storeId),
      ),
    );
  }

  void _quickAdd(MenuItem item) {
    ref.read(fnbBasketProvider(widget.storeId).notifier).add(item);
  }

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    final menuAsync = ref.watch(fnbMenuProvider(widget.storeId));
    final basket = ref.watch(fnbBasketProvider(widget.storeId));

    return menuAsync.when(
      skipLoadingOnRefresh: true,
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: CircularProgressIndicator(color: PixelColors.primary),
        ),
      ),
      error: (e, st) {
        debugPrint('FnbMealsSection load failed: $e\n$st');
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 32, 16, 0),
          child: Column(
            children: [
              Text(
                "Couldn't load the menu.",
                style: TextStyle(fontSize: 14, color: textSecond),
              ),
              TextButton(
                onPressed: () =>
                    ref.invalidate(fnbMenuProvider(widget.storeId)),
                child: const Text('Retry'),
              ),
            ],
          ),
        );
      },
      data: (items) {
        final sections = groupBySection(items);
        if (sections.isEmpty) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 32, 16, 0),
            child: Text(
              'No meals on the menu yet.',
              style: TextStyle(fontSize: 14, color: textSecond),
            ),
          );
        }
        final current = sections.firstWhere(
          (s) => s.title == _selected,
          orElse: () => sections.first,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, widget.topPadding, 16, 0),
              child: Text(
                'Meals',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: textPrimary,
                ),
              ),
            ),
            if (sections.length > 1)
              SizedBox(
                height: 52,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  itemCount: sections.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) => _SectionChip(
                    label: sections[i].title,
                    selected: sections[i].title == current.title,
                    isDark: isDark,
                    onTap: () => setState(() => _selected = sections[i].title),
                  ),
                ),
              )
            else
              const SizedBox(height: 8),
            for (var i = 0; i < current.items.length; i++) ...[
              _MealRow(
                item: current.items[i],
                isDark: isDark,
                inOrder: basket.countOf(current.items[i].id),
                canOrder: widget.canOrder,
                onTap: () => _openDish(current.items[i]),
                onAdd: () => current.items[i].hasSpiceChoice
                    ? _openDish(current.items[i])
                    : _quickAdd(current.items[i]),
              ),
              if (i < current.items.length - 1)
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: 16,
                  endIndent: 16,
                  color: isDark
                      ? PixelColors.darkBorder
                      : PixelColors.lightBorder,
                ),
            ],
          ],
        );
      },
    );
  }
}

// ─────────────────────────────────────────
//  SECTION CHIP
// ─────────────────────────────────────────

class _SectionChip extends StatelessWidget {
  const _SectionChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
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
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: selected ? PixelColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? PixelColors.primary : border),
          ),
          child: Text(
            label,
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

// ─────────────────────────────────────────
//  MEAL ROW
// ─────────────────────────────────────────

class _MealRow extends StatelessWidget {
  const _MealRow({
    required this.item,
    required this.isDark,
    required this.inOrder,
    required this.canOrder,
    required this.onTap,
    required this.onAdd,
  });

  final MenuItem item;
  final bool isDark;

  /// How many of this dish are already in the order.
  final int inOrder;
  final bool canOrder;
  final VoidCallback onTap;
  final VoidCallback onAdd;

  static const double _photo = 76;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final description = item.description.trim();

    return Semantics(
      button: true,
      label: '${item.name}, ${formatUgx(item.price)}'
          '${item.isAvailable ? '' : ', sold out'}',
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: _photo,
                  height: _photo,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (item.hasImage)
                        CachedNetworkImage(
                          imageUrl: item.imageUrl!,
                          fit: BoxFit.cover,
                          memCacheWidth: 240,
                          fadeInDuration: Duration.zero,
                          errorWidget: (_, __, ___) =>
                              ColoredBox(color: border),
                        )
                      else
                        ColoredBox(
                          color: border,
                          child: Icon(
                            Icons.restaurant_outlined,
                            size: 24,
                            color: textSecond,
                          ),
                        ),
                      if (!item.isAvailable)
                        const ColoredBox(
                          color: Color(0x73000000),
                          child: Center(
                            child: Text(
                              'Sold out',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        color: item.isAvailable ? textPrimary : textSecond,
                      ),
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          color: textSecond,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      formatUgx(item.price),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: item.isAvailable ? textPrimary : textSecond,
                      ),
                    ),
                  ],
                ),
              ),
              if (canOrder && item.isAvailable) ...[
                const SizedBox(width: 8),
                _AddButton(count: inOrder, onTap: onAdd),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "+" button. Shows how many are already in the order once there are some.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: count == 0 ? 'Add to order' : 'Add another, $count in order',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        // 44 is the touch target; the visible circle is smaller.
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              constraints: const BoxConstraints(minWidth: 32),
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: PixelColors.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: count == 0
                  ? const Icon(Icons.add, size: 18, color: Colors.white)
                  : Text(
                      '$count',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  ORDER PILL
// ─────────────────────────────────────────

/// Small floating button shown once something is in the order.
class FnbOrderPill extends StatelessWidget {
  const FnbOrderPill({
    super.key,
    required this.itemCount,
    required this.total,
    required this.onTap,
  });

  final int itemCount;
  final num total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'View order, $itemCount items, ${formatUgx(total)}',
      child: Material(
        color: PixelColors.primary,
        elevation: 3,
        shadowColor: const Color(0x33000000),
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.shopping_bag_outlined,
                    size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  'Order · ${itemCount == 1 ? '1 item' : '$itemCount items'}'
                  ' · ${formatUgx(total)}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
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