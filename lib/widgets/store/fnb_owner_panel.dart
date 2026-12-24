// lib/widgets/store/fnb_owner_panel.dart
//
// What the owner of a Food & Beverages centre sees on their own landing page,
// between the cover/name and the reviews. One scroll, nothing to open first:
//
//   1. Black dashboard card (bento): total revenue (completed orders only),
//      open orders (green below 10, red from 10), rating and reviews,
//      followers, dishes, then location, opening hours and about.
//   2. Menu: a row of small cards (photo, name, price). The dot on a card is
//      green while the dish is available and red when it is sold out; tap it
//      to flip. The last card adds a meal.
//   3. Offers: two flat rows. "Deals & flash sales" opens the deal sheet
//      (percent off a dish, optional end time); "Announcement" opens the
//      note that shows at the top of the page.
//   4. Orders: Dine-in / Takeaway / Delivery chips, a red dot on a chip while
//      an order of that type is waiting, tap a chip to list its open orders.
//      Tapping an order opens it to change its status; a delivery order also
//      shows where to deliver.
//
// New orders arrive live (one realtime channel for the centre).

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import '../../utils/haptics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../models/menu_order.dart';
import '../../models/store_model.dart';
import '../../services/fnb_announcement_service.dart';
import '../../services/menu_service.dart';
import '../../services/order_service.dart';
import '../../services/working_hours_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/order_status_style.dart';
import '../../utils/order_time.dart';
import '../../view/profile/menu_item_form_screen.dart';
import '../../view/profile/store_order_detail_screen.dart';
import 'fnb_announcement_sheet.dart';
import 'fnb_deal_sheet.dart';

class FnbOwnerPanel extends ConsumerStatefulWidget {
  const FnbOwnerPanel({
    super.key,
    required this.store,
    required this.cityName,
    required this.isDark,
  });

  final StoreModel store;
  final String cityName;
  final bool isDark;

  @override
  ConsumerState<FnbOwnerPanel> createState() => _FnbOwnerPanelState();
}

class _FnbOwnerPanelState extends ConsumerState<FnbOwnerPanel> {
  List<MenuItem> _items = const [];
  bool _menuLoading = true;
  bool _menuFailed = false;
  String? _menuError; // the reason, so a setup problem is visible

  List<MenuOrder> _orders = const [];
  bool _ordersLoading = true;
  bool _ordersFailed = false;
  num? _revenue; // null = not loaded (shows a dash)

  MenuOrderType? _openType;
  RealtimeChannel? _channel;

  String get _storeId => widget.store.id;
  bool get isDark => widget.isDark;

