import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/theme/app_theme.dart';

// ─────────────────────────────────────────
//  SUPABASE CLIENT
// ─────────────────────────────────────────
final supabase = Supabase.instance.client;

// ─────────────────────────────────────────
//  PROVIDERS
// ─────────────────────────────────────────

// Jobs provider
final jobsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final response = await supabase
      .from('jobs')
      .select('''
        id, title, location, is_remote, job_type,
        budget_min, budget_max, currency,
        status, application_count, created_at,
        poster:users!poster_id (
          id, display_name, username, avatar_url
        ),
        category:categories!category_id (
          id, name
        )
      ''')
      .eq('status', 'open')
      .order('created_at', ascending: false)
      .limit(20);

  return List<Map<String, dynamic>>.from(response);
});

// Services provider
final servicesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final response = await supabase
      .from('services')
      .select('''
        id, title, description, price, price_type,
        currency, location, is_remote, images,
        rating, review_count, created_at,
        provider:users!provider_id (
          id, display_name, username, avatar_url
        ),
        category:categories!category_id (
          id, name
        )
      ''')
      .eq('is_active', true)
      .order('created_at', ascending: false)
      .limit(20);

  return List<Map<String, dynamic>>.from(response);
});

// ─────────────────────────────────────────
//  TALENT VIEW
// ─────────────────────────────────────────

class TalentView extends ConsumerStatefulWidget {
  const TalentView({super.key});

  @override
  ConsumerState<TalentView> createState() => _TalentViewState();
}

class _TalentViewState extends ConsumerState<TalentView> {
  int _selectedFilter = 0;
  final List<String> _filters = ['All', 'Jobs', 'Services'];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final jobsAsync = ref.watch(jobsProvider);
    final servicesAsync = ref.watch(servicesProvider);

    return Scaffold(
      backgroundColor: isDark
          ? PixelColors.darkBackground
          : PixelColors.lightBackground,
      body: CustomScrollView(
        slivers: [
          // ── App Bar
          SliverAppBar(
            floating: true,
            snap: true,
            backgroundColor: isDark
                ? PixelColors.darkBackground
                : PixelColors.lightBackground,
            elevation: 0,
            scrolledUnderElevation: 0,
            titleSpacing: 16,
            title: Text(
              'Talent',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: isDark
                    ? PixelColors.darkTextPrimary
                    : PixelColors.lightTextPrimary,
                letterSpacing: -0.5,
              ),
            ),
            actions: [
              IconButton(
                icon: Icon(
                  Icons.search,
                  color: isDark
                      ? PixelColors.darkTextPrimary
                      : PixelColors.lightTextPrimary,
                ),
                onPressed: () {},
              ),
              const SizedBox(width: 4),
            ],
          ),

          // ── Filter Chips
          SliverToBoxAdapter(
            child: SizedBox(
              height: 48,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _filters.length,
                itemBuilder: (context, i) {
                  final isActive = _selectedFilter == i;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedFilter = i),
                    child: Container(
                      margin: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: isActive
                            ? PixelColors.orange
                            : (isDark
                                ? PixelColors.darkSurface
                                : PixelColors.lightSurface),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isActive
                              ? PixelColors.orange
                              : (isDark
                                  ? PixelColors.darkBorder
                                  : PixelColors.lightBorder),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        _filters[i],
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              isActive ? FontWeight.w600 : FontWeight.w400,
                          color: isActive
                              ? Colors.white
                              : (isDark
                                  ? PixelColors.darkTextSecond
                                  : PixelColors.lightTextSecond),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // ── Content
          if (_selectedFilter == 0 || _selectedFilter == 1)
            _buildJobsSection(jobsAsync, isDark),

          if (_selectedFilter == 0 || _selectedFilter == 2)
            _buildServicesSection(servicesAsync, isDark),

          const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
        ],
      ),
    );
  }

  // ── Jobs Section
  Widget _buildJobsSection(
    AsyncValue<List<Map<String, dynamic>>> jobsAsync,
    bool isDark,
  ) {
    return jobsAsync.when(
      loading: () => const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator(color: PixelColors.orange)),
        ),
      ),
      error: (e, _) => SliverToBoxAdapter(
        child: _ErrorState(message: e.toString(), isDark: isDark),
      ),
      data: (jobs) {
        if (jobs.isEmpty) {
          return SliverToBoxAdapter(
            child: _EmptyState(
              label: 'No jobs posted yet',
              isDark: isDark,
            ),
          );
        }
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, i) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _JobCard(job: jobs[i], isDark: isDark),
              ),
              childCount: jobs.length,
            ),
          ),
        );
      },
    );
  }

  // ── Services Section
  Widget _buildServicesSection(
    AsyncValue<List<Map<String, dynamic>>> servicesAsync,
    bool isDark,
  ) {
    return servicesAsync.when(
      loading: () => const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator(color: PixelColors.orange)),
        ),
      ),
      error: (e, _) => SliverToBoxAdapter(
        child: _ErrorState(message: e.toString(), isDark: isDark),
      ),
      data: (services) {
        if (services.isEmpty) {
          return SliverToBoxAdapter(
            child: _EmptyState(
              label: 'No services listed yet',
              isDark: isDark,
            ),
          );
        }
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, i) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _ServiceCard(service: services[i], isDark: isDark),
              ),
              childCount: services.length,
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────
//  JOB CARD
// ─────────────────────────────────────────

