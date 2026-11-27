// lib/models/menu_order.dart
//
// Maps to public.menu_orders and public.menu_order_items (sql/fnb_orders.sql):
// what a customer ordered from a Food & Beverages centre, as the owner sees it.

import 'menu_item.dart';

/// Where an order is in the kitchen. The key is what the database stores.
enum MenuOrderStatus {
  newOrder('new', 'New'),
  preparing('preparing', 'Preparing'),
  ready('ready', 'Ready'),
  completed('completed', 'Completed'),
  cancelled('cancelled', 'Cancelled');

  const MenuOrderStatus(this.key, this.label);

  final String key;
  final String label;

  /// Unknown values read as new, so an order is never hidden by a typo.
  static MenuOrderStatus fromKey(String? key) {
    for (final status in values) {
      if (status.key == key) return status;
    }
    return newOrder;
  }

  /// Still needs the owner's attention.
  bool get isOpen => this == newOrder || this == preparing || this == ready;

  /// The one forward step the owner can take, or null once finished.
  MenuOrderStatus? get next => switch (this) {
        newOrder => preparing,
        preparing => ready,
        ready => completed,
        _ => null,
      };

  /// Button text for moving to [next].
  String? get nextActionLabel => switch (this) {
        newOrder => 'Start preparing',
        preparing => 'Mark as ready',
        ready => 'Complete order',
        _ => null,
      };
}

class MenuOrderItem {
  const MenuOrderItem({
    required this.name,
    required this.unitPrice,
    required this.quantity,
    required this.lineTotal,
    this.spice,
  });

  final String name;
  final num unitPrice;
  final int quantity;
  final num lineTotal;
  final SpiceLevel? spice;

  factory MenuOrderItem.fromMap(Map<String, dynamic> map) {
    final unitPrice = map['unit_price'] as num? ?? 0;
    final quantity = map['quantity'] as int? ?? 1;
    return MenuOrderItem(
      name: map['name'] as String? ?? '',
      unitPrice: unitPrice,
      quantity: quantity,
      lineTotal: map['line_total'] as num? ?? unitPrice * quantity,
      spice: SpiceLevel.fromKey(map['spice'] as String?),
    );
  }
}

class MenuOrder {
  const MenuOrder({
    required this.id,
    required this.orderNo,
    required this.storeId,
    required this.buyerName,
    required this.status,
    required this.itemCount,
    required this.total,
    required this.createdAt,
    this.buyerPhone,
    this.items = const [],
  });

  final String id;
  final int orderNo;
  final String storeId;
  final String buyerName;
  final String? buyerPhone;
  final MenuOrderStatus status;
  final int itemCount;
  final num total;
  final DateTime createdAt;
  final List<MenuOrderItem> items;

  String get number => '#$orderNo';

  factory MenuOrder.fromMap(Map<String, dynamic> map) {
    final phone = (map['buyer_phone'] as String?)?.trim();
    return MenuOrder(
      id: map['id'] as String,
      orderNo: map['order_no'] as int? ?? 0,
      storeId: map['store_id'] as String,
      buyerName: map['buyer_name'] as String? ?? 'Customer',
      buyerPhone: (phone == null || phone.isEmpty) ? null : phone,
      status: MenuOrderStatus.fromKey(map['status'] as String?),
      itemCount: map['item_count'] as int? ?? 0,
      total: map['total'] as num? ?? 0,
      createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
      items: [
        for (final row in (map['menu_order_items'] as List?) ?? const [])
          MenuOrderItem.fromMap(Map<String, dynamic>.from(row as Map)),
      ],
    );
  }
}
