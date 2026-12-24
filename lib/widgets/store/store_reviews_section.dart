// lib/widgets/store/store_reviews_section.dart
//
// Reviews block for the store page:
//   - rating summary (average, count, 1-5 star breakdown)
//   - write / edit / delete your own review
//   - list of reviews (newest or most helpful), with Like on each
//   - "Show more" paging: 5 first, then 10 at a time
//
// All reads go through the get_store_review_summary / get_store_reviews RPCs
// so reviewer names and avatars come back without exposing the users table.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../services/store_page_service.dart';

/// Also watched by the store page to learn whether the viewer owns the store.
final reviewSummaryProvider =
    FutureProvider.autoDispose.family<ReviewSummary, String>(
  (ref, storeId) => StorePageService.instance.fetchReviewSummary(storeId),
);

class StoreReviewsSection extends ConsumerStatefulWidget {
  const StoreReviewsSection({
    super.key,
    required this.storeId,
    required this.isDark,
    this.topPadding = 28,
  });

  final String storeId;
  final bool isDark;

  /// Space above the block's title. Pages that separate blocks with a
  /// divider pass a smaller value.
  final double topPadding;

  @override
  ConsumerState<StoreReviewsSection> createState() =>
      _StoreReviewsSectionState();
}

class _StoreReviewsSectionState extends ConsumerState<StoreReviewsSection> {
  static const int _firstPage = 5;
  static const int _nextPage = 10;

  final List<StoreReview> _reviews = [];
  String _sort = 'recent';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _error;

  Color get _textPrimary => widget.isDark
      ? PixelColors.darkTextPrimary
      : PixelColors.lightTextPrimary;
  Color get _textSecond =>
      widget.isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
  Color get _surface =>
      widget.isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
  Color get _border =>
      widget.isDark ? PixelColors.darkBorder : PixelColors.lightBorder;

  @override
  void initState() {
    super.initState();
    _loadFirst();
  }

  // ── Loading ───────────────────────────────────────────────────

  Future<void> _loadFirst() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await StorePageService.instance.fetchReviews(
        storeId: widget.storeId,
        limit: _firstPage,
        offset: 0,
        sort: _sort,
      );
      if (!mounted) return;
      setState(() {
        _reviews
          ..clear()
          ..addAll(rows);
        _hasMore = rows.length == _firstPage;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final rows = await StorePageService.instance.fetchReviews(
        storeId: widget.storeId,
        limit: _nextPage,
        offset: _reviews.length,
        sort: _sort,
      );
      if (!mounted) return;
      setState(() {
        _reviews.addAll(rows);
        _hasMore = rows.length == _nextPage;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  Future<void> _refreshAll() async {
    ref.invalidate(reviewSummaryProvider(widget.storeId));
    await _loadFirst();
  }

  void _setSort(String sort) {
    if (_sort == sort) return;
    setState(() => _sort = sort);
    _loadFirst();
  }

  // ── Actions ───────────────────────────────────────────────────

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openEditor({String? reviewId}) async {
    var rating = 0;
    var body = '';

    if (reviewId != null) {
      try {
        final existing = await StorePageService.instance.fetchReview(reviewId);
        rating = existing.rating;
        body = existing.body;
      } catch (e) {
        _snack(e.toString());
        return;
      }
    }
    if (!mounted) return;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ReviewSheet(
        storeId: widget.storeId,
        reviewId: reviewId,
        initialRating: rating,
        initialBody: body,
        isDark: widget.isDark,
      ),
    );

    if (saved == true) await _refreshAll();
  }

  Future<void> _confirmDelete(String reviewId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete your review?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: PixelColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await StorePageService.instance.deleteReview(reviewId);
      await _refreshAll();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _toggleLike(int index) async {
    final review = _reviews[index];
    if (review.isMine) return;

    // Optimistic update, reverted if the call fails.
    setState(() {
      _reviews[index] = review.copyWith(
        likedByMe: !review.likedByMe,
        likeCount: review.likeCount + (review.likedByMe ? -1 : 1),
      );
    });

    try {
      await StorePageService.instance.toggleReviewLike(review.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _reviews[index] = review);
      _snack(e.toString());
    }
  }

  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final summary =
        ref.watch(reviewSummaryProvider(widget.storeId)).valueOrNull ??
            ReviewSummary.empty;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, widget.topPadding, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Reviews',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          _buildSummary(summary),
          const SizedBox(height: 12),
          _buildOwnReviewBar(summary),
          if (summary.count > 1) ...[
            const SizedBox(height: 12),
            _buildSortToggle(),
          ],
          const SizedBox(height: 8),
          _buildList(),
        ],
      ),
    );
  }

