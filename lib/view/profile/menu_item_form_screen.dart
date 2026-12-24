// lib/view/profile/menu_item_form_screen.dart
//
// Add or edit one menu item (dish or drink) of a Food & Beverages centre.
// Pops true when something changed (saved or deleted) so the menu list
// reloads.
//
// Photos: up to [kMaxMenuPhotos], all shown equally when the dish is opened.
// The first one is the small picture on the menu card. New photos are uploaded first, then the row is saved, then photos
// the owner removed are deleted. If the save fails the fresh uploads are
// removed again, so a failed save never leaves an orphaned file behind.
//
// Spice level: the owner ticks the levels customers may choose from. None
// ticked means the dish has no spice choice.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show Uint8List, debugPrint;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/menu_item.dart';
import '../../services/menu_service.dart';
import '../../utils/pm_theme.dart';
import '../../utils/price_input.dart';
import '../../utils/photo_crop.dart';

class MenuItemFormScreen extends StatefulWidget {
  const MenuItemFormScreen({
    super.key,
    required this.storeId,
    this.item,
    this.existingSections = const [],
  });

  final String storeId;

  /// Null when adding.
  final MenuItem? item;

  /// Section names already used on this menu, offered as quick picks.
  final List<String> existingSections;

  @override
  State<MenuItemFormScreen> createState() => _MenuItemFormScreenState();
}

