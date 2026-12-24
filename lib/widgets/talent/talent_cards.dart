import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../services/talent_apply_service.dart';
import '../../services/talent_service.dart';
import 'talent_apply_button.dart';

// ─────────────────────────────────────────
//  PALETTE
//  Resolves PixelColors tokens for the current brightness once,
//  so widgets don't repeat isDark ternaries.
// ─────────────────────────────────────────

class TalentPalette {
  const TalentPalette._({
    required this.background,
    required this.surface,
    required this.border,
    required this.textPrimary,
    required this.textSecond,
    required this.accent,
    required this.onAccent,
    required this.openBg,
    required this.openFg,
  });

  factory TalentPalette.of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? _dark : _light;
  }

  static const _light = TalentPalette._(
    background: PixelColors.lightBackground,
    surface: PixelColors.lightSurface,
    border: PixelColors.lightBorder,
    textPrimary: PixelColors.lightTextPrimary,
    textSecond: PixelColors.lightTextSecond,
    accent: Color(0xFF6B4226), // Walnut
    onAccent: Color(0xFFFFFFFF),
    openBg: Color(0xFFDCEFD9),
    openFg: Color(0xFF1E5B2A),
  );

  static const _dark = TalentPalette._(
    background: PixelColors.darkBackground,
    surface: PixelColors.darkSurface,
    border: PixelColors.darkBorder,
    textPrimary: PixelColors.darkTextPrimary,
    textSecond: PixelColors.darkTextSecond,
    accent: Color(0xFFD9B38C), // Tan: Walnut is too dark on a dark page
    onAccent: Color(0xFF241812),
    openBg: Color(0xFF1F3A24),
    openFg: Color(0xFF9AD6A1),
  );

  final Color background;
  final Color surface;
  final Color border;
  final Color textPrimary;
  final Color textSecond;

  /// Brand colour for buttons, salaries, tags and icons.
  final Color accent;
  final Color onAccent;

  /// The green "Open to work" label (kept apart from the brown brand colour
  /// so people never read like jobs).
  final Color openBg;
  final Color openFg;

  /// Blue is kept for links only ("Explore all", "See more").
  Color get link => PixelColors.primary;
}

// ─────────────────────────────────────────
//  FORMATTERS
// ─────────────────────────────────────────

String _scaled(double value, String suffix) =>
    '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)}$suffix';

/// 1500 -> "1.5K", 2000000 -> "2M".
String compactAmount(num value) {
  final n = value.toDouble();
  if (n >= 1000000) return _scaled(n / 1000000, 'M');
  if (n >= 1000) return _scaled(n / 1000, 'K');
  return n.toStringAsFixed(0);
}

/// "5m ago", "3h ago", "2d ago", "1mo ago".
String timeAgo(dynamic iso) {
  final created = DateTime.tryParse(iso?.toString() ?? '');
  if (created == null) return '';
  final diff = DateTime.now().difference(created);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 30) return '${diff.inDays}d ago';
  return '${diff.inDays ~/ 30}mo ago';
}

String _sentenceCase(String raw) {
  final s = raw.replaceAll('_', ' ').trim();
  if (s.isEmpty) return s;
  return '${s[0].toUpperCase()}${s.substring(1)}';
}

// ─────────────────────────────────────────
//  CATEGORY VISUALS
//  Icon per category slug, plus the bundled photo path.
//  Photos ship inside the app (no egress). To add one, save it as
//  assets/categories/<slug>.webp and declare assets/categories/ in
//  pubspec.yaml. A missing file falls back to the icon, so photos
//  can be added one at a time.
// ─────────────────────────────────────────

class TalentCategoryVisuals {
  TalentCategoryVisuals._();