  Widget _buildSummary(ReviewSummary summary) {
    if (summary.count == 0) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: _cardDecoration(),
        child: Text(
          'No reviews yet',
          style: TextStyle(fontSize: 13, color: _textSecond),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                summary.average.toStringAsFixed(1),
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 4),
              _Stars(rating: summary.average, size: 14),
              const SizedBox(height: 4),
              Text(
                summary.count == 1 ? '1 review' : '${summary.count} reviews',
                style: TextStyle(fontSize: 12, color: _textSecond),
              ),
            ],
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              children: [
                for (var star = 5; star >= 1; star--)
                  _StarBar(
                    star: star,
                    fraction: summary.stars[star - 1] / summary.count,
                    count: summary.stars[star - 1],
                    track: _border,
                    textColor: _textSecond,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOwnReviewBar(ReviewSummary summary) {
    if (summary.isOwnStore) return const SizedBox.shrink();

    final myId = summary.myReviewId;
    if (myId == null) {
      return SizedBox(
        width: double.infinity,
        height: 44,
        child: OutlinedButton.icon(
          onPressed: () => _openEditor(),
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: const Text(
            'Write a review',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: PixelColors.orange,
            side: const BorderSide(color: PixelColors.orange),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        Text(
          'Your review',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: _textPrimary,
          ),
        ),
        const Spacer(),
        TextButton(
          onPressed: () => _openEditor(reviewId: myId),
          style: TextButton.styleFrom(foregroundColor: PixelColors.orange),
          child: const Text('Edit'),
        ),
        TextButton(
          onPressed: () => _confirmDelete(myId),
          style: TextButton.styleFrom(foregroundColor: PixelColors.error),
          child: const Text('Delete'),
        ),
      ],
    );
  }

  Widget _buildSortToggle() {
    Widget pill(String label, String value) {
      final active = _sort == value;
      return GestureDetector(
        onTap: () => _setSort(value),
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: active ? PixelColors.orange : _surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active ? PixelColors.orange : _border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : _textSecond,
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        pill('Newest', 'recent'),
        pill('Most helpful', 'helpful'),
      ],
    );
  }

  Widget _buildList() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: CircularProgressIndicator(color: PixelColors.orange),
        ),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Text(
              "Couldn't load reviews",
              style: TextStyle(fontSize: 13, color: _textSecond),
            ),
            TextButton(
              onPressed: _loadFirst,
              style: TextButton.styleFrom(foregroundColor: PixelColors.orange),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    if (_reviews.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        for (var i = 0; i < _reviews.length; i++)
          _ReviewTile(
            review: _reviews[i],
            isDark: widget.isDark,
            onLike: () => _toggleLike(i),
          ),
        if (_hasMore)
          TextButton(
            onPressed: _loadingMore ? null : _loadMore,
            style: TextButton.styleFrom(foregroundColor: PixelColors.orange),
            child: _loadingMore
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: PixelColors.orange,
                    ),
                  )
                : const Text('Show more reviews'),
          ),
      ],
    );
  }

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      );
}

// ─────────────────────────────────────────
//  REVIEW TILE
// ─────────────────────────────────────────

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({
    required this.review,
    required this.isDark,
    required this.onLike,
  });

  final StoreReview review;
  final bool isDark;
  final VoidCallback onLike;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final surface = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;

    final posted = review.createdAt == null ? '' : _ago(review.createdAt!);
    final meta = review.editedAt == null ? posted : '$posted · edited';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Avatar(
                name: review.reviewerName,
                url: review.reviewerAvatar,
                border: border,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      review.isMine ? 'You' : review.reviewerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    if (meta.isNotEmpty)
                      Text(
                        meta,
                        style: TextStyle(fontSize: 11, color: textSecond),
                      ),
                  ],
                ),
              ),
              _Stars(rating: review.rating.toDouble(), size: 13),
            ],
          ),
          if (review.body.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              review.body,
              style: TextStyle(fontSize: 13.5, height: 1.4, color: textPrimary),
            ),
          ],
          const SizedBox(height: 8),
          _LikeButton(
            liked: review.likedByMe,
            count: review.likeCount,
            enabled: !review.isMine,
            idleColor: textSecond,
            onTap: onLike,
          ),
        ],
      ),
    );
  }
}

