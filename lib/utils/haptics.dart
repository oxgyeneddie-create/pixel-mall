// lib/utils/haptics.dart
//
// Every vibration in the app goes through here, so the "Vibration" switch
// in Account Settings turns all of it off at once. On by default. The
// choice is stored on the phone (shared_preferences): no network, no cost.
//
// Android also lets the person turn off touch feedback system-wide; that
// still applies on top of this switch.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppHaptics {
  AppHaptics._();

  static const String _key = 'haptics_enabled';
  static bool _enabled = true;

  static bool get enabled => _enabled;

  /// Reads the saved choice. Call once in main() before runApp.
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_key) ?? true;
    } catch (e, st) {
      // Keep the default (on) if storage can't be read.
      debugPrint('AppHaptics.load failed: $e\n$st');
    }
  }

  /// Saves the choice and gives a short tick when turning it on, so the
  /// person feels what they just enabled.
  static Future<void> setEnabled(bool value) async {
    _enabled = value;
    if (value) HapticFeedback.selectionClick();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (e, st) {
      debugPrint('AppHaptics.setEnabled failed: $e\n$st');
    }
  }

  /// A tiny tick: crossing a threshold, picking something.
  static void selection() {
    if (_enabled) HapticFeedback.selectionClick();
  }

  /// A firmer tap: a deliberate action completing.
  static void medium() {
    if (_enabled) HapticFeedback.mediumImpact();
  }
}
