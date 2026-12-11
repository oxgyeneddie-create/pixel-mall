// lib/view/talent/people_list_screen.dart
//
// "See more" under "People open to work": the full list, newest first,
// as flat rows with dividers.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/talent_service.dart';
import '../../widgets/talent/talent_cards.dart';
import 'talent_navigation.dart';

class PeopleListScreen extends ConsumerWidget {
  const PeopleListScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(openToWorkFeedProvider);
    try {
      await ref.read(openToWorkFeedProvider.future);
    } catch (e) {
      debugPrint('PeopleListScreen refresh failed: $e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = TalentPalette.of(context);
    final people = ref.watch(openToWorkFeedProvider);

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        title: const Text(
          'People open to work',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: people.when(
        loading: () => Center(
          child: CircularProgressIndicator(color: p.accent),
        ),
        error: (e, _) => TalentErrorState(
          onRetry: () => ref.invalidate(openToWorkFeedProvider),
        ),
        data: (rows) {
          if (rows.isEmpty) {
            return const TalentEmptyState(label: 'Nobody is open to work yet');
          }
          return RefreshIndicator(
            color: p.accent,
            onRefresh: () => _refresh(ref),
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: rows.length,
              separatorBuilder: (_, __) =>
                  Divider(height: 1, thickness: 1, color: p.border),
              itemBuilder: (context, i) => TalentPersonRow(
                profile: rows[i],
                onTap: () => openPersonDetail(context, rows[i]),
              ),
            ),
          );
        },
      ),
    );
  }
}
