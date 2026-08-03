import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../core/theme/app_theme.dart';

// ─────────────────────────────────────────
//  SUPABASE CLIENT
// ─────────────────────────────────────────
final supabase = Supabase.instance.client;

// ─────────────────────────────────────────
//  PROVIDER
// ─────────────────────────────────────────
final videosProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final response = await supabase
      .from('videos')
      .select('''
        id, caption, stream_url, thumbnail_url,
        view_count, like_count, share_count,
        created_at,
        uploader:users!uploader_id (
          id, display_name, username, avatar_url
        ),
        store:stores!store_id (
          id, name, logo_url, whatsapp
        ),
        product:products!product_id (
          id, title, price, currency
        )
      ''')
      .eq('is_active', true)
      .order('created_at', ascending: false)
      .limit(30);

  return List<Map<String, dynamic>>.from(response);
});

// ─────────────────────────────────────────
//  SHOWROOM VIEW — Grid
// ─────────────────────────────────────────

class ShowroomView extends ConsumerWidget {
  const ShowroomView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final videosAsync = ref.watch(videosProvider);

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
              'Showroom',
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

          // ── Content
          videosAsync.when(
            loading: () => const SliverFillRemaining(
              child: Center(
                child: CircularProgressIndicator(color: PixelColors.orange),
              ),
            ),
            error: (e, _) => SliverFillRemaining(
              child: Center(
                child: Text(
                  'Failed to load videos\n$e',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: PixelColors.error),
                ),
              ),
            ),
            data: (videos) {
              if (videos.isEmpty) {
                return SliverFillRemaining(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.play_circle_outline,
                          size: 56,
                          color: isDark
                              ? PixelColors.darkTextSecond
                              : PixelColors.lightTextSecond,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No videos yet',
                          style: TextStyle(
                            fontSize: 15,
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

              return SliverPadding(
                padding: const EdgeInsets.all(8),
                sliver: SliverGrid(
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => _GridCell(
                      video: videos[i],
                      isDark: isDark,
                      onTap: () => _openPlayer(context, videos, i),
                    ),
                    childCount: videos.length,
                  ),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.72,
                  ),
                ),
              );
            },
          ),

          const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
        ],
      ),
    );
  }

  void _openPlayer(
    BuildContext context,
    List<Map<String, dynamic>> videos,
    int index,
  ) {
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) =>
            _ShowroomPlayer(videos: videos, initialIndex: index),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 200),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  GRID CELL
// ─────────────────────────────────────────

class _GridCell extends StatelessWidget {
  final Map<String, dynamic> video;
  final bool isDark;
  final VoidCallback onTap;

  const _GridCell({
    required this.video,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final thumbnail = video['thumbnail_url'] as String?;
    final store = video['store'] as Map<String, dynamic>?;
    final product = video['product'] as Map<String, dynamic>?;
    final shopName = store?['name'] ?? 
        (video['uploader'] as Map<String, dynamic>?)?['display_name'] ?? '';
    final productTitle = product?['title'] ?? video['caption'] ?? '';
    final price = product?['price'];
    final currency = product?['currency'] ?? 'UGX';
    final priceText = price != null
        ? '$currency ${(price as num).toStringAsFixed(0)}'
        : null;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? PixelColors.darkSurface : PixelColors.lightSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? PixelColors.darkBorder : PixelColors.lightBorder,
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Thumbnail
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(12)),
                    child: thumbnail != null
                        ? CachedNetworkImage(
                            imageUrl: thumbnail,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => Container(
                              color: isDark
                                  ? PixelColors.darkBorder
                                  : PixelColors.lightBorder,
                            ),
                            errorWidget: (_, __, ___) => Container(
                              color: isDark
                                  ? PixelColors.darkBorder
                                  : PixelColors.lightBorder,
                              child: const Icon(Icons.play_circle_outline,
                                  color: Colors.white54),
                            ),
                          )
                        : Container(
                            color: isDark
                                ? PixelColors.darkBorder
                                : PixelColors.lightBorder,
                          ),
                  ),
                  // Gradient
                  ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(12)),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withOpacity(0.45),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Play button
                  Center(
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.25),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withOpacity(0.6),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                  // Shop name
                  if (shopName.isNotEmpty)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.45),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          shopName,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // ── Info
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    productTitle,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? PixelColors.darkTextPrimary
                          : PixelColors.lightTextPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (priceText != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      priceText,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: PixelColors.orange,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  FULLSCREEN PLAYER
// ─────────────────────────────────────────

class _ShowroomPlayer extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> videos;
  final int initialIndex;

  const _ShowroomPlayer({
    required this.videos,
    required this.initialIndex,
  });

  @override
  ConsumerState<_ShowroomPlayer> createState() => _ShowroomPlayerState();
}