class _JobCard extends StatelessWidget {
  final Map<String, dynamic> job;
  final bool isDark;

  const _JobCard({required this.job, required this.isDark});

  String get _salary {
    final min = job['budget_min'];
    final max = job['budget_max'];
    final currency = job['currency'] ?? 'UGX';
    if (min == null && max == null) return 'Negotiable';
    if (max == null) return '$currency ${_fmt(min)}+';
    return '$currency ${_fmt(min)}–${_fmt(max)}';
  }

  String _fmt(dynamic val) {
    if (val == null) return '0';
    final n = (val as num).toInt();
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(0)}K';
    return n.toString();
  }

  String get _timeAgo {
    final created = DateTime.tryParse(job['created_at'] ?? '');
    if (created == null) return '';
    final diff = DateTime.now().difference(created);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  List<String> get _tags {
    final type = job['job_type'] ?? 'full_time';
    final remote = job['is_remote'] == true;
    return [
      type.toString().replaceAll('_', ' ').toUpperCase(),
      remote ? 'Remote' : 'On-site',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final poster = job['poster'] as Map<String, dynamic>?;
    final avatarUrl = poster?['avatar_url'] as String?;
    final posterName = poster?['display_name'] ?? poster?['username'] ?? 'Unknown';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? PixelColors.darkSurface : PixelColors.lightSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundImage:
                    avatarUrl != null ? NetworkImage(avatarUrl) : null,
                backgroundColor:
                    isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
                child: avatarUrl == null
                    ? Icon(Icons.person,
                        color: isDark
                            ? PixelColors.darkTextSecond
                            : PixelColors.lightTextSecond)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job['title'] ?? '',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? PixelColors.darkTextPrimary
                            : PixelColors.lightTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.business_outlined,
                            size: 12,
                            color: isDark
                                ? PixelColors.darkTextSecond
                                : PixelColors.lightTextSecond),
                        const SizedBox(width: 4),
                        Text(
                          posterName,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? PixelColors.darkTextSecond
                                : PixelColors.lightTextSecond,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.location_on_outlined,
                            size: 12,
                            color: isDark
                                ? PixelColors.darkTextSecond
                                : PixelColors.lightTextSecond),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            job['is_remote'] == true
                                ? 'Remote'
                                : (job['location'] ?? 'Uganda'),
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? PixelColors.darkTextSecond
                                  : PixelColors.lightTextSecond,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Text(
                _salary,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: PixelColors.orange,
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Tags
          Wrap(
            spacing: 6,
            children: _tags.map((tag) {
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: PixelColors.orange.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  tag,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: PixelColors.orange,
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 12),

          // Bottom row
          Row(
            children: [
              Icon(Icons.access_time,
                  size: 12,
                  color: isDark
                      ? PixelColors.darkTextSecond
                      : PixelColors.lightTextSecond),
              const SizedBox(width: 4),
              Text(
                _timeAgo,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark
                      ? PixelColors.darkTextSecond
                      : PixelColors.lightTextSecond,
                ),
              ),
              const Spacer(),
              _MessageButton(isDark: isDark),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  SERVICE CARD
// ─────────────────────────────────────────

class _ServiceCard extends StatelessWidget {
  final Map<String, dynamic> service;
  final bool isDark;

  const _ServiceCard({required this.service, required this.isDark});

  String get _price {
    final price = service['price'];
    final type = service['price_type'] ?? 'fixed';
    final currency = service['currency'] ?? 'UGX';
    if (price == null) return 'Negotiable';
    final suffix = type == 'hourly'
        ? '/hr'
        : type == 'daily'
            ? '/day'
            : '';
    return 'From $currency ${(price as num).toStringAsFixed(0)}$suffix';
  }

  String get _timeAgo {
    final created = DateTime.tryParse(service['created_at'] ?? '');
    if (created == null) return '';
    final diff = DateTime.now().difference(created);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final provider = service['provider'] as Map<String, dynamic>?;
    final avatarUrl = provider?['avatar_url'] as String?;
    final providerName =
        provider?['display_name'] ?? provider?['username'] ?? 'Unknown';
    final rating = (service['rating'] as num?)?.toDouble() ?? 0.0;
    final reviewCount = service['review_count'] ?? 0;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? PixelColors.darkSurface : PixelColors.lightSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundImage:
                    avatarUrl != null ? NetworkImage(avatarUrl) : null,
                backgroundColor:
                    isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
                child: avatarUrl == null
                    ? Icon(Icons.person,
                        color: isDark
                            ? PixelColors.darkTextSecond
                            : PixelColors.lightTextSecond)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      service['title'] ?? '',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? PixelColors.darkTextPrimary
                            : PixelColors.lightTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      providerName,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? PixelColors.darkTextSecond
                            : PixelColors.lightTextSecond,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                _price,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: PixelColors.orange,
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Rating
          Row(
            children: [
              ...List.generate(5, (i) {
                return Icon(
                  i < rating.floor()
                      ? Icons.star
                      : (i < rating ? Icons.star_half : Icons.star_border),
                  size: 14,
                  color: PixelColors.orange,
                );
              }),
              const SizedBox(width: 6),
              Text(
                reviewCount > 0
                    ? '${rating.toStringAsFixed(1)} ($reviewCount reviews)'
                    : 'No reviews yet',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark
                      ? PixelColors.darkTextSecond
                      : PixelColors.lightTextSecond,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Bottom row
          Row(
            children: [
              Icon(Icons.access_time,
                  size: 12,
                  color: isDark
                      ? PixelColors.darkTextSecond
                      : PixelColors.lightTextSecond),
              const SizedBox(width: 4),
              Text(
                _timeAgo,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark
                      ? PixelColors.darkTextSecond
                      : PixelColors.lightTextSecond,
                ),
              ),
              const Spacer(),
              // WhatsApp
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: PixelColors.success.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: PixelColors.success.withOpacity(0.4),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.chat, size: 13, color: PixelColors.success),
                    SizedBox(width: 4),
                    Text(
                      'WhatsApp',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: PixelColors.success,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _MessageButton(isDark: isDark),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  MESSAGE BUTTON
// ─────────────────────────────────────────

class _MessageButton extends StatelessWidget {
  final bool isDark;

  const _MessageButton({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: PixelColors.orange,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: const [
          Icon(Icons.message_outlined, size: 13, color: Colors.white),
          SizedBox(width: 4),
          Text(
            'Message',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  EMPTY STATE
// ─────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final String label;
  final bool isDark;

  const _EmptyState({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Center(
        child: Column(
          children: [
            Icon(Icons.work_off_outlined,
                size: 48,
                color: isDark
                    ? PixelColors.darkTextSecond
                    : PixelColors.lightTextSecond),
            const SizedBox(height: 12),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: isDark
                    ? PixelColors.darkTextSecond
                    : PixelColors.lightTextSecond,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  ERROR STATE
// ─────────────────────────────────────────

class _ErrorState extends StatelessWidget {
  final String message;
  final bool isDark;

  const _ErrorState({required this.message, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Text(
          'Failed to load: $message',
          style: const TextStyle(color: PixelColors.error, fontSize: 13),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}