  static const Map<String, IconData> _icons = {
    'finance': Icons.account_balance_outlined,
    'transport': Icons.local_taxi_outlined,
    'education': Icons.school_outlined,
    'food-beverage': Icons.restaurant_outlined,
    'tech': Icons.computer_outlined,
    'art-craft': Icons.palette_outlined,
    'real-estate-accommodation': Icons.apartment_outlined,
    'agri-talent': Icons.agriculture_outlined,
    'engineering': Icons.engineering_outlined,
    'entertainment': Icons.celebration_outlined,
    'mdd': Icons.music_note_outlined,
  };
  static IconData iconFor(String? slug) => _icons[slug] ?? Icons.work_outline;

  static String imageFor(String? slug) =>
      'assets/categories/${slug ?? 'unknown'}.webp';
}

// ─────────────────────────────────────────
//  SHARED PIECES
// ─────────────────────────────────────────

class _CardShell extends StatelessWidget {
  const _CardShell({
    required this.palette,
    required this.child,
    this.onTap,
  });

  final TalentPalette palette;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: palette.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: palette.border),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: child,
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.url, required this.palette});

  final String? url;
  final TalentPalette palette;

  @override
  Widget build(BuildContext context) {
    final hasImage = url != null && url!.isNotEmpty;
    return CircleAvatar(
      radius: 20,
      backgroundColor: palette.border,
      backgroundImage: hasImage ? NetworkImage(url!) : null,
      onBackgroundImageError: hasImage
          ? (error, _) => debugPrint('Talent avatar failed to load: $error')
          : null,
      child: hasImage
          ? null
          : Icon(Icons.person, size: 20, color: palette.textSecond),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final accent = TalentPalette.of(context).accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: accent,
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.palette,
    required this.location,
    required this.posted,
  });

  final TalentPalette palette;
  final String location;
  final String posted;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 11, color: palette.textSecond);
    return Row(
      children: [
        Icon(Icons.location_on_outlined, size: 12, color: palette.textSecond),
        const SizedBox(width: 3),
        Expanded(
          child: Text(
            location,
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Text(posted, style: style),
      ],
    );
  }
}

/// "Under 1 km", "4.5 km" or "12 km", for the distance on a nearby job.
String formatDistanceKm(double km) {
  if (km < 1) return 'Under 1 km';
  if (km < 10) return '${km.toStringAsFixed(1)} km';
  return '${km.round()} km';
}

/// "UGX 10K–20K", "UGX 5K+", "Up to UGX 20K" or "Negotiable".
String jobSalaryLabel(Json job) {
  final min = job['budget_min'] as num?;
  final max = job['budget_max'] as num?;
  final currency = job['currency'] ?? 'UGX';
  if (min == null && max == null) return 'Negotiable';
  if (min == null) return 'Up to $currency ${compactAmount(max!)}';
  if (max == null) return '$currency ${compactAmount(min)}+';
  return '$currency ${compactAmount(min)}–${compactAmount(max)}';
}

// ─────────────────────────────────────────
//  JOB CARD
//  Width is set by the parent: fixed in the Careers row,
//  full width in lists.
// ─────────────────────────────────────────

class TalentJobCard extends StatelessWidget {
  const TalentJobCard({
    super.key,
    required this.job,
    this.onTap,
    this.showApply = false,
    this.distanceKm,
  });

  final Json job;
  final VoidCallback? onTap;

  /// Straight-line distance from the person, shown in the footer on the
  /// "Jobs in your region" row. Null everywhere else.
  final double? distanceKm;

  /// Adds the Apply button under the footer.
  final bool showApply;

  String get _salary => jobSalaryLabel(job);

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final poster = job['poster'] as Map<String, dynamic>?;
    final posterName =
        (poster?['display_name'] ?? poster?['username'] ?? 'Unknown')
            .toString();
    final isRemote = job['is_remote'] == true;
    final jobType = job['job_type']?.toString();
    final place = isRemote
        ? 'Remote'
        : (job['location']?.toString() ?? 'Location not set');
    final location = distanceKm == null
        ? place
        : '$place · ${formatDistanceKm(distanceKm!)}';

