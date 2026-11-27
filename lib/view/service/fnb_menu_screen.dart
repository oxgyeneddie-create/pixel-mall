// lib/view/service/fnb_menu_screen.dart
//
// The full menu of a Food & Beverages centre, opened when a customer taps
// "Menu" on the centre's page. Nothing here is downloaded before that tap.
//
//   - section chips (Starters, Mains, Drinks ...); one section at a time, so
//     only that section's photos load
//   - small photo tiles on the page background, three across; sold-out
//     dishes are dimmed and a count shows on dishes already in the order
//   - tap a dish: it opens big on its own page (fnb_dish_screen.dart), the
//     same way a product opens, with photos, spice level, quantity and
//     "Add to order"
//   - once something is added, a bar at the bottom keeps the running total
//     and opens the order sheet (see widgets/store/fnb_order_sheet.dart)

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../services/fnb_basket.dart';
import '../../services/menu_service.dart';
import '../../utils/currency_format.dart';
import '../../widgets/store/fnb_order_sheet.dart';
import 'fnb_dish_screen.dart';

class FnbMenuScreen extends ConsumerStatefulWidget {
  const FnbMenuScreen({super.key, required this.storeId, this.storeName});

  final String storeId;
  final String? storeName;

  @override
  ConsumerState<FnbMenuScreen> createState() => _FnbMenuScreenState();
}

class _FnbMenuScreenState extends ConsumerState<FnbMenuScreen> {
  static const int _columns = 3;
  static const double _gutter = 16;
  static const double _gap = 10;
  static const double _maxTextScale = 1.3;

  String? _selected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg =
        isDark ? PixelColors.darkBackground : PixelColors.lightBackground;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    final menuAsync = ref.watch(fnbMenuProvider(widget.storeId));
    final basket = ref.watch(fnbBasketProvider(widget.storeId));
    // Read ahead so the order sheet already knows where to send the order.
    ref.watch(fnbWhatsappProvider(widget.storeId));

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Menu',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            if (widget.storeName != null)
              Text(
                widget.storeName!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: textSecond),
              ),
          ],
        ),
      ),
      bottomNavigationBar: basket.isEmpty
          ? null
          : _OrderBar(
              itemCount: basket.itemCount,
              total: basket.total,
              isDark: isDark,
              onTap: () => showFnbOrderSheet(
                context,
                storeId: widget.storeId,
                storeName: widget.storeName,
                isDark: isDark,
              ),
            ),
      body: menuAsync.when(
        skipLoadingOnRefresh: true,
        loading: () => const Center(
          child: CircularProgressIndicator(color: PixelColors.primary),
        ),
        error: (e, st) {
          debugPrint('FnbMenuScreen load failed: $e\n$st');
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
            return Center(
              child: Text(
                'No items on the menu yet.',
                style: TextStyle(fontSize: 14, color: textSecond),
              ),
            );
          }
          final current = sections.firstWhere(
            (s) => s.title == _selected,
            orElse: () => sections.first,
          );

          return Column(
            children: [
              if (sections.length > 1)
                SizedBox(
                  height: 54,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    itemCount: sections.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, i) => _SectionChip(
                      label: sections[i].title,
                      selected: sections[i].title == current.title,
                      isDark: isDark,
                      onTap: () =>
                          setState(() => _selected = sections[i].title),
                    ),
                  ),
                ),
              Expanded(child: _grid(current.items, basket, isDark)),
            ],
          );
        },
      ),
    );
  }

  Widget _grid(List<MenuItem> items, List<BasketLine> basket, bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final tileWidth = (constraints.maxWidth -
                _gutter * 2 -
                _gap * (_columns - 1)) /
            _columns;
        final scale = MediaQuery.textScalerOf(context)
            .scale(1)
            .clamp(1.0, _maxTextScale)
            .toDouble();

        // Square photo, then two lines of name and one line of price. The
        // text scale is capped so the fixed tile height always fits it.
        return MediaQuery.withClampedTextScaling(
          maxScaleFactor: _maxTextScale,
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(_gutter, 8, _gutter, 24),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: _columns,
              crossAxisSpacing: _gap,
              mainAxisSpacing: 16,
              mainAxisExtent: tileWidth + 62 * scale,
            ),
            itemCount: items.length,
            itemBuilder: (context, i) => _MenuTile(
              item: items[i],
              isDark: isDark,
              inOrder: basket.countOf(items[i].id),
              onTap: () => _openDish(items[i]),
            ),
          ),
        );
      },
    );
  }

  void _openDish(MenuItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FnbDishScreen(item: item, storeId: widget.storeId),
      ),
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
//  MENU TILE
// ─────────────────────────────────────────

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.item,
    required this.isDark,
    required this.inOrder,
    required this.onTap,
  });

  final MenuItem item;
  final bool isDark;

  /// How many of this dish are already in the order.
  final int inOrder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;

    return Semantics(
      button: true,
      label: '${item.name}, ${formatUgx(item.price)}'
          '${item.isAvailable ? '' : ', sold out'}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (item.hasImage)
                      CachedNetworkImage(
                        imageUrl: item.imageUrl!,
                        fit: BoxFit.cover,
                        memCacheWidth: 300,
                        fadeInDuration: Duration.zero,
                        errorWidget: (_, __, ___) => ColoredBox(color: border),
                      )
                    else
                      ColoredBox(
                        color: border,
                        child: Icon(
                          Icons.restaurant_outlined,
                          size: 26,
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
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    if (inOrder > 0)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 22),
                          height: 22,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: PixelColors.primary,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Text(
                            '$inOrder',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: item.isAvailable ? textPrimary : textSecond,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              formatUgx(item.price),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: item.isAvailable ? textPrimary : textSecond,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  ORDER BAR (running total)
// ─────────────────────────────────────────

class _OrderBar extends StatelessWidget {
  const _OrderBar({
    required this.itemCount,
    required this.total,
    required this.isDark,
    required this.onTap,
  });

  final int itemCount;
  final num total;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg =
        isDark ? PixelColors.darkBackground : PixelColors.lightBackground;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottomInset),
      decoration: BoxDecoration(
        color: bg,
        border: Border(top: BorderSide(color: border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  itemCount == 1 ? '1 item' : '$itemCount items',
                  style: TextStyle(fontSize: 13, color: textSecond),
                ),
                Text(
                  formatUgx(total),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: textPrimary,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: PixelColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 22),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'View order',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
