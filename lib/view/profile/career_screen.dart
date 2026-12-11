// lib/view/profile/career_screen.dart
//
// "Careers" row on the Profile tab opens this screen:
//   Hiring        - post a job, your jobs with status and applicant count,
//                   pause / close / mark as filled / reopen
//   Open for work - your talent profile (shown under "People open to work"
//                   on the Talent tab) and your CV
//
// Anyone can post - no store needed.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/user_model.dart';
import '../../services/database_service.dart';
import '../../services/talent_posting_service.dart';
import '../../services/talent_profile_service.dart';
import '../../services/talent_service.dart' show careersProvider;
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import '../../widgets/profile/talent_form_widgets.dart';
import '../../widgets/profile/talent_profile_widgets.dart';
import 'cv_upload_screen.dart';
import 'post_job_screen.dart';
import 'talent_profile_screen.dart';

class CareerScreen extends StatefulWidget {
  const CareerScreen({super.key, required this.userId, required this.user});

  /// users.id of the signed-in user.
  final String userId;

  /// The signed-in user, for the CV state.
  final UserModel user;

  @override
  State<CareerScreen> createState() => _CareerScreenState();
}

class _CareerScreenState extends State<CareerScreen> {
  late UserModel _user = widget.user;
  List<Map<String, dynamic>> _jobs = [];

