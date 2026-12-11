import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/talent_apply_service.dart';
import '../../services/talent_service.dart';
import 'talent_cards.dart' show TalentPalette;

// ─────────────────────────────────────────
//  APPLY BUTTON
//  One widget for the job card, the careers row and the job detail screen.
//    - your own job      → nothing
//    - already applied   → disabled "Applied"
//    - signed out        → asks you to sign in
//    - no profile yet    → asks you to set up "Open to work" first
//    - otherwise         → note sheet, then submits (the profile is the
//                          application; no CV is needed)
// ─────────────────────────────────────────

class TalentApplyButton extends ConsumerWidget {
  const TalentApplyButton({super.key, required this.job, this.large = false});

  final Json job;

  /// Taller button without the top gap, for the detail screen's bottom bar.
  final bool large;

  Future<void> _apply(
    BuildContext context,
    WidgetRef ref,
    TalentViewer? viewer,
  ) async {
    final messenger = ScaffoldMessenger.of(context);

    void notify(String message) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }

    if (viewer == null) {
      notify('Sign in from the Profile tab to apply.');
      return;
    }

    if (!viewer.hasProfile) {
      notify(
        'Set up "Open to work" first: Profile, then Careers. '
        'That profile is your application.',
      );
      return;
    }

    final letter = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ApplySheet(
        jobTitle: (job['title'] ?? '').toString(),
        hasCv: viewer.hasCv,
      ),
    );
    if (letter == null) return; // dismissed

    final outcome = await submitApplication(
      jobId: job['id'] as String,
      viewer: viewer,
      coverLetter: letter.isEmpty ? null : letter,
    );

    switch (outcome) {
      case ApplyOutcome.applied:
        ref.invalidate(appliedJobIdsProvider);
        notify('Application sent.');
      case ApplyOutcome.alreadyApplied:
        ref.invalidate(appliedJobIdsProvider);
        notify("You've already applied to this job.");
      case ApplyOutcome.failed:
        notify("Couldn't send your application. Try again.");
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewerAsync = ref.watch(talentViewerProvider);
    final appliedAsync = ref.watch(appliedJobIdsProvider);

    final viewer = viewerAsync.valueOrNull;
    final posterId = (job['poster'] as Map<String, dynamic>?)?['id'];
    if (viewer != null && viewer.id == posterId) return const SizedBox.shrink();

    final applied = appliedAsync.valueOrNull?.contains(job['id']) ?? false;
    final loading = viewerAsync.isLoading || appliedAsync.isLoading;

    final palette = TalentPalette.of(context);
    final height = large ? 48.0 : 38.0;
    final button = applied
        ? OutlinedButton.icon(
            onPressed: null,
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Applied'),
            style: OutlinedButton.styleFrom(
              minimumSize: Size.fromHeight(height),
            ),
          )
        : FilledButton(
            onPressed: loading ? null : () => _apply(context, ref, viewer),
            style: FilledButton.styleFrom(
              backgroundColor: palette.accent,
              foregroundColor: palette.onAccent,
              minimumSize: Size.fromHeight(height),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('Apply'),
          );

    return Padding(
      padding: EdgeInsets.only(top: large ? 0 : 10),
      child: button,
    );
  }
}

class _ApplySheet extends StatefulWidget {
  const _ApplySheet({required this.jobTitle, required this.hasCv});

  final String jobTitle;
  final bool hasCv;

  @override
  State<_ApplySheet> createState() => _ApplySheetState();
}

class _ApplySheetState extends State<_ApplySheet> {
  final _letter = TextEditingController();

  @override
  void dispose() {
    _letter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = TalentPalette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Apply for ${widget.jobTitle}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            widget.hasCv
                ? 'Your Open to work profile and your CV are sent to the '
                    'employer.'
                : 'Your Open to work profile is sent to the employer. '
                    'No CV needed.',
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _letter,
            maxLines: 5,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Add a short note (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(_letter.text.trim()),
              style: FilledButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: palette.onAccent,
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('Send application'),
            ),
          ),
        ],
      ),
    );
  }
}
