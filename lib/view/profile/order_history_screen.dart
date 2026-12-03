// lib/view/profile/order_history_screen.dart
//
// The customer's own Food & Beverages orders (Profile > Order History).
//
//   Active  orders still with the kitchen (new, preparing, ready), each with
//           a progress line that moves live when the kitchen updates it.
//   Past    completed and cancelled orders, with Reorder.
//
// Cost: one query on open and on pull-to-refresh (latest 100 orders, items
// and centre nested), plus one realtime channel that exists only while this
// screen is open.
//
// Reorder rebuilds the basket from the order's lines against the centre's
// current menu, so dishes that are sold out, deleted or no longer offered at
// that spice level are skipped, and the customer is told which ones.
//
// Rows sit flat on the page background with dividers, no card boxes.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../models/menu_order.dart';
import '../../services/fnb_basket.dart';
import '../../services/menu_service.dart';
import '../../services/order_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/order_status_style.dart';
import '../../utils/order_time.dart';
import '../store_public_page.dart';

class OrderHistoryScreen extends ConsumerStatefulWidget {
  const OrderHistoryScreen({super.key, required this.userId});

  final String userId;

  @override
  ConsumerState<OrderHistoryScreen> createState() =>
      _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends ConsumerState<OrderHistoryScreen> {
  List<MenuOrder> _orders = const [];
  bool _loading = true;
  String? _error;
  RealtimeChannel? _channel;
  String? _reorderingId;

  @override
  void initState() {
    super.initState();
    _load();
    _channel = OrderService.instance.subscribeMine(
      onChange: () {
        if (mounted) _load(silent: true);
      },
    );
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) OrderService.instance.unsubscribe(channel);
    super.dispose();
  }

