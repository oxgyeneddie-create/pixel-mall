import 'package:flutter/material.dart';
import '../../utils/pm_theme.dart';

class OrderHistoryScreen extends StatefulWidget {
  final String userId;
  const OrderHistoryScreen({super.key, required this.userId});

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  final List<Map<String, dynamic>> _orders = [
    {'id': '#PM-1042', 'item': 'Handwoven Basket', 'store': 'Kampala Crafts', 'price': 'UGX 45,000', 'status': 'Delivered', 'date': 'May 28, 2025', 'initial': 'H'},
    {'id': '#PM-1038', 'item': 'Ankara Print Dress', 'store': 'Nakato Fashion', 'price': 'UGX 120,000', 'status': 'Delivered', 'date': 'May 15, 2025', 'initial': 'A'},
    {'id': '#PM-1031', 'item': 'Organic Shea Butter', 'store': 'Pure Uganda', 'price': 'UGX 28,000', 'status': 'Cancelled', 'date': 'May 3, 2025', 'initial': 'O'},
    {'id': '#PM-1025', 'item': 'Wooden Phone Stand', 'store': 'Craft Corner UG', 'price': 'UGX 35,000', 'status': 'Delivered', 'date': 'Apr 22, 2025', 'initial': 'W'},
  ];

  Color _statusColor(String status) {
    switch (status) {
      case 'Delivered': return PMColors.success;
      case 'Cancelled': return PMColors.error;
      case 'Processing': return PMColors.warning;
      default: return PMColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, size: 18, color: PMColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Order History', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: PMColors.textPrimary)),
        centerTitle: false,
      ),
      body: _orders.isEmpty
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.receipt_long_outlined, size: 52, color: PMColors.textTertiary),
                  SizedBox(height: 16),
                  Text('No orders yet', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: PMColors.textSecondary)),
                  SizedBox(height: 6),
                  Text('Your purchases will appear here', style: TextStyle(fontSize: 14, color: PMColors.textTertiary)),
                ],
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(PMSpacing.md),
              itemCount: _orders.length,
              separatorBuilder: (_, __) => const SizedBox(height: PMSpacing.sm),
              itemBuilder: (_, i) {
                final order = _orders[i];
                return Container(
                  padding: const EdgeInsets.all(PMSpacing.md),
                  decoration: BoxDecoration(
                    color: PMColors.cardLight,
                    borderRadius: BorderRadius.circular(PMRadius.card),
                    boxShadow: PMShadows.card,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(order['id'], style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PMColors.textTertiary)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: _statusColor(order['status']).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              order['status'],
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _statusColor(order['status'])),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(color: PMColors.background, borderRadius: BorderRadius.circular(10)),
                            child: Center(child: Text(order['initial'], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: PMColors.textTertiary))),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(order['item'], style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: PMColors.textPrimary)),
                                const SizedBox(height: 3),
                                Text(order['store'], style: const TextStyle(fontSize: 12, color: PMColors.textSecondary)),
                              ],
                            ),
                          ),
                          Text(order['price'], style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: PMColors.textPrimary)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(order['date'], style: const TextStyle(fontSize: 12, color: PMColors.textTertiary)),
                    ],
                  ),
                );
              },
            ),
    );
  }
}