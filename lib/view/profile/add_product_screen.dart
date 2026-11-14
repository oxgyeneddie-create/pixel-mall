// lib/view/profile/add_product_screen.dart
//
// Add Product flow, in the order the seller thinks about it:
//   photos → name → description → category → category-specific details
//   (condition, colors, specs — see category_fields.dart) → price →
//   stock → optional flash sale.
//
// Photos: the first 3 form the swipe gallery on the product page; up to
// 6 more show lower down the page (Amazon/Noon style). Photos fill in
// order, so "More photos" opens once the first 3 are in.
//
// Prices accept short forms: "25k", "2.5k", "1m" (see price_input.dart).
//
// The flash sale is created after the product row exists. If the
// product saves but the flash sale fails, the product is kept and the
// seller is told — nothing is rolled back.
//
// The 15-free-listing-slot limit is NOT enforced here yet — open
// decision from Products sprint planning, deferred on purpose.

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/product_model.dart' show ProductSpec;
import '../../services/product_service.dart';
import '../../utils/category_fields.dart';
import '../../utils/currency_format.dart';
import '../../utils/price_input.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';

class AddProductScreen extends StatefulWidget {
  final String storeId;

  const AddProductScreen({super.key, required this.storeId});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  static const int _maxImages = 9; // 3 gallery + 6 "more photos"
  static const int _maxColors = 8;
  static const int _maxSpecs = 12;
  static const _colorPresets = <String, Color>{
    'Black': Color(0xFF1C1C1E),
    'White': Color(0xFFFFFFFF),
    'Silver': Color(0xFFC7C7CC),
    'Grey': Color(0xFF8E8E93),
    'Blue': Color(0xFF007AFF),
    'Red': Color(0xFFFF3B30),
    'Green': Color(0xFF34C759),
    'Gold': Color(0xFFD4AF37),
  };
  static const _discountPresets = [10, 20, 30, 50];
  static const _durations = <String, Duration>{
    '6 hours': Duration(hours: 6),
    '24 hours': Duration(hours: 24),
    '3 days': Duration(days: 3),
    '7 days': Duration(days: 7),
  };

  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _comparePriceCtrl = TextEditingController();
  final _stockCtrl = TextEditingController(text: '0');
  final _discountCtrl = TextEditingController(text: '20');
  final _flashLimitCtrl = TextEditingController();
  final _customColorCtrl = TextEditingController();

  // Index 0 is the main photo; 0–2 are the gallery, 3+ are "more photos".
  final List<File> _images = [];
  List<Map<String, dynamic>> _categories = [];
  String? _categoryId;
  bool _loadingCategories = true;
  bool _saving = false;

  bool _flashOn = false;
  String _durationKey = '24 hours';

  // Category-specific details (only saved when the category uses them).
  String? _condition;
  final List<String> _colors = [];
  final List<_SpecRow> _specRows = [];

  String? get _categoryName {
    for (final c in _categories) {
      if (c['id'] == _categoryId) return c['name'] as String?;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _comparePriceCtrl.dispose();
    _stockCtrl.dispose();
    _discountCtrl.dispose();
    _flashLimitCtrl.dispose();
    _customColorCtrl.dispose();
    for (final r in _specRows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final cats = await ProductService.instance.fetchCategories();
      if (!mounted) return;
      setState(() {
        _categories = cats;
        _loadingCategories = false;
      });
    } catch (e) {
      // Category is a convenience, not a blocker — category_id is
      // nullable, so the product can still save without one.
      debugPrint('CATEGORY LOAD ERROR: $e');
      if (!mounted) return;
      setState(() => _loadingCategories = false);
    }
  }

  // ── Photos ────────────────────────────────────────────────────

  Future<void> _pickImage() async {
    if (_images.length >= _maxImages) return;
    try {
      final x = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1400,
        imageQuality: 85,
      );
      if (x == null || !mounted) return;
      setState(() => _images.add(File(x.path)));
    } catch (e) {
      debugPrint('PRODUCT IMAGE PICK ERROR: $e');
      _snack('Could not open your gallery. Please try again.', isError: true);
    }
  }

  void _removeImage(int index) => setState(() => _images.removeAt(index));

  // Tapping a thumbnail promotes it to the main photo.
  void _makeMain(int index) {
    if (index == 0) return;
    setState(() {
      final f = _images.removeAt(index);
      _images.insert(0, f);
    });
  }

  // ── Derived values for live previews ──────────────────────────

  double? get _price => parsePriceInput(_priceCtrl.text);

