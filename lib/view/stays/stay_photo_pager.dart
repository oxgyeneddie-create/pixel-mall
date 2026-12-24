// lib/view/stays/stay_photo_pager.dart
//
// A swipeable photo strip for one room type. The first photo is the room's
// cover and is always the one shown first; any further photos the owner
// added sit behind it and are reached by swiping. One photo means no dots
// and no swiping.
//
// Pages are built lazily, so only the photo on screen (and the one being
// swiped to) is downloaded.

import 'package:flutter/material.dart';

import '../../utils/stay_theme.dart';
import 'stay_widgets.dart';

class StayPhotoPager extends StatefulWidget {
  const StayPhotoPager({
    super.key,
    required this.urls,
    this.aspectRatio = 16 / 10,
    this.radius = 16,
    this.onTap,
  });

  final List<String> urls;
  final double aspectRatio;
  final double radius;

  /// Tapping a photo (not swiping) runs this.
  final VoidCallback? onTap;

  @override
  State<StayPhotoPager> createState() => _StayPhotoPagerState();
}

class _StayPhotoPagerState extends State<StayPhotoPager> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant StayPhotoPager old) {
    super.didUpdateWidget(old);
    // The owner may remove photos while this is on screen.
    if (_index >= widget.urls.length && widget.urls.isNotEmpty) {
      _index = widget.urls.length - 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final urls = widget.urls;
    final multiple = urls.length > 1;

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: AspectRatio(
        aspectRatio: widget.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (urls.isEmpty)
              GestureDetector(
                onTap: widget.onTap,
                child: const StayPhoto(radius: 0),
              )
            else
              PageView.builder(
                controller: _controller,
                itemCount: urls.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) => Semantics(
                  label: 'Photo ${i + 1} of ${urls.length}',
                  image: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onTap,
                    child: StayPhoto(url: urls[i], radius: 0),
                  ),
                ),
              ),
            if (multiple) ...[
              Positioned(
                top: 10,
                right: 10,
                child: _Counter(current: _index + 1, total: urls.length),
              ),
              Positioned(
                bottom: 10,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < urls.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _index ? 16 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: i == _index ? Colors.white : Colors.white60,
                            borderRadius: BorderRadius.circular(3),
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
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter({required this.current, required this.total});

  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.black45,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          '$current/$total',
          style: p.meta.copyWith(color: Colors.white, fontSize: 12),
        ),
      ),
    );
  }
}
