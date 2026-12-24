// lib/utils/photo_shape.dart
//
// The panel under a photo curves up over it; the photo itself stays flat.

import 'package:flutter/widgets.dart';

const double kPhotoRadius = 28;

const BorderRadius kPhotoTop =
    BorderRadius.vertical(top: Radius.circular(kPhotoRadius));

/// The curved top edge of a panel, laid over the bottom of the photo above it.
/// Use inside a [Stack]; [color] must match the panel.
class SheetLip extends StatelessWidget {
  const SheetLip({super.key, required this.color, this.top});

  final Color color;

  /// Distance from the top of the stack. Null pins the lip to the bottom.
  final double? top;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      top: top,
      bottom: top == null ? 0 : null,
      height: kPhotoRadius,
      child: DecoratedBox(
        decoration: BoxDecoration(color: color, borderRadius: kPhotoTop),
      ),
    );
  }
}
