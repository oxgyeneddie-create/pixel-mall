// lib/view/showroom_view.dart
//
// Showroom landing page (dark): Stores I follow, Explore, Service Center.
// Tapping a video opens the full-screen player at that video, and you swipe
// through the rest of that row.
//
// Nothing is fetched until the tab is first opened (MainShell keeps every tab
// alive in an IndexedStack). Pull down to refresh.
//
// News and Pixel Mall Feed are next (they need admin-posted content).
// Display-only: uploading lives in the store and service dashboards.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_theme.dart';
import '../models/video_model.dart';
import '../services/showroom_service.dart';
import '../widgets/showroom/showroom_cards.dart';
import 'showroom_player_screen.dart';
import 'store_public_page.dart';

class ShowroomView extends StatefulWidget {
  const ShowroomView({super.key, this.isActive = true});

  /// True while the Showroom tab is the selected tab.
  final bool isActive;

  @override
  State<ShowroomView> createState() => _ShowroomViewState();
}

class _ShowroomViewState extends State<ShowroomView> {
  ShowroomLanding? _data;
  bool _started = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.isActive) _start();
  }

  @override
  void didUpdateWidget(ShowroomView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) _start();
  }

  void _start() {
    if (_started) return;
    _started = true;
    unawaited(_load());
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await ShowroomService.instance.fetchLanding();
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
        _error = null;
      });
    } on ShowroomException catch (e) {
      if (!mounted) return;
      if (silent && _data != null) {
        // Keep what is on screen; just tell the user the refresh failed.
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(e.message)));
        return;
      }
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  // ── Navigation ────────────────────────────────────────────────

  void _openPlayer(List<ShowroomVideo> videos, int index) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ShowroomPlayerScreen(
          videos: videos,
          initialIndex: index,
          onVideoChanged: _applyUpdate,
        ),
      ),
    );
  }

  void _openStore(String storeId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StorePublicPage(storeId: storeId),
      ),
    );
  }

  /// Keeps like counts on the cards in sync with changes made in the player.
  void _applyUpdate(ShowroomVideo updated) {
    final data = _data;
    if (!mounted || data == null) return;
    setState(() => _data = data.replaceVideo(updated));
  }

  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: PixelColors.darkBackground,
        body: RefreshIndicator(
          color: PixelColors.orange,
          backgroundColor: PixelColors.darkSurface,
          onRefresh: () => _load(silent: true),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              const SliverToBoxAdapter(child: _Header()),
              ..._buildSections(),
              SliverToBoxAdapter(
                  child: SizedBox(
                      height: 32 + MediaQuery.paddingOf(context).bottom)),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSections() {
    final data = _data;

    if (data == null) {
      if (_loading) return const [SliverToBoxAdapter(child: _Skeleton())];
      return [
        SliverToBoxAdapter(
          child: _Message(
            icon: Icons.wifi_off_rounded,
            title: _error ?? 'Could not load Showroom.',
            actionLabel: 'Retry',
            onAction: _load,
          ),
        ),
      ];
    }

    if (data.isEmpty) {
      return [
        const SliverToBoxAdapter(
          child: _Message(
            icon: Icons.play_circle_outline,
            title: 'No videos yet',
            subtitle: 'Shops and service providers post their videos here.',
          ),
        ),
      ];
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final cardWidth = (screenWidth - 32) / 2.45;
    final cardHeight = cardWidth * 1.5;

    return [
      if (data.followedStores.isNotEmpty) ...[
        const SliverToBoxAdapter(
            child: ShowroomSectionTitle('Stores I follow')),
        SliverToBoxAdapter(
          child: _HorizontalRow(
            height: 118,
            itemCount: data.followedStores.length,
            itemBuilder: (_, i) => ShowroomStoreCard(
              store: data.followedStores[i],
              onTap: () => _openStore(data.followedStores[i].id),
            ),
          ),
        ),
      ],
      if (data.explore.isNotEmpty) ...[
        const SliverToBoxAdapter(child: ShowroomSectionTitle('Explore')),
        SliverToBoxAdapter(
          child: _HorizontalRow(
            height: cardHeight,
            itemCount: data.explore.length,
            itemBuilder: (_, i) => ShowroomVideoCard(
              video: data.explore[i],
              width: cardWidth,
              height: cardHeight,
              onTap: () => _openPlayer(data.explore, i),
            ),
          ),
        ),
      ],
      if (data.services.isNotEmpty) ...[
        const SliverToBoxAdapter(child: ShowroomSectionTitle('Service Center')),
        SliverToBoxAdapter(
          child: _HorizontalRow(
            height: cardHeight,
            itemCount: data.services.length,
            itemBuilder: (_, i) => ShowroomVideoCard(
              video: data.services[i],
              width: cardWidth,
              height: cardHeight,
              onTap: () => _openPlayer(data.services, i),
            ),
          ),
        ),
      ],
    ];
  }
}

// ─────────────────────────────────────────
//  PIECES
// ─────────────────────────────────────────

/// Title sits low in a tall bar with open space above it, like Talent.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, topInset + 44, 16, 0),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Showroom',
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
              color: PixelColors.darkTextPrimary,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Discover  •  Shop  •  Watch',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: PixelColors.darkTextSecond,
            ),
          ),
        ],
      ),
    );
  }
}

class _HorizontalRow extends StatelessWidget {
  const _HorizontalRow({
    required this.height,
    required this.itemCount,
    required this.itemBuilder,
  });

  final double height;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: itemCount,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: itemBuilder,
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final w = (MediaQuery.of(context).size.width - 32) / 2.45;
    Widget row(double h) => SizedBox(
          height: h,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: 3,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, __) => Container(
              width: w,
              decoration: BoxDecoration(
                color: PixelColors.darkSurface,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        );
    return Column(
      children: [
        const SizedBox(height: 28),
        row(w * 1.5),
        const SizedBox(height: 28),
        row(w * 1.5),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 72, 32, 0),
      child: Column(
        children: [
          Icon(icon, size: 52, color: PixelColors.darkTextSecond),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: PixelColors.darkTextPrimary,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: PixelColors.darkTextSecond,
              ),
            ),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: PixelColors.orange,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
