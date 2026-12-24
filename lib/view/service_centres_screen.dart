// lib/view/service_centres_screen.dart
//
// Opened from a "Service providers" category card on the Market tab. Lists
// the active service centres of one category as wide cards.
//
// A service centre is a row in `stores` with store_type = 'service' and
// exactly one category_id. For now a tap opens the standard store page;
// the dedicated service centre page comes later.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme/app_theme.dart';
import '../utils/service_kind.dart';
import '../widgets/market/fnb_centre_card.dart';
import '../widgets/market/service_centre_card.dart';
import '../widgets/service/art_header.dart';
import '../widgets/service/list_your_service.dart';
import 'store_public_page.dart';

/// Active service centres of one category: featured first, then best
/// rated. Capped at 50 until paging is needed.
final serviceCentresProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>(
        (ref, categoryId) async {
  try {
    final rows = await Supabase.instance.client
        .from('stores')
        .select('id, name, store_slug, logo_url, cover_url, rating, '
            'review_count, location, starting_price')
        .eq('store_type', 'service')
        .eq('category_id', categoryId)
        .eq('is_active', true)
        .order('is_featured', ascending: false)
        .order('rating', ascending: false)
        .limit(50);
    return List<Map<String, dynamic>>.from(rows);
  } catch (e, st) {
    debugPrint('serviceCentresProvider($categoryId) failed: $e\n$st');
    rethrow;
  }
});

class ServiceCentresScreen extends ConsumerWidget {
  const ServiceCentresScreen({
    super.key,
    required this.categoryId,
    required this.categoryName,
  });

  final String categoryId;
  final String categoryName;

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(serviceCentresProvider(categoryId));
    try {
      await ref.read(serviceCentresProvider(categoryId).future);
    } catch (_) {
      // The error state below already shows it, with a Retry.
    }
  }

  void _open(BuildContext context, String storeId) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StorePublicPage(storeId: storeId)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg =
        isDark ? PixelColors.darkBackground : PixelColors.lightBackground;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final async = ref.watch(serviceCentresProvider(categoryId));

    // Food & Beverages opens under its picture; other categories keep words.
    final isKulya = serviceKindFor(categoryName) == ServiceKind.fnb;

    // One body for both headers: a loader, a message or the list, as a sliver.
    final content = async.when<Widget>(
      loading: () => const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: CircularProgressIndicator(color: PixelColors.primary),
        ),
      ),
      error: (_, __) => _Message(
        text: "Couldn't load service centres",
        color: textSecond,
        action: TextButton(
          onPressed: () => ref.invalidate(serviceCentresProvider(categoryId)),
          child: const Text('Retry'),
        ),
      ),
      data: (centres) {
        if (centres.isEmpty) {
          // Not a full-screen filler, so the invite below stays in view.
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
              child: Text(
                'No service centres in $categoryName yet',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: textSecond),
              ),
            ),
          );
        }
        // Kulya: tall cards, two to a row.
        if (isKulya) {
          return SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.74,
              ),
              itemCount: centres.length,
              itemBuilder: (context, i) => FnbCentreCard(
                centre: centres[i],
                onTap: () => _open(context, centres[i]['id'] as String),
              ),
            ),
          );
        }
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          sliver: SliverList.separated(
            itemCount: centres.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, i) => ServiceCentreCard(
              centre: centres[i],
              onTap: () => _open(context, centres[i]['id'] as String),
            ),
          ),
        );
      },
    );

    return Scaffold(
      backgroundColor: bg,
      appBar: isKulya
          ? null
          : AppBar(
              actions: [
                ListYourService.button(
                  categoryName: categoryName,
                  button: 'Register',
                  onCreated: () => _refresh(ref),
                ),
              ],
              backgroundColor: bg,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              iconTheme: IconThemeData(color: textPrimary),
              title: Text(
                categoryName,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: textPrimary,
                ),
              ),
            ),
      body: RefreshIndicator(
        color: PixelColors.primary,
        edgeOffset:
            isKulya ? MediaQuery.paddingOf(context).top + kToolbarHeight : 0,
        onRefresh: () => _refresh(ref),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (isKulya)
              ArtHeaderSliver(
                title: 'Kulya',
                art: ArtHeader.kulya,
                sheetColor: bg,
                action: ListYourService.button(
                  categoryName: categoryName,
                  button: 'Register restaurant',
                  onCreated: () => _refresh(ref),
                ),
              ),
            content,
          ],
        ),
      ),
    );
  }
}

/// Centred message that stays pull-to-refresh friendly.
class _Message extends StatelessWidget {
  const _Message({required this.text, required this.color, this.action});

  final String text;
  final Color color;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: color),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}