  @override
  void initState() {
    super.initState();
    _loadMenu();
    _loadOrders();
    _channel = OrderService.instance.subscribe(
      _storeId,
      onChange: () => _loadOrders(quiet: true),
      onNewOrder: _announceNewOrder,
    );
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) OrderService.instance.unsubscribe(channel);
    super.dispose();
  }

  // ── Data ──────────────────────────────────────────────────────

  Future<void> _loadMenu() async {
    setState(() {
      _menuLoading = true;
      _menuFailed = false;
      _menuError = null;
    });
    try {
      final items = await MenuService.instance.fetchMenu(_storeId);
      if (!mounted) return;
      setState(() {
        _items = items;
        _menuLoading = false;
      });
    } catch (e, st) {
      debugPrint('FnbOwnerPanel: menu load failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _menuLoading = false;
        _menuFailed = true;
        _menuError = e is MenuException ? e.message : null;
      });
    }
  }

  Future<void> _loadOrders({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _ordersLoading = true;
        _ordersFailed = false;
      });
    }
    try {
      final results = await Future.wait<Object?>([
        OrderService.instance.fetchOrders(_storeId),
        // Revenue is a convenience: if it cannot load the rest still works.
        OrderService.instance
            .fetchRevenue(_storeId)
            .then<Object?>((v) => v)
            .catchError((Object e) {
          debugPrint('FnbOwnerPanel: revenue load failed: $e');
          return null;
        }),
      ]);
      if (!mounted) return;
      setState(() {
        _orders = results[0]! as List<MenuOrder>;
        _revenue = results[1] as num?;
        _ordersLoading = false;
        _ordersFailed = false;
      });
    } catch (e, st) {
      debugPrint('FnbOwnerPanel: orders load failed: $e\n$st');
      if (!mounted || quiet) return; // keep what is on screen
      setState(() {
        _ordersLoading = false;
        _ordersFailed = true;
      });
    }
  }

  void _announceNewOrder() {
    if (!mounted) return;
    AppHaptics.medium();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('New order received')));
  }

  // ── Menu actions ──────────────────────────────────────────────

  Future<void> _openForm([MenuItem? item]) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => MenuItemFormScreen(
          storeId: _storeId,
          item: item,
          existingSections: {for (final i in _items) i.section}.toList(),
        ),
      ),
    );
    if (changed == true) _loadMenu();
  }

  Future<void> _toggle(MenuItem item) async {
    final index = _items.indexWhere((i) => i.id == item.id);
    if (index == -1) return;
    AppHaptics.selection();

    // Optimistic: flip now, put it back if the save fails.
    final next = item.copyWith(isAvailable: !item.isAvailable);
    setState(() => _items = [..._items]..[index] = next);
    try {
      await MenuService.instance.setAvailable(item.id, next.isAvailable);
    } catch (e, st) {
      debugPrint('FnbOwnerPanel: toggle failed: $e\n$st');
      if (!mounted) return;
      setState(() => _items = [..._items]..[index] = item);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't update this dish.")),
        );
    }
  }

  Future<void> _openDeals() async {
    final changed = await showFnbDealSheet(
      context,
      items: _items,
      isDark: isDark,
    );
    if (changed == true && mounted) _loadMenu();
  }

  Future<void> _openAnnouncement() async {
    final current = ref.read(fnbAnnouncementProvider(_storeId)).valueOrNull;
    final changed = await showFnbAnnouncementSheet(
      context,
      storeId: _storeId,
      current: current,
      isDark: isDark,
    );
    if (changed == true && mounted) {
      ref.invalidate(fnbAnnouncementProvider(_storeId));
    }
  }

  // ── Order actions ─────────────────────────────────────────────

  Future<void> _openOrder(MenuOrder order) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => StoreOrderDetailScreen(order: order)),
    );
    if (changed == true) _loadOrders(quiet: true);
  }

  List<MenuOrder> get _openOrders => [
        for (final o in _orders.reversed)
          if (o.status.isOpen) o, // oldest first
      ];

  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _dashboard(),
        _menuSection(),
        _offersSection(),
        _ordersSection(),
      ],
    );
  }

  // ── 1. Dashboard card ─────────────────────────────────────────

  static const Color _ink = Color(0xFF111111);
  static const Color _tile = Color(0xFF1E1E1E);

  Widget _dashboard() {
    final store = widget.store;
    final open = _openOrders.length;
    final hours = ref.watch(storeHoursProvider(_storeId)).valueOrNull;
    final hoursText = hours == null
        ? 'Opening hours not set'
        : hours.statusLabel(DateTime.now());
    final about = store.description.trim();
    final location = [
      if (widget.cityName.isNotEmpty) widget.cityName,
      if (store.lat != null && store.lng != null) 'map pin set',
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _ink,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total revenue',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _revenue == null ? 'UGX —' : formatUgx(_revenue!),
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Completed orders only',
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.4),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _Tile(
                  label: 'Open orders',
                  value: _ordersLoading ? '—' : '$open',
                  valueColor:
                      open >= 10 ? PixelColors.error : PixelColors.success,
                  color: _tile,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Tile(
                  label: store.reviewCount > 0
                      ? '${store.reviewCount} '
                          '${store.reviewCount == 1 ? 'review' : 'reviews'}'
                      : 'No reviews yet',
                  value: store.reviewCount > 0
                      ? store.rating.toStringAsFixed(1)
                      : '—',
                  icon: store.reviewCount > 0 ? Icons.star_rounded : null,
                  iconColor: const Color(0xFFFFC043),
                  color: _tile,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _Tile(
                  label: 'Followers',
                  value: '${store.followerCount}',
                  color: _tile,
                  compact: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Tile(
                  label: 'Dishes',
                  value: _menuLoading ? '—' : '${_items.length}',
                  color: _tile,
                  compact: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _InfoLine(
            icon: Icons.location_on_outlined,
            text: location.isEmpty ? 'Location not set' : location,
          ),
          _InfoLine(icon: Icons.schedule_outlined, text: hoursText),
          if (about.isNotEmpty)
            _InfoLine(
              icon: Icons.info_outline,
              text: about,
              maxLines: 2,
            ),
        ],
      ),
    );
  }

  // ── 2. Menu strip ─────────────────────────────────────────────

  Widget _sectionHeader(String title, {String? trailing}) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
          ),
          if (trailing != null)
            Text(trailing, style: TextStyle(fontSize: 12, color: textSecond)),
        ],
      ),
    );
  }

  Widget _menuSection() {
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    Widget body;
    if (_menuLoading) {
      body = const SizedBox(
        height: 150,
        child: Center(
          child: CircularProgressIndicator(color: PixelColors.primary),
        ),
      );
    } else if (_menuFailed) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _menuError == null
                    ? "Couldn't load your menu."
                    : "Couldn't load your menu.\n$_menuError",
                style: TextStyle(fontSize: 14, color: textSecond),
              ),
            ),
            TextButton(onPressed: _loadMenu, child: const Text('Try again')),
          ],
        ),
      );
    } else {
      body = SizedBox(
        height: 168,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: _items.length + 1,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, i) {
            if (i == _items.length) {
              return _AddMealCard(isDark: isDark, onTap: _openForm);
            }
            final item = _items[i];
            return _MealCard(
              item: item,
              isDark: isDark,
              onOpen: () => _openForm(item),
              onToggle: () => _toggle(item),
            );
          },
        ),
      );
    }

    final available = _items.where((i) => i.isAvailable).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          'Menu',
          trailing: _items.isEmpty
              ? null
              : '$available of ${_items.length} available',
        ),
        body,
      ],
    );
  }

  // ── 3. Offers ─────────────────────────────────────────────────

  Widget _offersSection() {
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final announcement =
        ref.watch(fnbAnnouncementProvider(_storeId)).valueOrNull;
    final running = _items.where((i) => i.hasDeal).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Offers'),
        _OfferRow(
          icon: Icons.local_offer_outlined,
          title: 'Deals & flash sales',
          subtitle: running == 0 ? 'No deals running' : '$running running',
          isDark: isDark,
          onTap: _openDeals,
        ),
        Divider(
            height: 1, thickness: 1, indent: 16, endIndent: 16, color: border),
        _OfferRow(
          icon: Icons.campaign_outlined,
          title: 'Announcement',
          subtitle: announcement?.message ?? 'Nothing posted',
          isDark: isDark,
          onTap: _openAnnouncement,
        ),
      ],
    );
  }

  // ── 4. Orders ─────────────────────────────────────────────────

  Widget _ordersSection() {
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final options = ref.watch(fnbOptionsProvider(_storeId)).valueOrNull ??
        FnbOptions.defaults;

    final open = _openOrders;
    bool offered(MenuOrderType t) {
      switch (t) {
        case MenuOrderType.dineIn:
          return options.dineIn;
        case MenuOrderType.takeaway:
          return options.takeaway;
        case MenuOrderType.delivery:
          return options.delivery;
      }
    }

    // Show what the owner offers, plus any type that still has an open order
    // (e.g. delivery switched off while a delivery is on its way).
    final types = [
      for (final t in MenuOrderType.values)
        if (offered(t) || open.any((o) => o.orderType == t)) t,
    ];

    Widget body;
    if (_ordersLoading) {
      body = const Padding(
        padding: EdgeInsets.all(24),
        child: Center(
          child: CircularProgressIndicator(color: PixelColors.primary),
        ),
      );
    } else if (_ordersFailed) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                "Couldn't load your orders.",
                style: TextStyle(fontSize: 14, color: textSecond),
              ),
            ),
            TextButton(onPressed: _loadOrders, child: const Text('Try again')),
          ],
        ),
      );
    } else if (types.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
          'Turn on Dine-in, Takeaway or Delivery in settings to take orders.',
          style: TextStyle(fontSize: 13, color: textSecond),
        ),
      );
    } else {
      final selected =
          (_openType != null && types.contains(_openType)) ? _openType : null;
      final shown = selected == null
          ? const <MenuOrder>[]
          : [
              for (final o in open)
                if (o.orderType == selected) o
            ];

      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 10,
              children: [
                for (final t in types)
                  _TypeChip(
                    type: t,
                    isDark: isDark,
                    selected: t == selected,
                    count: open.where((o) => o.orderType == t).length,
                    hasNew: open.any(
                      (o) =>
                          o.orderType == t &&
                          o.status == MenuOrderStatus.newOrder,
                    ),
                    onTap: () => setState(
                      () => _openType = (t == selected) ? null : t,
                    ),
                  ),
              ],
            ),
          ),
          if (selected != null) ...[
            const SizedBox(height: 12),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'No active ${selected.label.toLowerCase()} orders.',
                  style: TextStyle(fontSize: 13, color: textSecond),
                ),
              )
            else
              for (final order in shown)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: _OrderTile(
                    order: order,
                    isDark: isDark,
                    border: border,
                    onTap: () => _openOrder(order),
                  ),
                ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Orders'),
        body,
        const SizedBox(height: 8),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  DASHBOARD PIECES