    return _CardShell(
      palette: p,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _Avatar(url: poster?['avatar_url'] as String?, palette: p),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (job['title'] ?? '').toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      posterName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.textSecond),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _salary,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: p.accent,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (jobType != null && jobType.isNotEmpty)
                _Tag(_sentenceCase(jobType)),
              _Tag(isRemote ? 'Remote' : 'On-site'),
            ],
          ),
          const SizedBox(height: 10),
          _Footer(
            palette: p,
            location: location,
            posted: timeAgo(job['created_at']),
          ),
          if (showApply) TalentApplyButton(job: job),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  JOB ROW
//  Flat list row in the style of a LinkedIn job list: logo on the left,
//  title, poster, place, then one meta line. No card, no button; tapping
//  opens the job, where Apply lives. The parent draws the dividers and
//  supplies the side padding.
// ─────────────────────────────────────────

class TalentJobRow extends ConsumerWidget {
  const TalentJobRow({super.key, required this.job, this.onTap});

  final Json job;
  final VoidCallback? onTap;

  static const double _logo = 56;

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return parts.take(2).map((w) => w[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = TalentPalette.of(context);
    final poster = job['poster'] as Map<String, dynamic>?;
    final posterName =
        (poster?['display_name'] ?? poster?['username'] ?? 'Unknown')
            .toString();
    final avatar = poster?['avatar_url'] as String?;
    final isRemote = job['is_remote'] == true;
    final place = isRemote
        ? 'Remote'
        : '${job['location'] ?? 'Location not set'} (On-site)';
    final jobType = job['job_type']?.toString();
    final applied =
        ref.watch(appliedJobIdsProvider).valueOrNull?.contains(job['id']) ??
            false;

    final meta = <String>[
      jobSalaryLabel(job),
      if (jobType != null && jobType.isNotEmpty) _sentenceCase(jobType),
      timeAgo(job['created_at']),
    ].where((e) => e.isNotEmpty).join(' · ');

    final logo = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: _logo,
        height: _logo,
        color: p.border,
        alignment: Alignment.center,
        child: (avatar != null && avatar.isNotEmpty)
            ? Image.network(
                avatar,
                width: _logo,
                height: _logo,
                fit: BoxFit.cover,
                errorBuilder: (_, error, __) {
                  debugPrint('Job row avatar failed to load: $error');
                  return _InitialsBox(text: _initials(posterName), palette: p);
                },
              )
            : _InitialsBox(text: _initials(posterName), palette: p),
      ),
    );

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              logo,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (job['title'] ?? '').toString(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      posterName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: p.textPrimary),
                    ),
                    Text(
                      place,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: p.textSecond),
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          if (applied)
                            TextSpan(
                              text: 'Applied · ',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: PixelColors.success,
                              ),
                            ),
                          TextSpan(text: meta),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: p.textSecond),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InitialsBox extends StatelessWidget {
  const _InitialsBox({required this.text, required this.palette});

  final String text;
  final TalentPalette palette;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.isEmpty ? '?' : text,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: palette.accent,
      ),
    );
  }
}

// ─────────────────────────────────────────
//  OPEN TO WORK
// ─────────────────────────────────────────

/// Small green label: "Open to work".
class TalentOpenPill extends StatelessWidget {
  const TalentOpenPill({super.key});

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: p.openBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        'Open to work',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: p.openFg,
        ),
      ),
    );
  }
}

/// Name, initials and avatar helpers shared by the row and detail screen.
String personName(Json profile) {
  final typed = (profile['full_name'] ?? '').toString().trim();
  if (typed.isNotEmpty) return typed;
  final person = profile['person'] as Map<String, dynamic>?;
  return (person?['display_name'] ?? person?['username'] ?? 'Unknown')
      .toString();
}

