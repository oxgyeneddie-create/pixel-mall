// lib/widgets/service/workshop_products_section.dart
//
// What a workshop sells, and the way for its owner to sell more.
//
// Products are ordinary rows of `products` with the workshop's store id, so
// there is no second catalogue to keep in step. That is also the path to
// Market: the Market category rows read `products` by category and never by
// store type, so anything a workshop lists here shows up in Market under its
// category with no extra step.
//
//   Visitors   the products grid; the whole block is hidden while the
//              workshop has nothing listed
//   Owner      the same grid (or "No products yet"), then "Add a product",
//              which opens the normal Add Product flow for this store

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/store_model.dart';
import '../../services/store_page_service.dart';
import '../../view/product_detail_screen.dart';
import '../../view/profile/add_product_screen.dart';
import '../store/store_products_section.dart';

class WorkshopProductsSection extends StatefulWidget {
  const WorkshopProductsSection({
    super.key,
    required this.store,
    required this.isOwn,
    required this.isDark,
  });

  final StoreModel store;
  final bool isOwn;
  final bool isDark;

  @override
  State<WorkshopProductsSection> createState() =>
      _WorkshopProductsSectionState();
}

class _WorkshopProductsSectionState extends State<WorkshopProductsSection> {
  /// Number of active products; null until the first answer arrives.
  int? _count;

  /// True when the count request failed. A visitor then still gets the grid
  /// (which has its own error message and Retry) instead of nothing.
  bool _countFailed = false;

  /// Bumped after a product is added so the grid below reloads from scratch.
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _loadCount();
  }

  Future<void> _loadCount() async {
    try {
      final n =
          await StorePageService.instance.fetchProductCount(widget.store.id);
      if (!mounted) return;
      setState(() {
        _count = n;
        _countFailed = false;
      });
    } catch (e, st) {
      debugPrint('WorkshopProductsSection: product count failed: $e\n$st');
      if (!mounted) return;
      setState(() => _countFailed = true);
    }
  }

  Future<void> _addProduct() async {
    final added = await Navigator.of(context).push<Object?>(
      MaterialPageRoute(
        builder: (_) => AddProductScreen(storeId: widget.store.id),
      ),
    );
    // AddProductScreen pops with the new product, or with nothing when the
    // owner backed out.
    if (added == null || !mounted) return;
    setState(() => _version++);
    _loadCount();
  }

  void _openProduct(String productId) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(productId: productId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // A visitor has no use for an empty block. While the count is still
    // loading, they see nothing rather than a block that flashes away.
    if (!widget.isOwn && _count == 0) return const SizedBox.shrink();

    final textSecond = widget.isDark
        ? PixelColors.darkTextSecond
        : PixelColors.lightTextSecond;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.isOwn || _count != null || _countFailed)
          KeyedSubtree(
            key: ValueKey(_version),
            child: StoreProductsSection(
              storeId: widget.store.id,
              isDark: widget.isDark,
              onOpenProduct: _openProduct,
            ),
          ),
        if (widget.isOwn)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OutlinedButton.icon(
                  onPressed: _addProduct,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add a product'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: PixelColors.orange,
                    side: const BorderSide(color: PixelColors.orange),
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Products you add here also appear in Market, so buyers '
                  'across Pixel Mall can find them.',
                  style: TextStyle(fontSize: 12, color: textSecond),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
