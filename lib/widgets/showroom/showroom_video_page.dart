// lib/widgets/showroom/showroom_video_page.dart
//
// One full-screen page of the Showroom player. Purely presentational: the
// player screen owns the video controllers and all state; this widget draws
// what it is given and reports taps.
//
//   Right rail  : Like, Message seller, Shop (only when a product is attached)
//   Bottom left : store row + Follow, location, title, caption, tags
//   Bottom      : draggable progress bar with time
//
// No gradients: legibility comes from a flat 25% black layer and a small
// text shadow.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_theme.dart';
import '../../models/video_model.dart';
import 'showroom_cards.dart' show compactCount;

const _shadow = [
  Shadow(color: Color(0x66000000), blurRadius: 4, offset: Offset(0, 1)),
];

class ShowroomVideoPage extends StatelessWidget {
  const ShowroomVideoPage({
    super.key,
    required this.video,
    required this.controller,
    required this.hasFailed,
    required this.isPaused,
    required this.isFollowing,
    required this.onTogglePlay,
    required this.onLike,
    required this.onFollow,
    required this.onOpenStore,
    required this.onMessage,
    required this.onShop,
    required this.onRetry,
  });

  final ShowroomVideo video;
  final VideoPlayerController? controller;
  final bool hasFailed;
  final bool isPaused;
  final bool isFollowing;
  final VoidCallback onTogglePlay;
  final VoidCallback onLike;
  final VoidCallback onFollow;
  final VoidCallback onOpenStore;
  final VoidCallback onMessage;
  final VoidCallback onShop;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final ready = c != null && c.value.isInitialized;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (!ready) _Thumbnail(url: video.thumbnailUrl),
        if (ready) _VideoSurface(controller: c),

        // Flat scrim for text legibility.
        const IgnorePointer(child: ColoredBox(color: Color(0x40000000))),

        // Tap anywhere on the video to pause or resume. Sits under every
        // control below so their taps win.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTogglePlay,
          ),
        ),

        if (!ready && !hasFailed) const Center(child: _Spinner()),
        if (ready)
          ValueListenableBuilder<VideoPlayerValue>(
            valueListenable: c,
            builder: (_, value, __) => value.isBuffering
                ? const Center(child: _Spinner())
                : const SizedBox.shrink(),
          ),
        if (isPaused && ready)
          const IgnorePointer(
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0x59000000),
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Icon(Icons.play_arrow_rounded,
                      color: Colors.white, size: 44),
                ),
              ),
            ),
          ),
        if (hasFailed) _PlaybackError(onRetry: onRetry),

        // Bottom-left info
        Positioned(
          left: 16,
          right: 84,
          bottom: bottomInset + 64,
          child: _InfoBlock(
            video: video,
            isFollowing: isFollowing,
            onFollow: onFollow,
            onOpenStore: onOpenStore,
          ),
        ),

        // Right rail
        Positioned(
          right: 10,
          bottom: bottomInset + 72,
          child: _Rail(
            video: video,
            onLike: onLike,
            onMessage: onMessage,
            onShop: onShop,
          ),
        ),

        // Progress bar + time
        if (ready)
          Positioned(
            left: 16,
            right: 16,
            bottom: bottomInset + 10,
            child: _ProgressRow(controller: c),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  VIDEO SURFACE
// ─────────────────────────────────────────

class _VideoSurface extends StatelessWidget {
  const _VideoSurface({required this.controller});
  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    final size = controller.value.size;
    if (size.isEmpty) return const SizedBox.shrink();
    // Portrait footage fills the screen; landscape is letterboxed rather
    // than cropped to a thin centre strip.
    final fit = size.width > size.height ? BoxFit.contain : BoxFit.cover;
    return SizedBox.expand(
      child: FittedBox(
        fit: fit,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.url});
  final String? url;

  @override
  Widget build(BuildContext context) {
    final u = url;
    if (u == null || u.isEmpty) return const SizedBox.shrink();
    return CachedNetworkImage(
      imageUrl: u,
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 120),
      errorWidget: (_, __, ___) => const SizedBox.shrink(),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 28,
      height: 28,
      child: CircularProgressIndicator(
        strokeWidth: 2.5,
        color: PixelColors.orange,
      ),
    );
  }
}

class _PlaybackError extends StatelessWidget {
  const _PlaybackError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, color: Colors.white70, size: 40),
          const SizedBox(height: 10),
          const Text(
            "Couldn't play this video",
            style: TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: onRetry,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white54),
              shape: const StadiumBorder(),
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  INFO BLOCK (bottom-left)
// ─────────────────────────────────────────

class _InfoBlock extends StatelessWidget {
  const _InfoBlock({
    required this.video,
    required this.isFollowing,
    required this.onFollow,
    required this.onOpenStore,
  });

