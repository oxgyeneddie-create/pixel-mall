// Places inside a tour company: the list, one place's gallery, and the
// owner's editor. Price is per person and optional.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/stay_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/stay_theme.dart';
import 'checkout_screen.dart';
import 'stay_widgets.dart';

typedef Place = Map<String, dynamic>;

List<String> _urls(Place p) => List<String>.from(p['image_urls'] as List);
String _price(Place p) => p['price'] == null
    ? 'Ask for price'
    : '${formatUgx(p['price'] as int)} per person';

class TourPlacesSection extends StatefulWidget {
  const TourPlacesSection(
      {super.key, required this.storeId, this.owner = false, this.onInquire});

  final String storeId;
  final bool owner;
  final VoidCallback? onInquire;

  @override
  State<TourPlacesSection> createState() => _TourPlacesSectionState();
}

class _TourPlacesSectionState extends State<TourPlacesSection> {
  late Future<List<Place>> _places = _load();

  Future<List<Place>> _load() async {
    try {
      return await Supabase.instance.client
          .from('tour_places')
          .select()
          .eq('store_id', widget.storeId)
          .order('created_at');
    } catch (e, st) {
      debugPrint('TourPlaces load failed: $e\n$st');
      rethrow;
    }
  }

  void _reload() {
    if (mounted) setState(() => _places = _load());
  }

  Future<void> _edit([Place? place]) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _PlaceEditor(storeId: widget.storeId, place: place),
    ));
    _reload();
  }

  Future<void> _delete(Place place) async {
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete ${place['name']}?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await Supabase.instance.client
          .from('tour_places')
          .delete()
          .eq('id', place['id'] as String);
      await StayService.instance.removeImages(_urls(place));
    } catch (e, st) {
      debugPrint('TourPlaces delete failed: $e\n$st');
      messenger.showSnackBar(
          const SnackBar(content: Text("Couldn't delete that place.")));
    }
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 22),
        Text('Places', style: p.h2),
        FutureBuilder<List<Place>>(
          future: _places,
          builder: (context, snap) {
            if (snap.hasError) {
              return TextButton(
                  onPressed: _reload,
                  child: const Text("Couldn't load places. Retry"));
            }
            final list = snap.data;
            if (list == null) return const LinearProgressIndicator();
            if (list.isEmpty) {
              return Text('No places added yet.', style: p.meta);
            }
            return Column(children: [
              for (final place in list) ...[
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  leading:
                      StayPhoto(url: _urls(place).first, width: 56, height: 56),
                  title: Text(place['name'] as String, style: p.bodyBold),
                  subtitle: Text(_price(place), style: p.meta),
                  onLongPress: widget.owner ? () => _delete(place) : null,
                  onTap: widget.owner
                      ? () => _edit(place)
                      : () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => _PlacePage(
                              place: place, onInquire: widget.onInquire))),
                ),
                Divider(height: 1, color: p.border),
              ],
            ]);
          },
        ),
        if (widget.owner) ...[
          const SizedBox(height: 12),
          StayButton(label: 'Add a place', quiet: true, onPressed: () => _edit()),
        ],
      ],
    );
  }
}

class _PlacePage extends StatelessWidget {
  const _PlacePage({required this.place, this.onInquire});

  final Place place;
  final VoidCallback? onInquire;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final urls = _urls(place);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(backgroundColor: p.bg, foregroundColor: p.text),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(place['name'] as String, style: p.h1),
          Text(_price(place), style: p.meta),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < urls.length && i < 5; i++)
                GestureDetector(
                  onTap: () => openStayPhotoViewer(context, urls, i),
                  child: StayPhoto(url: urls[i]),
                ),
              if (urls.length > 5)
                OutlinedButton(
                  onPressed: () => openStayPhotoViewer(context, urls, 5),
                  child: Text('+${urls.length - 5} more'),
                ),
            ],
          ),
          if (place['price'] != null) ...[
            const SizedBox(height: 20),
            StayButton(
              label: 'Reserve',
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => PlaceVisitScreen(place: place))),
            ),
          ],
          if (onInquire != null) ...[
            const SizedBox(height: 20),
            StayButton(label: 'Inquire', onPressed: onInquire),
          ],
        ],
      ),
    );
  }
}

class _PlaceEditor extends StatefulWidget {
  const _PlaceEditor({required this.storeId, this.place});

  final String storeId;
  final Place? place;

  @override
  State<_PlaceEditor> createState() => _PlaceEditorState();
}

