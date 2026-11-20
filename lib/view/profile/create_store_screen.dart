// lib/view/profile/create_store_screen.dart
//
// Shown for "Open a store" (product store) and, with a service category,
// for "Open a service centre" (store_type = 'service').
// This is the only place where store creation happens.
//
// Flow:
//   Profile tab → "Open a Store" → this screen → submit
//   → StoreDashboardScreen (on success)
//
// Design rules (Pixel Mall locked system):
//   Background: #F3EEE3 (oat)  |  Cards: #FFFFFF
//   CTA: #FF6B00 (orange, pill shape)
//   No gradients, no pink, no glow, no blobs

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/store_model.dart';
import '../../services/store_service.dart';
import '../../services/location_service.dart';
import 'store_dashboard_screen.dart';

class CreateStoreScreen extends StatefulWidget {
  const CreateStoreScreen({
    super.key,
    this.serviceCategoryId,
    this.serviceCategoryName,
  });

  /// Set when opening a service centre: the kind chosen in the picker.
  final String? serviceCategoryId;
  final String? serviceCategoryName;

  @override
  State<CreateStoreScreen> createState() => _CreateStoreScreenState();
}

class _CreateStoreScreenState extends State<CreateStoreScreen> {

  // ── Pixel Mall design tokens ──────────────────────────────────
  static const _bg       = Color(0xFFF3EEE3);
  static const _card     = Color(0xFFFFFFFF);
  static const _orange   = Color(0xFF2563EB);
  static const _textMain = Color(0xFF1C1C1E);
  static const _textSub  = Color(0xFF6C6C70);
  static const _border   = Color(0xFFE6DFD2);
  static const _error    = Color(0xFFFF3B30);

  bool get _isService => widget.serviceCategoryId != null;

  // ── Form state ────────────────────────────────────────────────
  final _formKey     = GlobalKey<FormState>();
  final _nameCon     = TextEditingController();
  final _descCon     = TextEditingController();
  final _whatsappCon = TextEditingController();

  // Dropdown selections — both ID and display name captured at selection time
  // so no lookup is needed at submit time.
  String? _categoryId;
  String? _categoryName;
  String? _cityCode;
  String? _cityName;

  // GPS snapshot captured silently on screen open. Stays null
  // if denied/unavailable — store creation never blocks on this.
  double? _lat;
  double? _lng;

  // Image files — null until the user picks something
  File? _coverFile;
  File? _logoFile;

  // Loading flags
  bool _dataLoading = true;
  bool _submitting  = false;

  // Dropdown data loaded from Supabase
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _cities     = [];

  final _picker = ImagePicker();

