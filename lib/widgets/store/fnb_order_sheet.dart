// lib/widgets/store/fnb_order_sheet.dart
//
// "Your order" sheet of a Food & Beverages centre: every line with its own
// quantity control and the total at the bottom.
//
// "Place order" sends the order into the app: the seller is notified and sees
// it on their Orders screen. WhatsApp is an optional second route, offered
// only when the seller switched it on and saved a number; it never replaces
// the in-app order.
//
// Payment is not handled here. The seller confirms the order and takes
// payment directly.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../models/menu_order.dart';
import '../../services/fnb_basket.dart';
import '../../services/location_service.dart';
import '../../services/menu_service.dart';
import '../../services/order_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/whatsapp_number.dart';
import 'fnb_qty_stepper.dart';

Future<void> showFnbOrderSheet(
  BuildContext context, {
  required String storeId,
  required String? storeName,
  required bool isDark,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor:
        isDark ? PixelColors.darkSurface : PixelColors.lightBackground,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _OrderSheet(
      storeId: storeId,
      storeName: storeName ?? 'your restaurant',
      isDark: isDark,
    ),
  );
}

class _OrderSheet extends ConsumerStatefulWidget {
  const _OrderSheet({
    required this.storeId,
    required this.storeName,
    required this.isDark,
  });

  final String storeId;
  final String storeName;
  final bool isDark;

  @override
  ConsumerState<_OrderSheet> createState() => _OrderSheetState();
}

class _OrderSheetState extends ConsumerState<_OrderSheet> {
  bool _placing = false;
  MenuOrderType? _pickedType;

  // Delivery: where to bring the order. A shared location, a written
  // description, or both; the order needs at least one.
  double? _lat;
  double? _lng;
  bool _locating = false;
  final TextEditingController _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _noteController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  bool get _hasDeliveryTarget =>
      (_lat != null && _lng != null) || _noteController.text.trim().isNotEmpty;

