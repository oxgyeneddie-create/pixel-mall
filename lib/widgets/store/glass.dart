// lib/widgets/store/glass.dart
//
// Frosted-glass surface used on the store page.
//
// Follows the design system's glass limits: blur max 20px, fill opacity max
// 15%. Both are fixed here so no caller can exceed them. Every BackdropFilter
// costs GPU time on low-end phones, so the store page uses this on a handful
// of small surfaces only (back button, identity card, pinned title bar,
// bottom action bar).

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.padding,
    this.tint = Colors.white,
    this.showBorder = true,
  });

  static const double _blur = 20;
  static const double _opacity = 0.15;

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color tint;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: _blur, sigmaY: _blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tint.withOpacity(_opacity),
            borderRadius: borderRadius,
            border: showBorder
                ? Border.all(color: Colors.white.withOpacity(0.35))
                : null,
          ),
          child: padding == null
              ? child
              : Padding(padding: padding!, child: child),
        ),
      ),
    );
  }
}

/// 44px round glass button (minimum comfortable touch target).
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Glass(
            borderRadius: BorderRadius.circular(22),
            // Dark tint keeps the icon readable over bright cover photos.
            tint: Colors.black,
            child: Icon(icon, size: 20, color: iconColor),
          ),
        ),
      ),
    );
  }
}
