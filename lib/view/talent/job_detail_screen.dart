import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../services/talent_service.dart';
import '../../widgets/talent/talent_apply_button.dart';
import '../../widgets/talent/talent_cards.dart';

// ─────────────────────────────────────────
//  JOB DETAIL
//  Opens instantly from the card's data (title, pay, tags), then loads
//  the description and requirements, which the list queries leave out.
// ─────────────────────────────────────────

class JobDetailScreen extends ConsumerWidget {
  const JobDetailScreen({super.key, required this.job});

  /// The card's row. Used for the header while the full job loads.
  final Json job;

  String _salary(Json j) {
    final min = j['budget_min'] as num?;
    final max = j['budget_max'] as num?;
    final currency = j['currency'] ?? 'UGX';
    if (min == null && max == null) return 'Negotiable';
    if (min == null) return 'Up to $currency ${compactAmount(max!)}';
    if (max == null) return '$currency ${compactAmount(min)}+';
    return '$currency ${compactAmount(min)}–${compactAmount(max)}';
  }

  String _label(String raw) {
    final s = raw.replaceAll('_', ' ').trim();
    return s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = TalentPalette.of(context);
    final detail = ref.watch(jobDetailProvider(job['id'] as String));

    // Full row once loaded, the card's row until then.
    final j = detail.valueOrNull ?? job;
    final poster = j['poster'] as Map<String, dynamic>?;
    final posterName =
        (poster?['display_name'] ?? poster?['username'] ?? 'Unknown')
            .toString();
    final avatar = poster?['avatar_url'] as String?;
    final category = (j['category'] as Map<String, dynamic>?)?['name'];
    final isRemote = j['is_remote'] == true;
    final jobType = j['job_type']?.toString();
    final location =
        isRemote ? 'Remote' : (j['location']?.toString() ?? 'Location not set');
    final description = (j['description'] ?? '').toString().trim();
    final requirements = (j['requirements'] ?? '').toString().trim();
    final applicants = (j['application_count'] as num?)?.toInt() ?? 0;

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        title: const Text(
          'Job details',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            (j['title'] ?? '').toString(),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: p.border,
                backgroundImage: (avatar != null && avatar.isNotEmpty)
                    ? NetworkImage(avatar)
                    : null,
                child: (avatar != null && avatar.isNotEmpty)
                    ? null
                    : Icon(Icons.person, color: p.textSecond),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      posterName,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
                    Text(
                      'Posted ${timeAgo(j['created_at'])}',
                      style: TextStyle(fontSize: 12, color: p.textSecond),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            _salary(j),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: PixelColors.orange,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (jobType != null && jobType.isNotEmpty)
                _Pill(_label(jobType), p),
              _Pill(isRemote ? 'Remote' : 'On-site', p),
              if (category != null) _Pill(category.toString(), p),
            ],
          ),
          const SizedBox(height: 16),
          _InfoRow(
            icon: Icons.location_on_outlined,
            text: location,
            palette: p,
          ),
          const SizedBox(height: 8),
          _InfoRow(
            icon: Icons.people_outline,
            text: applicants == 1 ? '1 applicant' : '$applicants applicants',
            palette: p,
          ),
          const SizedBox(height: 24),
          if (detail.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: CircularProgressIndicator(color: PixelColors.orange),
              ),
            )
          else if (detail.hasError)
            TalentErrorState(
              onRetry: () => ref.invalidate(jobDetailProvider(job['id'] as String)),
            )
          else ...[
            _Section(
              title: 'About the role',
              body: description.isEmpty ? 'No description provided.' : description,
              palette: p,
            ),
            if (requirements.isNotEmpty) ...[
              const SizedBox(height: 20),
              _Section(
                title: 'Requirements',
                body: requirements,
                palette: p,
              ),
            ],
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(
            color: p.background,
            border: Border(top: BorderSide(color: p.border)),
          ),
          child: TalentApplyButton(job: j, large: true),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.palette);

  final String label;
  final TalentPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: PixelColors.orange.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: PixelColors.orange,
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.text,
    required this.palette,
  });

  final IconData icon;
  final String text;
  final TalentPalette palette;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: palette.textSecond),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 14, color: palette.textSecond),
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.body,
    required this.palette,
  });

  final String title;
  final String body;
  final TalentPalette palette;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          body,
          style: TextStyle(
            fontSize: 15,
            height: 1.5,
            color: palette.textPrimary,
          ),
        ),
      ],
    );
  }
}