  /// The person's own open-to-work profile; null until they set one up (or
  /// if it could not be read, which never blocks the rest of the screen).
  Map<String, dynamic>? _profile;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final rows = await DatabaseService.instance.fetchMyPostedJobs(
        widget.userId,
      );
      Map<String, dynamic>? profile;
      try {
        profile = await TalentProfileService.instance.fetchMine(widget.userId);
      } on TalentProfileException catch (e) {
        debugPrint('CareerScreen: talent profile unavailable: $e');
      }
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _jobs = List<Map<String, dynamic>>.from(rows);
        _loading = false;
        _failed = false;
      });
    } catch (e, st) {
      debugPrint('CareerScreen: loading jobs failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _openPost() async {
    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => PostJobScreen(userId: widget.userId)),
    );
    if (posted == true) _load();
  }

  Future<void> _openProfile() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => TalentProfileScreen(
          userId: widget.userId,
          defaultCity: _user.city,
        ),
      ),
    );
    if (saved == true) _load(showSpinner: false);
  }

  Widget _profileRow() {
    final profile = _profile;
    final has = profile != null;
    final visible = profile != null && profile['open_to_work'] != false;
    final status = !has
        ? 'Not set up'
        : visible
            ? 'Visible on the Talent tab'
            : 'Hidden';

    return InkWell(
      onTap: _openProfile,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: PMSpacing.md,
          vertical: 14,
        ),
        child: Row(
          children: [
            const Icon(
              Icons.badge_outlined,
              size: 22,
              color: PMColors.textSecondary,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Open to work', style: PMTextStyles.bodyMedium),
                  const SizedBox(height: 2),
                  Text(
                    profile == null
                        ? status
                        : '${profile['profession']} · $status',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PMTextStyles.caption.copyWith(
                      color: visible
                          ? PMColors.success
                          : PMColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              has ? 'Edit' : 'Set up',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: PMColors.primary,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: PMColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCv() async {
    final updated = await Navigator.push<UserModel>(
      context,
      MaterialPageRoute(builder: (_) => CvUploadScreen(user: _user)),
    );
    if (updated != null && mounted) setState(() => _user = updated);
  }

  Widget _cvRow() {
    final has = _user.hasCv;
    final updatedAt = _user.cvUpdatedAt;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final status = !has
        ? 'Not uploaded'
        : updatedAt == null
            ? 'Uploaded'
            : 'Uploaded · ${months[updatedAt.month - 1]} ${updatedAt.day}, ${updatedAt.year}';

    return InkWell(
      onTap: _openCv,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: PMSpacing.md,
          vertical: 14,
        ),
        child: Row(
          children: [
            const Icon(
              Icons.description_outlined,
              size: 22,
              color: PMColors.textSecondary,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('My CV', style: PMTextStyles.bodyMedium),
                  const SizedBox(height: 2),
                  Text(
                    status,
                    style: PMTextStyles.caption.copyWith(
                      color: has ? PMColors.success : PMColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              has ? 'Update' : 'Upload',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: PMColors.primary,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: PMColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changeStatus(Map<String, dynamic> job, String status) async {
    try {
      await TalentPostingService.instance.setJobStatus(
        jobId: job['id'] as String,
        status: status,
      );
      if (!mounted) return;
      // Only open jobs appear on the Talent tab, so refresh its cached row.
      ProviderScope.containerOf(context, listen: false)
          .invalidate(careersProvider);
      await _load(showSpinner: false);
    } on TalentPostingException catch (e) {
      if (!mounted) return;
      showTalentSnack(context, e.message, isError: true);
    }
  }

  static String _statusLabel(String status) => switch (status) {
        JobStatus.open => 'Open',
        JobStatus.paused => 'Paused',
        JobStatus.closed => 'Closed',
        JobStatus.filled => 'Filled',
        _ => status,
      };

  static Color _statusColor(String status) => switch (status) {
        JobStatus.open => PMColors.success,
        JobStatus.paused => PMColors.warning,
        JobStatus.filled => PMColors.info,
        _ => PMColors.textSecondary,
      };

  static List<TalentListingAction> _actionsFor(String status) =>
      status == JobStatus.open
          ? const [
              TalentListingAction(JobStatus.paused, 'Pause'),
              TalentListingAction(JobStatus.closed, 'Close'),
              TalentListingAction(JobStatus.filled, 'Mark as filled'),
            ]
          : const [TalentListingAction(JobStatus.open, 'Reopen')];

  Widget _tile(Map<String, dynamic> job) {
    final status = (job['status'] ?? JobStatus.open).toString();
    final type = kJobTypes[job['job_type']] ?? '';
    final where = job['is_remote'] == true
        ? 'Remote'
        : (job['location']?.toString() ?? 'No location');
    final applicants = (job['application_count'] as num?)?.toInt() ?? 0;
    final views = (job['view_count'] as num?)?.toInt() ?? 0;
    final noun = applicants == 1 ? 'applicant' : 'applicants';

    return TalentListingTile(
      title: (job['title'] ?? '').toString(),
      subtitle: [type, where].where((s) => s.isNotEmpty).join(' · '),
      stats: '$applicants $noun · $views views',
      statusLabel: _statusLabel(status),
      statusColor: _statusColor(status),
      actions: _actionsFor(status),
      onAction: (value) => _changeStatus(job, value),
    );
  }

  List<Widget> _content() {
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.all(PMSpacing.xl),
          child: Center(
            child: CircularProgressIndicator(color: PMColors.orange),
          ),
        ),
      ];
    }
    if (_failed) {
      return [
        Padding(
          padding: const EdgeInsets.all(PMSpacing.lg),
          child: Column(
            children: [
              Text(
                "Couldn't load your jobs.",
                style: PMTextStyles.bodyRegular.copyWith(
                  color: PMColors.textSecondary,
                ),
              ),
              const SizedBox(height: PMSpacing.md),
              PMOrangeButton(label: 'Try Again', onTap: () => _load()),
            ],
          ),
        ),
      ];
    }
    if (_jobs.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(PMSpacing.lg),
          child: Text(
            "You haven't posted any jobs yet.",
            textAlign: TextAlign.center,
            style: PMTextStyles.bodyRegular.copyWith(
              color: PMColors.textSecondary,
            ),
          ),
        ),
      ];
    }
    return [for (final job in _jobs) _tile(job)];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        title: const Text('Careers', style: PMTextStyles.headline2),
        backgroundColor: PMColors.background,
        foregroundColor: PMColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: RefreshIndicator(
        color: PMColors.primary,
        onRefresh: () => _load(showSpinner: false),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: PMSpacing.xl),
          children: [
            const PMSectionHeader(title: 'Hiring'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: PMSpacing.md),
              child: PMOrangeButton(
                label: 'Post a job',
                width: double.infinity,
                onTap: _openPost,
              ),
            ),
            const PMSectionHeader(title: 'Your jobs'),
            ..._content(),
            const PMSectionHeader(title: 'Open for work'),
            _profileRow(),
            _cvRow(),
          ],
        ),
      ),
    );
  }
}