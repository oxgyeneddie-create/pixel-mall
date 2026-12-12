// lib/view/education/education_home_screen.dart
//
// Home of Education: opened from the Education banner on the Talent tab and
// from the Education card on the Market tab.
//
//   Education / Find a school     title and search (name, place)
//   All, Nursery ... Vocational   level chips
//   List of schools               best rated first
//
// Each school is an organization service centre. Tapping one opens its
// centre page, where a parent can message it with the Enquire button.
// Applications and fee details are not part of this version.
//
// One query loads the list (see DirectoryService); search and chips filter
// it on the phone.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/directory_models.dart';
import '../../services/directory_service.dart';
import '../../utils/stay_theme.dart';
import '../../widgets/service/directory_widgets.dart';
import '../store_public_page.dart';

class EducationHomeScreen extends ConsumerStatefulWidget {
  const EducationHomeScreen({super.key});

  @override
  ConsumerState<EducationHomeScreen> createState() =>
      _EducationHomeScreenState();
}

class _EducationHomeScreenState extends ConsumerState<EducationHomeScreen> {
  final _search = TextEditingController();
  SchoolLevel? _level;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(schoolsProvider);
    try {
      await ref.read(schoolsProvider.future);
    } catch (_) {
      // The error state below already shows it, with a Retry.
    }
  }

  void _open(DirectoryListing l) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StorePublicPage(storeId: l.storeId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final async = ref.watch(schoolsProvider);

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: p.accent,
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: DirectoryHeader(
                  title: 'Education',
                  subtitle: 'Find a school',
                  searchHint: 'Search by school name or place',
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SliverToBoxAdapter(
                child: DirectoryChipRow(
                  chips: [
                    DirectoryChip(
                      label: 'All',
                      selected: _level == null,
                      onTap: () => setState(() => _level = null),
                    ),
                    for (final l in SchoolLevel.values)
                      DirectoryChip(
                        label: l.label,
                        selected: _level == l,
                        onTap: () => setState(() => _level = l),
                      ),
                  ],
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ...async.when<List<Widget>>(
                loading: () => [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 64),
                      child: Center(
                        child: CircularProgressIndicator(color: p.accent),
                      ),
                    ),
                  ),
                ],
                error: (e, _) => [
                  SliverToBoxAdapter(
                    child: DirectoryMessage(
                      text: e is DirectoryException
                          ? e.message
                          : "Couldn't load schools.",
                      actionLabel: 'Retry',
                      onAction: _refresh,
                    ),
                  ),
                ],
                data: (all) {
                  final shown = DirectoryFilter.schools(
                    all,
                    level: _level,
                    query: _search.text,
                  );
                  if (shown.isEmpty) {
                    return [
                      SliverToBoxAdapter(
                        child: DirectoryMessage(
                          text: all.isEmpty
                              ? 'No schools yet. Run a school? Open an '
                                  'Education centre from your Profile.'
                              : 'No schools match. Try another level or '
                                  'search.',
                        ),
                      ),
                    ];
                  }
                  return [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                      sliver: SliverList.separated(
                        itemCount: shown.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 14),
                        itemBuilder: (context, i) {
                          final l = shown[i];
                          return DirectoryCard(
                            listing: l,
                            fallbackIcon: Icons.school_outlined,
                            tags: [
                              for (final lv in l.education.ordered) lv.label,
                            ],
                            onTap: () => _open(l),
                          );
                        },
                      ),
                    ),
                  ];
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
