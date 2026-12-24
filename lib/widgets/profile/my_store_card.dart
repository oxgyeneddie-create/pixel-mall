// lib/widgets/profile/my_store_card.dart
//
// Profile store card.
//   • The cover photo fills the whole card.
//   • The lower part of the photo blurs and darkens (fade, no hard edge) so the
//     name, stats and dashboard button stay readable on any photo.
//   • The logo stays centred.
//   • Tapping anywhere on the card (outside the dashboard button) calls
//     [onTap], which the Profile screen uses to open the public store page.
//
// Store fields used: coverUrl, hasCover, logoUrl, name, categoryName,
// cityName, isActive, totalSales, followerCount, formattedRevenue, rating.

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import '../../models/store_model.dart';
import '../../utils/pm_theme.dart';
import 'pm_profile_widgets.dart';

class MyStoreCard extends StatelessWidget {
  final StoreModel store;

  /// Null hides the button: the card itself opens the centre's page, which
  /// for a Food & Beverages centre already holds the dashboard.
  final VoidCallback? onDashboardTap;
  final VoidCallback? onTap;

  /// Label of the button at the bottom of the card. A product store says
  /// "View Dashboard"; a service centre says "Edit service centre".
  final String actionLabel;

  const MyStoreCard({
    super.key,
    required this.store,
    this.onDashboardTap,
    this.onTap,
    this.actionLabel = 'View Dashboard',
  });

  // Space above the logo so the photo shows before the content begins.
  static const double _photoLead = 88;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(PMRadius.card);

    return Container(
      margin: const EdgeInsets.fromLTRB(
        PMSpacing.md,
        PMSpacing.md,
        PMSpacing.md,
        0,
      ),
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: PMShadows.card,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Stack(
            children: [
              // ── Photo, blurred copy and scrim (all fill the card)
              Positioned.fill(child: _CoverBackdrop(store: store)),

              // ── Content (defines the card height)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PMSpacing.md,
                  _photoLead,
                  PMSpacing.md,
                  PMSpacing.md,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _StoreLogo(
                      logoUrl: store.logoUrl,
                      storeName: store.name,
                    ),
                    const SizedBox(height: 12),

                    // Name + open/closed badge
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            store.name,
                            style: PMTextStyles.headline2.copyWith(
                              color: Colors.white,
                            ),
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        _StatusBadge(isActive: store.isActive),
                      ],
                    ),

                    const SizedBox(height: 4),

                    Text(
                      '${store.categoryName} · ${store.cityName}',
                      style: PMTextStyles.caption.copyWith(
                        color: Colors.white70,
                      ),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 14),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _StoreStat(
                          value: '${store.totalSales}',
                          label: 'Sales',
                        ),
                        _StoreStat(
                          value: '${store.followerCount}',
                          label: 'Followers',
                        ),
                        _StoreStat(
                          value: store.formattedRevenue,
                          label: 'Revenue',
                        ),
                        _StoreStat(
                          value: store.rating > 0
                              ? store.rating.toStringAsFixed(1)
                              : '—',
                          label: 'Rating',
                          isRating: store.rating > 0,
                        ),
                      ],
                    ),

                    if (onDashboardTap != null) ...[
                      const SizedBox(height: 16),
                      PMOrangeButton(
                        label: actionLabel,
                        width: double.infinity,
                        onTap: onDashboardTap!,
                      ),
                    ],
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

// ─────────────────────────────────────────────
// Cover backdrop: sharp photo → blurred copy faded in from the middle
// down → dark scrim for text contrast.
//
// The blurred copy is a second render of the same image, masked with a
// gradient. (A BackdropFilter inside a ShaderMask would sample an empty
// layer and show no blur, so it is not used here.) Flutter's image cache
// serves both from one download.
// ─────────────────────────────────────────────
class _CoverBackdrop extends StatelessWidget {
  final StoreModel store;
  const _CoverBackdrop({required this.store});

  @override
  Widget build(BuildContext context) {
    if (!store.hasCover) {
      return const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF3A3A3C), Color(0xFF1C1C1E)],
          ),
        ),
      );
    }

    Widget photo() => Image.network(
          store.coverUrl!,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) =>
              const ColoredBox(color: Color(0xFF1C1C1E)),
        );

    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF1C1C1E)),
        photo(),

        // Blur that fades in from transparent (top) to full (bottom).
        ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.black],
            stops: [0.25, 0.7],
          ).createShader(bounds),
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: photo(),
          ),
        ),

        // Scrim so white text reads on bright photos.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Color(0x99000000)],
              stops: [0.3, 1.0],
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// Open a Store CTA — shown when user has no store (unchanged)
// ─────────────────────────────────────────────

class OpenStoreCard extends StatelessWidget {
  final VoidCallback onTap;

  const OpenStoreCard({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(
          PMSpacing.md,
          PMSpacing.md,
          PMSpacing.md,
          0,
        ),
        padding: const EdgeInsets.all(PMSpacing.md),
        decoration: BoxDecoration(
          color: PMColors.cardLight,
          borderRadius: BorderRadius.circular(PMRadius.card),
          boxShadow: PMShadows.card,
          border: Border.all(
            color: PMColors.orange.withOpacity(0.2),
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: PMColors.orangeLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.storefront_outlined,
                color: PMColors.orange,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Open a Store', style: PMTextStyles.headline2),
                  SizedBox(height: 2),
                  Text(
                    'Start selling on Pixel Mall today',
                    style: PMTextStyles.caption,
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              color: PMColors.textTertiary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Internal widgets
// ─────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final bool isActive;
  const _StatusBadge({required this.isActive});

  @override
  Widget build(BuildContext context) {
    final color = isActive ? PMColors.success : PMColors.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        isActive ? 'Open' : 'Closed',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _StoreLogo extends StatelessWidget {
  final String? logoUrl;
  final String storeName;
  const _StoreLogo({this.logoUrl, required this.storeName});

  String get _initials {
    final words = storeName.trim().split(' ');
    if (words.length >= 2 && words[0].isNotEmpty && words[1].isNotEmpty) {
      return '${words[0][0]}${words[1][0]}'.toUpperCase();
    }
    return storeName.isNotEmpty ? storeName[0].toUpperCase() : '?';
  }

  @override
  Widget build(BuildContext context) {
    final hasLogo = logoUrl != null && logoUrl!.isNotEmpty;
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: PMColors.cardLight,
        boxShadow: PMShadows.avatar,
        border: Border.all(color: Colors.white, width: 3),
        image: hasLogo
            ? DecorationImage(
                image: NetworkImage(logoUrl!),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: hasLogo
          ? null
          : Center(
              child: Text(
                _initials,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: PMColors.orange,
                ),
              ),
            ),
    );
  }
}

class _StoreStat extends StatelessWidget {
  final String value;
  final String label;
  final bool isRating;

  const _StoreStat({
    required this.value,
    required this.label,
    this.isRating = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isRating) ...[
              const Icon(Icons.star_rounded, size: 14, color: PMColors.orange),
              const SizedBox(width: 2),
            ],
            Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: PMTextStyles.statLabel.copyWith(color: Colors.white70),
        ),
      ],
    );
  }
}
