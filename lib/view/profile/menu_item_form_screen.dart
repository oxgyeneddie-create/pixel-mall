// lib/view/profile/menu_item_form_screen.dart
//
// Add or edit one menu item (dish or drink) of a Food & Beverages centre.
// Pops true when something changed (saved or deleted) so the menu list
// reloads.
//
// Photo handling: the new photo is uploaded first, then the row is saved,
// then the replaced photo is removed. If the save fails the fresh upload is
// removed again, so a failed save never leaves an orphaned file behind.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show Uint8List, debugPrint;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/menu_item.dart';
import '../../services/menu_service.dart';
import '../../utils/pm_theme.dart';
import '../../utils/price_input.dart';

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
  XFile? _newPhoto;
  Uint8List? _newPhotoBytes; // preview of _newPhoto, read once on pick
  late String? _photoUrl; // current saved photo, null once removed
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
    _photoUrl = item?.imageUrl;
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

  Future<void> _pickPhoto() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1000,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _newPhoto = file;
        _newPhotoBytes = bytes;
      });
    } catch (e, st) {
      debugPrint('MenuItemForm: pick photo failed: $e\n$st');
      if (mounted) _snack("Couldn't open your photos.");
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final service = MenuService.instance;
    final oldUrl = widget.item?.imageUrl;
    String? uploaded;

    try {
      var imageUrl = _photoUrl;
      if (_newPhoto != null) {
        uploaded = await service.uploadImage(widget.storeId, _newPhoto!);
        imageUrl = uploaded;
      }

      await service.saveItem(
        id: widget.item?.id,
        storeId: widget.storeId,
        name: _name.text,
        description: _description.text,
        price: parsePriceInput(_price.text)!,
        section: _section.text,
        isAvailable: _available,
        imageUrl: imageUrl,
        ingredients: parseIngredients(_ingredients.text),
      );

      // The row now points at the new photo (or none): drop the old file.
      if (oldUrl != null && oldUrl != imageUrl) {
        await service.removeImage(oldUrl);
      }
      if (mounted) Navigator.pop(context, true);
    } on MenuException catch (e) {
      if (uploaded != null) await service.removeImage(uploaded);
      if (mounted) {
        setState(() => _saving = false);
        _snack(e.message);
      }
    } catch (e, st) {
      debugPrint('MenuItemForm: save failed: $e\n$st');
      if (uploaded != null) await service.removeImage(uploaded);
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

  Widget _photoBox() {
    final Widget content;
    if (_newPhotoBytes != null) {
      content = Image.memory(_newPhotoBytes!, fit: BoxFit.cover);
    } else if (_photoUrl != null && _photoUrl!.isNotEmpty) {
      content = CachedNetworkImage(
        imageUrl: _photoUrl!,
        fit: BoxFit.cover,
        memCacheWidth: 288,
        fadeInDuration: Duration.zero,
        errorWidget: (_, __, ___) => const Center(
          child: Icon(Icons.broken_image_outlined,
              color: PMColors.textSecondary),
        ),
      );
    } else {
      content = const Center(
        child: Icon(
          Icons.add_a_photo_outlined,
          size: 30,
          color: PMColors.textSecondary,
        ),
      );
    }

    final hasPhoto =
        _newPhoto != null || (_photoUrl != null && _photoUrl!.isNotEmpty);

    return Row(
      children: [
        GestureDetector(
          onTap: _saving ? null : _pickPhoto,
          child: Container(
            width: 96,
            height: 96,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: PMColors.cardLight,
              borderRadius: BorderRadius.circular(PMRadius.card),
            ),
            child: content,
          ),
        ),
        const SizedBox(width: PMSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hasPhoto ? 'Photo added' : 'Add a photo',
                style: PMTextStyles.bodyMedium,
              ),
              const SizedBox(height: 2),
              Text(
                'Optional. Dishes with photos get more orders.',
                style: PMTextStyles.caption,
              ),
              if (hasPhoto)
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                            _newPhoto = null;
                            _newPhotoBytes = null;
                            _photoUrl = null;
                          }),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    alignment: Alignment.centerLeft,
                  ),
                  child: const Text(
                    'Remove photo',
                    style: TextStyle(color: PMColors.error),
                  ),
                ),
            ],
          ),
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
            PMSpacing.md, PMSpacing.sm, PMSpacing.md, PMSpacing.xl,
          ),
          children: [
            _photoBox(),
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
              validator: (v) => parseIngredients(v ?? '').length >
                      kMaxIngredients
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
            const SizedBox(height: PMSpacing.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Available today', style: PMTextStyles.bodyRegular),
              subtitle: Text(
                'Switch off to show it as sold out.',
                style: PMTextStyles.caption,
              ),
              value: _available,
              onChanged:
                  _saving ? null : (v) => setState(() => _available = v),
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
