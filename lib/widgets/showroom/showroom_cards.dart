// lib/widgets/showroom/showroom_cards.dart
//
// Building blocks of the Showroom landing page (dark surface):
//   * ShowroomSectionTitle   - section heading
//   * ShowroomStoreCard      - a followed store (logo + name)
//   * ShowroomVideoCard      - portrait video tile (thumbnail, play, likes)
//
// No gradients. The like pill sits on a flat translucent black chip.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/video_model.dart';

String _initial(String name) =>
    name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase();

String compactCount(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
  return '$n';
}

class ShowroomSectionTitle extends StatelessWidget {
  const ShowroomSectionTitle(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 12),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: PixelColors.darkTextPrimary,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  STORE CARD
// ─────────────────────────────────────────

class ShowroomStoreCard extends StatelessWidget {
  const ShowroomStoreCard({
    super.key,
    required this.store,
    required this.onTap,
  });

  final ShowroomStoreRef store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final logo = store.logoUrl;
    return Semantics(
      button: true,
      label: 'Open ${store.name}',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 96,
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
          decoration: BoxDecoration(
            color: PixelColors.darkSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PixelColors.darkBorder),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: PixelColors.darkBorder,
                  image: logo == null || logo.isEmpty
                      ? null
                      : DecorationImage(
                          image: CachedNetworkImageProvider(logo),
                          fit: BoxFit.cover,
                        ),
                ),
                child: logo == null || logo.isEmpty
                    ? Center(
                        child: Text(
                          _initial(store.name),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: PixelColors.orange,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 8),
              Text(
                store.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: PixelColors.darkTextPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  VIDEO CARD
// ─────────────────────────────────────────

class ShowroomVideoCard extends StatelessWidget {
  const ShowroomVideoCard({
    super.key,
    required this.video,
    required this.width,
    required this.height,
    required this.onTap,
  });

  final ShowroomVideo video;
  final double width;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final thumb = video.thumbnailUrl;
    final hasThumb = thumb != null && thumb.isNotEmpty;

    return Semantics(
      button: true,
      label: 'Play video from ${video.authorName}',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: width,
          height: height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: PixelColors.darkSurface),
                if (hasThumb)
                  CachedNetworkImage(
                    imageUrl: thumb,
                    fit: BoxFit.cover,
                    memCacheWidth: 360,
                    fadeInDuration: const Duration(milliseconds: 150),
                    errorWidget: (_, __, ___) => _NoThumbnail(video: video),
                  )
                else
                  _NoThumbnail(video: video),
                const Center(child: _PlayBadge()),
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: _LikeChip(video: video),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoThumbnail extends StatelessWidget {
  const _NoThumbnail({required this.video});
  final ShowroomVideo video;

  @override
  Widget build(BuildContext context) {
    final avatar = video.authorAvatarUrl;
    return Container(
      color: PixelColors.darkSurface,
      alignment: Alignment.center,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: PixelColors.darkBorder,
          image: avatar == null || avatar.isEmpty
              ? null
              : DecorationImage(
                  image: CachedNetworkImageProvider(avatar),
                  fit: BoxFit.cover,
                ),
        ),
        child: avatar == null || avatar.isEmpty
            ? Center(
                child: Text(
                  _initial(video.authorName),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: PixelColors.orange,
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

class _PlayBadge extends StatelessWidget {
  const _PlayBadge();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        color: Color(0x66000000),
        shape: BoxShape.circle,
      ),
      child: Padding(
        padding: EdgeInsets.all(8),
        child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 26),
      ),
    );
  }
}

class _LikeChip extends StatelessWidget {
  const _LikeChip({required this.video});
  final ShowroomVideo video;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0x8C000000),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            video.isLiked ? Icons.favorite : Icons.favorite_border,
            size: 13,
            color: video.isLiked ? PixelColors.error : Colors.white,
          ),
          const SizedBox(width: 4),
          Text(
            compactCount(video.likeCount),
            style: const TextStyle(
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
