// lib/view/profile/store_order_detail_screen.dart
//
// One order, as the owner reads it in the kitchen:
//
//   - order number, status and when it came in
//   - who ordered, with a Call button when they left a phone number
//   - every dish with its quantity, spice level and line price, then the total
//   - one button for the next step (Start preparing -> Mark as ready ->
//     Complete order, or Mark as delivered for a delivery) and a Cancel option while the order is still open
//
// Pops true when the status changed so the list reloads.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/menu_order.dart';
import '../../services/order_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/directions_launcher.dart';
import '../../utils/order_status_style.dart';
import '../../utils/order_time.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';

class StoreOrderDetailScreen extends StatefulWidget {
  const StoreOrderDetailScreen({super.key, required this.order});

  final MenuOrder order;

  @override
  State<StoreOrderDetailScreen> createState() => _StoreOrderDetailScreenState();
}

class _StoreOrderDetailScreenState extends State<StoreOrderDetailScreen> {
  late MenuOrderStatus _status;
  bool _busy = false;
  bool _changed = false;

  MenuOrder get _order => widget.order;

  @override
  void initState() {
    super.initState();
    _status = _order.status;
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _move(MenuOrderStatus to) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await OrderService.instance.setStatus(_order.id, to);
      if (!mounted) return;
      setState(() {
        _status = to;
        _busy = false;
        _changed = true;
      });
    } on OrderException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(e.message);
    } catch (e, st) {
      debugPrint('StoreOrderDetail: status change failed: $e\n$st');
      if (!mounted) return;
      setState(() => _busy = false);
      _snack("Couldn't update this order. Please try again.");
    }
  }

  Future<void> _confirmCancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this order?'),
        content: Text('${_order.number} for ${_order.buyerName} will be '
            'marked as cancelled.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep order'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Cancel order',
              style: TextStyle(color: PMColors.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) await _move(MenuOrderStatus.cancelled);
  }

  Future<void> _call(String phone) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
      if (!ok) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not start the call.')),
        );
      }
    } catch (e, st) {
      debugPrint('StoreOrderDetail: call failed: $e\n$st');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not start the call.')),
      );
    }
  }

  Widget _itemRow(MenuOrderItem item) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: PMSpacing.md,
        vertical: 12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 36,
            child: Text('${item.quantity}×', style: PMTextStyles.bodyMedium),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, style: PMTextStyles.bodyMedium),
                if (item.spice != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    '${item.spice!.label} spice',
                    style: PMTextStyles.caption,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: PMSpacing.sm),
          Text(formatUgx(item.lineTotal), style: PMTextStyles.bodyRegular),
        ],
      ),
    );
  }

  Future<void> _openMaps() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ok = await DirectionsLauncher.openDirections(
        lat: _order.deliveryLat!,
        lng: _order.deliveryLng!,
      );
      if (!ok) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not open maps.')),
        );
      }
    } catch (e, st) {
      debugPrint('OrderDetail: open maps failed: $e\n$st');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not open maps.')),
      );
    }
  }

  Widget? _actions() {
    final next = _status.next;
    if (next == null) return null;

    return Container(
      padding: EdgeInsets.fromLTRB(
        PMSpacing.md,
        PMSpacing.sm + 4,
        PMSpacing.md,
        PMSpacing.sm + 4 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: const BoxDecoration(
        color: PMColors.background,
        border: Border(top: BorderSide(color: PMColors.divider)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _busy ? null : () => _move(next),
              style: ElevatedButton.styleFrom(
                backgroundColor: PMColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(PMRadius.button),
                ),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _status.nextActionLabelFor(_order.orderType)!,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
          TextButton(
            onPressed: _busy ? null : _confirmCancel,
            child: const Text(
              'Cancel order',
              style: TextStyle(color: PMColors.error),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = orderStatusColor(_status);
    final phone = _order.buyerPhone;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: PMColors.background,
        appBar: AppBar(
          backgroundColor: PMColors.background,
          foregroundColor: PMColors.textPrimary,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          title: Text('Order ${_order.number}', style: PMTextStyles.headline2),
          centerTitle: false,
        ),
        bottomNavigationBar: _actions(),
        body: ListView(
          padding: const EdgeInsets.only(bottom: PMSpacing.xl),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PMSpacing.md,
                PMSpacing.xs,
                PMSpacing.md,
                0,
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _status.labelFor(_order.orderType),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(width: PMSpacing.sm),
                  Text(
                    '${_order.orderType.label} · '
                    '${orderDateTime(_order.createdAt)}',
                    style: PMTextStyles.caption,
                  ),
                ],
              ),
            ),
            const PMSectionHeader(title: 'Customer'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PMSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_order.buyerName, style: PMTextStyles.bodyMedium),
                        if (phone != null) ...[
                          const SizedBox(height: 2),
                          Text(phone, style: PMTextStyles.caption),
                        ],
                      ],
                    ),
                  ),
                  if (phone != null)
                    PMOrangeButton(
                      label: 'Call',
                      outlined: true,
                      onTap: () => _call(phone),
                    ),
                ],
              ),
            ),
            if (_order.orderType == MenuOrderType.delivery) ...[
              const PMSectionHeader(title: 'Deliver to'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: PMSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _order.deliveryNote ??
                            (_order.hasDeliveryPoint
                                ? 'Location shared by the customer'
                                : 'No delivery details were left. '
                                    'Call the customer.'),
                        style: PMTextStyles.bodyRegular,
                      ),
                    ),
                    if (_order.hasDeliveryPoint) ...[
                      const SizedBox(width: PMSpacing.sm),
                      PMOrangeButton(
                        label: 'Open in Maps',
                        outlined: true,
                        onTap: _openMaps,
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const PMSectionHeader(title: 'Items'),
            for (var i = 0; i < _order.items.length; i++) ...[
              _itemRow(_order.items[i]),
              if (i < _order.items.length - 1)
                const Divider(
                  height: 1,
                  thickness: 1,
                  indent: PMSpacing.md,
                  endIndent: PMSpacing.md,
                  color: PMColors.divider,
                ),
            ],
            const Divider(
              height: PMSpacing.lg,
              thickness: 1,
              indent: PMSpacing.md,
              endIndent: PMSpacing.md,
              color: PMColors.divider,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PMSpacing.md),
              child: Row(
                children: [
                  const Text('Total', style: PMTextStyles.bodyMedium),
                  const Spacer(),
                  Text(
                    formatUgx(_order.total),
                    style: PMTextStyles.headline2,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
