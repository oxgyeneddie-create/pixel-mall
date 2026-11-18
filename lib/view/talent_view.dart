import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_theme.dart';
import '../services/talent_apply_service.dart';
import '../services/talent_service.dart';
import '../widgets/talent/talent_cards.dart';
import '../widgets/talent/talent_service_tile.dart';
import 'talent/talent_list_screen.dart';
import 'talent/talent_navigation.dart';

// ─────────────────────────────────────────
//  WER HAND-OFF
//  The "Music, dance & drama" card opens the WER music app.
//  Fill these in once WER exposes a deep link and a store listing:
//    _werDeepLink : a scheme WER registers, e.g. 'wer://home'
//    _werStoreUrl : its Play Store page, used if WER isn't installed
//  While both are empty the card shows a message instead of failing.
// ─────────────────────────────────────────
const String _werDeepLink = '';
const String _werStoreUrl = '';

/// Services shown in the mixed "Latest services" list under the category row.
const TalentFeedQuery _latestServicesQuery =
    TalentFeedQuery(kind: TalentKind.services);
const int _latestServicesShown = 8;

// ─────────────────────────────────────────
//  TALENT VIEW
//  Display-only tab. Layout, top to bottom:
//    collapsing header → Explore all → Careers row → Services row
//  All creating and editing stays in Profile.
// ─────────────────────────────────────────

class TalentView extends ConsumerWidget {
  const TalentView({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(careersProvider);
    ref.invalidate(talentCategoriesProvider);
    ref.invalidate(talentFeedProvider(_latestServicesQuery));
    ref.invalidate(appliedJobIdsProvider);
    try {
      await Future.wait([
        ref.read(careersProvider.future),
        ref.read(talentCategoriesProvider.future),
        ref.read(talentFeedProvider(_latestServicesQuery).future),
      ]);
    } catch (e) {
      debugPrint('TalentView refresh failed: $e');
    }
  }

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Future<void> _openWer(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);

    void notify(String message) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }

    if (_werDeepLink.isEmpty && _werStoreUrl.isEmpty) {
      notify('WER is not linked yet.');
      return;
    }