  // ── Lifecycle ─────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _categoryId   = widget.serviceCategoryId;
    _categoryName = widget.serviceCategoryName;
    _loadDropdowns();
    _prefillWhatsApp();
    _captureLocationSilently();
  }

  @override
  void dispose() {
    _nameCon.dispose();
    _descCon.dispose();
    _whatsappCon.dispose();
    super.dispose();
  }

  // ── Data ──────────────────────────────────────────────────────

  Future<void> _loadDropdowns() async {
    try {
      final results = await Future.wait([
        StoreService.instance.fetchActiveCities(),
        StoreService.instance.fetchCategories(),
      ]);
      if (!mounted) return;
      setState(() {
        _cities      = results[0];
        _categories  = results[1];
        _dataLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _dataLoading = false);
      _snack('Could not load form data. Please try again.', isError: true);
    }
  }

  Future<void> _prefillWhatsApp() async {
    try {
      final user  = Supabase.instance.client.auth.currentUser;
      final phone = user?.phone ?? user?.userMetadata?['phone'] as String?;
      if (phone != null && phone.isNotEmpty && mounted) {
        _whatsappCon.text = phone;
      }
    } catch (_) {
      // Silent — WhatsApp is validated on submit
    }
  }

  // Runs in parallel with form loading and typing; never shown to the user,
  // never blocks submission either way.
  Future<void> _captureLocationSilently() async {
    final result = await LocationService.instance.getCurrentSnapshot();
    if (!mounted || !result.isSuccess) return;
    setState(() {
      _lat = result.position!.latitude;
      _lng = result.position!.longitude;
    });
  }

  // ── Image picking ─────────────────────────────────────────────

  Future<void> _pickCover() async {
    final x = await _picker.pickImage(
      source: ImageSource.gallery, maxWidth: 1400, imageQuality: 85,
    );
    if (x != null && mounted) setState(() => _coverFile = File(x.path));
  }

  Future<void> _pickLogo() async {
    final x = await _picker.pickImage(
      source: ImageSource.gallery, maxWidth: 500, imageQuality: 90,
    );
    if (x != null && mounted) setState(() => _logoFile = File(x.path));
  }

  // ── Submit ────────────────────────────────────────────────────

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_cityCode == null) {
      _snack('Please select your city.', isError: true);
      return;
    }
    if (_categoryId == null) {
      _snack(
        _isService
            ? 'Please choose the kind of service.'
            : 'Please select what you sell.',
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);

    try {
      final result = await StoreService.instance.createStore(
        name:           _nameCon.text,
        description:    _descCon.text,
        categoryId:     _categoryId!,
        cityCode:       _cityCode!,
        whatsappNumber: _whatsappCon.text,
        coverImageFile: _coverFile,
        logoFile:       _logoFile,
        lat:            _lat,
        lng:            _lng,
        storeType:      _isService ? 'service' : 'product',
      );

      if (!mounted) return;

      // Build StoreModel immediately from form data + RPC result.
      // This avoids a second network round-trip just to show the dashboard.
      final store = StoreModel(
        id:            result.id,
        ownerId:       Supabase.instance.client.auth.currentUser!.id,
        name:          _nameCon.text.trim(),
        description:   _descCon.text.trim(),
        categoryId:    _categoryId,
        categoryName:  _categoryName ?? 'General',
        coverUrl:      null,  // Will be loaded from Supabase on next fetch
        logoUrl:       null,
        cityCode:      _cityCode!,
        cityName:      _cityName ?? _cityCode!,
        whatsapp:      _whatsappCon.text.trim(),
        storeNumber:   result.storeNumber,
        storeSlug:     result.storeSlug,
        followerCount: 0,
        totalSales:    0,
        rating:        0.0,
        reviewCount:   0,
        isActive:      true,
        createdAt:     DateTime.now(),
      );

      // A service centre has no product dashboard: hand control back to
      // the picker / Service management, which close themselves.
      if (_isService) {
        Navigator.pop(context, true);
        return;
      }

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => StoreDashboardScreen(store: store),
        ),
      );

    } on Exception catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceAll('Exception: ', '');

      if (msg.contains('USER_ALREADY_HAS_STORE')) {
        _snack(
          _isService
              ? 'You already have a service centre on Pixel Mall.'
              : 'You already have a store on Pixel Mall.',
          isError: true,
        );
      } else if (msg.contains('INVALID_CITY_CODE')) {
        _snack('That city is not operational yet.', isError: true);
      } else if (msg.contains('INVALID_CATEGORY')) {
        _snack('Invalid category. Please try again.', isError: true);
      } else if (msg.contains('NOT_AUTHENTICATED')) {
        _snack('Please sign in to open a store.', isError: true);
      } else {
        _snack('Error: $msg', isError: true);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// The kind of service chosen in the picker. Read-only here.
  Widget _lockedCategory() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle, size: 20, color: _orange),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _categoryName ?? 'Service',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _textMain,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content:         Text(msg, style: const TextStyle(color: Colors.white)),
        backgroundColor: isError ? _error : _orange,
        behavior:        SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin:          const EdgeInsets.all(16),
        duration:        const Duration(seconds: 5),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _bg,
        body: _dataLoading
            ? const Center(
                child: CircularProgressIndicator(color: _orange),
              )
            : CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: _buildHeader()),
                  SliverToBoxAdapter(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 24),
                          _section(
                            label: 'Store details',
                            child: Column(
                              children: [
                                _field(
                                  con:       _nameCon,
                                  label:     'Store name',
                                  hint:      'e.g. Kibanda Collections',
                                  maxLength: 60,
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                          ? 'Store name is required'
                                          : null,
                                ),
                                const SizedBox(height: 16),
                                _field(
                                  con:      _descCon,
                                  label:    'Description',
                                  hint:     'e.g. Women\'s fashion and accessories',
                                  maxLines: 3,
                                  maxLength: 300,
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                          ? 'Description is required'
                                          : null,
                                ),
                              ],
                            ),
                          ),
                          if (_isService)
                            _section(
                              label: 'Kind of service',
                              child: _lockedCategory(),
                            ),
                          if (!_isService)
                          _section(
                            label: 'What you sell',
                            child: _dropdown(
                              label: 'Category',
                              hint:  'Select a category',
                              value: _categoryId,
                              items: _categories.map((c) =>
                                DropdownMenuItem<String>(
                                  value: c['id'] as String,
                                  child: Text(c['name'] as String),
                                ),
                              ).toList(),
                              onChanged: (v) {
                                if (v == null) return;
                                setState(() {
                                  _categoryId   = v;
                                  _categoryName = _categories
                                      .firstWhere((c) => c['id'] == v,
                                          orElse: () => {'name': 'General'})
                                      ['name'] as String;
                                });
                              },
                            ),
                          ),
                          _section(
                            label: 'Location',
                            child: _dropdown(
                              label: 'City',
                              hint:  'Select your city',
                              value: _cityCode,
                              items: _cities.map((c) =>
                                DropdownMenuItem<String>(
                                  value: c['code'] as String,
                                  child: Text(c['name'] as String),
                                ),
                              ).toList(),
                              onChanged: (v) {
                                if (v == null) return;
                                setState(() {
                                  _cityCode = v;
                                  _cityName = _cities
                                      .firstWhere((c) => c['code'] == v,
                                          orElse: () => {'name': v})
                                      ['name'] as String;
                                });
                              },
                            ),
                          ),
                          _section(
                            label: 'Contact',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _field(
                                  con:          _whatsappCon,
                                  label:        'WhatsApp number',
                                  hint:         '+256 771 234 567',
                                  keyboardType: TextInputType.phone,
                                  validator: (v) {
                                    if (v == null || v.trim().isEmpty) {
                                      return 'WhatsApp number is required';
                                    }
                                    final digits = v.replaceAll(RegExp(r'\D'), '');
                                    if (digits.length < 9) {
                                      return 'Enter a valid phone number';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Buyers will contact you via WhatsApp.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color:    _textSub,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 32),
                          _submitBtn(),
                          const SizedBox(height: 48),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // ── Header: tall cover + overlapping circular logo ────────────

  Widget _buildHeader() {
    return Stack(
      clipBehavior: Clip.none,
      children: [

        // Cover photo
        GestureDetector(
          onTap: _pickCover,
          child: Container(
            height: 230,
            width:  double.infinity,
            color:  const Color(0xFFD1D1D6),
            child: _coverFile != null
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.file(_coverFile!, fit: BoxFit.cover),
                      Container(color: Colors.black.withOpacity(0.20)),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_outlined,
                          size:  36,
                          color: Colors.white.withOpacity(0.65)),
                      const SizedBox(height: 8),
                      Text('Add cover photo',
                          style: TextStyle(
                            color:      Colors.white.withOpacity(0.65),
                            fontSize:   14,
                            fontWeight: FontWeight.w500,
                          )),
                      const SizedBox(height: 4),
                      Text('Optional',
                          style: TextStyle(
                            color:    Colors.white.withOpacity(0.4),
                            fontSize: 12,
                          )),
                    ],
                  ),
          ),
        ),

        // Back button
        Positioned(
          top:  MediaQuery.of(context).padding.top + 8,
          left: 12,
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width:  36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.38),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.arrow_back_ios_new,
                  color: Colors.white, size: 18),
            ),
          ),
        ),

        // Page title overlaid on cover
        Positioned(
          bottom: 52,
          left:   0,
          right:  0,
          child: Center(
            child: Text(
              _isService ? 'Open your service centre' : 'Open your store',
              style: TextStyle(
                color:      Colors.white.withOpacity(0.92),
                fontSize:   20,
                fontWeight: FontWeight.w700,
                shadows: [
                  Shadow(
                    color:      Colors.black.withOpacity(0.45),
                    blurRadius: 10,
                  ),
                ],
              ),
            ),
          ),
        ),

        // Logo circle — sits on the bottom edge of the cover
        Positioned(
          bottom: -42,
          left:   0,
          right:  0,
          child: Center(
            child: GestureDetector(
              onTap: _pickLogo,
              child: Container(
                width:  88,
                height: 88,
                decoration: BoxDecoration(
                  shape:  BoxShape.circle,
                  color:  _card,
                  border: Border.all(color: _card, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color:      Colors.black.withOpacity(0.10),
                      blurRadius: 16,
                      offset:     const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: _logoFile != null
                      ? Image.file(_logoFile!, fit: BoxFit.cover)
                      : Container(
                          color: const Color(0xFFE6DFD2),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: const [
                              Icon(Icons.add_a_photo_outlined,
                                  size: 22, color: _textSub),
                              SizedBox(height: 4),
                              Text('Logo',
                                  style: TextStyle(
                                    fontSize:   11,
                                    color:      _textSub,
                                    fontWeight: FontWeight.w500,
                                  )),
                            ],
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Section card ──────────────────────────────────────────────

  Widget _section({required String label, required Widget child}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize:      11,
              fontWeight:    FontWeight.w600,
              color:         _textSub,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width:   double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color:        _card,
              borderRadius: BorderRadius.circular(14),
              border:       Border.all(color: _border, width: 0.8),
            ),
            child: child,
          ),
        ],
      ),
    );
  }

  // ── Text field ────────────────────────────────────────────────

  Widget _field({
    required TextEditingController con,
    required String label,
    required String hint,
    int maxLines  = 1,
    int? maxLength,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
              fontSize:   13,
              fontWeight: FontWeight.w600,
              color:      _textMain,
            )),
        const SizedBox(height: 8),
        TextFormField(
          controller:   con,
          maxLines:     maxLines,
          maxLength:    maxLength,
          keyboardType: keyboardType,
          validator:    validator,
          style: const TextStyle(fontSize: 15, color: _textMain),
          decoration: InputDecoration(
            hintText:       hint,
            hintStyle:      const TextStyle(color: _textSub, fontSize: 15),
            counterText:    '',
            filled:         true,
            fillColor:      _bg,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14, vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide:   const BorderSide(color: _border, width: 0.8),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide:   const BorderSide(color: _border, width: 0.8),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide:   const BorderSide(color: _orange, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide:   const BorderSide(color: _error, width: 1.2),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide:   const BorderSide(color: _error, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  // ── Dropdown ──────────────────────────────────────────────────

  Widget _dropdown({
    required String  label,
    required String  hint,
    required String? value,
    required List<DropdownMenuItem<String>> items,
    required void Function(String?) onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
              fontSize:   13,
              fontWeight: FontWeight.w600,
              color:      _textMain,
            )),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color:        _bg,
            borderRadius: BorderRadius.circular(10),
            border:       Border.all(color: _border, width: 0.8),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value:      value,
              isExpanded: true,
              hint:       Text(hint,
                  style: const TextStyle(color: _textSub, fontSize: 15)),
              icon:       const Icon(Icons.keyboard_arrow_down, color: _textSub),
              style:      const TextStyle(fontSize: 15, color: _textMain),
              items:      items,
              onChanged:  onChanged,
            ),
          ),
        ),
      ],
    );
  }

  // ── Submit button ─────────────────────────────────────────────

  Widget _submitBtn() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        width:  double.infinity,
        height: 52,
        child: ElevatedButton(
          onPressed: _submitting ? null : _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor:         _orange,
            disabledBackgroundColor: _orange.withOpacity(0.55),
            foregroundColor:         Colors.white,
            elevation:               0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
            ),
          ),
          child: _submitting
              ? const SizedBox(
                  width:  22,
                  height: 22,
                  child:  CircularProgressIndicator(
                    color: Colors.white, strokeWidth: 2.5,
                  ),
                )
              : Text(
                  _isService ? 'Open service centre' : 'Open store',
                  style: TextStyle(
                    fontSize:      16,
                    fontWeight:    FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
        ),
      ),
    );
  }
}