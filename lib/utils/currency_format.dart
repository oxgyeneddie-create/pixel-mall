// lib/utils/currency_format.dart
//
// market_view.dart's _ProductCard and _FlashSaleCard work off raw
// Supabase-join Maps, not ProductModel instances, so they can't reach
// ProductModel's private _thousands() helper (product_model.dart line
// ~142) that already does this exact same digit-grouping. This is a
// deliberate small duplication rather than touching product_model.dart,
// which wasn't part of what was asked — consolidating both into one
// call site is a quick follow-up if you want it.

String formatUgx(num value) {
  final digits = value.toStringAsFixed(0).split('').reversed.toList();
  final out = <String>[];
  for (var i = 0; i < digits.length; i++) {
    if (i != 0 && i % 3 == 0) out.add(',');
    out.add(digits[i]);
  }
  return 'UGX ${out.reversed.join()}';
}
