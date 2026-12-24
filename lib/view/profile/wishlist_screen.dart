import 'package:flutter/material.dart';
import '../../utils/pm_theme.dart';

class WishlistScreen extends StatefulWidget {
  final String userId;
  const WishlistScreen({super.key, required this.userId});

  @override
  State<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends State<WishlistScreen> {
  final List<Map<String, dynamic>> _items = [
    {
      'name': 'Handwoven Basket',
      'store': 'Kampala Crafts',
      'price': 'UGX 45,000',
      'initial': 'H'
    },
    {
      'name': 'Ankara Print Dress',
      'store': 'Nakato Fashion',
      'price': 'UGX 120,000',
      'initial': 'A'
    },
    {
      'name': 'Organic Shea Butter',
      'store': 'Pure Uganda',
      'price': 'UGX 28,000',
      'initial': 'O'
    },
    {
      'name': 'Wooden Phone Stand',
      'store': 'Craft Corner UG',
      'price': 'UGX 35,000',
      'initial': 'W'
    },
  ];

  void _removeItem(int index) {
    setState(() => _items.removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios,
              size: 18, color: PMColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Wishlist',
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: PMColors.textPrimary)),
        centerTitle: false,
      ),
      body: _items.isEmpty
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.favorite_border,
                      size: 52, color: PMColors.textTertiary),
                  SizedBox(height: 16),
                  Text('Your wishlist is empty',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: PMColors.textSecondary)),
                  SizedBox(height: 6),
                  Text('Save products you love from the Market',
                      style: TextStyle(
                          fontSize: 14, color: PMColors.textTertiary)),
                ],
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(PMSpacing.md),
              itemCount: _items.length,
              separatorBuilder: (_, __) => const SizedBox(height: PMSpacing.sm),
              itemBuilder: (_, i) {
                final item = _items[i];
                return Container(
                  padding: const EdgeInsets.all(PMSpacing.md),
                  decoration: BoxDecoration(
                    color: PMColors.cardLight,
                    borderRadius: BorderRadius.circular(PMRadius.card),
                    boxShadow: PMShadows.card,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: PMColors.background,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: Text(item['initial'],
                              style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: PMColors.textTertiary)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item['name'],
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                    color: PMColors.textPrimary)),
                            const SizedBox(height: 3),
                            Text(item['store'],
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: PMColors.textSecondary)),
                            const SizedBox(height: 5),
                            Text(item['price'],
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: PMColors.orange)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.favorite,
                            color: PMColors.error, size: 22),
                        onPressed: () => _removeItem(i),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
