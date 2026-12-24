// lib/utils/service_type.dart
//
// Type scale of the Pixel Mall Services flow (welcome, kind picker, centre
// cards). Font: Inter, bundled in assets/fonts (variable file, so every
// weight comes from one ~850 KB asset and nothing is downloaded at runtime).
//
// Why Inter: it stays crisp at 12 px on low-density Android screens, has a
// real Medium and SemiBold, and reads as professional without being cold.
//
// Sizes and weights:
//   welcomeHeading  30 / 700     screenHeading  24 / 600
//   centreName      18 / 600     categoryName   15 / 500
//   body            14 / 400     button         15 / 600
//   meta            12 / 400     (reviews, location)
//
// `fontVariations` pins the wght axis so the weight is exact on every
// device; `fontWeight` is kept as the fallback.

import 'package:flutter/material.dart';

import 'pm_theme.dart';

class ServiceType {
  ServiceType._();

  static const String family = 'Inter';

  static const TextStyle welcomeHeading = TextStyle(
    fontFamily: family,
    fontSize: 30,
    fontWeight: FontWeight.w700,
    fontVariations: [FontVariation('wght', 700)],
    height: 1.15,
    letterSpacing: -0.6,
    color: PMColors.textPrimary,
  );

  static const TextStyle screenHeading = TextStyle(
    fontFamily: family,
    fontSize: 24,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    height: 1.2,
    letterSpacing: -0.4,
    color: PMColors.textPrimary,
  );

  static const TextStyle centreName = TextStyle(
    fontFamily: family,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    letterSpacing: -0.2,
    color: PMColors.textPrimary,
  );

  static const TextStyle categoryName = TextStyle(
    fontFamily: family,
    fontSize: 15,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('wght', 500)],
    color: PMColors.textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontFamily: family,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
    height: 1.45,
    color: PMColors.textSecondary,
  );

  static const TextStyle meta = TextStyle(
    fontFamily: family,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
    color: PMColors.textSecondary,
  );

  static const TextStyle button = TextStyle(
    fontFamily: family,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    color: Colors.white,
  );
}
