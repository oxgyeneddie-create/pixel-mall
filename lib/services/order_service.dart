// lib/services/order_service.dart
//
// In-app orders for Food & Beverages centres (sql/fnb_orders.sql).
//
//   customer: placeOrder()            -> place_menu_order RPC
//             fetchMyOrders(), subscribeMine()
//   owner:    fetchOrders(), countNew(), setStatus(), subscribe()
//
// The customer never writes the tables: the RPC re-reads prices, stock and
// spice levels from the menu, so the total is always the server's. The
// owner's status change is an RPC too. Reads are limited by RLS to the
// customer's own orders and the owner's centre.
//
// Cost: one query per screen load (latest 100 orders, items nested), and a
// realtime channel that exists only while the owner has an order screen open.

import 'package:flutter/foundation.dart' show VoidCallback, debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/menu_order.dart';
import 'fnb_basket.dart';

class OrderException implements Exception {
  const OrderException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// What a customer gets back after placing an order.
class PlacedOrder {
  const PlacedOrder({required this.id, required this.orderNo});
  final String id;
  final int orderNo;
}

class OrderService {
  OrderService._();
  static final OrderService instance = OrderService._();

  static const String _columns =
      'id, order_no, store_id, buyer_name, buyer_phone, status, order_type, '
      'delivery_lat, delivery_lng, delivery_note, item_count, total, created_at, '
      'menu_order_items(menu_item_id, name, unit_price, quantity, spice, line_total)';

  /// The customer's list also needs the centre's name and logo.
  static const String _myColumns = '$_columns, stores(name, logo_url)';

  /// The list is the latest orders only; older ones stay in the database.
  static const int _maxOrders = 100;

  SupabaseClient get _db => Supabase.instance.client;

  // ── Customer ──────────────────────────────────────────────────

  Future<PlacedOrder> placeOrder({
    required String storeId,
    required List<BasketLine> lines,
    MenuOrderType orderType = MenuOrderType.dineIn,
    double? deliveryLat,
    double? deliveryLng,
    String? deliveryNote,
  }) async {
    try {
      final result = await _db.rpc('place_menu_order', params: {
        'p_store_id': storeId,
        'p_order_type': orderType.key,
        'p_delivery_lat': deliveryLat,
        'p_delivery_lng': deliveryLng,
        'p_delivery_note': deliveryNote,
        'p_items': [
          for (final line in lines)
            {
              'item_id': line.item.id,
              'quantity': line.quantity,
              'spice': line.spice?.key,
            },
        ],
      });
      final map = Map<String, dynamic>.from(result as Map);
      return PlacedOrder(
        id: map['id'] as String,
        orderNo: map['order_no'] as int,
      );
    } on PostgrestException catch (e, st) {
      debugPrint('OrderService.placeOrder failed: $e\n$st');
      throw OrderException(_translate(e));
    }
  }

  /// The signed-in customer's own orders, newest first. RLS already limits
  /// the rows to buyer_id = auth.uid(); the filter is for the index.
  Future<List<MenuOrder>> fetchMyOrders() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw const OrderException('Sign in to see your orders.');
    try {
      final rows = await _db
          .from('menu_orders')
          .select(_myColumns)
          .eq('buyer_id', uid)
          .order('created_at', ascending: false)
          .limit(_maxOrders);
      return [
        for (final row in rows)
          MenuOrder.fromMap(Map<String, dynamic>.from(row)),
      ];
    } on PostgrestException catch (e, st) {
      debugPrint('OrderService.fetchMyOrders failed: $e\n$st');
      throw OrderException(_translate(e));
    }
  }

  /// Calls [onChange] when one of the customer's orders changes (the kitchen
  /// moved it along). Exists only while the orders screen is open; close it
  /// with [unsubscribe].
  RealtimeChannel? subscribeMine({required VoidCallback onChange}) {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    return _db
        .channel('my_menu_orders:$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'menu_orders',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'buyer_id',
            value: uid,
          ),
          callback: (_) => onChange(),
        )
        .subscribe();
  }

  // ── Owner ─────────────────────────────────────────────────────

  Future<List<MenuOrder>> fetchOrders(String storeId) async {
    try {
      final rows = await _db
          .from('menu_orders')
          .select(_columns)
          .eq('store_id', storeId)
          .order('created_at', ascending: false)
          .limit(_maxOrders);
      return [
        for (final row in rows)
          MenuOrder.fromMap(Map<String, dynamic>.from(row)),
      ];
    } on PostgrestException catch (e, st) {
      debugPrint('OrderService.fetchOrders failed: $e\n$st');
      throw OrderException(_translate(e));
    }
  }

  /// The owner's total of completed orders (a delivery counts once it is
  /// marked delivered). One small request, so the dashboard never downloads
  /// every order just to add them up.
  Future<num> fetchRevenue(String storeId) async {
    try {
      final value = await _db.rpc(
        'fnb_store_revenue',
        params: {'p_store_id': storeId},
      );
      return value is num ? value : num.tryParse('$value') ?? 0;
    } on PostgrestException catch (e, st) {
      debugPrint('OrderService.fetchRevenue failed: $e\n$st');
      throw OrderException(_translate(e));
    }
  }

  /// How many orders are waiting to be accepted.
  Future<int> countNew(String storeId) async {
    try {
      final rows = await _db
          .from('menu_orders')
          .select('id')
          .eq('store_id', storeId)
          .eq('status', MenuOrderStatus.newOrder.key)
          .limit(99);
      return rows.length;
    } on PostgrestException catch (e, st) {
      debugPrint('OrderService.countNew failed: $e\n$st');
      throw OrderException(_translate(e));
    }
  }

  Future<void> setStatus(String orderId, MenuOrderStatus status) async {
    try {
      await _db.rpc('set_menu_order_status', params: {
        'p_order_id': orderId,
        'p_status': status.key,
      });
    } on PostgrestException catch (e, st) {
      debugPrint('OrderService.setStatus failed: $e\n$st');
      throw OrderException(_translate(e));
    }
  }

  /// Calls [onChange] whenever an order of [storeId] is added or changed.
  /// [onNewOrder] fires only for a brand-new order. Close it with
  /// [unsubscribe] when the screen goes away.
  RealtimeChannel subscribe(
    String storeId, {
    required VoidCallback onChange,
    VoidCallback? onNewOrder,
  }) {
    return _db
        .channel('menu_orders:$storeId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'menu_orders',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'store_id',
            value: storeId,
          ),
          callback: (payload) {
            if (payload.eventType == PostgresChangeEvent.insert) {
              onNewOrder?.call();
            }
            onChange();
          },
        )
        .subscribe();
  }

  Future<void> unsubscribe(RealtimeChannel channel) async {
    try {
      await _db.removeChannel(channel);
    } catch (e, st) {
      debugPrint('OrderService.unsubscribe failed: $e\n$st');
    }
  }

  // ── Errors ────────────────────────────────────────────────────

  /// The RPCs raise plain sentences ("Pilau is sold out."), which are safe
  /// to show as they are. Database-level errors get a generic line.
  String _translate(PostgrestException e) {
    final msg = e.message;
    final lower = msg.toLowerCase();
    if (lower.contains('permission denied') || e.code == '42501') {
      return "You don't have permission to do that.";
    }
    if (e.code == 'P0001') return msg; // raised by our functions
    return "Something went wrong. Please try again.";
  }
}