// ─────────────────────────────────────────

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.value,
    required this.color,
    this.valueColor = Colors.white,
    this.icon,
    this.iconColor,
    this.compact = false,
  });

  final String label;
  final String value;
  final Color color;
  final Color valueColor;
  final IconData? icon;
  final Color? iconColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding:
          EdgeInsets.symmetric(horizontal: 14, vertical: compact ? 10 : 14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: compact ? 18 : 22, color: iconColor),
                const SizedBox(width: 4),
              ],
              Text(
                value,
                style: TextStyle(
                  fontSize: compact ? 18 : 26,
                  fontWeight: FontWeight.w700,
                  color: valueColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.55),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text, this.maxLines = 1});

  final IconData icon;
  final String text;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.white.withValues(alpha: 0.5)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                height: 1.3,
                color: Colors.white.withValues(alpha: 0.75),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  MENU CARDS
// ─────────────────────────────────────────

/// A flat row on the page background: icon, title, one line under it,
/// chevron. No box, so it sits like the rows of the Profile menu.
class _OfferRow extends StatelessWidget {
  const _OfferRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isDark,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    return Semantics(
      button: true,
      label: '$title, $subtitle',
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 22, color: PixelColors.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: textSecond),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 22, color: textSecond),
            ],
          ),
        ),
      ),
    );
  }
}

