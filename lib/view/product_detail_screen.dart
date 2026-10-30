// TEMPORARY DIAGNOSTIC VERSION — lib/view/product_detail_screen.dart
//
// Same file as before, with ONE addition: a bright magenta banner at
// the very top of build(), rendered BEFORE any data loads. If this
// file is what's actually running, the banner appears instantly on
// tap — no data needed, no waiting, can't be missed in a screenshot.
//
// If you tap a product and do NOT see a magenta banner at the top,
// that proves — on its own, no logcat needed — that whatever's
// showing isn't this file. That's the one fact we actually need.
//
// Once confirmed, delete this file and go back to the real one
// (the "final" product_detail_screen.dart from a couple messages
// back) — this version is for this one test only.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_theme.dart';
import '../models/product_model.dart';
import '../models/store_model.dart';
import '../services/product_service.dart';
import 'store_public_page.dart' show storePublicPageProvider, StorePublicPage;

final productDetailProvider =
    FutureProvider.family<ProductModel, String>((ref, productId) {
  return ProductService.instance.fetchProductById(productId);
});

class ProductDetailScreen extends ConsumerWidget {
  const ProductDetailScreen({super.key, required this.productId});

  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final productAsync = ref.watch(productDetailProvider(productId));

    return Scaffold(
      backgroundColor:
          isDark ? PixelColors.darkBackground : PixelColors.lightBackground,
      body: SafeArea(
        child: Column(
          children: [
            // ── DIAGNOSTIC BANNER — delete this Container after testing ──
            Container(
              width: double.infinity,
              color: Colors.pinkAccent,
              padding: const EdgeInsets.all(14),
              child: Text(
                '🔥 NEW FILE IS RUNNING — id: $productId',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
            // ── END DIAGNOSTIC BANNER ──
            Expanded(
              child: productAsync.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(color: PixelColors.orange),
                ),
                error: (e, _) => _ErrorBody(message: e.toString()),
                data: (product) =>
                    _ProductScrollView(product: product, isDark: isDark),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: productAsync.maybeWhen(
        data: (product) => _ContactBar(product: product, isDark: isDark),
        orElse: () => null,
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        const SizedBox(height: 16),
        const Icon(Icons.inventory_2_outlined,
            size: 48, color: PixelColors.lightTextSecond),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'Could not load this product.\n$message',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark
                  ? PixelColors.darkTextPrimary
                  : PixelColors.lightTextPrimary,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

class _ProductScrollView extends ConsumerWidget {
  const _ProductScrollView({required this.product, required this.isDark});

  final ProductModel product;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storeAsync = ref.watch(storePublicPageProvider(product.storeId));
    final hasDescription = (product.description ?? '').trim().isNotEmpty;
    final hasTags = product.tags.isNotEmpty;

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          expandedHeight: 320,
          pinned: true,
          backgroundColor:
              isDark ? PixelColors.darkBackground : PixelColors.lightBackground,
          iconTheme: const IconThemeData(color: Colors.white),
          flexibleSpace: FlexibleSpaceBar(
            background: _ImageCarousel(images: product.images, isDark: isDark),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: _ProductInfo(product: product, isDark: isDark),
          ),
        ),
        if (hasDescription)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: _DescriptionSection(
                description: product.description!,
                isDark: isDark,
              ),
            ),
          ),
        if (hasTags)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: _TagsSection(tags: product.tags, isDark: isDark),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
            child: Divider(
              height: 1,
              thickness: 0.5,
              color: isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
            child: storeAsync.when(
              loading: () => const SizedBox(
                height: 44,
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              ),
              error: (_, __) => const SizedBox.shrink(),
              data: (store) => _StoreRow(store: store, isDark: isDark),
            ),
          ),
        ),
      ],
    );
  }
}

class _ImageCarousel extends StatefulWidget {
  const _ImageCarousel({required this.images, required this.isDark});
  final List<String> images;
  final bool isDark;

