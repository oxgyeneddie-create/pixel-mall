// lib/view/product_detail_screen.dart
//
// Product detail, marketplace style: the whole photo visible over a blurred
// copy of itself (no plain white block), a thumbnail row under it (tap to
// switch, tap the photo to zoom), price with the discount percentage, a
// quick-facts strip (condition, warranty, store open now — only facts we can
// back up from data), description, specifications, tags, seller row, and a
// bottom bar with title, one-line summary, price and WhatsApp.
//
// No delivery or returns promises: payment and delivery happen off-platform.

import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_theme.dart';
import '../models/product_model.dart';
import '../models/store_model.dart';
import '../services/product_service.dart';
import '../services/working_hours_service.dart';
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
        child: productAsync.when(
          loading: () => const Center(
            child: CircularProgressIndicator(color: PixelColors.primary),
          ),
          error: (e, _) => _ErrorBody(
            isDark: isDark,
            onRetry: () => ref.invalidate(productDetailProvider(productId)),
          ),
          data: (product) =>
              _ProductScrollView(product: product, isDark: isDark),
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
  const _ErrorBody({required this.isDark, required this.onRetry});
  final bool isDark;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: BackButton(color: textPrimary),
        ),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.inventory_2_outlined, size: 48, color: textSecond),
                  const SizedBox(height: 16),
                  Text(
                    'Could not load this product',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textPrimary),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Check your connection and try again.',
                    style: TextStyle(fontSize: 13, color: textSecond),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: onRetry,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: PixelColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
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
    final hasSpecs = product.specs.isNotEmpty;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor:
              isDark ? PixelColors.darkBackground : PixelColors.lightBackground,
          leading: BackButton(color: textPrimary),
        ),
        SliverToBoxAdapter(
          child: _Gallery(images: product.images, isDark: isDark),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: _ProductInfo(product: product, isDark: isDark),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: _FactsStrip(product: product, isDark: isDark),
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
        if (hasSpecs)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: _SpecsSection(specs: product.specs, isDark: isDark),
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
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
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

class _Gallery extends StatefulWidget {
  const _Gallery({required this.images, required this.isDark});
  final List<String> images;
  final bool isDark;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _openViewer() {
    final controller = PageController(initialPage: _index);
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: controller,
              itemCount: widget.images.length,
              itemBuilder: (_, i) => InteractiveViewer(
                child: Center(
                  child: CachedNetworkImage(
                    imageUrl: widget.images[i],
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: SafeArea(
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    ).then((_) => controller.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final surface = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;

    if (widget.images.isEmpty) {
      return Container(
        height: 240,
        color: surface,
        child: Center(
          child: Icon(Icons.image_outlined, size: 48, color: border),
        ),
      );
    }

    return ClipRect(
      child: Stack(
        children: [
          // Blurred copy of the photo that is currently showing.
          Positioned.fill(
            child: _BlurBackdrop(url: widget.images[_index]),
          ),
          SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                children: [
                  SizedBox(
                    height: 300,
                    child: Stack(
                      children: [
                        PageView.builder(
                          controller: _controller,
                          itemCount: widget.images.length,
                          onPageChanged: (i) => setState(() => _index = i),
                          itemBuilder: (_, i) => GestureDetector(
                            onTap: _openViewer,
                            child: CachedNetworkImage(
                              imageUrl: widget.images[i],
                              fit: BoxFit.contain,
                              errorWidget: (_, __, ___) => const Center(
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  color: Colors.white54,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (widget.images.length > 1)
                          Positioned(
                            right: 12,
                            bottom: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.55),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${_index + 1}/${widget.images.length}',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (widget.images.length > 1) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 60,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: widget.images.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final selected = i == _index;
                          return GestureDetector(
                            onTap: () => _controller.animateToPage(
                              i,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOut,
                            ),
                            child: Container(
                              width: 60,
                              height: 60,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected
                                      ? PixelColors.primary
                                      : Colors.white54,
                                  width: selected ? 2 : 1,
                                ),
                              ),
                              child: CachedNetworkImage(
                                imageUrl: widget.images[i],
                                fit: BoxFit.contain,
                                errorWidget: (_, __, ___) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The current photo, cropped to fill, blurred and dimmed. Cross-fades when
/// the photo changes. Decoded at a small width: it is blurred anyway.
class _BlurBackdrop extends StatelessWidget {
  const _BlurBackdrop({required this.url});

  final String url;

  /// Blur radius. The design system caps glass blur at 20.
  static const double _sigma = 20;

  /// Dimming so the thumbnails and the count badge stay readable on bright
  /// photos.
  static const double _dimOpacity = 0.20;

  @override
  Widget build(BuildContext context) {
    final placeholder =
        ColoredBox(color: PixelColors.primary.withValues(alpha: 0.12));

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: RepaintBoundary(
        key: ValueKey(url),
        child: ImageFiltered(
          // Clamp stops the blur pulling transparent pixels in at the edges.
          imageFilter: ImageFilter.blur(
            sigmaX: _sigma,
            sigmaY: _sigma,
            tileMode: TileMode.clamp,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                memCacheWidth: 240,
                placeholder: (_, __) => placeholder,
                errorWidget: (_, __, ___) => placeholder,
              ),
              ColoredBox(
                color: Colors.black.withValues(alpha: _dimOpacity),
              ),
            ],
          ),
        ),
      ),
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
    final hasReviews = product.reviewCount > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(product.title,
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w800, color: textPrimary)),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(product.formattedPrice,
                style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: PixelColors.primary)),
            if (product.hasDiscount) ...[
              Text(product.formattedComparePrice,
                  style: TextStyle(
                      fontSize: 14,
                      decoration: TextDecoration.lineThrough,
                      color: textSecond)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: PixelColors.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('-${product.discountPercent}%',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: PixelColors.primary)),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(Icons.star_rounded,
                size: 16, color: hasReviews ? PixelColors.primary : textSecond),
            const SizedBox(width: 4),
            Text(
              hasReviews
                  ? '${product.rating.toStringAsFixed(1)} (${product.reviewCount})'
                  : 'No reviews yet',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: hasReviews ? textPrimary : textSecond),
            ),
          ],
        ),
        if (product.colors.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Colors: ${product.colors.join(' · ')}',
            style: TextStyle(fontSize: 13, color: textSecond),
          ),
        ],
      ],
    );
  }
}

/// Quick facts we can back up from the product's own data: condition,
/// warranty (a spec the seller filled in) and whether the store is open
/// now (from its working hours). Hidden when there is nothing to show.
class _FactsStrip extends ConsumerWidget {
  const _FactsStrip({required this.product, required this.isDark});
  final ProductModel product;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hours = ref.watch(storeHoursProvider(product.storeId)).maybeWhen(
          data: (h) => h,
          orElse: () => null,
        );

    String? warranty;
    for (final s in product.specs) {
      if (s.label.toLowerCase().contains('warranty')) warranty = s.value;
    }

    final facts = <(IconData, String, String)>[
      if (product.conditionLabel != null)
        (Icons.verified_outlined, 'Condition', product.conditionLabel!),
      if (warranty != null) (Icons.shield_outlined, 'Warranty', warranty),
      if (hours != null)
        (
          Icons.schedule_outlined,
          'Store',
          hours.isOpenAt(DateTime.now()) ? 'Open now' : 'Closed',
        ),
    ];
    if (facts.isEmpty) return const SizedBox.shrink();

    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: isDark ? PixelColors.darkSurface : PixelColors.lightSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final f in facts)
            Expanded(
              child: Column(
                children: [
                  Icon(f.$1, size: 22, color: PixelColors.primary),
                  const SizedBox(height: 6),
                  Text(f.$3,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: textPrimary)),
                  Text(f.$2, style: TextStyle(fontSize: 11, color: textSecond)),
                ],
              ),
            ),
        ],
      ),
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

class _SpecsSection extends StatelessWidget {
  const _SpecsSection({required this.specs, required this.isDark});
  final List<ProductSpec> specs;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Specifications',
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: textPrimary)),
        const SizedBox(height: 8),
        for (var i = 0; i < specs.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: Border(
                top: i == 0
                    ? BorderSide(color: border, width: 0.5)
                    : BorderSide.none,
                bottom: BorderSide(color: border, width: 0.5),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: Text(specs[i].label,
                      style: TextStyle(fontSize: 13, color: textSecond)),
                ),
                Expanded(
                  flex: 3,
                  child: Text(specs[i].value,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textPrimary)),
                ),
              ],
            ),
          ),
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
    final chipBorder =
        isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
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
                  ? CachedNetworkImage(
                      imageUrl: store.logoUrl!, fit: BoxFit.cover)
                  : ColoredBox(
                      color: PixelColors.primary,
                      child: Center(
                        child: Text(
                          store.name.isNotEmpty
                              ? store.name[0].toUpperCase()
                              : '?',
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
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: textPrimary)),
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

  /// One line for the bar: condition plus RAM and storage when the seller
  /// listed them, e.g. "Refurbished · 16 GB · 512 GB SSD".
  String? get _summary {
    final parts = <String>[
      if (product.conditionLabel != null) product.conditionLabel!,
    ];
    for (final key in const ['ram', 'storage']) {
      for (final s in product.specs) {
        if (s.label.toLowerCase() == key) {
          parts.add(s.value);
          break;
        }
      }
    }
    return parts.isEmpty ? null : parts.join(' · ');
  }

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
    final summary = _summary;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        decoration: BoxDecoration(
          color: isDark ? PixelColors.darkSurface : PixelColors.lightSurface,
          border: Border(
            top: BorderSide(
                color:
                    isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
                width: 0.5),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: textPrimary),
                  ),
                  if (summary != null)
                    Text(
                      summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: textSecond),
                    ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          product.formattedPrice,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: textPrimary),
                        ),
                      ),
                      if (product.hasDiscount) ...[
                        const SizedBox(width: 6),
                        Text('-${product.discountPercent}%',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: PixelColors.primary)),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              height: 46,
              child: ElevatedButton.icon(
                onPressed: isLoadingStore
                    ? null
                    : hasWhatsApp
                        ? () => _openWhatsApp(whatsapp)
                        : null,
                icon: isLoadingStore
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.chat_outlined, size: 18),
                label: Text(
                  isLoadingStore
                      ? 'Loading…'
                      : hasWhatsApp
                          ? 'WhatsApp'
                          : 'Unavailable',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: hasWhatsApp
                      ? PixelColors.success
                      : (isDark
                          ? PixelColors.darkBorder
                          : PixelColors.lightBorder),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