class _MenuItemFormScreenState extends State<MenuItemFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _ingredients;
  late final TextEditingController _price;
  late final TextEditingController _section;

  late bool _available;
  late final List<_Photo> _photos; // in the order added
  late final Set<SpiceLevel> _spice;
  bool _saving = false;

  bool get _editing => widget.item != null;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _name = TextEditingController(text: item?.name ?? '');
    _description = TextEditingController(text: item?.description ?? '');
    _ingredients = TextEditingController(
      text: item?.ingredients.join(', ') ?? '',
    );
    _price = TextEditingController(
      text: item == null ? '' : item.price.toStringAsFixed(0),
    );
    _section = TextEditingController(text: item?.section ?? kMenuSections[1]);
    _available = item?.isAvailable ?? true;
    _photos = [
      for (final url in item?.imageUrls ?? const <String>[]) _Photo.saved(url),
    ];
    _spice = {...?item?.spiceLevels};
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _ingredients.dispose();
    _price.dispose();
    _section.dispose();
    super.dispose();
  }

  List<String> get _sectionChoices {
    final seen = <String>{};
    return [
      for (final s in [...kMenuSections, ...widget.existingSections])
        if (seen.add(s.toLowerCase())) s,
    ];
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickPhotos() async {
    final room = kMaxMenuPhotos - _photos.length;
    if (room <= 0) return;
    try {
      final picked = await _picker.pickMultiImage(
        maxWidth: 1000,
        imageQuality: 80,
      );
      if (picked.isEmpty) return;
      final files = await cropEach(picked.take(room).toList());
      if (files.isEmpty) return;
      final bytes = await Future.wait(files.map((f) => f.readAsBytes()));
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < files.length; i++) {
          _photos.add(_Photo.picked(files[i], bytes[i]));
        }
      });
      if (picked.length > room) {
        _snack(
            'An item can have $kMaxMenuPhotos photos. The rest were skipped.');
      }
    } catch (e, st) {
      debugPrint('MenuItemForm: pick photos failed: $e\n$st');
      if (mounted) _snack("Couldn't open your photos.");
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final service = MenuService.instance;
    final uploaded = <String>[];

    try {
      final urls = <String>[];
      for (final photo in _photos) {
        final file = photo.file;
        if (file == null) {
          urls.add(photo.url!);
        } else {
          final url = await service.uploadImage(widget.storeId, file);
          uploaded.add(url);
          urls.add(url);
        }
      }

      await service.saveItem(
        id: widget.item?.id,
        storeId: widget.storeId,
        name: _name.text,
        description: _description.text,
        price: parsePriceInput(_price.text)!,
        section: _section.text,
        isAvailable: _available,
        imageUrls: urls,
        ingredients: parseIngredients(_ingredients.text),
        spiceLevels: [
          for (final level in SpiceLevel.values)
            if (_spice.contains(level)) level,
        ],
      );

      // The row now points at the new list: drop the photos that left it.
      await service.removeImages([
        for (final url in widget.item?.imageUrls ?? const <String>[])
          if (!urls.contains(url)) url,
      ]);
      if (mounted) Navigator.pop(context, true);
    } on MenuException catch (e) {
      await service.removeImages(uploaded);
      if (mounted) {
        setState(() => _saving = false);
        _snack(e.message);
      }
    } catch (e, st) {
      debugPrint('MenuItemForm: save failed: $e\n$st');
      await service.removeImages(uploaded);
      if (mounted) {
        setState(() => _saving = false);
        _snack("Couldn't save this item. Please try again.");
      }
    }
  }

  Future<void> _delete() async {
    final item = widget.item;
    if (item == null || _saving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this item?'),
        content: Text('"${item.name}" will be removed from your menu.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Delete',
              style: TextStyle(color: PMColors.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _saving = true);
    try {
      await MenuService.instance.deleteItem(item);
      if (mounted) Navigator.pop(context, true);
    } on MenuException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack(e.message);
      }
    }
  }

  InputDecoration _decoration(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: PMColors.cardLight,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PMRadius.button),
        borderSide: BorderSide.none,
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PMRadius.button),
        borderSide: const BorderSide(color: PMColors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PMRadius.button),
        borderSide: const BorderSide(color: PMColors.error),
      ),
    );
  }

  Widget _photoStrip() {
    const tile = 88.0;
    final canAdd = _photos.length < kMaxMenuPhotos;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('PHOTOS', style: PMTextStyles.sectionHeader),
        const SizedBox(height: 2),
        Text(
          'Up to $kMaxMenuPhotos photos. The first one is the small picture '
          'on your menu.',
          style: PMTextStyles.caption,
        ),
        const SizedBox(height: PMSpacing.sm),
        SizedBox(
          height: tile,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (var i = 0; i < _photos.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: PMSpacing.sm),
                  child: _photoTile(i, tile),
                ),
              if (canAdd)
                GestureDetector(
                  onTap: _saving ? null : _pickPhotos,
                  child: Container(
                    width: tile,
                    height: tile,
                    decoration: BoxDecoration(
                      color: PMColors.cardLight,
                      borderRadius: BorderRadius.circular(PMRadius.card),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.add_a_photo_outlined,
                          size: 26,
                          color: PMColors.textSecondary,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_photos.length}/$kMaxMenuPhotos',
                          style: PMTextStyles.caption,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _photoTile(int index, double size) {
    final photo = _photos[index];
    final Widget image = photo.bytes != null
        ? Image.memory(photo.bytes!, fit: BoxFit.cover)
        : CachedNetworkImage(
            imageUrl: photo.url!,
            fit: BoxFit.cover,
            memCacheWidth: 264,
            fadeInDuration: Duration.zero,
            errorWidget: (_, __, ___) => const Center(
              child: Icon(
                Icons.broken_image_outlined,
                color: PMColors.textSecondary,
              ),
            ),
          );

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(PMRadius.card),
            child: ColoredBox(color: PMColors.cardLight, child: image),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: Semantics(
              button: true,
              label: 'Remove photo ${index + 1}',
              child: GestureDetector(
                onTap: _saving
                    ? null
                    : () => setState(() => _photos.removeAt(index)),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      shape: BoxShape.circle,
                    ),
                    child:
                        const Icon(Icons.close, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _spiceSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('SPICE LEVEL', style: PMTextStyles.sectionHeader),
        const SizedBox(height: 2),
        Text(
          'Tick the levels a customer can choose from. '
          'Leave all empty if there is no choice.',
          style: PMTextStyles.caption,
        ),
        const SizedBox(height: PMSpacing.sm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final level in SpiceLevel.values)
              FilterChip(
                label: Text(level.label),
                selected: _spice.contains(level),
                onSelected: _saving
                    ? null
                    : (on) => setState(
                          () => on ? _spice.add(level) : _spice.remove(level),
                        ),
                selectedColor: PMColors.primaryLight,
                backgroundColor: PMColors.cardLight,
                side: BorderSide.none,
                showCheckmark: false,
                labelStyle: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: _spice.contains(level)
                      ? PMColors.primary
                      : PMColors.textPrimary,
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        foregroundColor: PMColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          _editing ? 'Edit item' : 'Add an item',
          style: PMTextStyles.headline2,
        ),
        centerTitle: false,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            PMSpacing.md,
            PMSpacing.sm,
            PMSpacing.md,
            PMSpacing.xl,
          ),
          children: [
            _photoStrip(),
            const SizedBox(height: PMSpacing.lg),
            TextFormField(
              controller: _name,
              enabled: !_saving,
              textCapitalization: TextCapitalization.words,
              maxLength: 80,
              decoration: _decoration('Name', hint: 'e.g. Chicken luwombo'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
            ),
            const SizedBox(height: PMSpacing.sm),
            TextFormField(
              controller: _description,
              enabled: !_saving,
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 4,
              maxLength: 300,
              decoration: _decoration(
                'Description',
                hint: 'What is in it, how big it is (optional)',
              ),
            ),
            const SizedBox(height: PMSpacing.sm),
            TextFormField(
              controller: _ingredients,
              enabled: !_saving,
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 4,
              decoration: _decoration(
                'Ingredients (optional)',
                hint: 'Chicken, tomato, onion, rice',
              ).copyWith(
                helperText: 'Separate with commas. Customers see these '
                    'when they open the dish.',
                helperMaxLines: 2,
              ),
              validator: (v) =>
                  parseIngredients(v ?? '').length > kMaxIngredients
                      ? 'Up to $kMaxIngredients ingredients'
                      : null,
            ),
            const SizedBox(height: PMSpacing.sm),
            TextFormField(
              controller: _price,
              enabled: !_saving,
              keyboardType: TextInputType.text,
              decoration: _decoration('Price (UGX)', hint: 'e.g. 25000 or 25k'),
              validator: (v) => parsePriceInput(v ?? '') == null
                  ? 'Enter a price, e.g. 25000'
                  : null,
            ),
            const SizedBox(height: PMSpacing.md),
            Text('SECTION', style: PMTextStyles.sectionHeader),
            const SizedBox(height: PMSpacing.sm),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final choice in _sectionChoices)
                  ChoiceChip(
                    label: Text(choice),
                    selected: _section.text.trim().toLowerCase() ==
                        choice.toLowerCase(),
                    onSelected: _saving
                        ? null
                        : (_) => setState(() => _section.text = choice),
                    selectedColor: PMColors.primaryLight,
                    backgroundColor: PMColors.cardLight,
                    side: BorderSide.none,
                    showCheckmark: false,
                    labelStyle: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: _section.text.trim().toLowerCase() ==
                              choice.toLowerCase()
                          ? PMColors.primary
                          : PMColors.textPrimary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: PMSpacing.sm),
            TextFormField(
              controller: _section,
              enabled: !_saving,
              textCapitalization: TextCapitalization.words,
              maxLength: 40,
              onChanged: (_) => setState(() {}),
              decoration: _decoration(
                'Or type your own',
                hint: 'e.g. Breakfast, Grills',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Pick a section' : null,
            ),
            const SizedBox(height: PMSpacing.md),
            _spiceSection(),
            const SizedBox(height: PMSpacing.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Available today',
                  style: PMTextStyles.bodyRegular),
              subtitle: Text(
                'Switch off to show it as sold out.',
                style: PMTextStyles.caption,
              ),
              value: _available,
              onChanged: _saving ? null : (v) => setState(() => _available = v),
              activeTrackColor: PMColors.primary,
            ),
            const SizedBox(height: PMSpacing.md),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: PMColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(PMRadius.button),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _editing ? 'Save changes' : 'Add to menu',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
            if (_editing) ...[
              const SizedBox(height: PMSpacing.sm),
              TextButton(
                onPressed: _saving ? null : _delete,
                child: const Text(
                  'Delete item',
                  style: TextStyle(color: PMColors.error),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One photo slot in the form: either already saved (a URL) or freshly
/// picked (the file to upload plus its bytes for the preview).
class _Photo {
  const _Photo.saved(String this.url)
      : file = null,
        bytes = null;
  const _Photo.picked(XFile this.file, Uint8List this.bytes) : url = null;

  final String? url;
  final XFile? file;
  final Uint8List? bytes;
}
