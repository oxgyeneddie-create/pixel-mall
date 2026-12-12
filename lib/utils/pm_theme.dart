import 'package:flutter/material.dart';

class PMColors {
  PMColors._();

  // Core
  static const Color background   = Color(0xFFF3EEE3);
  static const Color cardLight    = Color(0xFFFFFFFF);
  static const Color cardDark     = Color(0xFF1C1C1E);

  // Brand: Walnut brown. Blue is no longer a brand colour; it stays only
  // for links (see TalentPalette.link) and the semantic [info] colour.
  static const Color primary      = Color(0xFF6B4226);
  static const Color primaryLight = Color(0xFFF0E4D7);

  /// Legacy names from when the brand colour was orange. Same values as
  /// [primary] / [primaryLight]; kept so the Profile screens recolour
  /// without edits. New code should use [primary] / [primaryLight].
  static const Color orange       = primary;
  static const Color orangeLight  = primaryLight;

  // Semantic
  static const Color success      = Color(0xFF34C759);
  static const Color error        = Color(0xFFFF3B30);
  static const Color warning      = Color(0xFFFF9500);
  static const Color info         = Color(0xFF007AFF);

  // Text
  static const Color textPrimary   = Color(0xFF000000);
  static const Color textSecondary = Color(0xFF6E6E73);
  static const Color textTertiary  = Color(0xFFAEAEB2);

  // Divider
  static const Color divider = Color(0xFFE6DFD2);

  // Badge backgrounds
  static const Color badgeGrey = Color(0xFFE6DFD2);
}

class PMTextStyles {
  PMTextStyles._();

  static const TextStyle headline1 = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w700,
    color: PMColors.textPrimary,
    letterSpacing: -0.5,
  );

  static const TextStyle headline2 = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    color: PMColors.textPrimary,
    letterSpacing: -0.3,
  );

  static const TextStyle bodyRegular = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    color: PMColors.textPrimary,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: PMColors.textPrimary,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: PMColors.textSecondary,
    letterSpacing: 0.3,
  );

  static const TextStyle sectionHeader = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: PMColors.textSecondary,
    letterSpacing: 0.8,
  );

  static const TextStyle statNumber = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: PMColors.textPrimary,
    letterSpacing: -0.5,
  );

  static const TextStyle statLabel = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w500,
    color: PMColors.textSecondary,
    letterSpacing: 0.5,
  );
}

class PMRadius {
  PMRadius._();
  static const double card    = 16.0;
  static const double button  = 10.0;
  static const double badge   = 20.0;
  static const double avatar  = 100.0;
}

class PMSpacing {
  PMSpacing._();
  static const double xs  = 4.0;
  static const double sm  = 8.0;
  static const double md  = 16.0;
  static const double lg  = 24.0;
  static const double xl  = 32.0;
}

class PMShadows {
  PMShadows._();

  static const List<BoxShadow> card = [
    BoxShadow(
      color: Color(0x0A000000),
      blurRadius: 12,
      offset: Offset(0, 2),
      spreadRadius: 0,
    ),
    BoxShadow(
      color: Color(0x06000000),
      blurRadius: 4,
      offset: Offset(0, 1),
      spreadRadius: 0,
    ),
  ];

  static const List<BoxShadow> avatar = [
    BoxShadow(
      color: Color(0x1A000000),
      blurRadius: 8,
      offset: Offset(0, 2),
      spreadRadius: 0,
    ),
  ];
}