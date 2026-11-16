import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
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
  );

  static const _dark = TalentPalette._(
    background: PixelColors.darkBackground,
    surface: PixelColors.darkSurface,
    border: PixelColors.darkBorder,
    textPrimary: PixelColors.darkTextPrimary,
    textSecond: PixelColors.darkTextSecond,
  );

  final Color background;
  final Color surface;
  final Color border;
  final Color textPrimary;
  final Color textSecond;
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: PixelColors.orange.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: PixelColors.orange,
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
  });

  final Json job;
  final VoidCallback? onTap;

  /// Adds the Apply button under the footer.
  final bool showApply;

  String get _salary {
    final min = job['budget_min'] as num?;
    final max = job['budget_max'] as num?;
    final currency = job['currency'] ?? 'UGX';
    if (min == null && max == null) return 'Negotiable';
    if (min == null) return 'Up to $currency ${compactAmount(max!)}';
    if (max == null) return '$currency ${compactAmount(min)}+';
    return '$currency ${compactAmount(min)}–${compactAmount(max)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final poster = job['poster'] as Map<String, dynamic>?;
    final posterName =
        (poster?['display_name'] ?? poster?['username'] ?? 'Unknown')
            .toString();
    final isRemote = job['is_remote'] == true;
    final jobType = job['job_type']?.toString();
    final location =
        isRemote ? 'Remote' : (job['location']?.toString() ?? 'Location not set');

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
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: PixelColors.orange,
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
//  SERVICE CARD
// ─────────────────────────────────────────

class TalentServiceCard extends StatelessWidget {
  const TalentServiceCard({super.key, required this.service, this.onTap});

  final Json service;
  final VoidCallback? onTap;

  String get _price {
    final price = service['price'];
    if (price is! num) return 'Negotiable';
    final currency = service['currency'] ?? 'UGX';
    final suffix = switch (service['price_type']) {
      'hourly' => '/hr',
      'daily' => '/day',
      _ => '',
    };
    return 'From $currency ${compactAmount(price)}$suffix';
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final provider = service['provider'] as Map<String, dynamic>?;
    final providerName =
        (provider?['display_name'] ?? provider?['username'] ?? 'Unknown')
            .toString();
    final rating = (service['rating'] as num?)?.toDouble() ?? 0.0;
    final reviewCount = (service['review_count'] as num?)?.toInt() ?? 0;
    final isRemote = service['is_remote'] == true;
    final location = isRemote
        ? 'Remote'
        : (service['location']?.toString() ?? 'Location not set');

    return _CardShell(
      palette: p,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _Avatar(url: provider?['avatar_url'] as String?, palette: p),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (service['title'] ?? '').toString(),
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
                      providerName,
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
            _price,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: PixelColors.orange,
            ),
          ),
          const SizedBox(height: 8),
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
                    ? '${rating.toStringAsFixed(1)} ($reviewCount)'
                    : 'No reviews yet',
                style: TextStyle(fontSize: 12, color: p.textSecond),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _Footer(
            palette: p,
            location: location,
            posted: timeAgo(service['created_at']),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  CATEGORY CARD
//  Portrait photo card (150 x 225) with the label underneath,
//  for the horizontal row on the Talent tab. If the photo asset
//  is missing, the card shows the category icon instead.
// ─────────────────────────────────────────

const double kCategoryCardWidth = 150;
const double kCategoryCardImageHeight = 225;

/// Card + two lines of label: the height of the horizontal row.
const double kCategoryRowHeight = 276;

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
                    child: Icon(icon, size: 40, color: PixelColors.orange),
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