// lib/widgets/store/store_products_section.dart
//
// A store's products as small cards in a horizontal grid: 3 columns x 2 rows
// visible at once on a phone, scrolling sideways.
//
// Loading: the first request fetches 12 products; each time the user scrolls
// near the end, the next 6 are fetched. Only id/title/price/images are
// selected to keep each request small.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/store_page_service.dart';
import '../../utils/currency_format.dart';

class StoreProductsSection extends StatefulWidget {
  const StoreProductsSection({
    super.key,
    required this.storeId,
    required this.isDark,
    required this.onOpenProduct,
  });

  final String storeId;
  final bool isDark;
  final ValueChanged<String> onOpenProduct;

  @override
  State<StoreProductsSection> createState() => _StoreProductsSectionState();
}

class _StoreProductsSectionState extends State<StoreProductsSection> {
  static const int _firstPage = 12;
  static const int _nextPage = 6;

  // Tile geometry. Two rows of _tileHeight plus the gap between them.
  static const double _tileWidth = 108;
  static const double _tileHeight = 150;
  static const double _gap = 10;
  static const double _gridHeight = _tileHeight * 2 + _gap;

  final _scroll = ScrollController();
  final List<Map<String, dynamic>> _items = [];

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadFirst();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadFirst() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await StorePageService.instance.fetchProducts(
        storeId: widget.storeId,
        offset: 0,
        limit: _firstPage,
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(rows);
        _hasMore = rows.length == _firstPage;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    setState(() => _loadingMore = true);
    try {
      final rows = await StorePageService.instance.fetchProducts(
        storeId: widget.storeId,
        offset: _items.length,
        limit: _nextPage,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(rows);
        _hasMore = rows.length == _nextPage;
        _loadingMore = false;
      });
    } catch (_) {
      // Keep what is already on screen; the next scroll retries.
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 200) _loadMore();
  }

  @override
  Widget build(BuildContext context) {
    final textPrimary = widget.isDark
        ? PixelColors.darkTextPrimary
        : PixelColors.lightTextPrimary;
    final textSecond = widget.isDark
        ? PixelColors.darkTextSecond
        : PixelColors.lightTextSecond;

    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text(
              'Products',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                color: textPrimary,
              ),
            ),
          ),
          if (_loading)
            const SizedBox(
              height: _gridHeight,
              child: Center(
                child: CircularProgressIndicator(color: PixelColors.orange),
              ),
            )
          else if (_error != null)
            _Message(
              text: "Couldn't load products",
              color: textSecond,
              action: TextButton(
                onPressed: _loadFirst,
                style: TextButton.styleFrom(
                  foregroundColor: PixelColors.orange,
                ),
                child: const Text('Retry'),
              ),
            )
          else if (_items.isEmpty)
            _Message(text: 'No products yet', color: textSecond)
          else
            SizedBox(
              height: _gridHeight,
              child: GridView.builder(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _items.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2, // rows, because the grid scrolls sideways
                  mainAxisSpacing: _gap,
                  crossAxisSpacing: _gap,
                  mainAxisExtent: _tileWidth,
                ),
                itemBuilder: (context, i) {
                  final product = _items[i];
                  return _ProductTile(
                    product: product,
                    isDark: widget.isDark,
                    onTap: () => widget.onOpenProduct(product['id'] as String),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.color, this.action});

  final String text;
  final Color color;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: TextStyle(fontSize: 13, color: color)),
          if (action != null) action!,
        ],
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.product,
    required this.isDark,
    required this.onTap,
  });

  final Map<String, dynamic> product;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    final title = product['title'] as String? ?? '';
    final price = (product['price'] as num?)?.toDouble() ?? 0;
    final images = product['images'] as List<dynamic>? ?? const [];
    final imageUrl = images.isNotEmpty ? images.first as String? : null;

    final fallback = ColoredBox(
      color: border,
      child: Center(
        child: Icon(Icons.image_outlined, size: 22, color: textSecond),
      ),
    );

    return GestureDetector(
      onTap: onTap,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: double.infinity,
                  child: imageUrl == null || imageUrl.isEmpty
                      ? fallback
                      : CachedNetworkImage(
                          imageUrl: imageUrl,
                          fit: BoxFit.cover,
                          memCacheWidth: 240,
                          placeholder: (_, __) => ColoredBox(color: border),
                          errorWidget: (_, __, ___) => fallback,
                        ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              formatUgx(price),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: PixelColors.orange,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