class _LikeButton extends StatelessWidget {
  const _LikeButton({
    required this.liked,
    required this.count,
    required this.enabled,
    required this.idleColor,
    required this.onTap,
  });

  final bool liked;
  final int count;
  final bool enabled;
  final Color idleColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Your own review shows the count only, and nothing at all while it has
    // no likes.
    if (!enabled && count == 0) return const SizedBox.shrink();

    final color = liked ? PixelColors.orange : idleColor;

    return Semantics(
      button: enabled,
      label: liked ? 'Remove like' : 'Like this review',
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                liked ? Icons.favorite : Icons.favorite_border,
                size: 18,
                color: color,
              ),
              if (count > 0) ...[
                const SizedBox(width: 6),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.url, required this.border});

  final String name;
  final String? url;
  final Color border;

  @override
  Widget build(BuildContext context) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    final fallback = ColoredBox(
      color: PixelColors.orange,
      child: Center(
        child: Text(
          initial,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );

    return SizedBox(
      width: 36,
      height: 36,
      child: ClipOval(
        child: url == null || url!.isEmpty
            ? fallback
            : CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                memCacheWidth: 120,
                placeholder: (_, __) => ColoredBox(color: border),
                errorWidget: (_, __, ___) => fallback,
              ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  STARS + BARS
// ─────────────────────────────────────────

class _Stars extends StatelessWidget {
  const _Stars({required this.rating, required this.size});

  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            rating >= i
                ? Icons.star_rounded
                : (rating >= i - 0.5
                    ? Icons.star_half_rounded
                    : Icons.star_outline_rounded),
            size: size,
            color: PixelColors.orange,
          ),
      ],
    );
  }
}

class _StarBar extends StatelessWidget {
  const _StarBar({
    required this.star,
    required this.fraction,
    required this.count,
    required this.track,
    required this.textColor,
  });

  final int star;
  final double fraction;
  final int count;
  final Color track;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 10,
            child: Text(
              '$star',
              style: TextStyle(fontSize: 11, color: textColor),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: fraction.clamp(0.0, 1.0).toDouble(),
                minHeight: 6,
                backgroundColor: track,
                valueColor:
                    const AlwaysStoppedAnimation<Color>(PixelColors.orange),
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 22,
            child: Text(
              '$count',
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 11, color: textColor),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  WRITE / EDIT SHEET
// ─────────────────────────────────────────

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({
    required this.storeId,
    required this.reviewId,
    required this.initialRating,
    required this.initialBody,
    required this.isDark,
  });

  final String storeId;

  /// Null when writing a new review.
  final String? reviewId;
  final int initialRating;
  final String initialBody;
  final bool isDark;

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late int _rating = widget.initialRating;
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialBody);

  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_rating == 0) {
      setState(() => _error = 'Pick a star rating first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final service = StorePageService.instance;
      if (widget.reviewId == null) {
        await service.submitReview(
          storeId: widget.storeId,
          rating: _rating,
          body: _controller.text,
        );
      } else {
        await service.updateReview(
          reviewId: widget.reviewId!,
          rating: _rating,
          body: _controller.text,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final background =
        isDark ? PixelColors.darkBackground : PixelColors.lightBackground;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.reviewId == null ? 'Write a review' : 'Edit your review',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (var i = 1; i <= 5; i++)
                  Semantics(
                    button: true,
                    label: '$i star${i == 1 ? '' : 's'}',
                    child: GestureDetector(
                      onTap: () => setState(() => _rating = i),
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(
                          i <= _rating
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 34,
                          color: PixelColors.orange,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              maxLines: 4,
              maxLength: 500,
              style: TextStyle(fontSize: 14, color: textPrimary),
              decoration: InputDecoration(
                hintText: 'Share your experience (optional)',
                hintStyle: TextStyle(color: textSecond),
                filled: true,
                fillColor: background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: PixelColors.orange),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(
                _error!,
                style: const TextStyle(fontSize: 12, color: PixelColors.error),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _busy ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: PixelColors.orange,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        widget.reviewId == null
                            ? 'Post review'
                            : 'Save changes',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  HELPERS
// ─────────────────────────────────────────

String _ago(DateTime when) {
  final diff = DateTime.now().difference(when);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  if (diff.inDays < 30) return '${diff.inDays ~/ 7}w ago';
  if (diff.inDays < 365) return '${diff.inDays ~/ 30}mo ago';
  return '${diff.inDays ~/ 365}y ago';
}