class _MealCard extends StatelessWidget {
  const _MealCard({
    required this.item,
    required this.isDark,
    required this.onOpen,
    required this.onToggle,
  });

  final MenuItem item;
  final bool isDark;
  final VoidCallback onOpen;
  final VoidCallback onToggle;

  static const double _width = 132;
  static const double _photo = 96;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final dot = item.isAvailable ? PixelColors.success : PixelColors.error;

    return Semantics(
      button: true,
      label: '${item.name}, ${item.isAvailable ? 'available' : 'sold out'}',
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onOpen,
        child: Container(
          width: _width,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(17),
                    ),
                    child: Opacity(
                      opacity: item.isAvailable ? 1 : 0.5,
                      child: SizedBox(
                        width: _width,
                        height: _photo,
                        child: item.hasImage
                            ? CachedNetworkImage(
                                imageUrl: item.imageUrl!,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) =>
                                    _placeholder(border, textSecond),
                              )
                            : _placeholder(border, textSecond),
                      ),
                    ),
                  ),
                  // The availability dot. A generous tap area around a small
                  // dot; the white ring keeps it visible on any photo.
                  Positioned(
                    top: 0,
                    right: 0,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onToggle,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: dot,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                child: Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 0),
                child: Text(
                  !item.isAvailable
                      ? 'Sold out'
                      : item.hasDeal
                          ? '${formatUgx(item.effectivePrice)} · -${item.discountPercent}%'
                          : formatUgx(item.price),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: item.isAvailable ? textSecond : PixelColors.error,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder(Color background, Color icon) => Container(
        color: background,
        child: Icon(Icons.restaurant_outlined, size: 28, color: icon),
      );
}

class _AddMealCard extends StatelessWidget {
  const _AddMealCard({required this.isDark, required this.onTap});

  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    return Semantics(
      button: true,
      label: 'Add a meal',
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          width: 96,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_rounded, size: 30, color: PixelColors.primary),
              SizedBox(height: 4),
              Text(
                'Add meal',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: PixelColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  ORDER CHIPS AND TILES
// ─────────────────────────────────────────

class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.type,
    required this.isDark,
    required this.selected,
    required this.count,
    required this.hasNew,
    required this.onTap,
  });

  final MenuOrderType type;
  final bool isDark;
  final bool selected;
  final int count;
  final bool hasNew;
  final VoidCallback onTap;

  IconData get _icon {
    switch (type) {
      case MenuOrderType.dineIn:
        return Icons.restaurant_outlined;
      case MenuOrderType.takeaway:
        return Icons.shopping_bag_outlined;
      case MenuOrderType.delivery:
        return Icons.delivery_dining_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final surface = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final foreground = selected ? Colors.white : textPrimary;

    return Semantics(
      button: true,
      selected: selected,
      label: '${type.label}, $count open'
          '${hasNew ? ', new order waiting' : ''}',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: selected ? PixelColors.primary : surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? PixelColors.primary : border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_icon, size: 16, color: foreground),
                  const SizedBox(width: 6),
                  Text(
                    count > 0 ? '${type.label} · $count' : type.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: foreground,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (hasNew)
            Positioned(
              top: -3,
              right: -3,
              child: Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  color: PixelColors.error,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark
                        ? PixelColors.darkBackground
                        : PixelColors.lightBackground,
                    width: 2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({
    required this.order,
    required this.isDark,
    required this.border,
    required this.onTap,
  });

  final MenuOrder order;
  final bool isDark;
  final Color border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final color = orderStatusColor(order.status);
    final items =
        '${order.itemCount} ${order.itemCount == 1 ? 'item' : 'items'}';
    final isDelivery = order.orderType == MenuOrderType.delivery;
    final where = order.deliveryNote ??
        (order.hasDeliveryPoint ? 'Location shared' : null);

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${order.number} · ${order.buyerName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$items · ${formatUgx(order.total)} · '
                    '${orderAgo(order.createdAt)}',
                    style: TextStyle(fontSize: 12, color: textSecond),
                  ),
                  if (isDelivery && where != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: textSecond,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            where,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: textSecond),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                order.status.labelFor(order.orderType),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
