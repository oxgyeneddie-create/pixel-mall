import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:ui';

// ─────────────────────────────────────────
//  PIXEL MALL — APP THEME
//  Single source of truth for all colors,
//  text styles, glassmorphism, and themes.
//  Nothing gets hardcoded in screens.
// ─────────────────────────────────────────

class PixelColors {
  PixelColors._();

  // ── Brand ──────────────────────────────
  /// Walnut brown. Blue is no longer a brand colour.
  static const primary = Color(0xFF6B4226);

  /// Legacy name from when the brand colour was orange. Same value as
  /// [primary]; kept so existing screens recolour without edits. New code
  /// should use [primary].
  static const orange  = primary;

  static const success = Color(0xFF34C759);
  static const error   = Color(0xFFFF3B30);

  // ── Light mode ─────────────────────────
  static const lightBackground  = Color(0xFFF3EEE3);
  static const lightSurface     = Color(0xFFFFFFFF);
  static const lightBorder      = Color(0xFFE6DFD2);
  static const lightTextPrimary = Color(0xFF1A1A1A);
  static const lightTextSecond  = Color(0xFF6E6E73);
  static const lightButton      = primary;
  static const lightButtonText  = Color(0xFFFFFFFF);

  // ── Dark mode ──────────────────────────
  static const darkBackground   = Color(0xFF000000);
  static const darkSurface      = Color(0xFF1C1C1E);
  static const darkBorder       = Color(0xFF2C2C2E);
  static const darkTextPrimary  = Color(0xFFFFFFFF);
  static const darkTextSecond   = Color(0xFF98989D);
  static const darkButton       = primary;
  static const darkButtonText   = Color(0xFFFFFFFF);
}

// ─────────────────────────────────────────
//  GLASSMORPHISM CONSTANTS
//  Use these values only — never hardcode.
// ─────────────────────────────────────────

class PixelGlass {
  PixelGlass._();

  // Card on dark background
  static const cardBlur           = 12.0;
  static const cardBgOpacity      = 0.10;
  static const cardBorderOpacity  = 0.15;

  // Bottom nav bar
  static const navBlur            = 20.0;
  static const navBgOpacityLight  = 0.70;
  static const navBgOpacityDark   = 0.70;

  // Search bar
  static const searchBlur         = 8.0;
  static const searchBgOpacity    = 0.60;

  // Category pills
  static const pillBlur           = 6.0;
  static const pillBgOpacity      = 0.50;

  // Store header overlay
  static const storeHeaderBlur          = 16.0;
  static const storeHeaderBgOpacity     = 0.15;
  static const storeHeaderBorderOpacity = 0.20;

  // Helper: frosted card decoration
  static BoxDecoration cardDecoration({
    double radius = 12,
    bool isDark = false,
  }) =>
      BoxDecoration(
        color: Colors.white.withOpacity(cardBgOpacity),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: Colors.white.withOpacity(cardBorderOpacity),
          width: 1,
        ),
      );

  // Helper: wrap any widget in a glass blur
  static Widget wrap({
    required Widget child,
    required double blur,
    required BoxDecoration decoration,
    double radius = 12,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: decoration,
          child: child,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  TEXT STYLES
// ─────────────────────────────────────────

class PixelTextStyles {
  PixelTextStyles._();

  // ── Light ──────────────────────────────
  static const lightLargeTitle = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    color: PixelColors.lightTextPrimary,
    letterSpacing: -0.3,
  );

  static const lightTitle = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    color: PixelColors.lightTextPrimary,
    letterSpacing: -0.2,
  );

  static const lightBody = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    color: PixelColors.lightTextPrimary,
    height: 1.5,
  );

  static const lightCaption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: PixelColors.lightTextSecond,
  );

  // ── Dark ───────────────────────────────
  static const darkLargeTitle = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    color: PixelColors.darkTextPrimary,
    letterSpacing: -0.3,
  );

  static const darkTitle = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    color: PixelColors.darkTextPrimary,
    letterSpacing: -0.2,
  );

  static const darkBody = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    color: PixelColors.darkTextPrimary,
    height: 1.5,
  );

  static const darkCaption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: PixelColors.darkTextSecond,
  );
}

// ─────────────────────────────────────────
//  THEME DATA
// ─────────────────────────────────────────

class PixelTheme {
  PixelTheme._();

  static ThemeData get light {
    return ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: PixelColors.lightBackground,
      colorScheme: const ColorScheme.light(
        background: PixelColors.lightBackground,
        surface: PixelColors.lightSurface,
        onBackground: PixelColors.lightTextPrimary,
        onSurface: PixelColors.lightTextPrimary,
        primary: PixelColors.primary,
        onPrimary: PixelColors.lightButtonText,
        error: PixelColors.error,
      ),

      appBarTheme: const AppBarTheme(
        backgroundColor: PixelColors.lightBackground,
        foregroundColor: PixelColors.lightTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: PixelColors.lightTextPrimary,
          letterSpacing: -0.2,
        ),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarBrightness: Brightness.light,
          statusBarIconBrightness: Brightness.dark,
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: PixelColors.primary,
          foregroundColor: PixelColors.lightButtonText,
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          minimumSize: const Size(double.infinity, 52),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: PixelColors.primary,
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),

      cardTheme: CardThemeData(
        color: PixelColors.lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: PixelColors.lightBorder, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: PixelColors.lightSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PixelColors.lightBorder, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PixelColors.lightBorder, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PixelColors.primary, width: 1.5),
        ),
        hintStyle: const TextStyle(fontSize: 15, color: PixelColors.lightTextSecond),
      ),

      dividerTheme: const DividerThemeData(
        color: PixelColors.lightBorder,
        thickness: 1,
        space: 1,
      ),

      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.transparent,
        selectedItemColor: PixelColors.primary,
        unselectedItemColor: PixelColors.lightTextSecond,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
        unselectedLabelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w400),
      ),

      useMaterial3: true,
    );
  }

  static ThemeData get dark {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: PixelColors.darkBackground,
      colorScheme: const ColorScheme.dark(
        background: PixelColors.darkBackground,
        surface: PixelColors.darkSurface,
        onBackground: PixelColors.darkTextPrimary,
        onSurface: PixelColors.darkTextPrimary,
        primary: PixelColors.primary,
        onPrimary: PixelColors.darkButtonText,
        error: PixelColors.error,
      ),

      appBarTheme: const AppBarTheme(
        backgroundColor: PixelColors.darkBackground,
        foregroundColor: PixelColors.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: PixelColors.darkTextPrimary,
          letterSpacing: -0.2,
        ),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarBrightness: Brightness.dark,
          statusBarIconBrightness: Brightness.light,
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: PixelColors.primary,
          foregroundColor: PixelColors.darkButtonText,
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          minimumSize: const Size(double.infinity, 52),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: PixelColors.primary,
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        ),
      ),

      cardTheme: CardThemeData(
        color: PixelColors.darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: PixelColors.darkBorder, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: PixelColors.darkSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PixelColors.darkBorder, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PixelColors.darkBorder, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PixelColors.primary, width: 1.5),
        ),
        hintStyle: const TextStyle(fontSize: 15, color: PixelColors.darkTextSecond),
      ),

      dividerTheme: const DividerThemeData(
        color: PixelColors.darkBorder,
        thickness: 1,
        space: 1,
      ),

      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.transparent,
        selectedItemColor: PixelColors.primary,
        unselectedItemColor: PixelColors.darkTextSecond,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
        unselectedLabelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w400),
      ),

      useMaterial3: true,
    );
  }
}