String? personAvatar(Json profile) {
  final url = (profile['person'] as Map<String, dynamic>?)?['avatar_url'];
  return url is String && url.isNotEmpty ? url : null;
}

String personInitials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  final initials = parts.take(2).map((w) => w[0].toUpperCase()).join();
  return initials.isEmpty ? '?' : initials;
}

/// "5 years" / "1 year" as shown to employers.
String yearsLabel(int years) => years == 1 ? '1 year' : '$years years';

/// "Kampala · 5 years experience" for the second line of a person row.
String personMeta(Json profile) {
  final location = (profile['location'] ?? '').toString().trim();
  final years = (profile['experience_years'] as num?)?.toInt();
  return [
    if (location.isNotEmpty) location,
    if (years != null) '${yearsLabel(years)} experience',
  ].join(' · ');
}

/// Avatar circle: the photo when there is one, initials otherwise.
class TalentAvatar extends StatelessWidget {
  const TalentAvatar({super.key, required this.profile, this.size = 52});

  final Json profile;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final name = personName(profile);
    final url = personAvatar(profile);
    final initials = Text(
      personInitials(name),
      style: TextStyle(
        fontSize: size * 0.36,
        fontWeight: FontWeight.w700,
        color: p.accent,
      ),
    );
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: p.border,
        alignment: Alignment.center,
        child: url == null
            ? initials
            : Image.network(
                url,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, error, __) {
                  debugPrint('Person avatar failed to load: $error');
                  return initials;
                },
              ),
      ),
    );
  }
}

/// One person in the "People open to work" list: avatar, name, what they
/// do, where, and the green label. Flat row; the parent draws dividers and
/// supplies the side padding.
class TalentPersonRow extends StatelessWidget {
  const TalentPersonRow({
    super.key,
    required this.profile,
    this.onTap,
    this.trailingText,
  });

  final Json profile;
  final VoidCallback? onTap;

  /// Shown instead of the green label, e.g. "2d ago" on an applicant list.
  final String? trailingText;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final meta = personMeta(profile);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              TalentAvatar(profile: profile),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      personName(profile),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      (profile['profession'] ?? '').toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: p.textPrimary),
                    ),
                    if (meta.isNotEmpty)
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: p.textSecond),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (trailingText != null)
                Text(
                  trailingText!,
                  style: TextStyle(fontSize: 12, color: p.textSecond),
                )
              else
                const TalentOpenPill(),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  CATEGORY CARD
//  Photo card (180 x 190) with the label underneath,
//  for the horizontal row on the Talent tab. If the photo asset
//  is missing, the card shows the category icon instead.
// ─────────────────────────────────────────

const double kCategoryCardWidth = 180;
const double kCategoryCardImageHeight = 190;

/// Card + two lines of label: the height of the horizontal row.
const double kCategoryRowHeight = 241;

class TalentCategoryCard extends StatelessWidget {
  const TalentCategoryCard({
    super.key,
    required this.label,
    required this.icon,
    required this.imageAsset,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final String imageAsset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: kCategoryCardWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: kCategoryCardWidth,
              height: kCategoryCardImageHeight,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.border),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: Icon(icon, size: 40, color: p.accent),
                  ),
                  Image.asset(
                    imageAsset,
                    fit: BoxFit.cover,
                    // A missing photo is expected until one is added;
                    // the icon underneath stays visible.
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  EMPTY / ERROR STATES
// ─────────────────────────────────────────

class TalentEmptyState extends StatelessWidget {
  const TalentEmptyState({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.work_off_outlined, size: 40, color: p.textSecond),
            const SizedBox(height: 10),
            Text(label, style: TextStyle(fontSize: 14, color: p.textSecond)),
          ],
        ),
      ),
    );
  }
}

class TalentErrorState extends StatelessWidget {
  const TalentErrorState({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Couldn't load this right now.",
              style: TextStyle(fontSize: 14, color: p.textSecond),
            ),
            const SizedBox(height: 4),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
