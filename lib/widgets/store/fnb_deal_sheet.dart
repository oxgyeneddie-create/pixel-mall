// lib/widgets/store/fnb_deal_sheet.dart
//
// Where the owner of a Food & Beverages centre starts and ends deals.
//
//   1. a list of the dishes, each showing its deal if it has one
//   2. tap a dish: pick the percent off and how long it runs, see the new
//      price, then start (or end) the deal
//
// A deal with an end time is a flash sale and shows a countdown to
// customers. When the time passes the dish returns to its normal price on
// its own.
//
// Resolves to true when a deal was started or ended, so the caller can
// reload the menu.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';
import '../../services/menu_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/deal_time.dart';

Future<bool?> showFnbDealSheet(
  BuildContext context, {
  required List<MenuItem> items,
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
    builder: (_) => _DealSheet(items: items, isDark: isDark),
  );
}

const List<int> _percentChoices = [10, 15, 20, 25, 30, 40, 50];

/// How long a deal runs. null duration = until the owner ends it.
class _Length {
  const _Length(this.label, this.duration);
  final String label;
  final Duration? duration;
}

const List<_Length> _lengths = [
  _Length('Until I end it', null),
  _Length('24 hours', Duration(hours: 24)),
  _Length('3 days', Duration(days: 3)),
  _Length('7 days', Duration(days: 7)),
];

class _DealSheet extends StatefulWidget {
  const _DealSheet({required this.items, required this.isDark});

  final List<MenuItem> items;
  final bool isDark;

  @override
  State<_DealSheet> createState() => _DealSheetState();
}

class _DealSheetState extends State<_DealSheet> {
  MenuItem? _picked;
  int _percent = _percentChoices[2];
  _Length _length = _lengths.first;
  bool _busy = false;

  bool get isDark => widget.isDark;

  void _pick(MenuItem item) {
    setState(() {
      _picked = item;
      _percent = item.discountPercent != null &&
              _percentChoices.contains(item.discountPercent)
          ? item.discountPercent!
          : _percentChoices[2];
      _length = _lengths.first;
    });
  }

  Future<void> _save({required bool end}) async {
    final item = _picked;
    if (item == null || _busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await MenuService.instance.setDeal(
        item.id,
        percent: end ? null : _percent,
        endsAt: end || _length.duration == null
            ? null
            : DateTime.now().add(_length.duration!),
      );
      navigator.pop(true);
    } on MenuException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e, st) {
      debugPrint('FnbDealSheet: save failed: $e\n$st');
      if (!mounted) return;
      setState(() => _busy = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't save the deal.")),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final picked = _picked;
    return picked == null ? _list() : _editor(picked);
  }

  // ── 1. Dish list ──────────────────────────────────────────────

  Widget _list() {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final items = widget.items;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: Text(
            'Deals & flash sales',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            'Pick a dish. Give it an end time to make it a flash sale.',
            style: TextStyle(fontSize: 13, color: textSecond),
          ),
        ),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Text(
              'Add a dish to your menu first.',
              style: TextStyle(fontSize: 14, color: textSecond),
            ),
          )
        else
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 16),
              itemCount: items.length,
              separatorBuilder: (_, __) => Divider(
                height: 1,
                thickness: 1,
                indent: 20,
                endIndent: 20,
                color: border,
              ),
              itemBuilder: (context, i) {
                final item = items[i];
                final left = item.dealTimeLeft;
                return InkWell(
                  onTap: () => _pick(item),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.hasDeal
                                    ? '${formatUgx(item.effectivePrice)} · '
                                        '-${item.discountPercent}%'
                                        '${left == null ? '' : ' · ${dealEndsLabel(left)}'}'
                                    : formatUgx(item.price),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: item.hasDeal
                                      ? PixelColors.primary
                                      : textSecond,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          item.hasDeal ? 'Change' : 'Add deal',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: PixelColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  // ── 2. One dish ───────────────────────────────────────────────

  Widget _editor(MenuItem item) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;

    // Same rounding as menu_item_effective_price() in the database.
    final newPrice = (item.price * (100 - _percent) / 100).round();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Back',
                onPressed: _busy ? null : () => setState(() => _picked = null),
                icon: Icon(Icons.arrow_back, color: textPrimary),
              ),
              Expanded(
                child: Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Percent off',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in _percentChoices)
                _Chip(
                  label: '$p%',
                  selected: p == _percent,
                  isDark: isDark,
                  onTap: () => setState(() => _percent = p),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'How long',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in _lengths)
                _Chip(
                  label: option.label,
                  selected: option == _length,
                  isDark: isDark,
                  onTap: () => setState(() => _length = option),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Customers pay',
            style: TextStyle(fontSize: 13, color: textSecond),
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                formatUgx(newPrice),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: PixelColors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatUgx(item.price),
                style: TextStyle(
                  fontSize: 14,
                  color: textSecond,
                  decoration: TextDecoration.lineThrough,
                  decorationColor: textSecond,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _busy ? null : () => _save(end: false),
              style: ElevatedButton.styleFrom(
                backgroundColor: PixelColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: border,
                disabledForegroundColor: textSecond,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      item.hasDeal ? 'Update deal' : 'Start deal',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
          if (item.hasDeal)
            Center(
              child: TextButton(
                onPressed: _busy ? null : () => _save(end: true),
                child: const Text(
                  'End this deal',
                  style: TextStyle(color: PixelColors.error),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? PixelColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? PixelColors.primary : border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: selected ? Colors.white : text,
            ),
          ),
        ),
      ),
    );
  }
}