class _PlaceEditorState extends State<_PlaceEditor> {
  late final _name =
      TextEditingController(text: widget.place?['name'] as String? ?? '');
  late final _amount =
      TextEditingController(text: '${widget.place?['price'] ?? ''}');
  late final List<String> _kept =
      widget.place == null ? [] : _urls(widget.place!);
  final List<XFile> _new = [];
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _say(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  Future<void> _pick() async {
    try {
      final files = await ImagePicker()
          .pickMultiImage(maxWidth: 1600, imageQuality: 75);
      final room = 12 - _kept.length - _new.length;
      if (mounted) setState(() => _new.addAll(files.take(room)));
    } catch (e, st) {
      debugPrint('TourPlaces pick failed: $e\n$st');
      if (mounted) _say("Couldn't open your photos.");
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final raw = _amount.text.replaceAll(',', '').trim();
    final price = int.tryParse(raw);
    if (name.length < 2) return _say('Give the place a name.');
    if (raw.isNotEmpty && (price == null || price <= 0)) {
      return _say('Enter a valid price or leave it empty.');
    }
    if (_kept.isEmpty && _new.isEmpty) return _say('Add at least one photo.');
    setState(() => _saving = true);
    final uploaded = <String>[];
    try {
      for (final f in _new) {
        uploaded.add(await StayService.instance.uploadImage(widget.storeId, f));
      }
      final row = {
        'store_id': widget.storeId,
        'name': name,
        'price': price,
        'image_urls': [..._kept, ...uploaded],
      };
      final table = Supabase.instance.client.from('tour_places');
      if (widget.place == null) {
        await table.insert(row);
      } else {
        await table.update(row).eq('id', widget.place!['id'] as String);
        final gone =
            _urls(widget.place!).where((u) => !_kept.contains(u)).toList();
        await StayService.instance.removeImages(gone);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e, st) {
      debugPrint('TourPlaces save failed: $e\n$st');
      // Only a database refusal proves the row was not written.
      if (e is PostgrestException) {
        await StayService.instance.removeImages(uploaded);
      }
      if (mounted) {
        setState(() => _saving = false);
        _say("Couldn't save. Try again.");
      }
    }
  }

  Widget _thumb(Widget image, VoidCallback remove) => Stack(children: [
        SizedBox(width: 90, height: 90, child: image),
        Positioned(
          right: 0,
          child: IconButton.filled(
              iconSize: 14,
              onPressed: _saving ? null : remove,
              icon: const Icon(Icons.close)),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
          backgroundColor: p.bg,
          foregroundColor: p.text,
          title: Text(widget.place == null ? 'Add a place' : 'Edit place')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
              controller: _name,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Place name')),
          TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Entry price per person, UGX (optional)')),
          const SizedBox(height: 16),
          Text('Photos (first is the cover)', style: p.meta),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final u in _kept)
              _thumb(StayPhoto(url: u), () => setState(() => _kept.remove(u))),
            for (final f in _new)
              _thumb(Image.file(File(f.path), fit: BoxFit.cover),
                  () => setState(() => _new.remove(f))),
          ]),
          TextButton.icon(
              onPressed: _saving ? null : _pick,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Add photos')),
          const SizedBox(height: 16),
          StayButton(
              label: _saving ? 'Saving…' : 'Save',
              onPressed: _saving ? null : _save),
        ],
      ),
    );
  }
}

/// Priced places of one business, cheapest first, for the page's price line
/// and Reserve button.
final pricedPlacesProvider =
    FutureProvider.autoDispose.family<List<Place>, String>((ref, storeId) async {
  try {
    return await Supabase.instance.client
        .from('tour_places')
        .select()
        .eq('store_id', storeId)
        .not('price', 'is', null)
        .order('price');
  } catch (e, st) {
    debugPrint('pricedPlaces failed: $e\n$st');
    rethrow;
  }
});

/// Inquire and Reserve, floating at the bottom right of a beach or tour page.
class VisitBar extends ConsumerWidget {
  const VisitBar({super.key, required this.storeId, required this.onInquire});

  final String storeId;
  final VoidCallback onInquire;

  Future<void> _reserve(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final List<Place> places;
    try {
      places = await ref.read(pricedPlacesProvider(storeId).future);
    } catch (_) {
      ref.invalidate(pricedPlacesProvider(storeId));
      messenger.showSnackBar(const SnackBar(
          content: Text("Couldn't load prices. Try again.")));
      return;
    }
    if (!context.mounted) return;
    if (places.isEmpty) {
      messenger.showSnackBar(const SnackBar(
          content: Text('No price set yet. Tap Inquire to ask.')));
      return;
    }
    final place = places.length == 1
        ? places.first
        : await showModalBottomSheet<Place>(
            context: context,
            showDragHandle: true,
            builder: (sheet) => SafeArea(
              child: ListView(shrinkWrap: true, children: [
                for (final x in places)
                  ListTile(
                    title: Text(x['name'] as String),
                    subtitle: Text(_price(x)),
                    onTap: () => Navigator.pop(sheet, x),
                  ),
              ]),
            ),
          );
    if (place == null || !context.mounted) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PlaceVisitScreen(place: place)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = StayPalette.of(context);
    ref.watch(pricedPlacesProvider(storeId));
    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.centerRight,
        heightFactor: 1,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(40),
              border: Border.all(color: p.border)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            TextButton(
                onPressed: onInquire,
                child: Text('Inquire', style: p.bodyBold)),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF34C759),
                  foregroundColor: Colors.black,
                  minimumSize: const Size(150, 52)),
              onPressed: () => _reserve(context, ref),
              child: const Text('Reserve'),
            ),
          ]),
        ),
      ),
    );
  }
}
