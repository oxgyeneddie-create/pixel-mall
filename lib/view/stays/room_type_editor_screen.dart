// lib/view/stays/room_type_editor_screen.dart
//
// Add or edit one room type: name, short description, price per night or
// month, how many rooms of this type exist, how many guests one room sleeps, up to eight
// photos, and whether it can be booked.
//
// Several photos can be picked at once (the picker shows how many fit).
// Photos are shrunk when picked (1280 px wide, 80% quality), which keeps each
// upload around a few hundred KB. That is the biggest single saving on
// storage and egress. They upload only when Save is tapped, and photos the
// owner removed are deleted from storage after a successful save.
//
// Pops true when something was saved or deleted.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/stay_models.dart';
import '../../services/stay_service.dart';
import '../../utils/photo_crop.dart';
import '../../utils/stay_theme.dart';
import 'stay_widgets.dart';

class RoomTypeEditorScreen extends StatefulWidget {
  const RoomTypeEditorScreen({super.key, required this.storeId, this.room, this.visit = false});

  final String storeId;

  /// Tour place or venue: only photos, description and price.
  final bool visit;

  /// Null creates a new room type.
  final StayRoomType? room;

  @override
  State<RoomTypeEditorScreen> createState() => _RoomTypeEditorScreenState();
}

class _NewPhoto {
  const _NewPhoto(this.file, this.bytes);
  final XFile file;
  final Uint8List bytes;
}

class _RoomTypeEditorScreenState extends State<RoomTypeEditorScreen> {
  static const int _maxPhotos = 8;

  late final _name = TextEditingController(
      text: widget.room?.name ?? (widget.visit ? 'Visit' : ''));
  late final _description =
      TextEditingController(text: widget.room?.description ?? '');
  late final _price = TextEditingController(
    text: widget.room == null ? '' : '${widget.room!.pricePerNight}',
  );
  late final _rooms = TextEditingController(
    text: widget.room == null
        ? (widget.visit ? '100' : '1')
        : '${widget.room!.roomsTotal}',
  );

  late final _deposit = TextEditingController(
    text: widget.room?.deposit?.toString() ?? '',
  );
  late bool _monthly = widget.room?.isMonthly ?? false;

  static const _quickNames = [
    'Studio',
    '1 Bedroom',
    '2 Bedroom',
    'Single Room',
    'Double Room',
  ];

  late int _maxGuests = widget.room?.maxGuests ?? (widget.visit ? 20 : 2);
  late bool _active = widget.room?.isActive ?? true;
  late final List<String> _kept = [...?widget.room?.imageUrls];
  final List<String> _removed = [];
  final List<_NewPhoto> _added = [];
  bool _saving = false;

