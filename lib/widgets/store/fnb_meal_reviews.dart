// lib/widgets/store/fnb_meal_reviews.dart
//
// Reviews of one meal, shown at the bottom of its dish page.
//
//   - average and count (from the menu row, refreshed after a write)
//   - "Write a review" / "Edit your review", offered only to someone with a
//     completed order that contains the meal (the database enforces it; this
//     only decides whether to show the button)
//   - the reviews, newest first, ten at a time
//
// Cost: two requests when the dish page opens (the person's own state and the
// first ten reviews), one more per "Show more".

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/meal_review.dart';
import '../../models/menu_item.dart';
import '../../services/meal_review_service.dart';

const int _pageSize = 10;
const int _maxBodyLength = 500;

class FnbMealReviews extends StatefulWidget {
  const FnbMealReviews({super.key, required this.item, required this.isDark});

  final MenuItem item;
  final bool isDark;

  @override
  State<FnbMealReviews> createState() => _FnbMealReviewsState();
}

class _FnbMealReviewsState extends State<FnbMealReviews> {
  final List<MealReview> _reviews = [];
  MealReviewState _state = MealReviewState.none;
  late double _average = widget.item.avgRating;
  late int _count = widget.item.reviewCount;

  bool _loading = true;
  bool _loadingMore = false;
  bool _failed = false;
  bool _hasMore = false;

  bool get isDark => widget.isDark;
  String get _itemId => widget.item.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refreshSummary = false}) async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final results = await Future.wait<Object>([
        MealReviewService.instance.fetchState(_itemId),
        MealReviewService.instance
            .fetchReviews(itemId: _itemId, limit: _pageSize, offset: 0),
        if (refreshSummary) MealReviewService.instance.fetchSummary(_itemId),
      ]);
      if (!mounted) return;
      final page = results[1] as List<MealReview>;
      setState(() {
        _state = results[0] as MealReviewState;
        _reviews
          ..clear()
          ..addAll(page);
        _hasMore = page.length == _pageSize;
        if (refreshSummary) {
          final summary = results[2] as ({double average, int count});
          _average = summary.average;
          _count = summary.count;
        }
        _loading = false;
      });
    } catch (e, st) {
      debugPrint('FnbMealReviews: load failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await MealReviewService.instance.fetchReviews(
        itemId: _itemId,
        limit: _pageSize,
        offset: _reviews.length,
      );
      if (!mounted) return;
      setState(() {
        _reviews.addAll(page);
        _hasMore = page.length == _pageSize;
        _loadingMore = false;
      });
    } catch (e, st) {
      debugPrint('FnbMealReviews: load more failed: $e\n$st');
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't load more reviews.")),
        );
    }
  }

  Future<void> _openEditor() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor:
          isDark ? PixelColors.darkSurface : PixelColors.lightBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ReviewSheet(
        itemId: _itemId,
        mealName: widget.item.name,
        initialRating: _state.myRating ?? 0,
        initialBody: _state.myBody ?? '',
        isEdit: _state.hasReviewed,
        isDark: isDark,
      ),
    );
    if (changed == true) _load(refreshSummary: true);
  }

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Reviews',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const Spacer(),
            if (_count > 0) ...[
              const Icon(Icons.star_rounded, size: 18, color: Colors.amber),
              const SizedBox(width: 3),
              Text(
                '${_average.toStringAsFixed(1)} · '
                '${_count == 1 ? '1 review' : '$_count reviews'}',
                style: TextStyle(fontSize: 13, color: textSecond),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: PixelColors.primary,
                ),
              ),
            ),
          )
        else if (_failed)
          Row(
            children: [
              Expanded(
                child: Text(
                  "Couldn't load reviews.",
                  style: TextStyle(fontSize: 14, color: textSecond),
                ),
              ),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ],
          )
        else ...[
          if (_state.canReview)
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                onPressed: _openEditor,
                style: OutlinedButton.styleFrom(
                  foregroundColor: PixelColors.primary,
                  side: const BorderSide(color: PixelColors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  _state.hasReviewed ? 'Edit your review' : 'Write a review',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            )
          else if (!_state.isOwner)
            Text(
              'Only people who have received this meal can review it.',
              style: TextStyle(fontSize: 13, color: textSecond),
            ),
          if (_reviews.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'No reviews yet.',
                style: TextStyle(fontSize: 14, color: textSecond),
              ),
            )
          else
            for (var i = 0; i < _reviews.length; i++) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: border),
              _ReviewTile(review: _reviews[i], isDark: isDark),
            ],
          if (_hasMore)
            Center(
              child: TextButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: _loadingMore
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Show more reviews'),
              ),
            ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────
