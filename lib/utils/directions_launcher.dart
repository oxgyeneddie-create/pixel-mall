import 'package:url_launcher/url_launcher.dart';

/// Launches an external maps app for turn-by-turn directions to
/// a fixed point. Deliberately does NOT render any map in-app —
/// that's a separate, heavier feature (MapLibre preview) that
/// was explicitly descoped for v1.
///
/// Uses the universal Google Maps web URL scheme rather than a
/// native geo: URI. This works whether or not Google Maps is
/// installed (falls back to browser) and is identical on Android
/// and iOS — no platform branching needed, no API key required.
class DirectionsLauncher {
  DirectionsLauncher._();

  /// Opens directions to [lat]/[lng] from the user's current
  /// location. Returns false if nothing could handle the URL
  /// (extremely rare — would mean no browser and no maps app),
  /// so the caller can show a fallback message instead of
  /// failing silently.
  static Future<bool> openDirections({
    required double lat,
    required double lng,
  }) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
    );

    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
