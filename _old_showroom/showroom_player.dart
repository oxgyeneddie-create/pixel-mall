// lib/view/showroom/showroom_player.dart
//
// Full-screen vertical video player, opened from a Showroom row.
//
// Layout (matches the Nov 3 sketch):
//   Right rail      like, message the seller
//   Bottom left     shop handle, location, title, description, tags
//   Top left        back
//
// Comments are not here yet (next in the sprint order). The shop is shown
// only as a light outlined handle, with no product card under the video.
//
// Playback cost: only the visible page owns a VideoPlayerController. Pages
// that scroll away dispose theirs, so at most one stream is open at a time.
// The thumbnail is shown until the first frame is ready.
//
// No gradients (design system): legibility comes from one flat dim over
// the video plus text shadows.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_theme.dart';
import '../../services/showroom_service.dart';
import '../../widgets/showroom/showroom_cards.dart' show formatCount;
import '../store_public_page.dart';

typedef MessageSellerCallback = void Function(
  BuildContext context,
  ShowroomVideo video,
);

const Color _dim = Color(0x26000000);
const List<Shadow> _textShadow = [
  Shadow(blurRadius: 6, color: Color(0x99000000)),
];

// ─────────────────────────────────────────
//  PLAYER (page host)
// ─────────────────────────────────────────

class ShowroomPlayer extends StatefulWidget {
  const ShowroomPlayer({
    super.key,
    required this.videos,
    required this.initialIndex,
    required this.onMessageSeller,
  });

  final List<ShowroomVideo> videos;
  final int initialIndex;
  final MessageSellerCallback onMessageSeller;

  @override
  State<ShowroomPlayer> createState() => _ShowroomPlayerState();
}

class _ShowroomPlayerState extends State<ShowroomPlayer> {
  late final PageController _pages;
  late int _index;

  /// True while another screen (the store page) is on top of the player.
  bool _covered = false;

  Set<String> _liked = <String>{};
  final Map<String, int> _likeCounts = {};
  final Set<String> _likeInFlight = {};

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _pages = PageController(initialPage: widget.initialIndex);
    for (final v in widget.videos) {
      _likeCounts[v.id] = v.likeCount;
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _loadLiked();
  }

