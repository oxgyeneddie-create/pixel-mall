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
import '../../services/fnb_basket.dart';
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

  String get _storeId => widget.storeId;
  String get _storeName => widget.storeName;
  bool get isDark => widget.isDark;

  /// Sends the order into the app. On success the basket is cleared, which
  /// closes this sheet (see the listener in build), and a confirmation shows
  /// on the menu behind it.
  Future<void> _placeOrder(List<BasketLine> lines) async {
    if (_placing) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _placing = true);
    try {
      final placed = await OrderService.instance.placeOrder(
        storeId: _storeId,
        lines: lines,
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

    return ConstrainedBox(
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
                  '${formatUgx(line.item.price)} each',
                ].join(' · ');
                return Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                    onPressed:
                        (lines.isEmpty || _placing) ? null : () => _placeOrder(lines),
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
    );
  }
}
