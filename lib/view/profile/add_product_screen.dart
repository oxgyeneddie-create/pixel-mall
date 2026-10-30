// lib/view/profile/add_product_screen.dart
//
// Replaces the "Add New Product" stub in store_dashboard_screen.dart.
// Inserts into the confirmed 19-column `products` table.
//
// Two decisions made without asking again, flagged here rather than
// silently baked in:
//   1. `stock` is nullable with no DB default, so this form always
//      writes a value (defaults to 0) rather than leaving it null.
//   2. The 15-free-listing-slot limit is NOT enforced in this screen
//      yet — open decision from Products sprint planning, deferred
//      on purpose, not forgotten.

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/product_model.dart';
import '../../services/product_service.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';

class AddProductScreen extends StatefulWidget {
  final String storeId;

  const AddProductScreen({super.key, required this.storeId});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _comparePriceCtrl = TextEditingController();
  final _stockCtrl = TextEditingController(text: '0');

  final List<File> _pickedImages = [];
  List<Map<String, dynamic>> _categories = [];
  String? _categoryId;
  bool _loadingCategories = true;
  bool _saving = false;

  static const _maxImages = 6;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    try {
      final cats = await ProductService.instance.fetchCategories();
      if (!mounted) return;
      setState(() {
        _categories = cats;
        _loadingCategories = false;
      });
    } catch (_) {
      // Category list is a convenience, not a blocker — category_id
      // is nullable, so the product can still save without one.
      if (!mounted) return;
      setState(() => _loadingCategories = false);
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _comparePriceCtrl.dispose();
    _stockCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_pickedImages.length >= _maxImages) return;
    final x = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1400,
      imageQuality: 85,
    );
    if (x == null) return;
    setState(() => _pickedImages.add(File(x.path)));
  }

  void _removeImage(int index) {
    setState(() => _pickedImages.removeAt(index));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      // Images upload first — a product row should never be left
      // pointing at files that failed to upload.
      final imageUrls = <String>[];
      for (var i = 0; i < _pickedImages.length; i++) {
        final url = await ProductService.instance.uploadProductImage(
          storeId: widget.storeId,
          file: _pickedImages[i],
          index: i,
        );
        imageUrls.add(url);
      }

      final price = double.parse(_priceCtrl.text.trim());
      final comparePriceText = _comparePriceCtrl.text.trim();
      final comparePrice =
          comparePriceText.isEmpty ? null : double.parse(comparePriceText);
      final stockText = _stockCtrl.text.trim();
      final stock = stockText.isEmpty ? 0 : int.parse(stockText);

      final product = await ProductService.instance.createProduct(
        storeId: widget.storeId,
        title: _titleCtrl.text,
        description: _descCtrl.text,
        price: price,
        comparePrice: comparePrice,
        categoryId: _categoryId,
        stock: stock,
        images: imageUrls,
      );

      if (!mounted) return;
      Navigator.pop(context, product);
    } catch (e) {
      // debugPrint (not print) so this is a no-op in release builds by
      // convention but still visible during development — bare print()
      // doesn't get stripped either, but debugPrint is the standard
      // Flutter idiom and handles long output without truncation.
      debugPrint('PRODUCT SAVE ERROR: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Could not save product. Please try again.',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: PMColors.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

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
            const SizedBox(height: PMSpacing.sm),
            _buildImagePicker(),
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

            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionLabel('Price (UGX)'),
                      const SizedBox(height: PMSpacing.sm),
                      _textField(
                        controller: _priceCtrl,
                        hint: '0',
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Required';
                          if (double.tryParse(v.trim()) == null) return 'Invalid';
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: PMSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionLabel('Compare price'),
                      const SizedBox(height: PMSpacing.sm),
                      _textField(
                        controller: _comparePriceCtrl,
                        hint: 'Optional',
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          if (double.tryParse(v.trim()) == null) return 'Invalid';
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: PMSpacing.lg),

            _sectionLabel('Stock Quantity'),
            const SizedBox(height: PMSpacing.sm),
            _textField(
              controller: _stockCtrl,
              hint: '0',
              keyboardType: TextInputType.number,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return null;
                if (int.tryParse(v.trim()) == null) return 'Invalid';
                return null;
              },
            ),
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

  Widget _sectionLabel(String text) => Text(
        text,
        style: PMTextStyles.bodyRegular.copyWith(
          fontWeight: FontWeight.w600,
          color: PMColors.textPrimary,
        ),
      );

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    int maxLines = 1,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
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

  Widget _buildImagePicker() {
    return SizedBox(
      height: 88,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          ..._pickedImages.asMap().entries.map((entry) {
            final index = entry.key;
            final file = entry.value;
            return Padding(
              padding: const EdgeInsets.only(right: PMSpacing.sm),
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(PMRadius.card),
                    child: Image.file(
                      file,
                      width: 88,
                      height: 88,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: () => _removeImage(index),
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close,
                            size: 13, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          if (_pickedImages.length < _maxImages)
            GestureDetector(
              onTap: _pickImage,
              child: Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: PMColors.cardLight,
                  borderRadius: BorderRadius.circular(PMRadius.card),
                  border: Border.all(color: PMColors.divider),
                ),
                child: const Icon(Icons.add_photo_alternate_outlined,
                    color: PMColors.textTertiary),
              ),
            ),
        ],
      ),
    );
  }
}