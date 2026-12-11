// lib/view/profile/job_applicants_screen.dart
//
// The people who applied to one of your jobs. Each row opens that person's
// Open to work profile with their contact details and the note they sent.
// Employers see this only for their own jobs (enforced by RLS).

import 'package:flutter/material.dart';

import '../../services/talent_applicants_service.dart';
import '../../widgets/talent/talent_cards.dart';
import '../talent/person_detail_screen.dart';

class JobApplicantsScreen extends StatefulWidget {
  const JobApplicantsScreen({
    super.key,
    required this.jobId,
    required this.jobTitle,
  });

  final String jobId;
  final String jobTitle;

  @override
  State<JobApplicantsScreen> createState() => _JobApplicantsScreenState();
}

class _JobApplicantsScreenState extends State<JobApplicantsScreen> {
  late Future<List<Applicant>> _future = fetchApplicants(widget.jobId);

  void _reload() => setState(() => _future = fetchApplicants(widget.jobId));

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        title: Text(
          widget.jobTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: FutureBuilder<List<Applicant>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return Center(child: CircularProgressIndicator(color: p.accent));
          }
          if (snapshot.hasError) {
            return TalentErrorState(onRetry: _reload);
          }
          final applicants = snapshot.data ?? const <Applicant>[];
          if (applicants.isEmpty) {
            return const TalentEmptyState(label: 'No applicants yet');
          }
          return RefreshIndicator(
            color: p.accent,
            onRefresh: () async {
              _reload();
              await _future.catchError((_) => <Applicant>[]);
            },
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: applicants.length + 1,
              separatorBuilder: (_, __) =>
                  Divider(height: 1, thickness: 1, color: p.border),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 12),
                    child: Text(
                      applicants.length == 1
                          ? '1 applicant'
                          : '${applicants.length} applicants',
                      style: TextStyle(fontSize: 13, color: p.textSecond),
                    ),
                  );
                }
                final a = applicants[i - 1];
                final profile = a.profile;
                if (profile == null) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'Applicant without a profile',
                      style: TextStyle(color: p.textSecond),
                    ),
                  );
                }
                return TalentPersonRow(
                  profile: profile,
                  trailingText: timeAgo(a.appliedAt.toIso8601String()),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PersonDetailScreen(
                        profile: profile,
                        contact: a.contact,
                        note: a.note,
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