  /// [silent] keeps the list on screen while a live update reloads it.
  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final orders = await OrderService.instance.fetchMyOrders();
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _error = null;
        _loading = false;
      });
    } on OrderException catch (e) {
      if (!mounted) return;
      // A failed live refresh keeps what is already shown.
      if (silent && _orders.isNotEmpty) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e, st) {
      debugPrint('OrderHistoryScreen load failed: $e\n$st');
      if (!mounted) return;
      if (silent && _orders.isNotEmpty) return;
      setState(() {
        _error = 'Something went wrong. Please try again.';
        _loading = false;
      });
    }
  }

  Future<void> _reorder(MenuOrder order) async {
    if (_reorderingId != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _reorderingId = order.id);

    ProviderSubscription<List<BasketLine>>? hold;
    try {
      final menu = await MenuService.instance.fetchMenu(order.storeId);
      final byId = {for (final m in menu) m.id: m};
      final byName = {for (final m in menu) m.name.toLowerCase(): m};

      final lines = <(MenuItem, SpiceLevel?, int)>[];
      final skipped = <String>[];
      for (final line in order.items) {
        final item = (line.menuItemId != null ? byId[line.menuItemId] : null) ??
            byName[line.name.toLowerCase()];
        if (item == null || !item.isAvailable) {
          skipped.add(line.name);
          continue;
        }
        // A dish that needs a spice level keeps the one ordered, if it is
        // still offered; otherwise it is skipped rather than guessed.
        SpiceLevel? spice;
        if (item.spiceLevels.isNotEmpty) {
          if (line.spice != null && item.spiceLevels.contains(line.spice)) {
            spice = line.spice;
          } else {
            skipped.add(line.name);
            continue;
          }
        }
        lines.add((item, spice, line.quantity));
      }

      if (!mounted) return;
      if (lines.isEmpty) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('None of these dishes are available right now.'),
            ),
          );
        return;
      }

      // The basket is auto-disposed, so it is held open until the centre's
      // page (which watches it) has taken over.
      final provider = fnbBasketProvider(order.storeId);
      hold = ref.listenManual(provider, (_, __) {});
      final basket = ref.read(provider.notifier);
      for (final (item, spice, quantity) in lines) {
        basket.add(item, spice: spice, quantity: quantity);
      }

      if (skipped.isNotEmpty) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Not available now: ${skipped.join(', ')}.'),
            ),
          );
      }

      await navigator.push(
        MaterialPageRoute(
          builder: (_) => StorePublicPage(storeId: order.storeId),
        ),
      );
    } on MenuException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e, st) {
      debugPrint('OrderHistoryScreen reorder failed: $e\n$st');
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't repeat that order. Try again.")),
        );
    } finally {
      hold?.close();
      if (mounted) setState(() => _reorderingId = null);
    }
  }

  void _openStore(String storeId) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StorePublicPage(storeId: storeId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background =
        isDark ? PixelColors.darkBackground : PixelColors.lightBackground;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;

    final active = [
      for (final o in _orders)
        if (o.status.isOpen) o,
    ];
    final past = [
      for (final o in _orders)
        if (!o.status.isOpen) o,
    ];

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: background,
        appBar: AppBar(
          backgroundColor: background,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: textPrimary),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(
            'Orders',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: textPrimary,
            ),
          ),
          centerTitle: false,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Container(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: border)),
              ),
              child: TabBar(
                indicatorColor: PixelColors.primary,
                indicatorWeight: 2.5,
                dividerColor: Colors.transparent,
                labelColor: textPrimary,
                unselectedLabelColor: textSecond,
                labelStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
                tabs: [
                  Tab(
                    text: active.isEmpty
                        ? 'Active'
                        : 'Active (${active.length})',
                  ),
                  const Tab(text: 'Past'),
                ],
              ),
            ),
          ),
        ),
        body: _buildBody(
          active: active,
          past: past,
          textPrimary: textPrimary,
          textSecond: textSecond,
          border: border,
          isDark: isDark,
        ),
      ),
    );
  }

  Widget _buildBody({
    required List<MenuOrder> active,
    required List<MenuOrder> past,
    required Color textPrimary,
    required Color textSecond,
    required Color border,
    required bool isDark,
  }) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: PixelColors.primary),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: textSecond),
              ),
              const SizedBox(height: 8),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    return TabBarView(
      children: [
        _OrderList(
          orders: active,
          emptyTitle: 'No active orders',
          emptyHint: 'Orders you place show up here while they are prepared.',
          onRefresh: _load,
          builder: (order) => _OrderRow(
            order: order,
            isDark: isDark,
            onStoreTap: () => _openStore(order.storeId),
            reordering: false,
            onReorder: null,
          ),
          border: border,
          textPrimary: textPrimary,
          textSecond: textSecond,
        ),
        _OrderList(
          orders: past,
          emptyTitle: 'No past orders yet',
          emptyHint: 'Finished orders are kept here so you can order again.',
          onRefresh: _load,
          builder: (order) => _OrderRow(
            order: order,
            isDark: isDark,
            onStoreTap: () => _openStore(order.storeId),
            reordering: _reorderingId == order.id,
            onReorder: _reorderingId == null ? () => _reorder(order) : null,
          ),
          border: border,
          textPrimary: textPrimary,
          textSecond: textSecond,
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  LIST
// ─────────────────────────────────────────

class _OrderList extends StatelessWidget {
  const _OrderList({
    required this.orders,
    required this.emptyTitle,
    required this.emptyHint,
    required this.onRefresh,
    required this.builder,
    required this.border,
    required this.textPrimary,
    required this.textSecond,
  });

  final List<MenuOrder> orders;
  final String emptyTitle;
  final String emptyHint;
  final Future<void> Function({bool silent}) onRefresh;
  final Widget Function(MenuOrder order) builder;
  final Color border;
  final Color textPrimary;
  final Color textSecond;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: PixelColors.primary,
      onRefresh: () => onRefresh(silent: true),
      child: orders.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(height: MediaQuery.of(context).size.height * 0.22),
                Icon(Icons.receipt_long_outlined, size: 44, color: textSecond),
                const SizedBox(height: 14),
                Text(
                  emptyTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 40),
                  child: Text(
                    emptyHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: textSecond),
                  ),
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 32),
              itemCount: orders.length,
              separatorBuilder: (_, __) => Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                endIndent: 16,
                color: border,
              ),
              itemBuilder: (_, i) => builder(orders[i]),
            ),
    );
  }
}

