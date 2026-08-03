import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:geolocator/geolocator.dart';
import '../core/theme/app_theme.dart';
import '../services/location_service.dart';
import 'store_public_page.dart';

// ─────────────────────────────────────────
//  SUPABASE CLIENT
// ─────────────────────────────────────────
final supabase = Supabase.instance.client;

// ─────────────────────────────────────────
//  CATEGORY ICONS MAP
// ─────────────────────────────────────────
const _categoryIcons = {
  'electronics':  Icons.devices,
  'fashion':      Icons.checkroom,
  'food-drinks':  Icons.lunch_dining,
  'beauty':       Icons.face_retouching_natural,
  'home-living':  Icons.chair,
  'sports':       Icons.sports_soccer,
  'phones':       Icons.phone_android,
  'agriculture':  Icons.grass,
  'auto-parts':   Icons.directions_car,
  'health':       Icons.health_and_safety,
};

// ─────────────────────────────────────────
//  PROVIDERS
// ─────────────────────────────────────────

final productCategoriesProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final res = await supabase
      .from('categories')
      .select('id, name, slug')
      .eq('type', 'product')
      .order('sort_order');
  return List<Map<String, dynamic>>.from(res);
});

final flashSalesProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final now = DateTime.now().toIso8601String();
  final res = await supabase
      .from('flash_sales')
      .select('''
        id, discount_pct, sale_price, ends_at, sold_count, stock_limit,
        product:products!product_id (
          id, title, images, price
        )
      ''')
      .eq('is_active', true)
      .gte('ends_at', now)
      .order('ends_at')
      .limit(10);
  return List<Map<String, dynamic>>.from(res);
});

final popularShopsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final res = await supabase
      .from('stores')
      .select('id, name, store_slug, logo_url, cover_url, rating, review_count')
      .eq('is_active', true)
      .order('total_sales', ascending: false)
      .limit(10);
  return List<Map<String, dynamic>>.from(res);
});

final forYouProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final res = await supabase
      .from('products')
      .select('''
        id, title, price, images, rating, review_count,
        store:stores!store_id (
          id, name
        )
      ''')
      .eq('is_active', true)
      .order('created_at', ascending: false)
      .limit(20);
  return List<Map<String, dynamic>>.from(res);
});

// ─────────────────────────────────────────
//  LOCATION PROVIDERS
// ─────────────────────────────────────────

final userPositionProvider = StateProvider<LocationResult?>((ref) => null);
final nearMeEnabledProvider = StateProvider<bool>((ref) => true);

final nearbyShopsProvider = FutureProvider.family<
    List<Map<String, dynamic>>, ({double lat, double lng})>(
  (ref, coords) async {
    final res = await supabase.rpc('nearby_stores', params: {
      'user_lat': coords.lat,
      'user_lng': coords.lng,
      'radius_km': 8,
    });
    return List<Map<String, dynamic>>.from(res as List);
  },
);

// ─────────────────────────────────────────
//  MARKET VIEW
// ─────────────────────────────────────────

class MarketView extends ConsumerStatefulWidget {
  const MarketView({super.key});

  @override
  ConsumerState<MarketView> createState() => _MarketViewState();
}

class _MarketViewState extends ConsumerState<MarketView> {
  int _selectedCategory = 0;