  int get _photoCount => _kept.length + _added.length;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _price.dispose();
    _rooms.dispose();
    _deposit.dispose();
    super.dispose();
  }

  /// Lets the owner pick several photos in one go, up to the free slots.
  /// image_picker only accepts a limit of 2 or more, so the last free slot
  /// uses the single picker.
  Future<void> _pickPhotos() async {
    final free = _maxPhotos - _photoCount;
    if (free <= 0) return;
    final picker = ImagePicker();
    try {
      final List<XFile> files;
      if (free == 1) {
        final one = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1280,
          imageQuality: 80,
        );
        files = one == null ? const [] : [one];
      } else {
        files = await picker.pickMultiImage(
          maxWidth: 1280,
          imageQuality: 80,
          limit: free,
        );
      }
      if (files.isEmpty) return;
      final cropped = await cropEach(files.take(free).toList());
      final picked = <_NewPhoto>[];
      for (final file in cropped) {
        picked.add(_NewPhoto(file, await file.readAsBytes()));
      }
      if (!mounted) return;
      setState(() => _added.addAll(picked));
      if (files.length > free) {
        showStaySnack(context, 'Only $_maxPhotos photos fit. Added $free.');
      }
    } catch (e, st) {
      debugPrint('RoomTypeEditor: picking photos failed: $e\n$st');
      if (!mounted) return;
      showStaySnack(context, "Couldn't open your photos. Please try again.");
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final price = int.tryParse(_price.text.trim()) ?? 0;
    final rooms = int.tryParse(_rooms.text.trim()) ?? 0;
    if (name.isEmpty) return showStaySnack(context, 'Give the room a name.');
    if (price <= 0)
      return showStaySnack(context,
          _monthly ? 'Enter the monthly rent.' : 'Enter the price per night.');
    if (rooms < 1 || rooms > 500) {
      return showStaySnack(context, 'Rooms must be between 1 and 500.');
    }

    setState(() => _saving = true);
    final uploaded = <String>[];
    // Once the row write has been sent, a dropped connection can't tell us
    // whether it landed, so those uploads must not be deleted blindly.
    var writeSent = false;
    try {
      for (final photo in _added) {
        uploaded.add(
          await StayService.instance.uploadImage(widget.storeId, photo.file),
        );
      }
      writeSent = true;
      await StayService.instance.saveRoomType(
        id: widget.room?.id,
        storeId: widget.storeId,
        name: name,
        description: _description.text,
        pricePerNight: price,
        roomsTotal: rooms,
        maxGuests: _maxGuests,
        imageUrls: [..._kept, ...uploaded],
        isActive: _active,
        isMonthly: _monthly,
        deposit: int.tryParse(_deposit.text.trim()),
      );
      await StayService.instance.removeImages(_removed);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on StayException catch (e) {
      // The row was not saved, so photos uploaded for it are orphans.
      await StayService.instance.removeImages(uploaded);
      if (!mounted) return;
      setState(() => _saving = false);
      showStaySnack(context, e.message);
    } catch (e, st) {
      // Offline, timeout, unreadable file: none of these are StayException,
      // and without this the spinner never stops.
      debugPrint('RoomTypeEditor: save failed: $e\n$st');
      if (!writeSent) await StayService.instance.removeImages(uploaded);
      if (!mounted) return;
      setState(() => _saving = false);
      showStaySnack(
        context,
        writeSent
            ? 'Connection dropped. Check your rooms before saving again.'
            : "Couldn't upload. Check your connection and try again.",
      );
    }
  }

  Future<void> _delete() async {
    final room = widget.room;
    if (room == null) return;
    final p = StayPalette.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: p.surface,
        title: Text('Delete ${room.name}?', style: p.h2),
        content: Text(
          'This also removes its booking history. To stop selling it but '
          'keep the history, switch it off instead.',
          style: p.meta,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Keep it', style: TextStyle(color: p.text)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Delete', style: TextStyle(color: p.accent)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await StayService.instance.deleteRoomType(room);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on StayException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showStaySnack(context, e.message);
    } catch (e, st) {
      debugPrint('RoomTypeEditor: delete failed: $e\n$st');
      if (!mounted) return;
      setState(() => _saving = false);
      showStaySnack(context, "Couldn't delete. Check your connection.");
    }
  }

  InputDecoration _field(StayPalette p, String label,
          {String? hint, String? suffix}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        suffixText: suffix,
        labelStyle: p.meta,
        filled: true,
        fillColor: p.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.accent, width: 1.5),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final editing = widget.room != null;

    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
            widget.visit
                ? 'Photos and price'
                : editing
                    ? 'Edit room type'
                    : 'New room type',
            style: p.h2),
        actions: [
          if (editing)
            IconButton(
              tooltip: 'Delete room type',
              icon: const Icon(Icons.delete_outline),
              onPressed: _saving ? null : _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          SizedBox(
            height: 96,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final url in _kept)
                  _thumb(
                    p,
                    StayPhoto(url: url, width: 96, height: 96, radius: 14),
                    () => setState(() {
                      _kept.remove(url);
                      _removed.add(url);
                    }),
                  ),
                for (final photo in _added)
                  _thumb(
                    p,
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.memory(
                        photo.bytes,
                        width: 96,
                        height: 96,
                        fit: BoxFit.cover,
                      ),
                    ),
                    () => setState(() => _added.remove(photo)),
                  ),
                if (_photoCount < _maxPhotos)
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _saving ? null : _pickPhotos,
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: p.chip,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_a_photo_outlined, color: p.muted),
                          const SizedBox(height: 4),
                          Text(_photoCount == 0 ? 'Add photos' : 'Add more',
                              style: p.meta),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text('Everyone can browse these photos.', style: p.meta),
          const SizedBox(height: 14),
          if (!widget.visit) ...[
          Wrap(
            spacing: 8,
            children: [
              for (final n in _quickNames)
                ActionChip(
                  label: Text(n),
                  backgroundColor: p.chip,
                  side: BorderSide.none,
                  onPressed: () => setState(() => _name.text = n),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            maxLength: 80,
            style: p.body,
            decoration: _field(p, 'Name', hint: 'Deluxe Double'),
          ),
          const SizedBox(height: 4),
          ],
          TextField(
            controller: _description,
            maxLength: 600,
            maxLines: 3,
            style: p.body,
            decoration: _field(p, 'Description (optional)'),
          ),
          const SizedBox(height: 4),
          if (!widget.visit) ...[
          Wrap(
            spacing: 8,
            children: [
              for (final monthly in const [false, true])
                ChoiceChip(
                  label: Text(monthly ? 'Per month' : 'Per night'),
                  selected: _monthly == monthly,
                  selectedColor: p.accent,
                  backgroundColor: p.chip,
                  side: BorderSide.none,
                  showCheckmark: false,
                  labelStyle: TextStyle(
                    color: _monthly == monthly ? Colors.white : p.text,
                  ),
                  onSelected: (_) => setState(() => _monthly = monthly),
                ),
            ],
          ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _price,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: p.body,
                  decoration: _field(
                    p,
                    widget.visit
                        ? 'Price per day'
                        : _monthly
                            ? 'Monthly rent'
                            : 'Price per night',
                    suffix: 'UGX',
                  ),
                ),
              ),
          if (!widget.visit) ...[
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _rooms,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: p.body,
                  decoration: _field(p, 'How many rooms'),
                ),
              ),
          ],
            ],
          ),
          if (_monthly) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _deposit,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: p.body,
              decoration: _field(p, 'Deposit (optional)', suffix: 'UGX'),
            ),
          ],
          if (!widget.visit) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: Text('Guests per room', style: p.bodyBold)),
              IconButton(
                tooltip: 'Fewer guests',
                onPressed:
                    _maxGuests > 1 ? () => setState(() => _maxGuests--) : null,
                icon: const Icon(Icons.remove_circle_outline),
                color: p.accent,
              ),
              SizedBox(
                width: 32,
                child: Text(
                  '$_maxGuests',
                  style: p.bodyBold,
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                tooltip: 'More guests',
                onPressed:
                    _maxGuests < 20 ? () => setState(() => _maxGuests++) : null,
                icon: const Icon(Icons.add_circle_outline),
                color: p.accent,
              ),
            ],
          ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _active,
            activeThumbColor: p.accent,
            onChanged: (v) => setState(() => _active = v),
            title: Text('Available to book', style: p.bodyBold),
            subtitle: Text(
              'Switch off to stop new requests. Past bookings stay.',
              style: p.meta,
            ),
          ),
          const SizedBox(height: 16),
          StayButton(label: 'Save', loading: _saving, onPressed: _save),
        ],
      ),
    );
  }

  Widget _thumb(StayPalette p, Widget photo, VoidCallback onRemove) => Padding(
        padding: const EdgeInsets.only(right: 10),
        child: Stack(
          children: [
            photo,
            Positioned(
              top: 2,
              right: 2,
              child: Material(
                color: p.surface,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _saving ? null : onRemove,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(Icons.close, size: 16, color: p.text),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}