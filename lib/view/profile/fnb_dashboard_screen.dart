// lib/view/profile/fnb_dashboard_screen.dart
//
// Owner hub for a Food & Beverages centre, opened from the dashboard button
// on the centre's Profile card:
//   - Orders         (customer orders; a badge counts the ones still new)
//   - Menu           (dishes, drinks, prices, photos)
//   - Opening hours  (the same screen stores use)
//   - What you offer (dine-in / takeaway / delivery, saved as you tap)
//   - View public page
//   - Service settings (name, photos, description, WhatsApp: the edit screen)

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/menu_item.dart';
import '../../models/store_model.dart';
import '../../services/menu_service.dart';
import '../../services/order_service.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import '../store_public_page.dart';
import 'edit_service_centre_screen.dart';
import 'menu_manager_screen.dart';
import 'store_orders_screen.dart';
import 'working_hours_screen.dart';

class FnbDashboardScreen extends StatefulWidget {
  const FnbDashboardScreen({super.key, required this.store});

  final StoreModel store;

  @override
  State<FnbDashboardScreen> createState() => _FnbDashboardScreenState();
}

class _FnbDashboardScreenState extends State<FnbDashboardScreen> {
  FnbOptions? _options; // null while loading
  bool _optionsFailed = false;
  int _newOrders = 0;
  RealtimeChannel? _ordersChannel;

  String get _storeId => widget.store.id;

  @override
  void initState() {
    super.initState();
    _loadOptions();
    _loadNewOrders();
    _ordersChannel = OrderService.instance.subscribe(
      _storeId,
      onChange: _loadNewOrders,
      onNewOrder: _announceNewOrder,
    );
  }

  @override
  void dispose() {
    final channel = _ordersChannel;
    if (channel != null) OrderService.instance.unsubscribe(channel);
    super.dispose();
  }

  Future<void> _loadNewOrders() async {
    try {
      final count = await OrderService.instance.countNew(_storeId);
      if (!mounted) return;
      setState(() => _newOrders = count);
    } catch (e, st) {
      // The badge is a convenience: keep the last count if this fails.
      debugPrint('FnbDashboard: load new orders failed: $e\n$st');
    }
  }

  void _announceNewOrder() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('New order received')));
  }

  /// The edit screen changes what this page shows (name, photos), so after
  /// a save the dashboard closes and Profile reloads with the new details.
  Future<void> _openSettings() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditServiceCentreScreen(centre: widget.store),
      ),
    );
    if (saved == true && mounted) Navigator.pop(context, true);
  }

  Future<void> _openOrders() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => StoreOrdersScreen(storeId: _storeId)),
    );
    if (mounted) _loadNewOrders();
  }

  Future<void> _loadOptions() async {
    setState(() => _optionsFailed = false);
    try {
      final options = await MenuService.instance.fetchOptions(_storeId);
      if (!mounted) return;
      setState(() => _options = options);
    } catch (e, st) {
      debugPrint('FnbDashboard: load options failed: $e\n$st');
      if (!mounted) return;
      setState(() => _optionsFailed = true);
    }
  }

  Future<void> _setOptions(FnbOptions next) async {
    final previous = _options;
    setState(() => _options = next); // optimistic
    try {
      await MenuService.instance.saveOptions(_storeId, next);
    } catch (e, st) {
      debugPrint('FnbDashboard: save options failed: $e\n$st');
      if (!mounted) return;
      setState(() => _options = previous);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't save. Please try again.")),
        );
    }
  }

  void _go(Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  Widget _offerSection() {
    final options = _options;
    if (_optionsFailed) {
      return Padding(
        padding: const EdgeInsets.all(PMSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Text(
                "Couldn't load your options.",
                style: PMTextStyles.bodyRegular.copyWith(
                  color: PMColors.textSecondary,
                ),
              ),
            ),
            PMOrangeButton(label: 'Retry', onTap: _loadOptions),
          ],
        ),
      );
    }
    if (options == null) {
      return const Padding(
        padding: EdgeInsets.all(PMSpacing.lg),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: PMColors.primary,
            ),
          ),
        ),
      );
    }
    return PMFlatGroup(
      children: [
        _OptionRow(
          icon: Icons.restaurant_outlined,
          label: 'Dine-in',
          value: options.dineIn,
          onChanged: (v) => _setOptions(options.copyWith(dineIn: v)),
        ),
        _OptionRow(
          icon: Icons.shopping_bag_outlined,
          label: 'Takeaway',
          value: options.takeaway,
          onChanged: (v) => _setOptions(options.copyWith(takeaway: v)),
        ),
        _OptionRow(
          icon: Icons.delivery_dining_outlined,
          label: 'Delivery',
          value: options.delivery,
          onChanged: (v) => _setOptions(options.copyWith(delivery: v)),
        ),
      ],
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
        title: Text(
          widget.store.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: PMTextStyles.headline2,
        ),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.only(top: PMSpacing.sm, bottom: PMSpacing.xl),
        children: [
          PMFlatGroup(
            children: [
              PMFlatRow(
                icon: Icons.receipt_long_outlined,
                label: 'Orders',
                subtitle: 'Customer orders and their status',
                trailing: _newOrders > 0 ? _NewOrdersBadge(_newOrders) : null,
                onTap: _openOrders,
              ),
              PMFlatRow(
                icon: Icons.menu_book_outlined,
                label: 'Menu',
                subtitle: 'Dishes, drinks, prices and photos',
                onTap: () => _go(MenuManagerScreen(storeId: _storeId)),
              ),
              PMFlatRow(
                icon: Icons.schedule_outlined,
                label: 'Opening hours',
                onTap: () => _go(WorkingHoursScreen(storeId: _storeId)),
              ),
              PMFlatRow(
                icon: Icons.visibility_outlined,
                label: 'View public page',
                subtitle: 'See what customers see',
                onTap: () => _go(StorePublicPage(storeId: _storeId)),
              ),
              PMFlatRow(
                icon: Icons.settings_outlined,
                label: 'Service settings',
                subtitle: 'Name, photos, description and WhatsApp',
                onTap: _openSettings,
              ),
            ],
          ),
          const PMSectionHeader(title: 'WHAT YOU OFFER'),
          _offerSection(),
        ],
      ),
    );
  }
}

/// "3 new" pill on the Orders row.
class _NewOrdersBadge extends StatelessWidget {
  const _NewOrdersBadge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: PMColors.primary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count new',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Same row metrics as PMFlatRow, with a switch instead of a chevron.
class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PMSpacing.md, vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 22, color: PMColors.textSecondary),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: PMTextStyles.bodyRegular)),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: PMColors.primary,
          ),
        ],
      ),
    );
  }
}
