import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/talent_service.dart';
import '../../widgets/talent/talent_cards.dart';
import '../../widgets/talent/talent_service_tile.dart';
import 'talent_navigation.dart';

// ─────────────────────────────────────────
//  TALENT LIST SCREEN
//  One screen for every drill-down from the Talent tab:
//    - Explore all      (no category, kind: all)
//    - Careers See more (kind: jobs)
//    - Services See more(kind: services)
//    - A category card  (categoryId set)
//  Jobs and services are merged newest-first.
// ─────────────────────────────────────────

class TalentListScreen extends ConsumerStatefulWidget {
  const TalentListScreen({
    super.key,
    required this.title,
    this.categoryId,
    this.initialKind = TalentKind.all,
    this.showKindFilter = true,
  });

  final String title;
  final String? categoryId;
  final TalentKind initialKind;

  /// False for a drill-down that must stay on one kind (a Services
  /// category, Careers), so jobs never show up under services.
  final bool showKindFilter;

  @override
  ConsumerState<TalentListScreen> createState() => _TalentListScreenState();
}

class _TalentListScreenState extends ConsumerState<TalentListScreen> {
  late TalentKind _kind = widget.initialKind;
  late String? _categoryId = widget.categoryId;

  static const _kinds = <TalentKind, String>{
    TalentKind.all: 'All',
    TalentKind.jobs: 'Jobs',
    TalentKind.services: 'Services',
  };

  TalentFeedQuery get _query =>
      TalentFeedQuery(kind: _kind, categoryId: _categoryId);

  Future<void> _refresh() async {
    ref.invalidate(talentFeedProvider(_query));
    try {
      await ref.read(talentFeedProvider(_query).future);
    } catch (e) {
      debugPrint('TalentListScreen refresh failed: $e');
    }
  }

  String get _emptyLabel => switch (_kind) {
        TalentKind.jobs => 'No jobs here yet',
        TalentKind.services => 'No services here yet',
        TalentKind.all => 'Nothing here yet',
      };

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final feed = ref.watch(talentFeedProvider(_query));

    // The category row only appears on screens that aren't already
    // scoped to one category.
    final categories = widget.categoryId == null
        ? ref.watch(talentCategoriesProvider).maybeWhen(
              data: (rows) => rows,
              orElse: () => const <Json>[],
            )
        : const <Json>[];

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        title: Text(
          widget.title,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: Column(
        children: [
          if (widget.showKindFilter)
            _ChipRow(
              chips: [
                for (final entry in _kinds.entries)
                  _FilterChip(
                    label: entry.value,
                    selected: _kind == entry.key,
                    palette: p,
                    onTap: () => setState(() => _kind = entry.key),
                  ),
              ],
            ),
          if (categories.isNotEmpty)
            _ChipRow(
              chips: [
                _FilterChip(
                  label: 'All categories',
                  selected: _categoryId == null,
                  palette: p,
                  onTap: () => setState(() => _categoryId = null),
                ),
                for (final c in categories)
                  _FilterChip(
                    label: (c['name'] ?? '').toString(),
                    selected: _categoryId == c['id'],
                    palette: p,
                    onTap: () =>
                        setState(() => _categoryId = c['id'] as String?),
                  ),
              ],
            ),
          Expanded(
            child: feed.when(
              loading: () => Center(
                child: CircularProgressIndicator(color: p.accent),
              ),
              error: (e, _) => TalentErrorState(
                onRetry: () => ref.invalidate(talentFeedProvider(_query)),
              ),
              data: (items) {
                if (items.isEmpty) return TalentEmptyState(label: _emptyLabel);
                return RefreshIndicator(
                  color: p.accent,
                  onRefresh: _refresh,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: items.length,
                    // Jobs are flat rows with a divider between them;
                    // services stay as tiles with a gap.
                    separatorBuilder: (_, i) =>
                        items[i].isJob && items[i + 1].isJob
                            ? Divider(height: 1, thickness: 1, color: p.border)
                            : const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final item = items[i];
                      return item.isJob
                          ? TalentJobRow(
                              job: item.data,
                              onTap: () => openJobDetail(context, item.data),
                            )
                          : TalentServiceTile(item: item);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  FILTER CHIPS
// ─────────────────────────────────────────

class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.chips});

  final List<Widget> chips;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: chips,
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final TalentPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? palette.accent : palette.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? palette.accent : palette.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? palette.onAccent : palette.textSecond,
          ),
        ),
      ),
    );
  }
}