//  REVIEW TILE
// ─────────────────────────────────────────

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.review, required this.isDark});

  final MealReview review;
  final bool isDark;

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String? get _date {
    final d = review.createdAt;
    if (d == null) return null;
    final text = '${d.day} ${_months[d.month - 1]} ${d.year}';
    return review.editedAt == null ? text : '$text · edited';
  }

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final name = review.isMine ? 'You' : review.reviewerName;
    final avatar = review.reviewerAvatar;
    final date = _date;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: border,
            backgroundImage: (avatar == null || avatar.isEmpty)
                ? null
                : CachedNetworkImageProvider(avatar),
            child: (avatar == null || avatar.isEmpty)
                ? Text(
                    name.isEmpty ? '?' : name[0].toUpperCase(),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    _Stars(rating: review.rating, size: 14),
                    if (date != null) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          date,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: textSecond),
                        ),
                      ),
                    ],
                  ],
                ),
                if (review.body.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    review.body,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      color: textPrimary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.rating, required this.size});

  final int rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$rating out of 5 stars',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 1; i <= 5; i++)
              Icon(
                i <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
                size: size,
                color: Colors.amber,
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  REVIEW SHEET
// ─────────────────────────────────────────

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({
    required this.itemId,
    required this.mealName,
    required this.initialRating,
    required this.initialBody,
    required this.isEdit,
    required this.isDark,
  });

  final String itemId;
  final String mealName;
  final int initialRating;
  final String initialBody;
  final bool isEdit;
  final bool isDark;

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late int _rating = widget.initialRating;
  late final TextEditingController _body =
      TextEditingController(text: widget.initialBody);
  bool _saving = false;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_rating == 0 || _saving) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      await MealReviewService.instance.submit(
        itemId: widget.itemId,
        rating: _rating,
        body: _body.text,
      );
      navigator.pop(true);
    } on MealReviewException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e, st) {
      debugPrint('FnbMealReviews: save failed: $e\n$st');
      if (!mounted) return;
      setState(() => _saving = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't save your review.")),
        );
    }
  }

  Future<void> _delete() async {
    if (_saving) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      await MealReviewService.instance.delete(widget.itemId);
      navigator.pop(true);
    } on MealReviewException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e, st) {
      debugPrint('FnbMealReviews: delete failed: $e\n$st');
      if (!mounted) return;
      setState(() => _saving = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't delete your review.")),
        );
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

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.isEdit ? 'Edit your review' : 'Review ${widget.mealName}',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  Semantics(
                    button: true,
                    selected: i == _rating,
                    label: '$i ${i == 1 ? 'star' : 'stars'}',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _rating = i),
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(
                          i <= _rating
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 36,
                          color: Colors.amber,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _body,
              maxLines: 4,
              minLines: 3,
              maxLength: _maxBodyLength,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(fontSize: 15, color: textPrimary),
              decoration: InputDecoration(
                hintText: 'What was it like? (optional)',
                hintStyle: TextStyle(color: textSecond),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: PixelColors.primary),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: (_rating == 0 || _saving) ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: PixelColors.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: border,
                  disabledForegroundColor: textSecond,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        widget.isEdit ? 'Save changes' : 'Post review',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
            if (widget.isEdit)
              Center(
                child: TextButton(
                  onPressed: _saving ? null : _delete,
                  child: const Text(
                    'Delete my review',
                    style: TextStyle(color: PixelColors.error),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
