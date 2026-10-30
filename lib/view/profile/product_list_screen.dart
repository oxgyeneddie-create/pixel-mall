// lib/view/profile/product_list_screen.dart
//
// "My Listings" — view + delete for now. Full edit flow is a
// deliberate follow-up sprint, not an oversight.

import 'package:flutter/material.dart';
import '../../models/product_model.dart';
import '../../services/product_service.dart';
import '../../utils/pm_theme.dart';

class ProductListScreen extends StatefulWidget {
  final String storeId;

  const ProductListScreen({super.key, required this.storeId});

  @override
  State<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends State<ProductListScreen> {
  List<ProductModel> _products = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final products =
          await ProductService.instance.fetchProductsByStore(widget.storeId);
      if (!mounted) return;
      setState(() {
        _products = products;
        _loading = false;
      });
    } catch (e) {
      debugPrint('PRODUCT LIST LOAD ERROR: $e');
      if (!mounted) return;
      setState(() {
        _error = 'Could not load products.';
        _loading = false;
      });
    }
  }

  Future<void> _confirmDelete(ProductModel p) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PMRadius.card),
        ),
        title: const Text('Delete Product', style: PMTextStyles.headline2),
        content: Text(
          'Remove "${p.title}" from your store? This can\'t be undone.',
          style: PMTextStyles.bodyRegular,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel',
                style: TextStyle(color: PMColors.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Delete',
              style: TextStyle(
                  color: PMColors.error, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await ProductService.instance.deleteProduct(p.id);
        if (!mounted) return;
        setState(() => _products.removeWhere((x) => x.id == p.id));
      } catch (e) {
        debugPrint('PRODUCT DELETE ERROR: $e');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete. Try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        title: const Text('My Listings', style: PMTextStyles.headline2),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
          onPressed: () => Navigator.pop(context, _products.length),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: PMColors.orange))
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, style: PMTextStyles.bodyRegular),
                      const SizedBox(height: PMSpacing.sm),
                      TextButton(
                        onPressed: _load,
                        child: const Text(
                          'Retry',
                          style: TextStyle(
                              color: PMColors.orange,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                )
              : _products.isEmpty
                  ? Center(
                      child: Text(
                        'No products listed yet.',
                        style: PMTextStyles.bodyRegular
                            .copyWith(color: PMColors.textTertiary),
                      ),
                    )
                  : RefreshIndicator(
                      color: PMColors.orange,
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(PMSpacing.md),
                        itemCount: _products.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: PMSpacing.sm),
                        itemBuilder: (_, i) => _ProductTile(
                          product: _products[i],
                          onDelete: () => _confirmDelete(_products[i]),
                        ),
                      ),
                    ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  final ProductModel product;
  final VoidCallback onDelete;

  const _ProductTile({required this.product, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(PMSpacing.sm),
      decoration: BoxDecoration(
        color: PMColors.cardLight,
        borderRadius: BorderRadius.circular(PMRadius.card),
        boxShadow: PMShadows.card,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: product.hasImages
                ? Image.network(
                    product.primaryImage,
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _placeholder(),
                  )
                : _placeholder(),
          ),
          const SizedBox(width: PMSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.title,
                  style: PMTextStyles.bodyRegular
                      .copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(product.formattedPrice, style: PMTextStyles.caption),
                const SizedBox(height: 2),
                Text(
                  product.inStock
                      ? '${product.stock} in stock'
                      : 'Out of stock',
                  style: PMTextStyles.caption.copyWith(
                    color: product.inStock
                        ? PMColors.textTertiary
                        : PMColors.error,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon:
                const Icon(Icons.delete_outline, color: PMColors.textTertiary),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }

  Widget _placeholder() => Container(
        width: 56,
        height: 56,
        color: const Color(0xFFD1D1D6),
        child: const Icon(Icons.inventory_2_outlined,
            size: 22, color: Colors.white),
      );
}