// lib/widgets/store/store_go_to_section.dart
//
// Location block of a service centre that wants a quiet page: one "Go to
// store" row, and the map only opens when it is tapped. Nothing map-related
// is created (or downloaded) until then.
//
// A centre without a pin shows its city as plain text, same as the standard
// location block.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../core/theme/app_theme.dart';
import '../../models/store_model.dart';
import '../../utils/directions_launcher.dart';

class StoreGoToSection extends StatelessWidget {
  const StoreGoToSection({
    super.key,
    required this.store,
    required this.cityName,
    required this.isDark,
    this.topPadding = 28,
  });

  final StoreModel store;
  final String cityName;
  final bool isDark;

  /// Space above the block's title. Pages that separate blocks with a
  /// divider pass a smaller value.
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final tappable = store.hasLocation;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, topPadding, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Location',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            button: tappable,
            label: tappable ? 'Go to store, $cityName' : cityName,
            child: InkWell(
              onTap: tappable
                  ? () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => StoreMapScreen(
                            store: store,
                            cityName: cityName,
                            isDark: isDark,
                          ),
                        ),
                      )
                  : null,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: border),
                    bottom: BorderSide(color: border),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 20,
                      color: tappable ? PixelColors.primary : textSecond,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tappable ? 'Go to store' : cityName,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: tappable
                                  ? PixelColors.primary
                                  : textSecond,
                            ),
                          ),
                          if (tappable && cityName.isNotEmpty)
                            Text(
                              cityName,
                              style:
                                  TextStyle(fontSize: 13, color: textSecond),
                            ),
                        ],
                      ),
                    ),
                    if (tappable)
                      Icon(Icons.chevron_right, size: 22, color: textSecond),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  MAP SCREEN
// ─────────────────────────────────────────

/// Full-screen map with the store's pin and a button that hands over to the
/// phone's maps app for directions.
class StoreMapScreen extends StatefulWidget {
  const StoreMapScreen({
    super.key,
    required this.store,
    required this.cityName,
    required this.isDark,
  });

  final StoreModel store;
  final String cityName;
  final bool isDark;

  @override
  State<StoreMapScreen> createState() => _StoreMapScreenState();
}

class _StoreMapScreenState extends State<StoreMapScreen> {
  MapLibreMapController? _controller;

  // addSymbol must wait for the style (see store_info_sections.dart).
  final _styleReady = Completer<void>();

  Future<void> _addPin() async {
    await _styleReady.future;
    final ctrl = _controller;
    if (ctrl == null || !mounted) return;
    await ctrl.addSymbol(
      SymbolOptions(
        geometry: LatLng(widget.store.lat!, widget.store.lng!),
        iconImage: 'marker-15',
        iconSize: 1.8,
      ),
    );
  }

  Future<void> _openDirections() async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await DirectionsLauncher.openDirections(
      lat: widget.store.lat!,
      lng: widget.store.lng!,
    );
    if (!ok && mounted) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not open a maps app.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final bg =
        isDark ? PixelColors.darkBackground : PixelColors.lightBackground;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final store = widget.store;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              store.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            if (widget.cityName.isNotEmpty)
              Text(
                widget.cityName,
                style: TextStyle(fontSize: 12, color: textSecond),
              ),
          ],
        ),
      ),
      body: MapLibreMap(
        // Dev-only tiles, same as the other map in the app. Swap for the
        // production style before launch.
        styleString: 'https://demotiles.maplibre.org/style.json',
        initialCameraPosition: CameraPosition(
          target: LatLng(store.lat!, store.lng!),
          zoom: 15,
        ),
        onMapCreated: (c) => _controller = c,
        onStyleLoadedCallback: () {
          if (!_styleReady.isCompleted) _styleReady.complete();
          _addPin();
        },
        rotateGesturesEnabled: false,
        tiltGesturesEnabled: false,
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: bg,
            border: Border(top: BorderSide(color: border)),
          ),
          child: SizedBox(
            height: 50,
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _openDirections,
              icon: const Icon(Icons.directions_outlined, size: 20),
              label: const Text(
                'Get directions',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: PixelColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}