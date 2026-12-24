// lib/view/profile/store_orders_screen.dart
//
// The owner's inbox of customer orders for a Food & Beverages centre.
//
//   Active   new, preparing and ready orders, oldest first so nothing waits
//   History  completed and cancelled orders, newest first
//
// Rows sit on the page background (no cards). A new order shows a blue
// "New" tag. The list refreshes by itself the moment a customer places an
// order, and a banner tells the owner one arrived.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/menu_order.dart';
import '../../services/order_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/order_status_style.dart';
import '../../utils/order_time.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import 'store_order_detail_screen.dart';

class StoreOrdersScreen extends StatefulWidget {
  const StoreOrdersScreen({super.key, required this.storeId});

  final String storeId;

  @override
  State<StoreOrdersScreen> createState() => _StoreOrdersScreenState();
}

class _StoreOrdersScreenState extends State<StoreOrdersScreen> {
  List<MenuOrder> _orders = [];
  bool _loading = true;
  bool _failed = false;
  bool _showHistory = false;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    _channel = OrderService.instance.subscribe(
      widget.storeId,
      onChange: () => _load(quiet: true),
      onNewOrder: _announceNewOrder,
    );
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) OrderService.instance.unsubscribe(channel);
    super.dispose();
  }

  void _announceNewOrder() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('New order received')));
  }

  /// [quiet] reloads without the spinner, for live updates.
  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final orders = await OrderService.instance.fetchOrders(widget.storeId);
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _loading = false;
        _failed = false;
      });
    } catch (e, st) {
      debugPrint('StoreOrders: load failed: $e\n$st');
      if (!mounted) return;
      if (quiet) return; // keep what is on screen
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Future<void> _open(MenuOrder order) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => StoreOrderDetailScreen(order: order)),
    );
    if (changed == true) _load(quiet: true);
  }

  List<MenuOrder> get _active => [
        for (final o in _orders.reversed)
          if (o.status.isOpen) o,
      ];

  List<MenuOrder> get _history => [
        for (final o in _orders)
          if (!o.status.isOpen) o,
      ];

  Widget _tab(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? PMColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(PMRadius.badge),
          border: Border.all(
            color: selected ? PMColors.primary : PMColors.divider,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: selected ? Colors.white : PMColors.textPrimary,
          ),
        ),
      ),
    );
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
              "Couldn't load your orders.",
              style: PMTextStyles.bodyRegular.copyWith(
                color: PMColors.textSecondary,
              ),
            ),
            const SizedBox(height: PMSpacing.sm),
            PMOrangeButton(label: 'Retry', onTap: _load),
          ],
        ),
      );
    }

    final shown = _showHistory ? _history : _active;
    if (shown.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(PMSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.receipt_long_outlined,
                size: 48,
                color: PMColors.textTertiary,
              ),
              const SizedBox(height: PMSpacing.md),
              Text(
                _showHistory ? 'No past orders yet' : 'No active orders',
                style: PMTextStyles.bodyMedium,
              ),
              const SizedBox(height: 4),
              Text(
                _showHistory
                    ? 'Completed and cancelled orders show here.'
                    : 'New orders appear here the moment customers place them.',
                textAlign: TextAlign.center,
                style: PMTextStyles.caption,
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: PMColors.primary,
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: PMSpacing.xl),
        itemCount: shown.length,
        separatorBuilder: (_, __) => const Divider(
          height: 1,
          thickness: 1,
          indent: PMSpacing.md,
          endIndent: PMSpacing.md,
          color: PMColors.divider,
        ),
        itemBuilder: (_, i) => _OrderRow(
          order: shown[i],
          onTap: () => _open(shown[i]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _active.length;

    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        foregroundColor: PMColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text('Orders', style: PMTextStyles.headline2),
        centerTitle: false,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PMSpacing.md,
              PMSpacing.xs,
              PMSpacing.md,
              PMSpacing.sm,
            ),
            child: Row(
              children: [
                _tab(
                  activeCount > 0 ? 'Active ($activeCount)' : 'Active',
                  !_showHistory,
                  () => setState(() => _showHistory = false),
                ),
                const SizedBox(width: PMSpacing.sm),
                _tab(
                  'History',
                  _showHistory,
                  () => setState(() => _showHistory = true),
                ),
              ],
            ),
          ),
          Expanded(child: _body()),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  ORDER ROW
// ─────────────────────────────────────────

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order, required this.onTap});

  final MenuOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = orderStatusColor(order.status);
    final items = order.itemCount == 1 ? '1 item' : '${order.itemCount} items';

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: PMSpacing.md,
          vertical: 14,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(order.number, style: PMTextStyles.bodyMedium),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          order.buyerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: PMTextStyles.bodyRegular,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${order.orderType.label} · $items · '
                    '${orderAgo(order.createdAt)}',
                    style: PMTextStyles.caption,
                  ),
                ],
              ),
            ),
            const SizedBox(width: PMSpacing.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(formatUgx(order.total), style: PMTextStyles.bodyMedium),
                const SizedBox(height: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    order.status.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: PMColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
