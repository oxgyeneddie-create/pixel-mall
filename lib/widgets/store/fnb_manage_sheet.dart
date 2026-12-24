// lib/widgets/store/fnb_manage_sheet.dart
//
// The owner's settings for a Food & Beverages centre, opened from the gear on
// the centre's own landing page. Everything that is not a daily action lives
// here so the page itself stays about orders and the menu:
//
//   - Opening hours
//   - Service settings (name, photos, description, WhatsApp)
//   - What you offer: Dine-in, Takeaway, Delivery. Each switch saves at once.
//
// Resolves to true when the centre's own details changed (the page should
// reload them); null otherwise.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../models/store_model.dart';
import '../../services/menu_service.dart';
import '../../view/profile/edit_service_centre_screen.dart';
import '../../view/profile/working_hours_screen.dart';

Future<bool?> showFnbManageSheet(
  BuildContext context, {
  required StoreModel store,
  required bool isDark,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor:
        isDark ? PixelColors.darkSurface : PixelColors.lightBackground,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _ManageSheet(store: store, isDark: isDark),
  );
}

class _ManageSheet extends ConsumerStatefulWidget {
  const _ManageSheet({required this.store, required this.isDark});

  final StoreModel store;
  final bool isDark;

  @override
  ConsumerState<_ManageSheet> createState() => _ManageSheetState();
}

class _ManageSheetState extends ConsumerState<_ManageSheet> {
  bool _saving = false;

  String get _storeId => widget.store.id;
  bool get isDark => widget.isDark;

  Future<void> _openHours() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => WorkingHoursScreen(storeId: _storeId)),
    );
  }

  Future<void> _openSettings() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EditServiceCentreScreen(centre: widget.store),
      ),
    );
    if (saved == true && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _setOptions(FnbOptions next) async {
    if (_saving) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await MenuService.instance.saveOptions(_storeId, next);
      ref.invalidate(fnbOptionsProvider(_storeId));
    } catch (e, st) {
      debugPrint('FnbManageSheet: save options failed: $e\n$st');
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't save. Please try again.")),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final options = ref.watch(fnbOptionsProvider(_storeId)).valueOrNull ??
        FnbOptions.defaults;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    Widget row({
      required IconData icon,
      required String label,
      String? subtitle,
      required VoidCallback onTap,
    }) {
      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 22, color: textSecond),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: textPrimary,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(fontSize: 12, color: textSecond),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 20, color: textSecond),
            ],
          ),
        ),
      );
    }

    Widget offer({
      required IconData icon,
      required String label,
      required bool value,
      required ValueChanged<bool> onChanged,
    }) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
        child: Row(
          children: [
            Icon(icon, size: 22, color: textSecond),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 15, color: textPrimary),
              ),
            ),
            Switch(
              value: value,
              activeTrackColor: PixelColors.primary,
              onChanged: _saving ? null : onChanged,
            ),
          ],
        ),
      );
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: 12 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Text(
                'Settings',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
            ),
            row(
              icon: Icons.schedule_outlined,
              label: 'Opening hours',
              onTap: _openHours,
            ),
            row(
              icon: Icons.settings_outlined,
              label: 'Service settings',
              subtitle: 'Name, photos, description and WhatsApp',
              onTap: _openSettings,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
              child: Text(
                'WHAT YOU OFFER',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                  color: textSecond,
                ),
              ),
            ),
            offer(
              icon: Icons.restaurant_outlined,
              label: 'Dine-in',
              value: options.dineIn,
              onChanged: (v) => _setOptions(FnbOptions(
                dineIn: v,
                takeaway: options.takeaway,
                delivery: options.delivery,
              )),
            ),
            offer(
              icon: Icons.shopping_bag_outlined,
              label: 'Takeaway',
              value: options.takeaway,
              onChanged: (v) => _setOptions(FnbOptions(
                dineIn: options.dineIn,
                takeaway: v,
                delivery: options.delivery,
              )),
            ),
            offer(
              icon: Icons.delivery_dining_outlined,
              label: 'Delivery',
              value: options.delivery,
              onChanged: (v) => _setOptions(FnbOptions(
                dineIn: options.dineIn,
                takeaway: options.takeaway,
                delivery: v,
              )),
            ),
          ],
        ),
      ),
    );
  }
}
