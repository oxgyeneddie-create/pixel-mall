// lib/view/stays/stay_widgets.dart
//
// Small pieces shared by the Stays screens: photo, status pill, button.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../models/stay_models.dart';
import '../../utils/stay_theme.dart';

/// A photo with a quiet placeholder. Decoded at display size so a big
/// upload never costs big memory.
class StayPhoto extends StatelessWidget {
  const StayPhoto({
    super.key,
    this.url,
    this.width,
    this.height,
    this.radius = 14,
    this.icon = Icons.hotel_outlined,
  });

  final String? url;
  final double? width;
  final double? height;
  final double radius;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final placeholder = ColoredBox(
      color: p.chip,
      child: Center(child: Icon(icon, color: p.muted)),
    );
    final src = url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: (src == null || src.isEmpty)
            ? placeholder
            : CachedNetworkImage(
                imageUrl: src,
                fit: BoxFit.cover,
                memCacheWidth: width == null ? 900 : (width! * dpr).round(),
                placeholder: (_, __) => placeholder,
                errorWidget: (_, __, ___) => placeholder,
              ),
      ),
    );
  }
}

class StayStatusPill extends StatelessWidget {
  const StayStatusPill(this.status, {super.key});

  final StayBookingStatus status;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (bg, fg) = p.statusColors(status, isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: p.meta.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

/// The main button of the Stays screens: Walnut, full width, pill.
class StayButton extends StatelessWidget {
  const StayButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.quiet = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  /// True draws the secondary look: soft fill, normal text colour.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: quiet ? p.chip : p.accent,
          foregroundColor: quiet ? p.text : p.onAccent,
          disabledBackgroundColor: p.chip,
          disabledForegroundColor: p.muted,
          shape: const StadiumBorder(),
          textStyle: p.bodyBold.copyWith(fontSize: 16),
        ),
        child: loading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: p.onAccent,
                ),
              )
            : Text(label),
      ),
    );
  }
}

/// A bordered surface, the card of the Stays screens.
class StayCard extends StatelessWidget {
  const StayCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

void showStaySnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
