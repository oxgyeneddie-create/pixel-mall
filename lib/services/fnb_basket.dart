// lib/services/fnb_basket.dart
//
// The customer's running order at one Food & Beverages centre. It lives in
// memory only and is dropped when the menu screen closes; nothing is saved
// or sent until the customer taps "Order on WhatsApp".
//
// The same dish with a different spice level is a separate line, so
// "2 x Hot" and "1 x Mild" stay distinct.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/menu_item.dart';
import '../utils/currency_format.dart';

/// Most of one dish (at one spice level) a customer can add in one go.
const int kMaxPerLine = 20;

class BasketLine {
  const BasketLine({
    required this.item,
    required this.quantity,
    this.spice,
  });

  final MenuItem item;
  final SpiceLevel? spice;
  final int quantity;

  String get key => '${item.id}|${spice?.key ?? ''}';
  num get lineTotal => item.price * quantity;

  BasketLine withQuantity(int value) =>
      BasketLine(item: item, spice: spice, quantity: value);
}

extension BasketTotals on List<BasketLine> {
  int get itemCount => fold(0, (sum, line) => sum + line.quantity);
  num get total => fold<num>(0, (sum, line) => sum + line.lineTotal);

  /// How many of one dish are in the basket, across spice levels.
  int countOf(String itemId) => fold(
        0,
        (sum, line) => line.item.id == itemId ? sum + line.quantity : sum,
      );
}

class FnbBasket extends StateNotifier<List<BasketLine>> {
  FnbBasket() : super(const []);

  /// Adds [quantity] of [item]; merges into an existing line for the same
  /// dish and spice level.
  void add(MenuItem item, {SpiceLevel? spice, int quantity = 1}) {
    final line = BasketLine(item: item, spice: spice, quantity: quantity);
    final index = state.indexWhere((l) => l.key == line.key);
    if (index == -1) {
      state = [
        ...state,
        line.withQuantity(quantity.clamp(1, kMaxPerLine).toInt())
      ];
      return;
    }
    final merged =
        (state[index].quantity + quantity).clamp(1, kMaxPerLine).toInt();
    state = [
      for (var i = 0; i < state.length; i++)
        if (i == index) state[i].withQuantity(merged) else state[i],
    ];
  }

  /// Sets a line's quantity; zero or less removes the line.
  void setQuantity(String key, int quantity) {
    if (quantity <= 0) {
      state = [
        for (final line in state)
          if (line.key != key) line,
      ];
      return;
    }
    state = [
      for (final line in state)
        if (line.key == key)
          line.withQuantity(quantity.clamp(1, kMaxPerLine).toInt())
        else
          line,
    ];
  }

  void clear() => state = const [];
}

/// One basket per centre. Auto-disposed: closing the menu empties it.
final fnbBasketProvider = StateNotifierProvider.autoDispose
    .family<FnbBasket, List<BasketLine>, String>((ref, storeId) => FnbBasket());

/// The text sent to the seller, e.g.
///   Hi, I'd like to order from Mama Rose (Pixel Mall):
///
///   2 x Chicken luwombo (Hot) - UGX 50,000
///
///   Total: UGX 50,000
String buildOrderMessage(String storeName, List<BasketLine> lines) {
  final buffer = StringBuffer()
    ..writeln("Hi, I'd like to order from $storeName (Pixel Mall):")
    ..writeln();
  for (final line in lines) {
    final spice = line.spice == null ? '' : ' (${line.spice!.label})';
    buffer.writeln(
      '${line.quantity} x ${line.item.name}$spice - ${formatUgx(line.lineTotal)}',
    );
  }
  buffer
    ..writeln()
    ..write('Total: ${formatUgx(lines.total)}');
  return buffer.toString();
}