  Timer? _flashTimer;
  Duration _flashRemaining = Duration.zero;
  String? _flashEndsAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _requestLocationOnce(),
    );
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    super.dispose();
  }

  // ── Location ──────────────────────────────────────────────────

  Future<void> _requestLocationOnce() async {
    final result = await LocationService.instance.getCurrentSnapshot();
    if (!mounted) return;
    ref.read(userPositionProvider.notifier).state = result;
    if (result.isSuccess) {
      LocationService.instance.saveUserLocation(
        result.position!.latitude,
        result.position!.longitude,
      );
    } else {
      ref.read(nearMeEnabledProvider.notifier).state = false;
    }
  }

  // ── Flash sale timer ──────────────────────────────────────────

  void _startTimer(String endsAt) {
    if (_flashEndsAt == endsAt) return;
    _flashEndsAt = endsAt;
    _flashTimer?.cancel();

    final end = DateTime.tryParse(endsAt);
    if (end == null) return;

    setState(() {
      _flashRemaining = end.difference(DateTime.now());
      if (_flashRemaining.isNegative) _flashRemaining = Duration.zero;
    });

    _flashTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final remaining = end.difference(DateTime.now());
      if (remaining.isNegative) {
        _flashTimer?.cancel();
        ref.invalidate(flashSalesProvider);
        setState(() => _flashRemaining = Duration.zero);
      } else {
        setState(() => _flashRemaining = remaining);
      }
    });
  }

  String get _timerText {
    final h = _flashRemaining.inHours.toString().padLeft(2, '0');
    final m = (_flashRemaining.inMinutes % 60).toString().padLeft(2, '0');
    final s = (_flashRemaining.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  // ── Navigation ────────────────────────────────────────────────

  void _openStore(String storeId) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StorePublicPage(storeId: storeId),
      ),
    );
  }

  // Product detail navigation — wired to a placeholder until
  // the Products Sprint builds the real detail screen.
  // Replace this body with the real Navigator.push call then.
  void _openProduct(String productId) {
    // TODO: Products Sprint — replace with real product detail screen
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Product detail coming soon'),
        backgroundColor: PixelColors.orange,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ─────────────────────────────────────────
  //  BUILD
  // ─────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final categoriesAsync = ref.watch(productCategoriesProvider);
    final flashAsync      = ref.watch(flashSalesProvider);
    final shopsAsync      = ref.watch(popularShopsProvider);
    final forYouAsync     = ref.watch(forYouProvider);

    final userPosition  = ref.watch(userPositionProvider);
    final nearMeEnabled = ref.watch(nearMeEnabledProvider);
    final hasLocation   = userPosition?.isSuccess ?? false;

    return Scaffold(
      backgroundColor: isDark
          ? PixelColors.darkBackground
          : PixelColors.lightBackground,
      body: CustomScrollView(
        slivers: [
          _buildAppBar(isDark),
          _buildSearchBar(isDark),
          _buildCategories(categoriesAsync, isDark),
          _buildFlashSalesSection(flashAsync, isDark),
          _buildSectionHeader(
            hasLocation && nearMeEnabled ? 'Shops Near You' : 'Popular Shops',
            isDark,
            trailing: hasLocation
                ? _buildNearMeToggle(nearMeEnabled, isDark)
                : null,
          ),
          hasLocation && nearMeEnabled
              ? _buildNearbyShops(userPosition!.position!, isDark)
              : _buildPopularShops(shopsAsync, isDark),
          _buildSectionHeader('For You', isDark),
          _buildForYouGrid(forYouAsync, isDark),
          const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  //  APP BAR
  // ─────────────────────────────────────────

  Widget _buildAppBar(bool isDark) {
    return SliverAppBar(
      floating: true,
      snap: true,
      backgroundColor:
          isDark ? PixelColors.darkBackground : PixelColors.lightBackground,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 16,
      title: const Text(
        'Pixel Mall',
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: PixelColors.orange,
          letterSpacing: -0.5,
        ),
      ),
      actions: [
        IconButton(
          icon: Icon(
            Icons.notifications_outlined,
            color: isDark
                ? PixelColors.darkTextPrimary
                : PixelColors.lightTextPrimary,
          ),
          onPressed: () {},
        ),
        IconButton(
          icon: Icon(
            Icons.shopping_cart_outlined,
            color: isDark
                ? PixelColors.darkTextPrimary
                : PixelColors.lightTextPrimary,
          ),
          onPressed: () {},
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  // ─────────────────────────────────────────
  //  SEARCH BAR
  // ─────────────────────────────────────────

  Widget _buildSearchBar(bool isDark) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: isDark
                ? PixelColors.darkSurface
                : PixelColors.lightSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark
                  ? PixelColors.darkBorder
                  : PixelColors.lightBorder,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              const SizedBox(width: 12),
              Icon(
                Icons.search,
                size: 18,
                color: isDark
                    ? PixelColors.darkTextSecond
                    : PixelColors.lightTextSecond,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Search products, stores...',
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark
                        ? PixelColors.darkTextSecond
                        : PixelColors.lightTextSecond,
                  ),
                ),
              ),
              Icon(
                Icons.mic_none,
                size: 18,
                color: isDark
                    ? PixelColors.darkTextSecond
                    : PixelColors.lightTextSecond,
              ),
              const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  //  CATEGORIES
  // ─────────────────────────────────────────

  Widget _buildCategories(
    AsyncValue<List<Map<String, dynamic>>> async,
    bool isDark,
  ) {
    return SliverToBoxAdapter(
      child: SizedBox(
        height: 56,
        child: async.when(
          loading: () => const Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: PixelColors.orange),
            ),
          ),
          error: (_, __) => const SizedBox.shrink(),
          data: (categories) => ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: categories.length,
            itemBuilder: (context, i) {
              final cat      = categories[i];
              final isActive = _selectedCategory == i;
              final slug     = cat['slug'] as String;
              final icon     = _categoryIcons[slug] ?? Icons.category;

              return GestureDetector(
                onTap: () => setState(() => _selectedCategory = i),
                child: Container(
                  margin: const EdgeInsets.symmetric(
                      horizontal: 4, vertical: 8),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: isActive
                        ? PixelColors.orange
                        : (isDark
                            ? PixelColors.darkSurface
                            : PixelColors.lightSurface),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isActive
                          ? PixelColors.orange
                          : (isDark
                              ? PixelColors.darkBorder
                              : PixelColors.lightBorder),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        icon,
                        size: 15,
                        color: isActive
                            ? Colors.white
                            : (isDark
                                ? PixelColors.darkTextSecond
                                : PixelColors.lightTextSecond),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        cat['name'] as String,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isActive
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: isActive
                              ? Colors.white
                              : (isDark
                                  ? PixelColors.darkTextSecond
                                  : PixelColors.lightTextSecond),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  //  SECTION HEADER
  // ─────────────────────────────────────────

  Widget _buildSectionHeader(
    String title,
    bool isDark, {
    Widget? trailing,
  }) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? PixelColors.darkTextPrimary
                    : PixelColors.lightTextPrimary,
                letterSpacing: -0.2,
              ),
            ),
            if (trailing != null) trailing,
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  //  NEAR ME TOGGLE
  // ─────────────────────────────────────────

  Widget _buildNearMeToggle(bool enabled, bool isDark) {
    return GestureDetector(
      onTap: () =>
          ref.read(nearMeEnabledProvider.notifier).state = !enabled,
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: enabled
              ? PixelColors.orange
              : (isDark
                  ? PixelColors.darkSurface
                  : PixelColors.lightSurface),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: enabled
                ? PixelColors.orange
                : (isDark
                    ? PixelColors.darkBorder
                    : PixelColors.lightBorder),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.near_me,
              size: 13,
              color: enabled
                  ? Colors.white
                  : (isDark
                      ? PixelColors.darkTextSecond
                      : PixelColors.lightTextSecond),
            ),
            const SizedBox(width: 4),
            Text(
              'Near Me',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: enabled
                    ? Colors.white
                    : (isDark
                        ? PixelColors.darkTextSecond
                        : PixelColors.lightTextSecond),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  //  FLASH SALES
  // ─────────────────────────────────────────

  Widget _buildFlashSalesSection(
    AsyncValue<List<Map<String, dynamic>>> flashAsync,
    bool isDark,
  ) {
    return flashAsync.when(
      loading: () =>
          const SliverToBoxAdapter(child: SizedBox.shrink()),
      error: (_, __) =>
          const SliverToBoxAdapter(child: SizedBox.shrink()),
      data: (sales) {
        if (sales.isEmpty) {
          return const SliverToBoxAdapter(child: SizedBox.shrink());
        }

        final endsAt = sales.first['ends_at'] as String;
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _startTimer(endsAt));

        return SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Flash Sales 🔥',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? PixelColors.darkTextPrimary
                            : PixelColors.lightTextPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    _buildTimer(isDark),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 220,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: sales.length,
                  itemBuilder: (context, i) => _FlashSaleCard(
                    sale: sales[i],
                    isDark: isDark,
                    onTap: () {
                      final product = sales[i]['product']
                          as Map<String, dynamic>?;
                      if (product != null) {
                        _openProduct(product['id'] as String);
                      }
                    },
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTimer(bool isDark) {
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: PixelColors.orange.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        _timerText,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: PixelColors.orange,
          letterSpacing: 1,
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  //  POPULAR SHOPS
  // ─────────────────────────────────────────

  Widget _buildPopularShops(
    AsyncValue<List<Map<String, dynamic>>> async,
    bool isDark,
  ) {
    return SliverToBoxAdapter(
      child: async.when(
        loading: () => const SizedBox(
          height: 145,
          child: Center(
            child:
                CircularProgressIndicator(color: PixelColors.orange),
          ),
        ),
        error: (_, __) => const SizedBox.shrink(),
        data: (shops) {
          if (shops.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No shops yet',
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark
                        ? PixelColors.darkTextSecond
                        : PixelColors.lightTextSecond,
                  ),
                ),
              ),
            );
          }
          return SizedBox(
            height: 145,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding:
                  const EdgeInsets.symmetric(horizontal: 12),
              itemCount: shops.length,
              itemBuilder: (context, i) => _ShopCard(
                shop: shops[i],
                isDark: isDark,
                onTap: () =>
                    _openStore(shops[i]['id'] as String),
              ),
            ),
          );
        },
      ),
    );
  }

  // ─────────────────────────────────────────
  //  NEARBY SHOPS
  // ─────────────────────────────────────────

  Widget _buildNearbyShops(Position position, bool isDark) {
    final coords =
        (lat: position.latitude, lng: position.longitude);
    final async = ref.watch(nearbyShopsProvider(coords));

    return SliverToBoxAdapter(
      child: async.when(
        loading: () => const SizedBox(
          height: 145,
          child: Center(
            child:
                CircularProgressIndicator(color: PixelColors.orange),
          ),
        ),
        error: (_, __) => const SizedBox.shrink(),
        data: (shops) {
          if (shops.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No shops nearby yet',
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark
                        ? PixelColors.darkTextSecond
                        : PixelColors.lightTextSecond,
                  ),
                ),
              ),
            );
          }
          return SizedBox(
            height: 145,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding:
                  const EdgeInsets.symmetric(horizontal: 12),
              itemCount: shops.length,
              itemBuilder: (context, i) => _ShopCard(
                shop: shops[i],
                isDark: isDark,
                onTap: () =>
                    _openStore(shops[i]['id'] as String),
              ),
            ),
          );
        },
      ),
    );
  }

  // ─────────────────────────────────────────
  //  FOR YOU GRID
  // ─────────────────────────────────────────

  Widget _buildForYouGrid(
    AsyncValue<List<Map<String, dynamic>>> async,
    bool isDark,
  ) {
    return async.when(
      loading: () => const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(
            child:
                CircularProgressIndicator(color: PixelColors.orange),
          ),
        ),
      ),
      error: (e, _) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Text(
              'Failed to load products\n$e',
              style: const TextStyle(
                  color: PixelColors.error, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
      data: (products) {
        if (products.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'No products yet',
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark
                        ? PixelColors.darkTextSecond
                        : PixelColors.lightTextSecond,
                  ),
                ),
              ),
            ),
          );
        }
        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverGrid(
            delegate: SliverChildBuilderDelegate(
              (context, i) => _ProductCard(
                product: products[i],
                isDark: isDark,
                onTap: () =>
                    _openProduct(products[i]['id'] as String),
              ),
              childCount: products.length,
            ),
            gridDelegate:
                const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.72,
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────
//  FLASH SALE CARD
// ─────────────────────────────────────────

class _FlashSaleCard extends StatelessWidget {
  final Map<String, dynamic> sale;
  final bool isDark;
  final VoidCallback? onTap;

  const _FlashSaleCard({
    required this.sale,
    required this.isDark,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final product = sale['product'] as Map<String, dynamic>?;
    if (product == null) return const SizedBox.shrink();

    final images      = product['images'] as List<dynamic>? ?? [];
    final imageUrl    = images.isNotEmpty ? images.first as String : null;
    final title       = product['title'] as String? ?? '';
    final salePrice   = (sale['sale_price'] as num?)?.toDouble() ?? 0;
    final origPrice   = (product['price'] as num?)?.toDouble() ?? 0;
    final discountPct = sale['discount_pct'] as int? ?? 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 150,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: isDark
              ? PixelColors.darkSurface
              : PixelColors.lightSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? PixelColors.darkBorder
                : PixelColors.lightBorder,
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(12)),
                  child: imageUrl != null
                      ? CachedNetworkImage(
                          imageUrl: imageUrl,
                          height: 120,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => Container(
                            height: 120,
                            color: isDark
                                ? PixelColors.darkBorder
                                : PixelColors.lightBorder,
                          ),
                          errorWidget: (_, __, ___) => Container(
                            height: 120,
                            color: isDark
                                ? PixelColors.darkBorder
                                : PixelColors.lightBorder,
                          ),
                        )
                      : Container(
                          height: 120,
                          color: isDark
                              ? PixelColors.darkBorder
                              : PixelColors.lightBorder,
                        ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: PixelColors.error,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '-$discountPct%',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? PixelColors.darkTextPrimary
                          : PixelColors.lightTextPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'UGX ${salePrice.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: PixelColors.orange,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'UGX ${origPrice.toStringAsFixed(0)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? PixelColors.darkTextSecond
                          : PixelColors.lightTextSecond,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  SHOP CARD
// ─────────────────────────────────────────

class _ShopCard extends StatelessWidget {
  final Map<String, dynamic> shop;
  final bool isDark;
  final VoidCallback? onTap;

  const _ShopCard({
    required this.shop,
    required this.isDark,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final name        = shop['name'] as String? ?? '';
    final logoUrl     = shop['logo_url'] as String?;
    final coverUrl    = shop['cover_url'] as String?;
    final rating      = (shop['rating'] as num?)?.toDouble() ?? 0.0;
    final reviewCount = shop['review_count'] as int? ?? 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 130,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: isDark
              ? PixelColors.darkSurface
              : PixelColors.lightSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? PixelColors.darkBorder
                : PixelColors.lightBorder,
            width: 1,
          ),
        ),
        child: Column(
          children: [
            SizedBox(
              height: 72,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(12)),
                    child: coverUrl != null
                        ? CachedNetworkImage(
                            imageUrl: coverUrl,
                            height: 56,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => Container(
                              height: 56,
                              color: isDark
                                  ? PixelColors.darkBorder
                                  : PixelColors.lightBorder,
                            ),
                          )
                        : Container(
                            height: 56,
                            decoration: BoxDecoration(
                              color: PixelColors.orange.withOpacity(0.15),
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(12)),
                            ),
                          ),
                  ),
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? PixelColors.darkSurface
                                : PixelColors.lightSurface,
                            width: 2,
                          ),
                        ),
                        child: ClipOval(
                          child: logoUrl != null
                              ? CachedNetworkImage(
                                  imageUrl: logoUrl,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) =>
                                      _logoFallback(name),
                                )
                              : _logoFallback(name),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                name,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? PixelColors.darkTextPrimary
                      : PixelColors.lightTextPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.star,
                    size: 11, color: PixelColors.orange),
                const SizedBox(width: 3),
                Text(
                  reviewCount > 0
                      ? '${rating.toStringAsFixed(1)} ($reviewCount)'
                      : 'New',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark
                        ? PixelColors.darkTextSecond
                        : PixelColors.lightTextSecond,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _logoFallback(String name) {
    return Container(
      color: PixelColors.orange,
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  PRODUCT CARD
// ─────────────────────────────────────────

class _ProductCard extends StatelessWidget {
  final Map<String, dynamic> product;
  final bool isDark;
  final VoidCallback? onTap;

  const _ProductCard({
    required this.product,
    required this.isDark,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final title    = product['title'] as String? ?? '';
    final price    = (product['price'] as num?)?.toDouble() ?? 0;
    final images   = product['images'] as List<dynamic>? ?? [];
    final imageUrl = images.isNotEmpty ? images.first as String : null;
    final rating   = (product['rating'] as num?)?.toDouble() ?? 0.0;
    final store    = product['store'] as Map<String, dynamic>?;
    final storeName = store?['name'] as String? ?? '';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? PixelColors.darkSurface
              : PixelColors.lightSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? PixelColors.darkBorder
                : PixelColors.lightBorder,
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(12)),
              child: imageUrl != null
                  ? CachedNetworkImage(
                      imageUrl: imageUrl,
                      height: 140,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(
                        height: 140,
                        color: isDark
                            ? PixelColors.darkBorder
                            : PixelColors.lightBorder,
                      ),
                      errorWidget: (_, __, ___) => Container(
                        height: 140,
                        color: isDark
                            ? PixelColors.darkBorder
                            : PixelColors.lightBorder,
                        child: const Icon(Icons.image_outlined,
                            color: Colors.white54),
                      ),
                    )
                  : Container(
                      height: 140,
                      color: isDark
                          ? PixelColors.darkBorder
                          : PixelColors.lightBorder,
                      child: const Icon(Icons.image_outlined,
                          color: Colors.white54),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? PixelColors.darkTextPrimary
                          : PixelColors.lightTextPrimary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'UGX ${price.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: PixelColors.orange,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.star,
                          size: 12, color: PixelColors.orange),
                      const SizedBox(width: 3),
                      Text(
                        rating > 0
                            ? rating.toStringAsFixed(1)
                            : 'New',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: isDark
                              ? PixelColors.darkTextSecond
                              : PixelColors.lightTextSecond,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          storeName,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark
                                ? PixelColors.darkTextSecond
                                : PixelColors.lightTextSecond,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}