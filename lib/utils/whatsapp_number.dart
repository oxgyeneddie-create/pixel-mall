// lib/utils/whatsapp_number.dart
//
// wa.me needs the full international number, digits only.
//   +256 771 234567 -> 256771234567
//   0771234567      -> 256771234567 (Uganda default for local numbers)

String whatsappDigits(String raw) {
  final trimmed = raw.trim();
  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (trimmed.startsWith('+')) return digits;
  if (digits.startsWith('0')) return '256${digits.substring(1)}';
  return digits;
}