  Future<void> _shareLocation() async {
    if (_locating) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _locating = true);
    final result = await LocationService.instance.getCurrentSnapshot();
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (result.isSuccess) {
        _lat = result.position!.latitude;
        _lng = result.position!.longitude;
      }
    });
    if (!result.isSuccess) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              result.message ??
                  "Couldn't get your location. Describe where you are instead.",
            ),
          ),
        );
    }
  }

  String get _storeId => widget.storeId;
  String get _storeName => widget.storeName;
  bool get isDark => widget.isDark;

  /// Sends the order into the app. On success the basket is cleared, which
  /// closes this sheet (see the listener in build), and a confirmation shows
  /// on the menu behind it.
  Future<void> _placeOrder(
    List<BasketLine> lines,
    MenuOrderType orderType,
  ) async {
    if (_placing) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _placing = true);
    try {
      final placed = await OrderService.instance.placeOrder(
        storeId: _storeId,
        lines: lines,
        orderType: orderType,
        deliveryLat: orderType == MenuOrderType.delivery ? _lat : null,
        deliveryLng: orderType == MenuOrderType.delivery ? _lng : null,
        deliveryNote: orderType == MenuOrderType.delivery
            ? _noteController.text.trim()
            : null,
      );
      ref.read(fnbBasketProvider(_storeId).notifier).clear();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 5),
            content: Text(
              'Order #${placed.orderNo} sent to $_storeName. '
              "They'll start on it shortly.",
            ),
          ),
        );
    } on OrderException catch (e) {
      if (!mounted) return;
      setState(() => _placing = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e, st) {
      debugPrint('FnbOrderSheet: place order failed: $e\n$st');
      if (!mounted) return;
      setState(() => _placing = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text("Couldn't place your order. Please try again."),
          ),
        );
    }
  }

  Future<void> _sendOnWhatsApp(
    BuildContext context,
    String number,
    List<BasketLine> lines,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final text = Uri.encodeComponent(buildOrderMessage(_storeName, lines));
    final uri = Uri.parse('https://wa.me/${whatsappDigits(number)}?text=$text');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not open WhatsApp.')),
        );
      }
    } catch (e, st) {
      debugPrint('FnbOrderSheet: WhatsApp launch failed: $e\n$st');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not open WhatsApp.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lines = ref.watch(fnbBasketProvider(_storeId));
    final number = ref.watch(fnbWhatsappProvider(_storeId)).valueOrNull;
    final options = ref.watch(fnbOptionsProvider(_storeId)).valueOrNull ??
        FnbOptions.defaults;
    final types = <MenuOrderType>[
      if (options.dineIn) MenuOrderType.dineIn,
      if (options.takeaway) MenuOrderType.takeaway,
      if (options.delivery) MenuOrderType.delivery,
    ];
    final orderType = (_pickedType != null && types.contains(_pickedType))
        ? _pickedType!
        : (types.isEmpty ? MenuOrderType.dineIn : types.first);

    // Removing the last line, or placing the order, empties the basket:
    // nothing left to show.
    ref.listen<List<BasketLine>>(fnbBasketProvider(_storeId), (_, next) {
      if (next.isEmpty && context.mounted) Navigator.of(context).pop();
    });

    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final maxHeight = MediaQuery.of(context).size.height * 0.85;
    final basket = ref.read(fnbBasketProvider(_storeId).notifier);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Your order',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: basket.clear,
                    child: const Text(
                      'Clear',
                      style: TextStyle(color: PixelColors.error),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: lines.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1,
                  thickness: 1,
                  indent: 16,
                  endIndent: 16,
                  color: border,
                ),
                itemBuilder: (context, i) {
                  final line = lines[i];
                  final detail = [
                    if (line.spice != null) line.spice!.label,
                    '${formatUgx(line.item.effectivePrice)} each',
                  ].join(' · ');
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                line.item.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                detail,
                                style:
                                    TextStyle(fontSize: 13, color: textSecond),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            FnbQtyStepper(
                              value: line.quantity,
                              min: 0,
                              isDark: isDark,
                              onChanged: (v) => basket.setQuantity(line.key, v),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              formatUgx(line.lineTotal),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (types.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Row(
                  children: [
                    for (final type in types) ...[
                      ChoiceChip(
                        label: Text(type.label),
                        selected: type == orderType,
                        showCheckmark: false,
                        selectedColor:
                            PixelColors.primary.withValues(alpha: 0.14),
                        labelStyle: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: type == orderType
                              ? PixelColors.primary
                              : textSecond,
                        ),
                        side: BorderSide(
                          color:
                              type == orderType ? PixelColors.primary : border,
                        ),
                        onSelected: (_) => setState(() => _pickedType = type),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            if (orderType == MenuOrderType.delivery)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _locating ? null : _shareLocation,
                      icon: _locating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              _lat != null
                                  ? Icons.check_circle_outline
                                  : Icons.my_location_outlined,
                              size: 18,
                            ),
                      label: Text(
                        _lat != null
                            ? 'Location shared · tap to update'
                            : 'Share my location',
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _lat != null
                            ? PixelColors.success
                            : PixelColors.primary,
                        side: BorderSide(
                          color: _lat != null ? PixelColors.success : border,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _noteController,
                      maxLength: 120,
                      textCapitalization: TextCapitalization.sentences,
                      style: TextStyle(fontSize: 14, color: textPrimary),
                      decoration: InputDecoration(
                        isDense: true,
                        counterText: '',
                        hintText: 'Landmark or where to find you (optional '
                            'if you shared your location)',
                        hintStyle: TextStyle(fontSize: 13, color: textSecond),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: PixelColors.primary),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Container(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + bottomInset),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: border)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        'Total',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        formatUgx(lines.total),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          color: textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: (lines.isEmpty ||
                              _placing ||
                              (orderType == MenuOrderType.delivery &&
                                  !_hasDeliveryTarget))
                          ? null
                          : () => _placeOrder(lines, orderType),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: PixelColors.primary,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: border,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _placing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Place order',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                  if (number != null)
                    TextButton(
                      onPressed: (lines.isEmpty || _placing)
                          ? null
                          : () => _sendOnWhatsApp(context, number, lines),
                      child: const Text('Send on WhatsApp instead'),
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
