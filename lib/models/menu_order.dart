// lib/models/menu_order.dart
//
// Maps to public.menu_orders and public.menu_order_items (sql/fnb_orders.sql):
// what a customer ordered from a Food & Beverages centre. Read by the owner
// (their centre's orders) and by the customer (their own orders).

import 'menu_item.dart';

/// Where an order is in the kitchen. The key is what the database stores.
/// How the customer wants the order: eaten in, collected, or brought to them.
/// The key is what the database stores.
enum MenuOrderType {
  dineIn('dine_in', 'Dine-in'),
  takeaway('takeaway', 'Takeaway'),
  delivery('delivery', 'Delivery');

  const MenuOrderType(this.key, this.label);

  final String key;
  final String label;

  /// Unknown or missing values read as dine-in, so an older order still shows.
  static MenuOrderType fromKey(String? key) {
    for (final type in values) {
      if (type.key == key) return type;
    }
    return dineIn;
  }
}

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

  /// Status text for the tag. A finished delivery reads "Delivered".
  String labelFor(MenuOrderType type) =>
      (this == completed && type == MenuOrderType.delivery)
          ? 'Delivered'
          : label;

  /// Button text for the last step, which differs for deliveries.
  String? nextActionLabelFor(MenuOrderType type) =>
      (this == ready && type == MenuOrderType.delivery)
          ? 'Mark as delivered'
          : nextActionLabel;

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
    this.menuItemId,
  });

  /// Null once the dish has been deleted from the menu.
  final String? menuItemId;
  final String name;
  final num unitPrice;
  final int quantity;
  final num lineTotal;
  final SpiceLevel? spice;

  factory MenuOrderItem.fromMap(Map<String, dynamic> map) {
    final unitPrice = map['unit_price'] as num? ?? 0;
    final quantity = map['quantity'] as int? ?? 1;
    return MenuOrderItem(
      menuItemId: map['menu_item_id'] as String?,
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
    this.orderType = MenuOrderType.dineIn,
    this.deliveryLat,
    this.deliveryLng,
    this.deliveryNote,
    this.buyerPhone,
    this.storeName,
    this.storeLogoUrl,
    this.items = const [],
  });

  final String id;
  final int orderNo;
  final String storeId;

  /// Filled only when the order was loaded for the customer (it joins the
  /// centre). The owner's own list leaves them null.
  final String? storeName;
  final String? storeLogoUrl;
  final String buyerName;
  final String? buyerPhone;
  final MenuOrderStatus status;
  final MenuOrderType orderType;

  /// Delivery orders only: where the customer shared their location, and/or
  /// how they described the place. Either can be missing.
  final double? deliveryLat;
  final double? deliveryLng;
  final String? deliveryNote;
  final int itemCount;
  final num total;
  final DateTime createdAt;
  final List<MenuOrderItem> items;

  String get number => '#$orderNo';

  bool get hasDeliveryPoint => deliveryLat != null && deliveryLng != null;

  factory MenuOrder.fromMap(Map<String, dynamic> map) {
    final phone = (map['buyer_phone'] as String?)?.trim();
    final store = map['stores'];
    return MenuOrder(
      storeName: store is Map ? store['name'] as String? : null,
      storeLogoUrl: store is Map ? store['logo_url'] as String? : null,
      id: map['id'] as String,
      orderNo: map['order_no'] as int? ?? 0,
      storeId: map['store_id'] as String,
      buyerName: map['buyer_name'] as String? ?? 'Customer',
      buyerPhone: (phone == null || phone.isEmpty) ? null : phone,
      status: MenuOrderStatus.fromKey(map['status'] as String?),
      orderType: MenuOrderType.fromKey(map['order_type'] as String?),
      deliveryLat: (map['delivery_lat'] as num?)?.toDouble(),
      deliveryLng: (map['delivery_lng'] as num?)?.toDouble(),
      deliveryNote: (map['delivery_note'] as String?)?.trim().isEmpty ?? true
          ? null
          : (map['delivery_note'] as String).trim(),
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
