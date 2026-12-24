enum ApplicationStatus { pending, viewed, accepted, rejected }

class ApplicationModel {
  final String id;
  final String userId;
  final String jobId;
  final String jobTitle;
  final String companyName;
  final String? companyLogoUrl;
  final ApplicationStatus status;
  final DateTime appliedAt;
  final DateTime? respondedAt;

  const ApplicationModel({
    required this.id,
    required this.userId,
    required this.jobId,
    required this.jobTitle,
    required this.companyName,
    this.companyLogoUrl,
    required this.status,
    required this.appliedAt,
    this.respondedAt,
  });

  factory ApplicationModel.fromSupabaseMap(Map<String, dynamic> map) {
    final job = map['jobs'] as Map<String, dynamic>? ?? {};
    final poster = job['users'] as Map<String, dynamic>? ?? {};

    ApplicationStatus status;
    switch (map['status'] as String? ?? 'pending') {
      case 'reviewing':
      case 'shortlisted':
        status = ApplicationStatus.viewed;
        break;
      case 'hired':
        status = ApplicationStatus.accepted;
        break;
      case 'rejected':
        status = ApplicationStatus.rejected;
        break;
      default:
        status = ApplicationStatus.pending;
    }

    return ApplicationModel(
      id: map['id'] as String,
      userId: map['applicant_id'] as String? ?? '',
      jobId: job['id'] as String? ?? '',
      jobTitle: job['title'] as String? ?? 'Unknown Job',
      companyName: poster['display_name'] as String? ?? 'Unknown Company',
      companyLogoUrl: poster['avatar_url'] as String?,
      status: status,
      appliedAt: DateTime.parse(map['created_at'] as String),
      respondedAt: map['viewed_at'] != null
          ? DateTime.parse(map['viewed_at'] as String)
          : null,
    );
  }

  // Fallback mock data for development
  static Future<List<ApplicationModel>> fetchByUserId(String userId) async {
    await Future.delayed(const Duration(milliseconds: 500));
    return [
      ApplicationModel(
        id: 'app_001',
        userId: userId,
        jobId: 'job_101',
        jobTitle: 'Graphic Designer',
        companyName: 'Kampala Creative Co.',
        status: ApplicationStatus.viewed,
        appliedAt: DateTime.now().subtract(const Duration(days: 2)),
      ),
      ApplicationModel(
        id: 'app_002',
        userId: userId,
        jobId: 'job_102',
        jobTitle: 'Social Media Manager',
        companyName: 'Pixel Agency UG',
        status: ApplicationStatus.pending,
        appliedAt: DateTime.now().subtract(const Duration(days: 5)),
      ),
      ApplicationModel(
        id: 'app_003',
        userId: userId,
        jobId: 'job_103',
        jobTitle: 'Product Photographer',
        companyName: 'Studio Nairobi',
        status: ApplicationStatus.accepted,
        appliedAt: DateTime.now().subtract(const Duration(days: 10)),
        respondedAt: DateTime.now().subtract(const Duration(days: 7)),
      ),
    ];
  }

  String get statusLabel {
    switch (status) {
      case ApplicationStatus.pending:
        return 'Pending';
      case ApplicationStatus.viewed:
        return 'Viewed';
      case ApplicationStatus.accepted:
        return 'Accepted';
      case ApplicationStatus.rejected:
        return 'Rejected';
    }
  }
}
