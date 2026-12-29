// lib/view/stays/stay_extras.dart
//
// Saved places (heart + list) and map search for Stays.
// Saved places need sql/stays_saved.sql.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../utils/map_style.dart';
import '../../utils/stay_theme.dart';
import '../store_public_page.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Store ids the signed-in person has saved.
final savedIdsProvider = FutureProvider.autoDispose<Set<String>>((ref) async {
  if (_db.auth.currentUser == null) return {};
  try {
    final rows = await _db.from('saved_places').select('store_id').limit(200);
    return {for (final r in rows) r['store_id'] as String};
  } catch (e, st) {
    debugPrint('savedIdsProvider failed: $e\n$st');
    rethrow;
  }
});

void _openStore(BuildContext context, String id) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => StorePublicPage(storeId: id)));

class SaveHeart extends ConsumerStatefulWidget {
  const SaveHeart({super.key, required this.storeId});
  final String storeId;

  @override
  ConsumerState<SaveHeart> createState() => _SaveHeartState();
}

class _SaveHeartState extends ConsumerState<SaveHeart> {
  bool _busy = false;

  Future<void> _toggle(bool saved) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) =>
        messenger.showSnackBar(SnackBar(content: Text(text)));
    if (_db.auth.currentUser == null) return say('Sign in to save places.');
    setState(() => _busy = true);
    try {
      if (saved) {
        await _db.from('saved_places').delete().eq('store_id', widget.storeId);
      } else {
        await _db.from('saved_places').upsert(
          {'store_id': widget.storeId},
          onConflict: 'user_id,store_id',
          ignoreDuplicates: true,
        );
      }
      if (!mounted) return;
      ref.invalidate(savedIdsProvider);
      await ref.read(savedIdsProvider.future);
    } catch (e, st) {
      debugPrint('SaveHeart failed: $e\n$st');
      say("Couldn't update saved places. Please try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final saved =
        ref.watch(savedIdsProvider).valueOrNull?.contains(widget.storeId) ??
            false;
    return Material(
      color: p.surface,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: saved ? 'Remove from saved' : 'Save',
        icon: Icon(
          saved ? Icons.favorite : Icons.favorite_border,
          color: saved ? p.accent : p.text,
        ),
        onPressed: _busy ? null : () => _toggle(saved),
      ),
    );
  }
}

class SavedStaysScreen extends StatefulWidget {
  const SavedStaysScreen({super.key});

  @override
  State<SavedStaysScreen> createState() => _SavedStaysScreenState();
}

class _SavedStaysScreenState extends State<SavedStaysScreen> {
  late Future<List<Map<String, dynamic>>> _rows = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    try {
      return await _db
          .from('saved_places')
          .select('store_id, stores(name, location)')
          .order('created_at', ascending: false)
          .limit(200);
    } catch (e, st) {
      debugPrint('SavedStaysScreen load failed: $e\n$st');
      rethrow;
    }
  }

  void _reload() => setState(() {
        _rows = _load();
      });

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        title: Text('Saved places', style: p.h2),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _rows,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: TextButton(
                onPressed: _reload,
                child: const Text("Couldn't load. Tap to retry."),
              ),
            );
          }
          final rows = [
            for (final r in snap.data!)
              if (r['stores'] != null) r,
          ];
          if (rows.isEmpty) {
            return Center(child: Text('Nothing saved yet.', style: p.meta));
          }
          return ListView.separated(
            itemCount: rows.length,
            separatorBuilder: (_, __) => Divider(height: 1, color: p.border),
            itemBuilder: (context, i) {
              final store = rows[i]['stores'] as Map;
              return ListTile(
                title: Text('${store['name']}', style: p.bodyBold),
                subtitle: Text('${store['location'] ?? ''}', style: p.meta),
                trailing: Icon(Icons.chevron_right, color: p.muted),
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StorePublicPage(
                        storeId: rows[i]['store_id'] as String,
                      ),
                    ),
                  );
                  if (mounted) _reload();
                },
              );
            },
          );
        },
      ),
    );
  }
}

/// Every pinned Stays property on one map. Search jumps to the first match.
class StayMapScreen extends StatefulWidget {
  const StayMapScreen({super.key});

  @override
  State<StayMapScreen> createState() => _StayMapScreenState();
}

class _StayMapScreenState extends State<StayMapScreen> {
  MapLibreMapController? _map;
  List<Map<String, dynamic>> _places = [];

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // Runs once the style is ready, so circles can be drawn.
  Future<void> _load() async {
    try {
      final rows = await _db
          .from('stores')
          .select('id, name, location, lat, lng, '
              'categories!category_id!inner(name)')
          .eq('store_type', 'service')
          .eq('is_active', true)
          .ilike('categories.name', 'real estate%')
          .not('lat', 'is', null)
          .not('lng', 'is', null)
          .limit(200);
      if (!mounted) return;
      _places = rows;
      for (final r in rows) {
        await _map?.addCircle(
          CircleOptions(
            geometry: _at(r),
            circleRadius: 9,
            circleColor: '#6B4226',
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 3,
          ),
          {'id': r['id'], 'name': r['name']},
        );
      }
      if (rows.isEmpty) _say('No properties are on the map yet.');
    } catch (e, st) {
      debugPrint('StayMapScreen load failed: $e\n$st');
      _say("Couldn't load the map pins. Go back and try again.");
    }
  }

  LatLng _at(Map<String, dynamic> r) =>
      LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble());

  void _search(String text) {
    final q = text.trim().toLowerCase();
    if (q.isEmpty) return;
    for (final r in _places) {
      if ('${r['name']} ${r['location'] ?? ''}'.toLowerCase().contains(q)) {
        _map?.animateCamera(CameraUpdate.newLatLngZoom(_at(r), 14));
        return;
      }
    }
    _say('No property matches "$text".');
  }

  void _tapped(Circle circle) {
    final data = circle.data;
    if (data == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${data['name']}'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => _openStore(context, data['id'] as String),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        title: TextField(
          textInputAction: TextInputAction.search,
          onSubmitted: _search,
          style: p.body,
          decoration: const InputDecoration(
            hintText: 'Search name or area',
            border: InputBorder.none,
          ),
        ),
      ),
      body: MapLibreMap(
        styleString: kMapStyle,
        initialCameraPosition:
            const CameraPosition(target: LatLng(1.3, 32.4), zoom: 6),
        onMapCreated: (c) {
          _map = c;
          c.onCircleTapped.add(_tapped);
        },
        onStyleLoadedCallback: _load,
      ),
    );
  }
}