// ─────────────────────────────────────────
//  ONE ORDER
// ─────────────────────────────────────────

class _OrderRow extends StatelessWidget {
  const _OrderRow({
    required this.order,
    required this.isDark,
    required this.onStoreTap,
    required this.reordering,
    required this.onReorder,
  });

  final MenuOrder order;
  final bool isDark;
  final VoidCallback onStoreTap;
  final bool reordering;

  /// Null disables the Reorder button while another reorder is running.
  final VoidCallback? onReorder;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final statusColor = orderStatusColor(order.status);

    final summary = [
      for (final item in order.items)
        '${item.quantity}× ${item.name}'
            '${item.spice == null ? '' : ' (${item.spice!.label})'}',
    ].join(', ');

    // Reorder is offered on finished orders only (not active, not cancelled).
    final showReorder = order.status == MenuOrderStatus.completed;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onStoreTap,
            borderRadius: BorderRadius.circular(10),
            child: Row(
              children: [
                _Logo(url: order.storeLogoUrl, name: order.storeName ?? ''),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.storeName ?? 'Restaurant',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Order ${order.number} · ${orderDateTime(order.createdAt)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: textSecond),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  order.status.labelFor(order.orderType),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
          if (order.status.isOpen) ...[
            const SizedBox(height: 16),
            _Progress(
              status: order.status,
              type: order.orderType,
              isDark: isDark,
            ),
          ],
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  summary,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.35,
                    color: textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                formatUgx(order.total),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            order.orderType.label,
            style: TextStyle(fontSize: 12, color: textSecond),
          ),
          if (showReorder) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton.icon(
                onPressed: onReorder,
                icon: reordering
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.replay, size: 18),
                label: const Text(
                  'Reorder',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: PixelColors.primary,
                  side: const BorderSide(color: PixelColors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  PROGRESS LINE
// ─────────────────────────────────────────

/// Sent -> Preparing -> Ready -> Completed (Delivered for deliveries). The
/// steps are the kitchen's real statuses, nothing is estimated.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.status,
    required this.type,
    required this.isDark,
  });

  final MenuOrderStatus status;
  final MenuOrderType type;
  final bool isDark;

  int get _step => switch (status) {
        MenuOrderStatus.newOrder => 0,
        MenuOrderStatus.preparing => 1,
        MenuOrderStatus.ready => 2,
        _ => 3,
      };

  @override
  Widget build(BuildContext context) {
    final labels = [
      'Sent',
      'Preparing',
      'Ready',
      MenuOrderStatus.completed.labelFor(type),
    ];
    final idle = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final step = _step;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 2,
                        color: i == 0
                            ? Colors.transparent
                            : (i <= step ? PixelColors.primary : idle),
                      ),
                    ),
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i <= step ? PixelColors.primary : idle,
                      ),
                      child: i <= step
                          ? const Icon(Icons.check,
                              size: 10, color: Colors.white)
                          : null,
                    ),
                    Expanded(
                      child: Container(
                        height: 2,
                        color: i == labels.length - 1
                            ? Colors.transparent
                            : (i < step ? PixelColors.primary : idle),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: i == step ? FontWeight.w700 : FontWeight.w500,
                    color: i == step ? textPrimary : textSecond,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  LOGO
// ─────────────────────────────────────────

class _Logo extends StatelessWidget {
  const _Logo({required this.url, required this.name});

  final String? url;
  final String name;

  static const double _size = 44;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: PixelColors.primary.withOpacity(0.12),
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: PixelColors.primary,
          ),
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: _size,
        height: _size,
        child: (url == null || url!.isEmpty)
            ? fallback
            : CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                memCacheWidth: 160,
                errorWidget: (_, __, ___) => fallback,
              ),
      ),
    );
  }
}