  int? get _discount {
    final v = int.tryParse(_discountCtrl.text.trim());
    if (v == null || v < 1 || v > 90) return null;
    return v;
  }

  double? get _salePrice {
    final p = _price;
    final d = _discount;
    if (p == null || d == null) return null;
    return (p * (100 - d) / 100).roundToDouble();
  }

  // ── Save ──────────────────────────────────────────────────────

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final price = _price!; // validated above
    final compare = parsePriceInput(_comparePriceCtrl.text);
    final stockText = _stockCtrl.text.trim();
    final stock = stockText.isEmpty ? 0 : int.parse(stockText);
    final cfg = fieldsForCategory(_categoryName);
    final specs = cfg.specs
        ? _specRows
            .where((r) =>
                r.label.text.trim().isNotEmpty && r.value.text.trim().isNotEmpty)
            .map((r) => ProductSpec(
                label: r.label.text.trim(), value: r.value.text.trim()))
            .toList()
        : <ProductSpec>[];

    setState(() => _saving = true);
    try {
      // Images upload first — a product row should never be left
      // pointing at files that failed to upload. Order is preserved,
      // so images[0] stays the main photo.
      final imageUrls = <String>[];
      for (var i = 0; i < _images.length; i++) {
        imageUrls.add(await ProductService.instance.uploadProductImage(
          storeId: widget.storeId,
          file: _images[i],
          index: i,
        ));
      }

      final product = await ProductService.instance.createProduct(
        storeId: widget.storeId,
        title: _titleCtrl.text,
        description: _descCtrl.text,
        price: price,
        comparePrice: compare,
        categoryId: _categoryId,
        stock: stock,
        images: imageUrls,
        condition: cfg.condition ? _condition : null,
        colors: cfg.colors ? List<String>.from(_colors) : const [],
        specs: specs,
      );

      if (_flashOn) {
        try {
          final limitText = _flashLimitCtrl.text.trim();
          await ProductService.instance.createFlashSale(
            storeId: widget.storeId,
            productId: product.id,
            discountPct: _discount!,
            salePrice: _salePrice!,
            endsAt: DateTime.now().add(_durations[_durationKey]!),
            stockLimit: limitText.isEmpty ? null : int.parse(limitText),
          );
        } catch (e) {
          debugPrint('FLASH SALE CREATE ERROR: $e');
          // The product is saved — keep it, and say what didn't happen.
          if (!mounted) return;
          _snack(
            'Product saved, but the flash sale could not be created.',
            isError: true,
          );
          Navigator.pop(context, product);
          return;
        }
      }

      if (!mounted) return;
      Navigator.pop(context, product);
    } catch (e) {
      debugPrint('PRODUCT SAVE ERROR: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('Could not save product. Please try again.', isError: true);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: Colors.white)),
        backgroundColor: isError ? PMColors.error : PMColors.orange,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        title: const Text('Add Product', style: PMTextStyles.headline2),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(PMSpacing.md),
          children: [
            _sectionLabel('Photos'),
            const SizedBox(height: 2),
            Text(
              'Up to 9 photos. The first 3 are the swipe gallery; the rest show lower on the product page. Tap a photo to make it the main one.',
              style: PMTextStyles.caption,
            ),
            const SizedBox(height: PMSpacing.sm),
            _buildPhotos(),
            const SizedBox(height: PMSpacing.lg),

            _sectionLabel('Product Name'),
            const SizedBox(height: PMSpacing.sm),
            _textField(
              controller: _titleCtrl,
              hint: 'e.g. Nike Air Max 90',
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: PMSpacing.lg),

            _sectionLabel('Description'),
            const SizedBox(height: PMSpacing.sm),
            _textField(
              controller: _descCtrl,
              hint: 'Describe the product…',
              maxLines: 4,
            ),
            const SizedBox(height: PMSpacing.lg),

            _sectionLabel('Category'),
            const SizedBox(height: PMSpacing.sm),
            _buildCategoryPicker(),
            const SizedBox(height: PMSpacing.lg),

            ..._buildCategoryDetails(),

            _sectionLabel('Price (UGX)'),
            const SizedBox(height: PMSpacing.sm),
            _textField(
              controller: _priceCtrl,
              hint: 'e.g. 25000 or 25k',
              keyboardType: TextInputType.text,
              onChanged: (_) => setState(() {}),
              validator: (v) =>
                  parsePriceInput(v ?? '') == null ? 'Enter a price' : null,
            ),
            _hint(_price == null ? 'Tip: 25k = 25,000' : formatUgx(_price!)),
            const SizedBox(height: PMSpacing.md),

            _sectionLabel('Compare price (optional)'),
            const SizedBox(height: PMSpacing.sm),
            _textField(
              controller: _comparePriceCtrl,
              hint: 'The old price, e.g. 30k',
              keyboardType: TextInputType.text,
              onChanged: (_) => setState(() {}),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return null;
                final c = parsePriceInput(v);
                if (c == null) return 'Invalid amount';
                final p = _price;
                if (p != null && c <= p) return 'Must be higher than price';
                return null;
              },
            ),
            const SizedBox(height: PMSpacing.lg),

            _sectionLabel('Stock'),
            const SizedBox(height: PMSpacing.sm),
            _textField(
              controller: _stockCtrl,
              hint: '0',
              keyboardType: TextInputType.number,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return null;
                final n = int.tryParse(v.trim());
                if (n == null || n < 0) return 'Invalid';
                return null;
              },
            ),
            const SizedBox(height: PMSpacing.lg),

            _buildFlashSale(),
            const SizedBox(height: PMSpacing.xl),

            PMOrangeButton(
              label: _saving ? 'Saving…' : 'Save Product',
              onTap: _saving ? () {} : _save,
            ),
            const SizedBox(height: PMSpacing.xl),
          ],
        ),
      ),
    );
  }

  // ── Photos: compact tiles, 4 per row ──────────────────────────

  Widget _buildPhotos() {
    return LayoutBuilder(builder: (context, constraints) {
      const perRow = 4;
      const gap = PMSpacing.sm;
      final size = (constraints.maxWidth - gap * (perRow - 1)) / perRow;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (var i = 0; i < _images.length; i++)
            SizedBox(
              width: size,
              height: size,
              child: _photoTile(i, badge: i == 0 ? 'Main' : null),
            ),
          if (_images.length < _maxImages)
            SizedBox(
              width: size,
              height: size,
              child: _addTile(
                onTap: _pickImage,
                label: _images.isEmpty ? 'Add photo' : 'Add',
              ),
            ),
        ],
      );
    });
  }

  Widget _photoTile(int index, {String? badge}) {
    return GestureDetector(
      onTap: () => _makeMain(index),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(PMRadius.card),
            child: Image.file(_images[index], fit: BoxFit.cover),
          ),
          if (badge != null)
            Positioned(
              left: 8,
              bottom: 8,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.55),
                  borderRadius: BorderRadius.circular(PMRadius.badge),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
              onTap: () => _removeImage(index),
              child: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, size: 14, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _addTile({
    required VoidCallback onTap,
    required String label,
    bool large = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: PMColors.cardLight,
          borderRadius: BorderRadius.circular(PMRadius.card),
          border: Border.all(color: PMColors.divider),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.add_photo_alternate_outlined,
              size: large ? 34 : 24,
              color: large ? PMColors.orange : PMColors.textTertiary,
            ),
            const SizedBox(height: 6),
            Text(label, style: PMTextStyles.caption),
          ],
        ),
      ),
    );
  }

  Widget _emptySlot() {
    return Container(
      decoration: BoxDecoration(
        color: PMColors.cardLight.withOpacity(0.5),
        borderRadius: BorderRadius.circular(PMRadius.card),
        border: Border.all(color: PMColors.divider),
      ),
    );
  }

  // ── Flash sale ────────────────────────────────────────────────

  Widget _buildFlashSale() {
    return Container(
      padding: const EdgeInsets.all(PMSpacing.md),
      decoration: BoxDecoration(
        color: PMColors.cardLight,
        borderRadius: BorderRadius.circular(PMRadius.card),
        boxShadow: PMShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.flash_on_outlined,
                  size: 20, color: PMColors.orange),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Run a flash sale', style: PMTextStyles.bodyMedium),
              ),
              Switch.adaptive(
                value: _flashOn,
                activeColor: PMColors.orange,
                onChanged: (v) => setState(() => _flashOn = v),
              ),
            ],
          ),
          if (_flashOn) ...[
            const SizedBox(height: PMSpacing.sm),
            const Divider(height: 1, color: PMColors.divider),
            const SizedBox(height: PMSpacing.md),
            Text('Discount', style: PMTextStyles.caption),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: _discountPresets.map((d) {
                final selected = _discountCtrl.text.trim() == '$d';
                return _chip(
                  label: '$d%',
                  selected: selected,
                  onTap: () => setState(() => _discountCtrl.text = '$d'),
                );
              }).toList(),
            ),
            const SizedBox(height: PMSpacing.sm),
            _textField(
              controller: _discountCtrl,
              hint: 'Custom %, 1–90',
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              validator: (v) {
                if (!_flashOn) return null;
                final n = int.tryParse((v ?? '').trim());
                if (n == null || n < 1 || n > 90) return 'Enter 1 to 90';
                return null;
              },
            ),
            _hint(_salePrice == null
                ? 'Sale price shows once price and discount are set'
                : 'Sale price: ${formatUgx(_salePrice!)}'),
            const SizedBox(height: PMSpacing.md),
            Text('Ends in', style: PMTextStyles.caption),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _durations.keys.map((k) {
                return _chip(
                  label: k,
                  selected: _durationKey == k,
                  onTap: () => setState(() => _durationKey = k),
                );
              }).toList(),
            ),
            const SizedBox(height: PMSpacing.md),
            Text('Units on sale (optional)', style: PMTextStyles.caption),
            const SizedBox(height: 8),
            _textField(
              controller: _flashLimitCtrl,
              hint: 'Leave empty for no limit',
              keyboardType: TextInputType.number,
              validator: (v) {
                if (!_flashOn || v == null || v.trim().isEmpty) return null;
                final n = int.tryParse(v.trim());
                if (n == null || n < 1) return 'Invalid';
                return null;
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? PMColors.orange : PMColors.background,
          borderRadius: BorderRadius.circular(PMRadius.badge),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : PMColors.textPrimary,
          ),
        ),
      ),
    );
  }

  // ── Category-specific details ─────────────────────────────────

  List<Widget> _buildCategoryDetails() {
    final cfg = fieldsForCategory(_categoryName);
    if (!cfg.hasAny) return const [];
    return [
      if (cfg.condition) ...[
        _sectionLabel('Condition'),
        const SizedBox(height: PMSpacing.sm),
        Wrap(
          spacing: 8,
          children: productConditions.entries.map((e) {
            return _chip(
              label: e.value,
              selected: _condition == e.key,
              onTap: () => setState(
                  () => _condition = _condition == e.key ? null : e.key),
            );
          }).toList(),
        ),
        const SizedBox(height: PMSpacing.lg),
      ],
      if (cfg.colors) ...[
        _sectionLabel('Colors'),
        const SizedBox(height: PMSpacing.sm),
        _buildColors(),
        const SizedBox(height: PMSpacing.lg),
      ],
      if (cfg.specs) ...[
        _sectionLabel('Specifications'),
        const SizedBox(height: PMSpacing.sm),
        _buildSpecs(cfg),
        const SizedBox(height: PMSpacing.lg),
      ],
    ];
  }

  void _toggleColor(String name) {
    setState(() {
      if (_colors.contains(name)) {
        _colors.remove(name);
      } else if (_colors.length < _maxColors) {
        _colors.add(name);
      }
    });
  }

  void _addCustomColor() {
    final raw = _customColorCtrl.text.trim();
    if (raw.isEmpty) return;
    final name = raw[0].toUpperCase() + raw.substring(1);
    if (!_colors.any((c) => c.toLowerCase() == name.toLowerCase()) &&
        _colors.length < _maxColors) {
      setState(() => _colors.add(name));
    }
    _customColorCtrl.clear();
  }

  Widget _buildColors() {
    final custom =
        _colors.where((c) => !_colorPresets.containsKey(c)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ..._colorPresets.entries.map((e) {
              final selected = _colors.contains(e.key);
              return GestureDetector(
                onTap: () => _toggleColor(e.key),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected ? PMColors.orange : PMColors.cardLight,
                    borderRadius: BorderRadius.circular(PMRadius.badge),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: e.value,
                          shape: BoxShape.circle,
                          border: Border.all(color: PMColors.divider),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        e.key,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color:
                              selected ? Colors.white : PMColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
            ...custom.map((c) => _chip(
                  label: '$c  ✕',
                  selected: true,
                  onTap: () => _toggleColor(c),
                )),
          ],
        ),
        const SizedBox(height: PMSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _textField(
                controller: _customColorCtrl,
                hint: 'Other color, e.g. Space Grey',
              ),
            ),
            const SizedBox(width: PMSpacing.sm),
            TextButton(
              onPressed: _addCustomColor,
              child: const Text('Add',
                  style: TextStyle(color: PMColors.orange)),
            ),
          ],
        ),
      ],
    );
  }

  void _addSpecRow([String label = '']) {
    if (_specRows.length >= _maxSpecs) return;
    setState(() => _specRows.add(_SpecRow(label)));
  }

  void _removeSpecRow(int index) {
    final row = _specRows[index];
    setState(() => _specRows.removeAt(index));
    // Dispose after the frame so the field isn't torn down mid-build.
    WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
  }

  Widget _buildSpecs(CategoryFieldConfig cfg) {
    final used =
        _specRows.map((r) => r.label.text.trim().toLowerCase()).toSet();
    final suggestions = cfg.specSuggestions
        .where((s) => !used.contains(s.toLowerCase()))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _specRows.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: PMSpacing.sm),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: _textField(
                    controller: _specRows[i].label,
                    hint: 'e.g. RAM',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: PMSpacing.sm),
                Expanded(
                  flex: 3,
                  child: _textField(
                    controller: _specRows[i].value,
                    hint: 'e.g. 16GB',
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  color: PMColors.textTertiary,
                  onPressed: () => _removeSpecRow(i),
                ),
              ],
            ),
          ),
        if (suggestions.isNotEmpty && _specRows.length < _maxSpecs)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: suggestions
                .map((s) => GestureDetector(
                      onTap: () => _addSpecRow(s),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: PMColors.cardLight,
                          borderRadius: BorderRadius.circular(PMRadius.badge),
                          border: Border.all(color: PMColors.divider),
                        ),
                        child: Text('+ $s',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w500)),
                      ),
                    ))
                .toList(),
          ),
        if (_specRows.length < _maxSpecs)
          TextButton(
            onPressed: () => _addSpecRow(),
            child: const Text('+ Custom spec',
                style: TextStyle(color: PMColors.orange)),
          ),
      ],
    );
  }

  // ── Shared bits ───────────────────────────────────────────────

  Widget _sectionLabel(String text) => Text(
        text,
        style: PMTextStyles.bodyRegular.copyWith(
          fontWeight: FontWeight.w600,
          color: PMColors.textPrimary,
        ),
      );

  Widget _hint(String text) => Padding(
        padding: const EdgeInsets.only(top: 6, left: 4),
        child: Text(text, style: PMTextStyles.caption),
      );

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    int maxLines = 1,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      onChanged: onChanged,
      validator: validator,
      style: PMTextStyles.bodyRegular,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle:
            PMTextStyles.bodyRegular.copyWith(color: PMColors.textTertiary),
        filled: true,
        fillColor: PMColors.cardLight,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: PMSpacing.md,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PMRadius.card),
          borderSide: BorderSide.none,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PMRadius.card),
          borderSide: const BorderSide(color: PMColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PMRadius.card),
          borderSide: const BorderSide(color: PMColors.error),
        ),
      ),
    );
  }

  Widget _buildCategoryPicker() {
    if (_loadingCategories) {
      return Container(
        height: 48,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: PMSpacing.md),
        decoration: BoxDecoration(
          color: PMColors.cardLight,
          borderRadius: BorderRadius.circular(PMRadius.card),
        ),
        child: const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (_categories.isEmpty) {
      return Container(
        padding:
            const EdgeInsets.symmetric(horizontal: PMSpacing.md, vertical: 14),
        decoration: BoxDecoration(
          color: PMColors.cardLight,
          borderRadius: BorderRadius.circular(PMRadius.card),
        ),
        child: Text(
          'No categories available — product will save without one.',
          style: PMTextStyles.caption,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: PMSpacing.md),
      decoration: BoxDecoration(
        color: PMColors.cardLight,
        borderRadius: BorderRadius.circular(PMRadius.card),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _categoryId,
          isExpanded: true,
          hint: Text(
            'Select a category (optional)',
            style:
                PMTextStyles.bodyRegular.copyWith(color: PMColors.textTertiary),
          ),
          items: _categories
              .map((c) => DropdownMenuItem<String>(
                    value: c['id'] as String,
                    child: Text(
                      c['name'] as String? ?? '',
                      style: PMTextStyles.bodyRegular,
                    ),
                  ))
              .toList(),
          onChanged: (v) => setState(() => _categoryId = v),
        ),
      ),
    );
  }
}

class _SpecRow {
  final TextEditingController label;
  final TextEditingController value = TextEditingController();

  _SpecRow(String initialLabel)
      : label = TextEditingController(text: initialLabel);

  void dispose() {
    label.dispose();
    value.dispose();
  }
}