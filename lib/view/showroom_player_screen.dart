// lib/view/showroom_player_screen.dart
//
// Full-screen vertical video player, opened from the Showroom landing page
// at the tapped video; swipe up and down through the same row.
//
// Cost and performance rules:
//   * At most two video controllers exist at a time: the visible video and
//     the next one. Everything else is disposed.
//   * Playback pauses when the app is backgrounded or a page, sheet or chat
//     is opened on top, and resumes on return.
//
// Display-only: uploading lives in the store and service dashboards.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../models/video_model.dart';
import '../services/chat_service.dart';
import '../services/showroom_service.dart';
import '../widgets/showroom/showroom_video_page.dart';
import '../widgets/store/store_message_sheet.dart';
import 'chat/chat_screen.dart';
import 'product_detail_screen.dart';
import 'store_public_page.dart';

class ShowroomPlayerScreen extends StatefulWidget {
  const ShowroomPlayerScreen({
    super.key,
    required this.videos,
    required this.initialIndex,
    this.onVideoChanged,
  });

  final List<ShowroomVideo> videos;
  final int initialIndex;

  /// Called after a like changes, so the landing page cards stay in sync.
  final ValueChanged<ShowroomVideo>? onVideoChanged;

  @override
  State<ShowroomPlayerScreen> createState() => _ShowroomPlayerScreenState();
}

