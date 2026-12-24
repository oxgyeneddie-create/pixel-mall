// lib/utils/deal_time.dart
//
// Short "Ends in ..." text for a deal with an end time (a flash sale).

/// "Ends in 25 min", "Ends in 5h", "Ends in 3 days". Rounds down, and never
/// reads "0": under a minute is "Ends in 1 min".
String dealEndsLabel(Duration left) {
  if (left.inMinutes < 60) {
    final minutes = left.inMinutes < 1 ? 1 : left.inMinutes;
    return 'Ends in $minutes min';
  }
  if (left.inHours < 48) return 'Ends in ${left.inHours}h';
  return 'Ends in ${left.inDays} days';
}