  @override
  State<_ImageCarousel> createState() => _ImageCarouselState();
}

class _ImageCarouselState extends State<_ImageCarousel> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.images.isEmpty) {
      return ColoredBox(
        color: widget.isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
        child: const Center(
          child: Icon(Icons.image_outlined, size: 48, color: Colors.white54),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _controller,
          itemCount: widget.images.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (_, i) => CachedNetworkImage(
            imageUrl: widget.images[i],
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) =>
                ColoredBox(color: PixelColors.orange.withOpacity(0.12)),
          ),
        ),
        if (widget.images.length > 1)
          Positioned(
            bottom: 12,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(widget.images.length, (i) {
                final active = i == _index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active ? Colors.white : Colors.white54,
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}

class _ProductInfo extends StatelessWidget {
  const _ProductInfo({required this.product, required this.isDark});
  final ProductModel product;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(product.title,
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w800, color: textPrimary)),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(product.formattedPrice,
                style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: PixelColors.orange)),
            if (product.hasDiscount) ...[
              const SizedBox(width: 8),
              Text(product.formattedComparePrice,
                  style: TextStyle(
                      fontSize: 14,
                      decoration: TextDecoration.lineThrough,
                      color: textSecond)),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            const Icon(Icons.star_rounded, size: 16, color: PixelColors.orange),
            const SizedBox(width: 4),
            Text(
              product.reviewCount > 0
                  ? '${product.rating.toStringAsFixed(1)} (${product.reviewCount})'
                  : 'New',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: textPrimary),
            ),
          ],
        ),
      ],
    );
  }
}

class _DescriptionSection extends StatelessWidget {
  const _DescriptionSection({required this.description, required this.isDark});
  final String description;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Description',
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: textPrimary)),
        const SizedBox(height: 8),
        Text(description,
            style: TextStyle(fontSize: 14, height: 1.5, color: textSecond)),
      ],
    );
  }
}

class _TagsSection extends StatelessWidget {
  const _TagsSection({required this.tags, required this.isDark});
  final List<String> tags;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final chipBg = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
    final chipBorder = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tags',
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: textPrimary)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: tags
              .map((tag) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: chipBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: chipBorder),
                    ),
                    child: Text(tag,
                        style: TextStyle(fontSize: 12, color: textSecond)),
                  ))
              .toList(),
        ),
      ],
    );
  }
}

class _StoreRow extends StatelessWidget {
  const _StoreRow({required this.store, required this.isDark});
  final StoreModel store;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => StorePublicPage(storeId: store.id)),
      ),
      child: Row(
        children: [
          ClipOval(
            child: SizedBox(
              width: 44,
              height: 44,
              child: store.logoUrl != null && store.logoUrl!.isNotEmpty
                  ? CachedNetworkImage(imageUrl: store.logoUrl!, fit: BoxFit.cover)
                  : ColoredBox(
                      color: PixelColors.orange,
                      child: Center(
                        child: Text(
                          store.name.isNotEmpty ? store.name[0].toUpperCase() : '?',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 16),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(store.name,
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700, color: textPrimary)),
                const SizedBox(height: 2),
                Text('Sold by this store · ${store.followerCount} followers',
                    style: TextStyle(fontSize: 12, color: textSecond)),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: textSecond),
        ],
      ),
    );
  }
}

class _ContactBar extends ConsumerWidget {
  const _ContactBar({required this.product, required this.isDark});
  final ProductModel product;
  final bool isDark;

  Future<void> _openWhatsApp(String whatsapp) async {
    final clean = whatsapp.replaceAll(RegExp(r'[^\d+]'), '');
    final message = Uri.encodeComponent(
      "Hi, I'm interested in ${product.title} (${product.formattedPrice}) on Pixel Mall.",
    );
    final uri = Uri.parse('https://wa.me/$clean?text=$message');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storeAsync = ref.watch(storePublicPageProvider(product.storeId));
    final isLoadingStore = storeAsync.isLoading;
    final whatsapp = storeAsync.maybeWhen(
      data: (store) => store.whatsapp,
      orElse: () => null,
    );
    final hasWhatsApp = whatsapp != null && whatsapp.isNotEmpty;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        decoration: BoxDecoration(
          color: isDark ? PixelColors.darkSurface : PixelColors.lightSurface,
          border: Border(
            top: BorderSide(
                color: isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
                width: 0.5),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Price', style: TextStyle(fontSize: 11, color: textSecond)),
                  Text(product.formattedPrice,
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800, color: textPrimary)),
                ],
              ),
            ),
            const SizedBox(width: 16),
            SizedBox(
              height: 46,
              child: ElevatedButton.icon(
                onPressed:
                    isLoadingStore ? null : hasWhatsApp ? () => _openWhatsApp(whatsapp!) : null,
                icon: isLoadingStore
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.chat_outlined, size: 18),
                label: Text(
                  isLoadingStore
                      ? 'Loading…'
                      : hasWhatsApp
                          ? 'WhatsApp Seller'
                          : 'Contact unavailable',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: hasWhatsApp
                      ? PixelColors.success
                      : (isDark ? PixelColors.darkBorder : PixelColors.lightBorder),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}