class _ShowroomPlayerScreenState extends State<ShowroomPlayerScreen>
    with WidgetsBindingObserver {
  late final PageController _pageController;
  late final List<ShowroomVideo> _videos;

  final Map<int, VideoPlayerController> _controllers = {};
  final Set<int> _failed = {};
  final Map<String, bool> _following = {};
  final Set<String> _likeBusy = {};
  final Set<String> _followBusy = {};

  late int _index;
  bool _appResumed = true;
  bool _routeOpen = false;
  bool _userPaused = false;

  bool get _shouldPlay => _appResumed && !_routeOpen;

  // ── Lifecycle ─────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _videos = List.of(widget.videos);
    _index = widget.initialIndex.clamp(0, math.max(0, _videos.length - 1));
    _pageController = PageController(initialPage: _index);
    WidgetsBinding.instance.addObserver(this);
    _warmUp(_index);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    _syncPlayback();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final c in _controllers.values) {
      unawaited(c.dispose());
    }
    _controllers.clear();
    _pageController.dispose();
    super.dispose();
  }

  // ── Video controllers ─────────────────────────────────────────

  void _warmUp(int index) {
    unawaited(_ensureController(index));
    unawaited(_ensureController(index + 1));
    unawaited(_loadFollowState(index));
  }

  Future<void> _ensureController(int i) async {
    if (i < 0 || i >= _videos.length || _controllers.containsKey(i)) return;

    VideoPlayerController? controller;
    try {
      controller =
          VideoPlayerController.networkUrl(Uri.parse(_videos[i].streamUrl));
      _controllers[i] = controller;
      _failed.remove(i);
      await controller.initialize();
      // Disposed (and removed) while initialising: whoever removed it
      // already disposed it.
      if (!mounted || _controllers[i] != controller) return;
      await controller.setLooping(true);
      _syncPlayback();
      setState(() {});
    } catch (e, st) {
      debugPrint('Showroom: could not play ${_videos[i].id}: $e\n$st');
      if (controller != null && _controllers[i] == controller) {
        _controllers.remove(i);
        unawaited(controller.dispose());
      }
      if (mounted) setState(() => _failed.add(i));
    }
  }

  void _trimControllers() {
    final stale =
        _controllers.keys.where((k) => k != _index && k != _index + 1).toList();
    for (final k in stale) {
      final c = _controllers.remove(k);
      if (c != null) unawaited(c.dispose());
    }
  }

  void _syncPlayback() {
    _controllers.forEach((i, c) {
      if (!c.value.isInitialized) return;
      final shouldRun = i == _index && _shouldPlay && !_userPaused;
      if (shouldRun && !c.value.isPlaying) unawaited(c.play());
      if (!shouldRun && c.value.isPlaying) unawaited(c.pause());
    });
  }

  void _retryVideo(int i) {
    final old = _controllers.remove(i);
    if (old != null) unawaited(old.dispose());
    setState(() => _failed.remove(i));
    unawaited(_ensureController(i));
  }

  // ── Interaction ───────────────────────────────────────────────

  void _onPageChanged(int i) {
    setState(() {
      _index = i;
      _userPaused = false;
    });
    _trimControllers();
    _warmUp(i);
    _syncPlayback();
  }

  void _togglePlay() {
    final c = _controllers[_index];
    if (c == null || !c.value.isInitialized) return;
    setState(() => _userPaused = !_userPaused);
    _syncPlayback();
  }

  Future<void> _toggleLike(int i) async {
    final video = _videos[i];
    if (_likeBusy.contains(video.id)) return;
    _likeBusy.add(video.id);

    final nextLiked = !video.isLiked;
    final delta = nextLiked ? 1 : -1;
    final optimistic = video.copyWith(
      isLiked: nextLiked,
      likeCount: math.max(0, video.likeCount + delta),
    );
    setState(() => _videos[i] = optimistic);
    widget.onVideoChanged?.call(optimistic);

    try {
      await ShowroomService.instance.setLiked(video.id, nextLiked);
    } on ShowroomException catch (e) {
      if (mounted) {
        setState(() => _videos[i] = video);
        widget.onVideoChanged?.call(video);
        _toast(e.message);
      }
    } finally {
      _likeBusy.remove(video.id);
    }
  }

  Future<void> _loadFollowState(int i) async {
    if (i < 0 || i >= _videos.length) return;
    final storeId = _videos[i].storeId;
    if (storeId == null || _following.containsKey(storeId)) return;
    try {
      final following =
          await ShowroomService.instance.isFollowingStore(storeId);
      if (!mounted || following == null) return;
      setState(() => _following[storeId] = following);
    } on ShowroomException catch (e) {
      debugPrint('Showroom: follow state failed: ${e.message}');
    }
  }

  Future<void> _toggleFollow(int i) async {
    final storeId = _videos[i].storeId;
    if (storeId == null || _followBusy.contains(storeId)) return;
    if (!ShowroomService.instance.isSignedIn) {
      _toast('Sign in from the Profile tab to follow stores.');
      return;
    }
    _followBusy.add(storeId);

    final was = _following[storeId] ?? false;
    setState(() => _following[storeId] = !was);

    try {
      await ShowroomService.instance.toggleFollowStore(storeId);
    } on ShowroomException catch (e) {
      if (mounted) {
        setState(() => _following[storeId] = was);
        _toast(e.message);
      }
    } finally {
      _followBusy.remove(storeId);
    }
  }

  /// Runs [action] (push a page, show a sheet) with playback paused, and
  /// resumes when it finishes.
  Future<void> _withPaused(Future<void> Function() action) async {
    setState(() => _routeOpen = true);
    _syncPlayback();
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() => _routeOpen = false);
        _syncPlayback();
      }
    }
  }

  Future<void> _openStore(String storeId) => _withPaused(
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => StorePublicPage(storeId: storeId),
          ),
        ),
      );

  Future<void> _openProduct(String productId) => _withPaused(
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ProductDetailScreen(productId: productId),
          ),
        ),
      );

  /// Store videos go through the store's Message sheet. Service videos have
  /// no store, so they message the uploader directly.
  Future<void> _messageSeller(ShowroomVideo video) {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final store = video.store;

    return _withPaused(() async {
      if (store != null) {
        await showStoreMessageSheet(
          context,
          storeId: store.id,
          storeName: store.name,
          storeLogoUrl: store.logoUrl,
          isDark: true,
          // WhatsApp is only offered on the store page, where the seller's
          // own opt-in setting is available. Here it is in-app chat only.
          whatsappNumber: null,
        );
        return;
      }
      try {
        final conversationId =
            await ChatService.instance.startWithUser(video.uploaderId);
        await navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => ChatScreen(
              conversationId: conversationId,
              title: video.authorName,
              avatarUrl: video.authorAvatarUrl,
            ),
          ),
        );
      } on ChatException catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            PageView.builder(
              controller: _pageController,
              scrollDirection: Axis.vertical,
              onPageChanged: _onPageChanged,
              itemCount: _videos.length,
              itemBuilder: (context, i) {
                final video = _videos[i];
                final storeId = video.storeId;
                final product = video.product;
                return ShowroomVideoPage(
                  key: ValueKey(video.id),
                  video: video,
                  controller: _controllers[i],
                  hasFailed: _failed.contains(i),
                  isPaused: i == _index && _userPaused,
                  isFollowing:
                      storeId != null && (_following[storeId] ?? false),
                  onTogglePlay: _togglePlay,
                  onLike: () => _toggleLike(i),
                  onFollow: () => _toggleFollow(i),
                  onOpenStore: () {
                    if (storeId != null) _openStore(storeId);
                  },
                  onMessage: () => _messageSeller(video),
                  onShop: () {
                    if (product != null) _openProduct(product.id);
                  },
                  onRetry: () => _retryVideo(i),
                );
              },
            ),
            Positioned(
              top: topInset + 8,
              left: 12,
              child: Semantics(
                button: true,
                label: 'Back',
                child: GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0x73000000),
                    ),
                    child: const Icon(Icons.arrow_back_ios_new_rounded,
                        size: 18, color: Colors.white),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
