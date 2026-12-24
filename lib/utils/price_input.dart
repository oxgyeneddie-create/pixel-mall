// lib/utils/price_input.dart
//
// Parses what a seller types into a price field. Sellers can type
// plain digits ("25000"), thousands separators ("25,000"), or short
// forms ("25k", "2.5k", "1m"). Returns null when the text is not a
// usable amount.

double? parsePriceInput(String raw) {
  final text = raw.trim().toLowerCase().replaceAll(',', '').replaceAll(' ', '');
  if (text.isEmpty) return null;

  var multiplier = 1.0;
  var body = text;
  if (text.endsWith('k')) {
    multiplier = 1000;
    body = text.substring(0, text.length - 1);
  } else if (text.endsWith('m')) {
    multiplier = 1000000;
    body = text.substring(0, text.length - 1);
  }

  final value = double.tryParse(body);
  if (value == null || value.isNaN || value.isInfinite) return null;
  final result = value * multiplier;
  return result > 0 ? result.roundToDouble() : null;
}
