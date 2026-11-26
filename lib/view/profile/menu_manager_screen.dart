// lib/view/profile/menu_manager_screen.dart
//
// Owner's menu list for a Food & Beverages centre. Items sit directly on the
// page background in sections, each with a switch for "available today".
// Tap an item to edit it; tap "Add an item" to create one.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';

import '../../models/menu_item.dart';
import '../../services/menu_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import 'menu_item_form_screen.dart';

class MenuManagerScreen extends StatefulWidget {
  const MenuManagerScreen({super.key, required this.storeId});

  final String storeId;

  @override
  State<MenuManagerScreen> createState() => _MenuManagerScreenState();
}

class _MenuManagerScreenState extends State<MenuManagerScreen> {
  List<MenuItem> _items = [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final items = await MenuService.instance.fetchMenu(widget.storeId);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e, st) {
      debugPrint('MenuManager: load failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Future<void> _openForm([MenuItem? item]) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => MenuItemFormScreen(
          storeId: widget.storeId,
          item: item,
          existingSections: {for (final i in _items) i.section}.toList(),
        ),
      ),
    );
    if (changed == true) _load();
  }

  Future<void> _toggle(MenuItem item, bool available) async {
    final index = _items.indexWhere((i) => i.id == item.id);
    if (index == -1) return;

    // Optimistic: flip now, put it back if the save fails.
    setState(() => _items[index] = item.copyWith(isAvailable: available));
    try {
      await MenuService.instance.setAvailable(item.id, available);
    } catch (e, st) {
      debugPrint('MenuManager: toggle failed: $e\n$st');
      if (!mounted) return;
      setState(() => _items[index] = item);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't update this item.")),
        );
    }
  }

  Widget _body() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: PMColors.primary),
      );
    }
    if (_failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Couldn't load your menu.",
              style: PMTextStyles.bodyRegular.copyWith(
                color: PMColors.textSecondary,
              ),
            ),
            const SizedBox(height: PMSpacing.md),
            PMOrangeButton(label: 'Try Again', onTap: _load),
          ],
        ),
      );
    }

    final sections = groupBySection(_items);
    return RefreshIndicator(
      color: PMColors.primary,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: PMSpacing.sm, bottom: PMSpacing.xl),
        children: [
          PMFlatGroup(
            children: [
              PMFlatRow(
                icon: Icons.add_circle_outline,
                label: 'Add an item',
                subtitle: 'A dish or a drink',
                onTap: _openForm,
              ),
            ],
          ),
          if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(PMSpacing.lg),
              child: Text(
                'Your menu is empty. Add your first dish or drink so '
                'customers can see what you serve and what it costs.',
                style: PMTextStyles.bodyRegular.copyWith(
                  color: PMColors.textSecondary,
                ),
              ),
            ),
          for (final section in sections) ...[
            PMSectionHeader(title: section.title),
            for (var i = 0; i < section.items.length; i++) ...[
              _ItemRow(
                item: section.items[i],
                onTap: () => _openForm(section.items[i]),
                onToggle: (v) => _toggle(section.items[i], v),
              ),
              if (i < section.items.length - 1)
                const Divider(
                  height: 1,
                  thickness: 1,
                  indent: PMSpacing.md,
                  endIndent: PMSpacing.md,
                  color: PMColors.divider,
                ),
            ],
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        foregroundColor: PMColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text('Menu', style: PMTextStyles.headline2),
        centerTitle: false,
      ),
      body: _body(),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.onTap,
    required this.onToggle,
  });

  final MenuItem item;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;

  static const double _thumb = 52;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: PMSpacing.md,
          vertical: PMSpacing.sm + 2,
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: _thumb,
                height: _thumb,
                child: item.hasImage
                    ? CachedNetworkImage(
                        imageUrl: item.imageUrl!,
                        fit: BoxFit.cover,
                        memCacheWidth: 156,
                        fadeInDuration: Duration.zero,
                        errorWidget: (_, __, ___) =>
                            const ColoredBox(color: PMColors.badgeGrey),
                      )
                    : const ColoredBox(
                        color: PMColors.badgeGrey,
                        child: Icon(
                          Icons.restaurant_outlined,
                          color: PMColors.textSecondary,
                          size: 22,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: PMSpacing.md - 2),
            Expanded(
              child: Opacity(
                opacity: item.isAvailable ? 1 : 0.5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PMTextStyles.bodyMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.isAvailable
                          ? formatUgx(item.price)
                          : '${formatUgx(item.price)} · Sold out',
                      style: PMTextStyles.caption,
                    ),
                  ],
                ),
              ),
            ),
            Switch(
              value: item.isAvailable,
              onChanged: onToggle,
              activeTrackColor: PMColors.primary,
            ),
          ],
        ),
      ),
    );
  }
}
