// lib/utils/photo_shape.dart
//
// One corner size for photo cards and photo headers, so they can't drift apart.

import 'package:flutter/widgets.dart';

const double kPhotoRadius = 28;

/// Headers: rounded at the top, flat where they meet the page.
const BorderRadius kPhotoTop =
    BorderRadius.vertical(top: Radius.circular(kPhotoRadius));