    try {
      if (_werDeepLink.isNotEmpty &&
          await launchUrl(
            Uri.parse(_werDeepLink),
            mode: LaunchMode.externalApplication,
          )) {
        return;
      }
      if (_werStoreUrl.isNotEmpty &&
          await launchUrl(
            Uri.parse(_werStoreUrl),
            mode: LaunchMode.externalApplication,
          )) {
        return;
      }
      notify("Couldn't open WER.");
    } catch (e, st) {
      debugPrint('Opening WER failed: $e\n$st');
      notify("Couldn't open WER.");
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = TalentPalette.of(context);
    final careers = ref.watch(careersProvider);
    final categories = ref.watch(talentCategoriesProvider);
    final latestServices = ref.watch(talentFeedProvider(_latestServicesQuery));

    return Scaffold(
      backgroundColor: p.background,
      body: RefreshIndicator(
        color: PixelColors.orange,
        onRefresh: () => _refresh(ref),
        child: CustomScrollView(
          slivers: [
            // ── Collapsing header
            SliverAppBar(
              pinned: true,
              expandedHeight: 150,
              backgroundColor: p.background,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              flexibleSpace: FlexibleSpaceBar(
                centerTitle: false,
                titlePadding:
                    const EdgeInsetsDirectional.only(start: 16, bottom: 14),
                title: Text(
                  'Talents',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: p.textPrimary,
                  ),
                ),
              ),
            ),

            // ── Explore all (words only)
            SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.centerLeft,
                child: InkWell(
                  onTap: () => _push(
                    context,
                    const TalentListScreen(title: 'Explore all'),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Text(
                      'Explore all',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: PixelColors.orange,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // ── Careers
            SliverToBoxAdapter(
              child: _SectionHeader(
                title: 'Explore career opportunities',
                palette: p,
                onSeeMore: () => _push(
                  context,
                  const TalentListScreen(
                    title: 'Careers',
                    initialKind: TalentKind.jobs,
                    showKindFilter: false,
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 224, // card + Apply button
                child: careers.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(color: PixelColors.orange),
                  ),
                  error: (e, _) => TalentErrorState(
                    onRetry: () => ref.invalidate(careersProvider),
                  ),
                  data: (jobs) {
                    if (jobs.isEmpty) {
                      return const TalentEmptyState(label: 'No jobs posted yet');
                    }
                    return ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: jobs.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (context, i) => SizedBox(
                        width: 280,
                        child: TalentJobCard(
                          job: jobs[i],
                          showApply: true,
                          onTap: () => openJobDetail(context, jobs[i]),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            // ── Services
            SliverToBoxAdapter(
              child: _SectionHeader(
                title: 'Service providers',
                palette: p,
                onSeeMore: () => _push(
                  context,
                  const TalentListScreen(
                    title: 'Service providers',
                    initialKind: TalentKind.services,
                    showKindFilter: false,
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: kCategoryRowHeight,
                child: categories.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(color: PixelColors.orange),
                  ),
                  error: (e, _) => TalentErrorState(
                    onRetry: () => ref.invalidate(talentCategoriesProvider),
                  ),
                  data: (rows) => ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: rows.length + 1,
                    separatorBuilder: (_, __) => const SizedBox(width: 16),
                    itemBuilder: (context, i) {
                      // Last card hands off to WER instead of opening a list.
                      if (i == rows.length) {
                        return TalentCategoryCard(
                          label: 'Music, dance & drama',
                          icon: TalentCategoryVisuals.iconFor('mdd'),
                          imageAsset: TalentCategoryVisuals.imageFor('mdd'),
                          onTap: () => _openWer(context),
                        );
                      }
                      final row = rows[i];
                      final slug = row['slug'] as String?;
                      final name = (row['name'] ?? '').toString();
                      return TalentCategoryCard(
                        label: name,
                        icon: TalentCategoryVisuals.iconFor(slug),
                        imageAsset: TalentCategoryVisuals.imageFor(slug),
                        onTap: () => _push(
                          context,
                          TalentListScreen(
                            title: name,
                            categoryId: row['id'] as String?,
                            initialKind: TalentKind.services,
                            showKindFilter: false,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),

            // ── Latest services (every category mixed, newest first)
            SliverToBoxAdapter(
              child: _SectionHeader(
                title: 'Latest service providers',
                palette: p,
                onSeeMore: () => _push(
                  context,
                  const TalentListScreen(
                    title: 'Service providers',
                    initialKind: TalentKind.services,
                    showKindFilter: false,
                  ),
                ),
              ),
            ),
            latestServices.when(
              loading: () => const SliverToBoxAdapter(
                child: SizedBox(
                  height: 120,
                  child: Center(
                    child: CircularProgressIndicator(color: PixelColors.orange),
                  ),
                ),
              ),
              error: (e, _) => SliverToBoxAdapter(
                child: SizedBox(
                  height: 120,
                  child: TalentErrorState(
                    onRetry: () =>
                        ref.invalidate(talentFeedProvider(_latestServicesQuery)),
                  ),
                ),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return const SliverToBoxAdapter(
                    child: SizedBox(
                      height: 120,
                      child: TalentEmptyState(label: 'No services posted yet'),
                    ),
                  );
                }
                final shown = items.take(_latestServicesShown).toList();
                return SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.separated(
                    itemCount: shown.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) =>
                        TalentServiceTile(item: shown[i]),
                  ),
                );
              },
            ),

            // Clears the floating bottom nav.
            const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  SECTION HEADER
// ─────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.palette,
    required this.onSeeMore,
  });

  final String title;
  final TalentPalette palette;
  final VoidCallback onSeeMore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
          ),
          TextButton(
            onPressed: onSeeMore,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('See more'),
          ),
        ],
      ),
    );
  }
}