  @override
  void dispose() {
    _pages.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _loadLiked() async {
    final ids = await ShowroomService.instance
        .fetchLikedIds(widget.videos.map((v) => v.id));
    if (!mounted) return;
    setState(() => _liked = ids);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleLike(ShowroomVideo video) async {
    final id = video.id;
    if (_likeInFlight.contains(id)) return;
    if (!ShowroomService.instance.isSignedIn) {
      _snack('Sign in to like videos.');
      return;
    }

    final wasLiked = _liked.contains(id);
    _likeInFlight.add(id);
    setState(() {
      wasLiked ? _liked.remove(id) : _liked.add(id);
      final next = (_likeCounts[id] ?? 0) + (wasLiked ? -1 : 1);
      _likeCounts[id] = next < 0 ? 0 : next;
    });

    try {
      await ShowroomService.instance.setLike(id, liked: !wasLiked);
    } on ShowroomException catch (e) {
      if (!mounted) return;
      setState(() {
        wasLiked ? _liked.add(id) : _liked.remove(id);
        final back = (_likeCounts[id] ?? 0) + (wasLiked ? 1 : -1);
        _likeCounts[id] = back < 0 ? 0 : back;
      });
      _snack(e.message);
    } finally {
      _likeInFlight.remove(id);
    }
  }

  Future<void> _openStore(String storeId) async {
    // The store page is a normal screen: bring the system bars back for it,
    // and pause the video underneath.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    setState(() => _covered = true);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => StorePublicPage(storeId: storeId)),
    );
    if (!mounted) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    setState(() => _covered = false);
  }

  @override
  Widget build(BuildContext context) {
    final myId = ShowroomService.instance.currentUserId;

    return Scaffold(
      backgroundColor: Colors.black,
      body: PageView.builder(
        controller: _pages,
        scrollDirection: Axis.vertical,
        itemCount: widget.videos.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) {
          final video = widget.videos[i];
          return _VideoPage(
            key: ValueKey(video.id),
            video: video,
            isActive: i == _index,
            suspended: _covered,
            isLiked: _liked.contains(video.id),
            likeCount: _likeCounts[video.id] ?? video.likeCount,
            canMessage: video.uploaderId != myId,
            onLike: () => _toggleLike(video),
            onMessage: () => widget.onMessageSeller(context, video),
            onOpenStore:
                video.hasStore ? () => _openStore(video.storeId!) : null,
            onBack: () => Navigator.of(context).pop(),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────
//  ONE VIDEO PAGE
// ─────────────────────────────────────────

class _VideoPage extends StatefulWidget {
  const _VideoPage({
    super.key,
    required this.video,
    required this.isActive,
    required this.suspended,
    required this.isLiked,
    required this.likeCount,
    required this.canMessage,
    required this.onLike,
    required this.onMessage,
    required this.onOpenStore,
    required this.onBack,
  });

  final ShowroomVideo video;
  final bool isActive;
  final bool suspended;
  final bool isLiked;
  final int likeCount;
  final bool canMessage;
  final VoidCallback onLike;
  final VoidCallback onMessage;
  final VoidCallback? onOpenStore;
  final VoidCallback onBack;

  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _failed = false;
  bool _userPaused = false;

  /// Bumped on every start/stop so a slow initialize() that finishes after
  /// the page was scrolled away is ignored.
  int _session = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.isActive) _start();
  }

  @override
  void didUpdateWidget(covariant _VideoPage old) {
    super.didUpdateWidget(old);
    if (widget.isActive && !old.isActive) {
      _start();
    } else if (!widget.isActive && old.isActive) {
      _stop();
    }
    if (widget.suspended != old.suspended) {
      final c = _controller;
      if (c == null || !c.value.isInitialized) return;
      if (widget.suspended) {
        c.pause();
      } else if (widget.isActive && !_userPaused) {
        c.play();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session++;
    _controller?.dispose();
    _controller = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    if (state == AppLifecycleState.resumed) {
      if (widget.isActive && !widget.suspended && !_userPaused) c.play();
    } else {
      c.pause();
    }
  }

  Future<void> _start() async {
    final session = ++_session;
    _failed = false;
    _userPaused = false;

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.video.streamUrl),
    );
    _controller = controller;

    try {
      await controller.initialize();
      // Scrolled away (or disposed) while loading: _stop already released it.
      if (!mounted || session != _session) return;
      await controller.setLooping(true);
      if (!widget.suspended) await controller.play();
      if (mounted && session == _session) setState(() {});
    } catch (e) {
      if (!mounted || session != _session) return;
      debugPrint('Showroom video ${widget.video.id} failed to play: $e');
      _controller = null;
      controller.dispose();
      setState(() => _failed = true);
    }
  }

  void _stop() {
    _session++;
    final c = _controller;
    _controller = null;
    c?.dispose();
    if (mounted) setState(() {});
  }

  void _togglePlay() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    setState(() {
      if (c.value.isPlaying) {
        c.pause();
        _userPaused = true;
      } else {
        c.play();
        _userPaused = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final current = _controller;
    final ready =
        (current != null && current.value.isInitialized) ? current : null;
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Stack(
      fit: StackFit.expand,
      children: [
        // ── Video (or thumbnail until the first frame)
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _togglePlay,
          child: ready != null
              ? _VideoSurface(controller: ready)
              : _Poster(video: widget.video),
        ),
        const IgnorePointer(child: ColoredBox(color: _dim)),

        // ── Loading / paused / error state
        if (_failed)
          _ErrorOverlay(onRetry: _start)
        else if (widget.isActive)
          IgnorePointer(child: _StateOverlay(controller: current, userPaused: _userPaused)),

        // ── Progress hairline
        if (ready != null) _ProgressLine(controller: ready),

        // ── Back
        Positioned(
          top: topInset + 8,
          left: 8,
          child: IconButton(
            tooltip: 'Back',
            onPressed: widget.onBack,
            icon: const Icon(Icons.arrow_back_ios_new,
                color: Colors.white, size: 20, shadows: _textShadow),
          ),
        ),

        // ── Right rail
        Positioned(
          right: 8,
          bottom: bottomInset + 28,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _RailButton(
                icon: widget.isLiked ? Icons.favorite : Icons.favorite_border,
                color: widget.isLiked ? PixelColors.error : Colors.white,
                label: formatCount(widget.likeCount),
                onTap: widget.onLike,
              ),
              if (widget.canMessage) ...[
                const SizedBox(height: 18),
                _RailButton(
                  icon: Icons.chat_bubble_outline,
                  color: Colors.white,
                  label: 'Message',
                  onTap: widget.onMessage,
                ),
              ],
            ],
          ),
        ),

        // ── Bottom left info
        Positioned(
          left: 16,
          right: 84,
          bottom: bottomInset + 28,
          child: _InfoBlock(video: widget.video, onOpenStore: widget.onOpenStore),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  PIECES
// ─────────────────────────────────────────

class _Poster extends StatelessWidget {
  const _Poster({required this.video});

  final ShowroomVideo video;

  @override
  Widget build(BuildContext context) {
    final url = video.thumbnailUrl;
    return ColoredBox(
      color: Colors.black,
      child: url == null
          ? const SizedBox.expand()
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              errorWidget: (_, __, ___) => const SizedBox.expand(),
            ),
    );
  }
}

/// Portrait video fills the screen; landscape is letterboxed, not cropped.
class _VideoSurface extends StatelessWidget {
  const _VideoSurface({required this.controller});

  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    final size = controller.value.size;
    final portrait = size.height > size.width;
    return ColoredBox(
      color: Colors.black,
      child: ClipRect(
        child: SizedBox.expand(
          child: FittedBox(
            fit: portrait ? BoxFit.cover : BoxFit.contain,
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: VideoPlayer(controller),
            ),
          ),
        ),
      ),
    );
  }
}

/// Spinner while loading or buffering, pause mark after a manual pause.
class _StateOverlay extends StatelessWidget {
  const _StateOverlay({required this.controller, required this.userPaused});

  final VideoPlayerController? controller;
  final bool userPaused;

  @override
  Widget build(BuildContext context) {
    const spinner = Center(
      child: SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: PixelColors.orange,
        ),
      ),
    );

    final c = controller;
    if (c == null || !c.value.isInitialized) return spinner;

    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: c,
      builder: (_, value, __) {
        if (value.isBuffering) return spinner;
        if (userPaused && !value.isPlaying) {
          return const Center(
            child: Icon(Icons.play_arrow_rounded,
                size: 72, color: Colors.white, shadows: _textShadow),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}

class _ErrorOverlay extends StatelessWidget {
  const _ErrorOverlay({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'This video could not be played.',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              shadows: _textShadow,
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onRetry,
            child: const Text('Retry',
                style: TextStyle(color: PixelColors.orange)),
          ),
        ],
      ),
    );
  }
}

class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.controller});

  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: controller,
        builder: (_, value, __) {
          final total = value.duration.inMilliseconds;
          final fraction = total == 0
              ? 0.0
              : (value.position.inMilliseconds / total).clamp(0.0, 1.0).toDouble();
          return Align(
            alignment: Alignment.bottomLeft,
            child: FractionallySizedBox(
              widthFactor: fraction,
              child: const SizedBox(
                height: 2,
                child: ColoredBox(color: PixelColors.orange),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 30, color: color, shadows: _textShadow),
            const SizedBox(height: 3),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                shadows: _textShadow,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoBlock extends StatelessWidget {
  const _InfoBlock({required this.video, required this.onOpenStore});

  final ShowroomVideo video;
  final VoidCallback? onOpenStore;

  @override
  Widget build(BuildContext context) {
    final title = video.title;
    final description = video.description;
    final location = video.storeLocation;
    final tags = video.tags.map((t) => '#$t').join('  ');
    final avatar = video.handleAvatar;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Light outlined handle, tappable only when there is a store page.
        GestureDetector(
          onTap: onOpenStore,
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0x66FFFFFF)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: PixelColors.darkBorder,
                  backgroundImage:
                      avatar != null ? CachedNetworkImageProvider(avatar) : null,
                  child: avatar == null
                      ? const Icon(Icons.storefront_outlined,
                          size: 13, color: Colors.white70)
                      : null,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    video.handle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      shadows: _textShadow,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (location != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.location_on_outlined,
                  size: 14, color: Colors.white, shadows: _textShadow),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  location,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white,
                    shadows: _textShadow,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (title.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              shadows: _textShadow,
            ),
          ),
        ],
        if (description.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              height: 1.35,
              color: Colors.white,
              shadows: _textShadow,
            ),
          ),
        ],
        if (tags.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            tags,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              shadows: _textShadow,
            ),
          ),
        ],
      ],
    );
  }
}