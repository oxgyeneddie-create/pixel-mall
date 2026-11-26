// lib/view/service/fnb_menu_screen.dart
//
// The full menu of a Food & Beverages centre, opened when a customer taps
// "Menu" on the centre's page. Nothing here is downloaded before that tap.
//
//   - section chips (Starters, Mains, Drinks ...); one section at a time, so
//     only that section's photos load
//   - flat rows on the page background, photo on the right, sold-out dimmed
//   - tap a dish for a larger photo, the description and its ingredients

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../services/menu_service.dart';
import '../../utils/currency_format.dart';

class FnbMenuScreen extends ConsumerStatefulWidget {
  const FnbMenuScreen({super.key, required this.storeId, this.storeName});

  final String storeId;
  final String? storeName;

  @override
  ConsumerState<FnbMenuScreen> createState() => _FnbMenuScreenState();
}

class _FnbMenuScreenState extends ConsumerState<FnbMenuScreen> {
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
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 32),
                  itemCount: current.items.length,
                  itemBuilder: (context, i) => _MenuRow(
                    item: current.items[i],
                    isDark: isDark,
                    showDivider: i < current.items.length - 1,
                    onTap: () => _openDish(current.items[i], isDark),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openDish(MenuItem item, bool isDark) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor:
          isDark ? PixelColors.darkSurface : PixelColors.lightBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _DishSheet(item: item, isDark: isDark),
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
//  MENU ROW
// ─────────────────────────────────────────

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.item,
    required this.isDark,
    required this.showDivider,
    required this.onTap,
  });

  final MenuItem item;
  final bool isDark;
  final bool showDivider;
  final VoidCallback onTap;

  static const double _photo = 88;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;

    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Opacity(
            opacity: item.isAvailable ? 1 : 0.5,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                        if (item.description.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            item.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.35,
                              color: textSecond,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          item.isAvailable
                              ? formatUgx(item.price)
                              : 'Sold out',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (item.hasImage) ...[
                    const SizedBox(width: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: _photo,
                        height: _photo,
                        child: CachedNetworkImage(
                          imageUrl: item.imageUrl!,
                          fit: BoxFit.cover,
                          memCacheWidth: 264,
                          fadeInDuration: Duration.zero,
                          errorWidget: (_, __, ___) =>
                              ColoredBox(color: border),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            thickness: 1,
            indent: 16,
            endIndent: 16,
            color: border,
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  DISH DETAIL (bottom sheet)
// ─────────────────────────────────────────

class _DishSheet extends StatelessWidget {
  const _DishSheet({required this.item, required this.isDark});

  final MenuItem item;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: item.hasImage ? 0.78 : 0.5,
      minChildSize: 0.35,
      maxChildSize: 0.92,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: EdgeInsets.zero,
        children: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          if (item.hasImage)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: CachedNetworkImage(
                    imageUrl: item.imageUrl!,
                    fit: BoxFit.cover,
                    memCacheWidth: 1080,
                    fadeInDuration: Duration.zero,
                    errorWidget: (_, __, ___) => ColoredBox(color: border),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.isAvailable
                      ? formatUgx(item.price)
                      : '${formatUgx(item.price)} · Sold out',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: item.isAvailable
                        ? textPrimary
                        : textSecond,
                  ),
                ),
                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    item.description,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      color: textPrimary,
                    ),
                  ),
                ],
                if (item.ingredients.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  Text(
                    'Ingredients',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final ingredient in item.ingredients)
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
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
