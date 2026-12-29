// lib/widgets/service/art_header.dart
//
// A tall page header where a picture stands in for the title. It shrinks to a
// normal bar with the title in words once the person scrolls.
//
// The pictures are 4:3 (1080 x 810 WebP) in the public `stay-assets` bucket,
// so they can change without a release. Phones keep their copy, so a changed
// picture needs a new file name (-v2).

import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/stay_assets.dart';
import '../../utils/stay_theme.dart';
import '../../utils/photo_shape.dart';

class ArtHeader {
  const ArtHeader(this.file, this.color);

  final String file;

  /// The picture's own background colour, so its edges disappear.
  final Color color;

  static const rides = ArtHeader('header-rides-v1.webp', Color(0xFFFECEF6));
  static const kulya = ArtHeader('header-kulya-v1.webp', Color(0xFFFAFAFA));
  static const education =
      ArtHeader('header-education-v1.webp', Color(0xFFE6E6E6));
}

class ArtHeaderSliver extends StatelessWidget {
  const ArtHeaderSliver({
    super.key,
    required this.title,
    required this.art,
    this.action,
    this.sheetColor,
    this.artInset = 0,
  });

  /// Pushes the picture down so it clears the [action] button.
  final double artInset;

  /// Sits top right, on the picture and on the collapsed bar.
  final Widget? action;

  final String title;
  final ArtHeader art;

  /// The page's background, for the curved edge. Defaults to the Stays one.
  final Color? sheetColor;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final media = MediaQuery.of(context);
    // Full picture on phones; capped so it never swallows a tablet.
    final height = math.min(media.size.width * 0.75, 340.0) + artInset;
    final collapsed = media.padding.top + kToolbarHeight + kPhotoRadius;
    // The art backgrounds are all light, so ink stays dark in both themes.
    final ink = StayPalette.light.text;

    return SliverAppBar(
      pinned: true,
      expandedHeight: height + kPhotoRadius,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(kPhotoRadius),
        child: Container(
          height: kPhotoRadius,
          decoration: BoxDecoration(
            color: sheetColor ?? p.bg,
            borderRadius: kPhotoTop,
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 10,
                offset: Offset(0, -3),
              ),
            ],
          ),
        ),
      ),
      backgroundColor: art.color,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      leading: IconButton(
        tooltip: 'Back',
        icon: Icon(Icons.arrow_back, color: ink),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      actions: [if (action != null) action!],
      flexibleSpace: LayoutBuilder(
        builder: (context, box) {
          // 1 when fully open, 0 when collapsed.
          final open = ((box.maxHeight - collapsed) /
                  math.max(
                    1,
                    height + kPhotoRadius + media.padding.top - collapsed,
                  ))
              .clamp(0.0, 1.0);
          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                top: media.padding.top + artInset,
                left: 0,
                right: 0,
                // The curve only laps the picture's plain lower margin.
                bottom: kPhotoRadius - 12,
                child: Opacity(
                  opacity: open,
                  child: CachedNetworkImage(
                    imageUrl: StayAssets.url(art.file),
                    fit: BoxFit.contain,
                    memCacheWidth: 1080,
                    imageBuilder: (context, image) => Semantics(
                      header: true,
                      label: title,
                      child: Image(image: image, fit: BoxFit.contain),
                    ),
                    errorWidget: (_, url, error) {
                      debugPrint('Header art failed: $url: $error');
                      return Center(
                        child: Text(title, style: p.h1.copyWith(color: ink)),
                      );
                    },
                  ),
                ),
              ),
              Positioned(
                left: 56,
                right: 16,
                bottom: kPhotoRadius,
                height: kToolbarHeight,
                child: Opacity(
                  opacity: open < 0.25 ? 1 - open * 4 : 0,
                  child: ExcludeSemantics(
                    excluding: open >= 0.25,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(title, style: p.h2.copyWith(color: ink)),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}