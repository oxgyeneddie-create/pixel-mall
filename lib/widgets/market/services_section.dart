// lib/widgets/market/services_section.dart
//
// "Service providers": the Services row on the Market tab. One tall image
// card per category (the same 10 talent categories as the Talent tab),
// each with a count of its service centres. Tapping a card opens that
// category's list of service centres.
//
// Category photos ship in assets/categories/<slug>.webp; a missing photo
// keeps the icon. Counts come from one small RPC (service_category_counts)
// instead of downloading every centre. If that call fails the cards still
// show, just without a count.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../services/talent_service.dart' show talentCategoriesProvider;
import '../../view/service_centres_screen.dart';
import '../../utils/directory_kind.dart';
import '../../view/education/education_home_screen.dart';
import '../../view/rides/rides_home_screen.dart';
import '../../view/stays/stays_home_screen.dart';
import '../talent/talent_cards.dart'
    show TalentCategoryVisuals, kCategoryCardWidth, kCategoryCardImageHeight;

/// category_id -> number of active service centres.
final serviceCategoryCountsProvider =
    FutureProvider<Map<String, int>>((ref) async {
  try {
    final rows =
        await Supabase.instance.client.rpc('service_category_counts');
    return {
      for (final r in List<Map<String, dynamic>>.from(rows as List))
        r['category_id'] as String: (r['centres'] as num).toInt(),
    };
  } catch (e, st) {
    debugPrint('serviceCategoryCountsProvider failed: $e\n$st');
    return const <String, int>{};
  }
});

/// Image + label + count + gap.
const double _kRowHeight = 261;

/// A sliver: drop it straight into the Market CustomScrollView.
class ServicesSection extends ConsumerWidget {
  const ServicesSection({super.key});

  void _open(BuildContext context, String id, String name) {
    // Real Estate & Accommodation opens Stays, not the generic centre list.
    final isStays = name.trim().toLowerCase().startsWith('real estate');
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => switch (directoryKindFor(name)) {
          DirectoryKind.rides => const RidesHomeScreen(),
          DirectoryKind.education => const EducationHomeScreen(),
          null => isStays
              ? const StaysHomeScreen()
              : ServiceCentresScreen(categoryId: id, categoryName: name),
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final categories = ref.watch(talentCategoriesProvider);
    final counts = ref.watch(serviceCategoryCountsProvider).value ??
        const <String, int>{};

    return categories.when(
      loading: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
      error: (_, __) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  "Couldn't load services",
                  style: TextStyle(
                    color: isDark
                        ? PixelColors.darkTextSecond
                        : PixelColors.lightTextSecond,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => ref.invalidate(talentCategoriesProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (rows) {
        if (rows.isEmpty) {
          return const SliverToBoxAdapter(child: SizedBox.shrink());
        }
        return SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
                child: Text(
                  'Service providers',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: isDark
                        ? PixelColors.darkTextPrimary
                        : PixelColors.lightTextPrimary,
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: _kRowHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, i) {
                    final row = rows[i];
                    final id = row['id'] as String;
                    final name = row['name'] as String;
                    final slug = row['slug'] as String?;
                    return _ServiceCategoryCard(
                      label: name,
                      slug: slug,
                      centres: counts[id] ?? 0,
                      isDark: isDark,
                      onTap: () => _open(context, id, name),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ServiceCategoryCard extends StatelessWidget {
  const _ServiceCategoryCard({
    required this.label,
    required this.slug,
    required this.centres,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final String? slug;
  final int centres;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: kCategoryCardWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: kCategoryCardWidth,
              height: kCategoryCardImageHeight,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: border),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: Icon(
                      TalentCategoryVisuals.iconFor(slug),
                      size: 40,
                      color: PixelColors.primary,
                    ),
                  ),
                  Image.asset(
                    TalentCategoryVisuals.imageFor(slug),
                    fit: BoxFit.cover,
                    // A missing photo keeps the icon underneath.
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              centres == 0
                  ? 'No centres yet'
                  : centres == 1
                      ? '1 centre'
                      : '$centres centres',
              style: TextStyle(fontSize: 13, color: textSecond),
            ),
          ],
        ),
      ),
    );
  }
}