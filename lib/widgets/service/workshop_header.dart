// lib/widgets/service/workshop_header.dart
//
// Top of a Workshops page: the profile photo and the name, nothing else.
// There is no cover photo on a workshop. A carpenter's face or sign says
// more than a stretched banner, and it saves them one upload.
//
//     [ photo ]   Name
//                 Workshops · Kampala · 4.6 (12)
//
//     1,204 followers                       [Follow]
//
// The back button is drawn by ServiceCentrePage over the top of the page, so
// this block starts below the status bar and that button.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/store_model.dart';
import '../store/image_viewer.dart';

class WorkshopHeader extends StatelessWidget {
  const WorkshopHeader({
    super.key,
    required this.store,
    required this.cityName,
    required this.isDark,
    required this.followRow,
  });

  final StoreModel store;
  final String cityName;
  final bool isDark;

  /// Followers + Follow button, built by StorePublicPage because the follow
  /// state lives there.
  final Widget followRow;

  static const double _photoSize = 96;
  static const double _photoRadius = 26;

  /// Clears the status bar and the round back button above it.
  static const double _backButtonClearance = 64;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final topPad = MediaQuery.of(context).padding.top;

    final meta = <String>[
      if (store.categoryName.isNotEmpty) store.categoryName,
      if (cityName.isNotEmpty) cityName,
      if (store.reviewCount > 0)
        '${store.rating.toStringAsFixed(1)} (${store.reviewCount})',
    ].join(' · ');

    return Padding(
      padding: EdgeInsets.fromLTRB(16, topPad + _backButtonClearance, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: store.hasLogo
                    ? () => showImageViewer(
                          context,
                          imageUrl: store.logoUrl!,
                          heroTag: 'service-logo-${store.id}',
                        )
                    : null,
                child: _ProfilePhoto(
                  url: store.hasLogo ? store.logoUrl : null,
                  name: store.name,
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      store.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: textPrimary,
                      ),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        meta,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: textSecond),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          followRow,
        ],
      ),
    );
  }
}

class _ProfilePhoto extends StatelessWidget {
  const _ProfilePhoto({
    required this.url,
    required this.name,
    required this.isDark,
  });

  final String? url;
  final String name;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    final fallback = ColoredBox(
      color: PixelColors.orange.withValues(alpha: 0.12),
      child: Center(
        child: Text(
          initial,
          style: const TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.w800,
            color: PixelColors.orange,
          ),
        ),
      ),
    );

    return Semantics(
      image: true,
      label: '$name profile photo',
      child: SizedBox(
        width: WorkshopHeader._photoSize,
        height: WorkshopHeader._photoSize,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(WorkshopHeader._photoRadius),
          child: url == null
              ? fallback
              : CachedNetworkImage(
                  imageUrl: url!,
                  fit: BoxFit.cover,
                  memCacheWidth: 300,
                  placeholder: (_, __) => fallback,
                  errorWidget: (_, __, ___) => fallback,
                ),
        ),
      ),
    );
  }
}