class _ShowroomPlayerState extends ConsumerState<_ShowroomPlayer> {
  late PageController _pageController;
  late int _currentIndex;
  final Map<int, bool> _liked = {};

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    _pageController.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _toggleLike(int index) async {
    final video = widget.videos[index];
    final videoId = video['id'] as String;
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;

    final isLiked = _liked[index] ?? false;
    setState(() => _liked[index] = !isLiked);

    try {
      if (!isLiked) {
        await supabase
            .from('video_likes')
            .insert({'video_id': videoId, 'user_id': userId});
      } else {
        await supabase
            .from('video_likes')
            .delete()
            .eq('video_id', videoId)
            .eq('user_id', userId);
      }
    } catch (_) {
      // Revert on error
      setState(() => _liked[index] = isLiked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: PageView.builder(
        controller: _pageController,
        scrollDirection: Axis.vertical,
        onPageChanged: (i) => setState(() => _currentIndex = i),
        itemCount: widget.videos.length,
        itemBuilder: (context, i) {
          return _PlayerPage(
            video: widget.videos[i],
            isLiked: _liked[i] ?? false,
            onLike: () => _toggleLike(i),
            onBack: () => Navigator.of(context).pop(),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────
//  SINGLE PLAYER PAGE
// ─────────────────────────────────────────

class _PlayerPage extends StatelessWidget {
  final Map<String, dynamic> video;
  final bool isLiked;
  final VoidCallback onLike;
  final VoidCallback onBack;

  const _PlayerPage({
    required this.video,
    required this.isLiked,
    required this.onLike,
    required this.onBack,
  });

  String _fmt(num n) {
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }

  @override
  Widget build(BuildContext context) {
    final thumbnail = video['thumbnail_url'] as String?;
    final uploader = video['uploader'] as Map<String, dynamic>?;
    final store = video['store'] as Map<String, dynamic>?;
    final product = video['product'] as Map<String, dynamic>?;

    final avatarUrl = store?['logo_url'] ?? uploader?['avatar_url'];
    final displayName = store?['name'] ??
        uploader?['display_name'] ??
        uploader?['username'] ??
        'Unknown';
    final caption = product?['title'] ?? video['caption'] ?? '';
    final description = video['caption'] ?? '';
    final price = product?['price'];
    final currency = product?['currency'] ?? 'UGX';
    final priceText = price != null
        ? '$currency ${(price as num).toStringAsFixed(0)}'
        : null;
    final likes = _fmt((video['like_count'] as num?) ?? 0);
    final shares = _fmt((video['share_count'] as num?) ?? 0);

    return Stack(
      fit: StackFit.expand,
      children: [
        // ── Background
        thumbnail != null
            ? CachedNetworkImage(
                imageUrl: thumbnail,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) =>
                    Container(color: Colors.grey[900]),
              )
            : Container(color: Colors.grey[900]),

        // ── Gradient
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.4, 1.0],
              colors: [
                Colors.transparent,
                Colors.black.withOpacity(0.80),
              ],
            ),
          ),
        ),

        // ── Top bar
        Positioned(
          top: MediaQuery.of(context).padding.top + 8,
          left: 8,
          right: 16,
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new,
                    color: Colors.white, size: 20),
                onPressed: onBack,
              ),
              const Spacer(),
              const Icon(Icons.more_horiz, color: Colors.white, size: 24),
            ],
          ),
        ),

        // ── Bottom left — info
        Positioned(
          bottom: 40,
          left: 16,
          right: 80,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Shop/user row
              Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundImage: avatarUrl != null
                        ? NetworkImage(avatarUrl)
                        : null,
                    backgroundColor: PixelColors.darkBorder,
                    child: avatarUrl == null
                        ? const Icon(Icons.person,
                            color: Colors.white54, size: 16)
                        : null,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    displayName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Follow',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (caption.isNotEmpty)
                Text(
                  caption,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withOpacity(0.80),
                    height: 1.4,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (priceText != null) ...[
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () {},
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 10),
                    decoration: BoxDecoration(
                      color: PixelColors.orange,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.shopping_bag_outlined,
                            color: Colors.white, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          priceText,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),

        // ── Bottom right — actions
        Positioned(
          bottom: 40,
          right: 12,
          child: Column(
            children: [
              _ActionButton(
                icon: isLiked ? Icons.favorite : Icons.favorite_border,
                label: likes,
                color: isLiked ? PixelColors.error : Colors.white,
                onTap: onLike,
              ),
              const SizedBox(height: 20),
              _ActionButton(
                icon: Icons.chat_bubble_outline,
                label: 'Comment',
                color: Colors.white,
                onTap: () {},
              ),
              const SizedBox(height: 20),
              _ActionButton(
                icon: Icons.reply_outlined,
                label: shares,
                color: Colors.white,
                onTap: () {},
                flipHorizontal: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  ACTION BUTTON
// ─────────────────────────────────────────

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool flipHorizontal;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.flipHorizontal = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Transform(
            alignment: Alignment.center,
            transform: flipHorizontal
                ? (Matrix4.identity()..scale(-1.0, 1.0, 1.0))
                : Matrix4.identity(),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(height: 4),
          Text(
            label,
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