  final ShowroomVideo video;
  final bool isFollowing;
  final VoidCallback onFollow;
  final VoidCallback onOpenStore;

  @override
  Widget build(BuildContext context) {
    final hasStore = video.storeId != null;
    final location = video.locationLabel;
    final tags = video.tags.take(3).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            GestureDetector(
              onTap: hasStore ? onOpenStore : null,
              child: _Avatar(
                url: video.authorAvatarUrl,
                name: video.authorName,
                size: 40,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: GestureDetector(
                onTap: hasStore ? onOpenStore : null,
                child: Text(
                  video.authorName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    shadows: _shadow,
                  ),
                ),
              ),
            ),
            if (hasStore) ...[
              const SizedBox(width: 10),
              _FollowPill(isFollowing: isFollowing, onTap: onFollow),
            ],
          ],
        ),
        if (location != null) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_on, size: 14, color: Colors.white70),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  location,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.white70,
                    shadows: _shadow,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (video.title.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            video.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              shadows: _shadow,
            ),
          ),
        ],
        if (video.caption.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            video.caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              height: 1.35,
              color: Colors.white,
              shadows: _shadow,
            ),
          ),
        ],
        if (tags.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [for (final t in tags) _TagChip(tag: t)],
          ),
        ],
      ],
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.tag});
  final String tag;

  @override
  Widget build(BuildContext context) {
    final label = tag.startsWith('#') ? tag : '#$tag';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0x26FFFFFF),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _FollowPill extends StatelessWidget {
  const _FollowPill({required this.isFollowing, required this.onTap});
  final bool isFollowing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: isFollowing ? 'Unfollow store' : 'Follow store',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            color: isFollowing ? Colors.transparent : PixelColors.orange,
            border: Border.all(
              color: isFollowing ? Colors.white70 : PixelColors.orange,
              width: 1.2,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            isFollowing ? 'Following' : 'Follow',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.url, required this.name, required this.size});
  final String? url;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final hasImage = url != null && url!.isNotEmpty;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: PixelColors.darkBorder,
        border: Border.all(color: Colors.white, width: 1.5),
        image: hasImage
            ? DecorationImage(
                image: CachedNetworkImageProvider(url!),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: hasImage
          ? null
          : Center(
              child: Text(
                name.isEmpty
                    ? '?'
                    : String.fromCharCode(name.runes.first).toUpperCase(),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: PixelColors.orange,
                ),
              ),
            ),
    );
  }
}

// ─────────────────────────────────────────
//  RIGHT RAIL
// ─────────────────────────────────────────

class _Rail extends StatelessWidget {
  const _Rail({
    required this.video,
    required this.onLike,
    required this.onMessage,
    required this.onShop,
  });

  final ShowroomVideo video;
  final VoidCallback onLike;
  final VoidCallback onMessage;
  final VoidCallback onShop;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _RailButton(
          semantics: video.isLiked ? 'Unlike video' : 'Like video',
          icon: video.isLiked ? Icons.favorite : Icons.favorite_border,
          iconColor: video.isLiked ? PixelColors.error : Colors.white,
          label: compactCount(video.likeCount),
          onTap: onLike,
        ),
        const SizedBox(height: 14),
        _RailButton(
          semantics: 'Message seller',
          icon: Icons.chat_bubble_outline,
          label: 'Message',
          onTap: onMessage,
        ),
        if (video.product != null) ...[
          const SizedBox(height: 14),
          _RailButton(
            semantics: 'Shop this product',
            icon: Icons.shopping_bag_outlined,
            label: 'Shop',
            filled: true,
            onTap: onShop,
          ),
        ],
      ],
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.semantics,
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor = Colors.white,
    this.filled = false,
  });

  final String semantics;
  final IconData icon;
  final Color iconColor;
  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantics,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 56,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: filled
                      ? PixelColors.orange
                      : const Color(0x59000000),
                ),
                child: Icon(icon, size: 24, color: iconColor),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  shadows: _shadow,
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
//  PROGRESS
// ─────────────────────────────────────────

class _ProgressRow extends StatelessWidget {
  const _ProgressRow({required this.controller});
  final VideoPlayerController controller;

  static String _mmss(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: VideoProgressIndicator(
            controller,
            allowScrubbing: true,
            padding: const EdgeInsets.symmetric(vertical: 10),
            colors: const VideoProgressColors(
              playedColor: PixelColors.orange,
              bufferedColor: Color(0x40FFFFFF),
              backgroundColor: Color(0x26FFFFFF),
            ),
          ),
        ),
        const SizedBox(width: 12),
        ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: controller,
          builder: (_, value, __) => Text(
            '${_mmss(value.position)} / ${_mmss(value.duration)}',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: Colors.white70,
              shadows: _shadow,
            ),
          ),
        ),
      ],
    );
  }
}