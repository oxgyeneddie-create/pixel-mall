// lib/widgets/profile/my_store_card.dart
//
// Updated to match new StoreModel fields:
//   store.coverUrl     (was store.bannerUrl)
//   store.categoryName (was store.category)
//   store.isActive     (was store.isOpen)
//   store.totalSales   (unchanged)
//   store.followerCount (new field)
//   store.rating        (unchanged)
//
// Layout unchanged — cover banner + overlapping logo DP +
// store name + category + stats + dashboard button.

import 'package:flutter/material.dart';
import '../../models/store_model.dart';
import '../../utils/pm_theme.dart';
import 'pm_profile_widgets.dart';

class MyStoreCard extends StatelessWidget {
  final StoreModel store;
  final VoidCallback onDashboardTap;

  const MyStoreCard({
    super.key,
    required this.store,
    required this.onDashboardTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        PMSpacing.md, PMSpacing.md, PMSpacing.md, 0,
      ),
      decoration: BoxDecoration(
        color:        PMColors.cardLight,
        borderRadius: BorderRadius.circular(PMRadius.card),
        boxShadow:    PMShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [

          // ── Cover banner + overlapping logo ─────────────────
          Stack(
            clipBehavior: Clip.none,
            children: [

              // Cover banner
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(PMRadius.card),
                ),
                child: store.hasCover
                    ? Image.network(
                        store.coverUrl!,
                        height:           90,
                        width:            double.infinity,
                        fit:              BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            _BannerPlaceholder(storeName: store.name),
                      )
                    : _BannerPlaceholder(storeName: store.name),
              ),

              // Logo — centered on the bottom border of the banner
              Positioned(
                bottom: -28,
                left:   0,
                right:  0,
                child: Center(
                  child: _StoreLogo(
                    logoUrl:   store.logoUrl,
                    storeName: store.name,
                  ),
                ),
              ),
            ],
          ),

          // Space for the overlapping logo
          const SizedBox(height: 36),

          // ── Store info ───────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PMSpacing.md, 0, PMSpacing.md, PMSpacing.md,
            ),
            child: Column(
              children: [

                // Store name + open/closed badge
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        store.name,
                        style:     PMTextStyles.headline2,
                        textAlign: TextAlign.center,
                        overflow:  TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: store.isActive
                            ? PMColors.success.withOpacity(0.12)
                            : PMColors.error.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        store.isActive ? 'Open' : 'Closed',
                        style: TextStyle(
                          fontSize:   11,
                          fontWeight: FontWeight.w600,
                          color: store.isActive
                              ? PMColors.success
                              : PMColors.error,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 4),

                // Category + city
                Text(
                  '${store.categoryName} · ${store.cityName}',
                  style:     PMTextStyles.caption,
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 12),

                // Quick stats row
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
                      value:    store.rating > 0
                          ? store.rating.toStringAsFixed(1)
                          : '—',
                      label:    'Rating',
                      isRating: store.rating > 0,
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // Dashboard button
                PMOrangeButton(
                  label: 'View Dashboard',
                  width: double.infinity,
                  onTap: onDashboardTap,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Open a Store CTA — shown when user has no store
// No changes needed here.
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
          PMSpacing.md, PMSpacing.md, PMSpacing.md, 0,
        ),
        padding: const EdgeInsets.all(PMSpacing.md),
        decoration: BoxDecoration(
          color:        PMColors.cardLight,
          borderRadius: BorderRadius.circular(PMRadius.card),
          boxShadow:    PMShadows.card,
          border: Border.all(
            color: PMColors.orange.withOpacity(0.2),
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              width:  44,
              height: 44,
              decoration: BoxDecoration(
                color:        PMColors.orangeLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.storefront_outlined,
                color: PMColors.orange,
                size:  22,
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
              size:  20,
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

class _BannerPlaceholder extends StatelessWidget {
  final String storeName;
  const _BannerPlaceholder({required this.storeName});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 90,
      width:  double.infinity,
      color:  const Color(0xFF1C1C1E),
      child: Center(
        child: Text(
          storeName,
          style: const TextStyle(
            color:       Colors.white38,
            fontSize:    13,
            fontWeight:  FontWeight.w600,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }
}

class _StoreLogo extends StatelessWidget {
  final String? logoUrl;
  final String  storeName;
  const _StoreLogo({this.logoUrl, required this.storeName});

  String get _initials {
    final words = storeName.trim().split(' ');
    if (words.length >= 2) {
      return '${words[0][0]}${words[1][0]}'.toUpperCase();
    }
    return storeName.isNotEmpty ? storeName[0].toUpperCase() : '?';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width:  56,
      height: 56,
      decoration: BoxDecoration(
        shape:     BoxShape.circle,
        color:     PMColors.cardLight,
        boxShadow: PMShadows.avatar,
        border:    Border.all(color: PMColors.cardLight, width: 3),
        image: logoUrl != null
            ? DecorationImage(
                image: NetworkImage(logoUrl!),
                fit:   BoxFit.cover,
              )
            : null,
      ),
      child: logoUrl == null
          ? Center(
              child: Text(
                _initials,
                style: const TextStyle(
                  fontSize:   16,
                  fontWeight: FontWeight.w700,
                  color:      PMColors.orange,
                ),
              ),
            )
          : null,
    );
  }
}

class _StoreStat extends StatelessWidget {
  final String value;
  final String label;
  final bool   isRating;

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
          children: [
            if (isRating) ...[
              const Icon(Icons.star_rounded,
                  size: 14, color: PMColors.orange),
              const SizedBox(width: 2),
            ],
            Text(
              value,
              style: const TextStyle(
                fontSize:   14,
                fontWeight: FontWeight.w700,
                color:      PMColors.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(label, style: PMTextStyles.statLabel),
      ],
    );
  }
}