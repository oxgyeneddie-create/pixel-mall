// lib/view/profile/store_dashboard_screen.dart
//
// Owner-only screen. Shown after store creation and when the
// owner taps their store card on the Profile tab.
//
// "Store manager" is a horizontal row of cards: My Products, Add
// Product, Look for Talents, and More (scrolls down to Store
// Settings). Flash sales are created inside Add Product; services are
// offered from the Profile tab's Service managers card, so neither has
// a row here any more.
//
// Look for Talents opens PostJobScreen. That screen's RLS check is
// poster_id = my_user_id() (users.id, not the auth id), so the id is
// resolved through DatabaseService.fetchCurrentUser() at tap time
// instead of assuming store.ownerId is the same value.
//
// Uses StoreModel fields from the confirmed schema:
//   coverUrl, logoUrl, whatsapp, cityCode, cityName, storeNumber,
//   categoryName, followerCount, totalSales, rating, reviewCount, isActive

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/store_model.dart';
import '../../models/working_hours.dart';
import '../../services/database_service.dart';
import '../../services/store_service.dart';
import '../../services/product_service.dart';
import '../../services/working_hours_service.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import 'add_product_screen.dart';
import 'post_job_screen.dart';
import 'product_list_screen.dart';
import 'store_page_settings_screen.dart';
import 'working_hours_screen.dart';

class StoreDashboardScreen extends StatefulWidget {
  final StoreModel store;

  const StoreDashboardScreen({super.key, required this.store});

  @override
  State<StoreDashboardScreen> createState() => _StoreDashboardScreenState();
}

class _StoreDashboardScreenState extends State<StoreDashboardScreen> {
  // PMColors.orange and PMColors.error are already used directly in
  // product_list_screen.dart and add_product_screen.dart, so this file
  // reuses them instead of keeping a second hardcoded copy that could
  // drift. _green stays local — couldn't confirm PMColors exposes an
  // equivalent success/green token without seeing pm_theme.dart.
  static const _green = Color(0xFF34C759);

  late StoreModel _store;
  bool _uploadingCover = false;
  bool _uploadingLogo  = false;

  int _productCount = 0;
  bool _loadingProductCount = true;
  WorkingHours? _hours;
  bool _hoursLoading = true;

  final _picker = ImagePicker();
  final _scrollCtrl = ScrollController();
  final _settingsKey = GlobalKey();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _store = widget.store;
    _loadProductCount();
    _loadHours();
  }

  Future<void> _loadHours() async {
    try {
      final hours = await WorkingHoursService.instance.fetch(_store.id);
      if (!mounted) return;
      setState(() {
        _hours = hours;
        _hoursLoading = false;
      });
    } catch (e) {
      // The row just shows "Not set" — the screen itself still works.
      debugPrint('DASHBOARD HOURS LOAD ERROR: $e');
      if (!mounted) return;
      setState(() => _hoursLoading = false);
    }
  }

  Future<void> _openWorkingHours() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => WorkingHoursScreen(storeId: _store.id),
      ),
    );
    if (saved == true) {
      _snack('Working hours saved.');
      _loadHours();
    }
  }

  Future<void> _loadProductCount() async {
    try {
      final count = await ProductService.instance.fetchProductCount(_store.id);
      if (!mounted) return;
      setState(() {
        _productCount = count;
        _loadingProductCount = false;
      });
    } catch (e) {
      debugPrint('PRODUCT COUNT LOAD ERROR: $e');
      if (!mounted) return;
      setState(() => _loadingProductCount = false);
    }
  }

  Future<void> _openAddProduct() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddProductScreen(storeId: _store.id),
      ),
    );
    // AddProductScreen pops with the created product on success, or
    // null if the owner backed out — only refresh when something changed.
    if (result != null) _loadProductCount();
  }

  Future<void> _openMyListings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductListScreen(storeId: _store.id),
      ),
    );
    // Refresh regardless of what's returned — deletes inside the
    // listings screen should be reflected here too.
    _loadProductCount();
  }

  Future<void> _openLookForTalents() async {
    try {
      final user = await DatabaseService.instance.fetchCurrentUser();
      if (!mounted) return;
      if (user == null) {
        _snack('Could not find your account. Please sign in again.',
            isError: true);
        return;
      }
      final posted = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => PostJobScreen(userId: user.id)),
      );
      if (posted == true) _snack('Job posted.');
    } catch (e) {
      debugPrint('LOOK FOR TALENTS ERROR: $e');
      _snack('Could not open the job form. Please try again.', isError: true);
    }
  }

  void _scrollToSettings() {
    final ctx = _settingsKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      alignment: 0.05,
    );
  }

  // WhatsApp on/off + social links shown on the public store page.
  Future<void> _openPageSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StorePageSettingsScreen(
          storeId:  _store.id,
          whatsapp: _store.whatsapp,
        ),
      ),
    );
  }

  // ── Image picking + upload ────────────────────────────────────

  Future<void> _pickAndUploadCover() async {
    final x = await _picker.pickImage(
      source: ImageSource.gallery, maxWidth: 1400, imageQuality: 85,
    );
    if (x == null || !mounted) return;

    // Capture the old URL before doing anything — we only delete it
    // after the new one is confirmed uploaded and saved.
    final oldUrl = _store.coverUrl;

    setState(() => _uploadingCover = true);
    try {
      final url = await StoreService.instance.uploadImage(
        storeId: _store.id,
        bucket:  'store-covers',
        file:    File(x.path),
      );
      await StoreService.instance.updateStore(
        storeId:  _store.id,
        coverUrl: url,
      );
      if (!mounted) return;
      setState(() {
        _store = _store.copyWith(coverUrl: url);
        _uploadingCover = false;
      });
      _snack('Cover photo updated.');

      // Clean up the old file now that the new one is live.
      // Non-fatal by design — never undo a successful update over this.
      if (oldUrl != null && oldUrl.isNotEmpty) {
        StoreService.instance.deleteImage(
          bucket:    'store-covers',
          publicUrl: oldUrl,
        ).catchError((e) {
          // Old file just stays orphaned in storage — logged so it's
          // visible if this starts failing consistently.
          debugPrint('OLD COVER CLEANUP ERROR: $e');
        });
      }
    } catch (e) {
      debugPrint('COVER UPLOAD ERROR: $e');
      if (!mounted) return;
      setState(() => _uploadingCover = false);
      _snack('Could not update cover photo. Please try again.', isError: true);
    }
  }

  Future<void> _pickAndUploadLogo() async {
    final x = await _picker.pickImage(
      source: ImageSource.gallery, maxWidth: 500, imageQuality: 90,
    );
    if (x == null || !mounted) return;

    // Capture the old URL before doing anything — we only delete it
    // after the new one is confirmed uploaded and saved.
    final oldUrl = _store.logoUrl;

    setState(() => _uploadingLogo = true);
    try {
      final url = await StoreService.instance.uploadImage(
        storeId: _store.id,
        bucket:  'store-logos',
        file:    File(x.path),
      );
      await StoreService.instance.updateStore(
        storeId: _store.id,
        logoUrl: url,
      );
      if (!mounted) return;
      setState(() {
        _store = _store.copyWith(logoUrl: url);
        _uploadingLogo = false;
      });
      _snack('Logo updated.');

      // Clean up the old file now that the new one is live.
      // Non-fatal by design — never undo a successful update over this.
      if (oldUrl != null && oldUrl.isNotEmpty) {
        StoreService.instance.deleteImage(
          bucket:    'store-logos',
          publicUrl: oldUrl,
        ).catchError((e) {
          // Old file just stays orphaned in storage — logged so it's
          // visible if this starts failing consistently.
          debugPrint('OLD LOGO CLEANUP ERROR: $e');
        });
      }
    } catch (e) {
      debugPrint('LOGO UPLOAD ERROR: $e');
      if (!mounted) return;
      setState(() => _uploadingLogo = false);
      _snack('Could not update logo. Please try again.', isError: true);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content:         Text(msg, style: const TextStyle(color: Colors.white)),
        backgroundColor: isError ? PMColors.error : PMColors.orange,
        behavior:        SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin:          const EdgeInsets.all(16),
        duration:        const Duration(seconds: 3),
      ),
    );
  }

  // ── Bottom sheet: choose what to edit ─────────────────────────

  void _showEditBannerLogoSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: PMColors.cardLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width:  36,
              height: 4,
              decoration: BoxDecoration(
                color: PMColors.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Edit Banner & Logo', style: PMTextStyles.headline2),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined, color: PMColors.textSecondary),
              title: const Text('Change Cover Photo', style: PMTextStyles.bodyRegular),
              onTap: () {
                Navigator.pop(sheetCtx);
                _pickAndUploadCover();
              },
            ),
            ListTile(
              leading: const Icon(Icons.account_circle_outlined, color: PMColors.textSecondary),
              title: const Text('Change Logo', style: PMTextStyles.bodyRegular),
              onTap: () {
                Navigator.pop(sheetCtx);
                _pickAndUploadLogo();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: PMColors.background,
        body: CustomScrollView(
          controller: _scrollCtrl,
          slivers: [
            _buildHeader(context),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(PMSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: PMSpacing.lg),
                    _buildStoreMeta(),
                    const SizedBox(height: PMSpacing.md),
                    _buildRevenueCard(),
                    const SizedBox(height: PMSpacing.md),
                    _buildStatsRow(),
                    const SizedBox(height: PMSpacing.lg),
                    const Text('Store manager',
                        style: PMTextStyles.sectionHeader),
                    const SizedBox(height: PMSpacing.sm),
                    _buildManagerRow(),
                    const SizedBox(height: PMSpacing.lg),
                    Text('Store Settings',
                        key: _settingsKey,
                        style: PMTextStyles.sectionHeader),
                    const SizedBox(height: PMSpacing.sm),
                    _buildSettingsGroup(),
                    const SizedBox(height: PMSpacing.xl),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Header: cover + overlapping logo + store number ───────────

  Widget _buildHeader(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;

    return SliverToBoxAdapter(
      child: Stack(
        clipBehavior: Clip.none,
        children: [

          // Cover image
          Container(
            height: 190,
            width:  double.infinity,
            color:  const Color(0xFFD1D1D6),
            child: _store.hasCover
                ? Image.network(
                    _store.coverUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _coverPlaceholder(),
                  )
                : _coverPlaceholder(),
          ),

          // Upload overlay spinner while cover is uploading
          if (_uploadingCover)
            Positioned.fill(
              child: Container(
                height: 190,
                color: Colors.black.withOpacity(0.35),
                child: const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              ),
            ),

          // Back button
          Positioned(
            top:  topPad + 8,
            left: 12,
            child: _iconButton(
              icon:  Icons.arrow_back_ios_new,
              onTap: () => Navigator.pop(context, _store),
            ),
          ),

          // Edit button — reserved for full store-edit sprint (name/desc/etc)
          Positioned(
            top:   topPad + 8,
            right: 12,
            child: _iconButton(
              icon:  Icons.edit_outlined,
              onTap: () {
                // Wired in the store-settings sprint
              },
            ),
          ),

          // Store number badge — shown inside cover at bottom
          if (_store.storeNumber != null)
            Positioned(
              bottom: 52,
              left:   0,
              right:  0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color:        Colors.black.withOpacity(0.45),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _store.storeNumber!,
                    style: const TextStyle(
                      color:         Colors.white,
                      fontSize:      12,
                      fontWeight:    FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ),

          // Logo — centered, overlaps bottom edge of cover
          Positioned(
            bottom: -40,
            left:   0,
            right:  0,
            child: Center(
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Container(
                    width:  80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape:     BoxShape.circle,
                      color:     PMColors.cardLight,
                      border:    Border.all(color: PMColors.cardLight, width: 3),
                      boxShadow: PMShadows.card,
                    ),
                    child: ClipOval(
                      child: _store.hasLogo
                          ? Image.network(
                              _store.logoUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => _initialsAvatar(),
                            )
                          : _initialsAvatar(),
                    ),
                  ),
                  if (_uploadingLogo)
                    Container(
                      width:  80,
                      height: 80,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black26,
                      ),
                      child: const Center(
                        child: SizedBox(
                          width: 22, height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2.2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Pixel Mall design system: no gradients, no glow, no pink.
  // Empty state is a flat neutral surface with a centered icon —
  // legible regardless of whether store.name is shown elsewhere.
  Widget _coverPlaceholder() {
    return Container(
      color: const Color(0xFFD1D1D6),
      child: Center(
        child: Icon(
          Icons.storefront_outlined,
          size: 40,
          color: Colors.white.withOpacity(0.75),
        ),
      ),
    );
  }

  Widget _iconButton({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width:  36,
        height: 36,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.38),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }

  Widget _initialsAvatar() {
    // Guard empty/whitespace-only segments — an empty store name (or
    // double spaces) would otherwise crash on w[0] of an empty string.
    final words = _store.name.trim().split(' ').where((w) => w.isNotEmpty);
    final initials = words.take(2).map((w) => w[0].toUpperCase()).join();
    return Container(
      color: PMColors.orange.withOpacity(0.10),
      child: Center(
        child: Text(
          initials.isEmpty ? '?' : initials,
          style: const TextStyle(
            fontSize:   24,
            fontWeight: FontWeight.w700,
            color:      PMColors.orange,
          ),
        ),
      ),
    );
  }

  // ── Store meta row (name + status badge) ─────────────────────

  Widget _buildStoreMeta() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _store.name,
                style: PMTextStyles.headline2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Text(
                '${_store.categoryName} · ${_store.cityName}',
                style: PMTextStyles.caption,
              ),
            ],
          ),
        ),
        // Open / Closed badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _store.isActive
                ? _green.withOpacity(0.12)
                : PMColors.textTertiary.withOpacity(0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            _store.isActive ? 'Open' : 'Closed',
            style: TextStyle(
              fontSize:   11,
              fontWeight: FontWeight.w600,
              color:      _store.isActive ? _green : PMColors.textTertiary,
            ),
          ),
        ),
      ],
    );
  }

  // ── Revenue card ──────────────────────────────────────────────

  Widget _buildRevenueCard() {
    return Container(
      width:   double.infinity,
      padding: const EdgeInsets.all(PMSpacing.md),
      decoration: BoxDecoration(
        color:        PMColors.textPrimary,
        borderRadius: BorderRadius.circular(PMRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'TOTAL REVENUE',
            style: TextStyle(
              fontSize:      10,
              fontWeight:    FontWeight.w600,
              color:         Colors.white54,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _store.formattedRevenue,
            style: const TextStyle(
              fontSize:      28,
              fontWeight:    FontWeight.w700,
              color:         Colors.white,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: PMSpacing.md),
          Row(
            children: [
              _revStat('Sales',     '${_store.totalSales}'),
              const SizedBox(width: PMSpacing.lg),
              _revStat('Followers', '${_store.followerCount}'),
              const SizedBox(width: PMSpacing.lg),
              _revStat('Rating',    _store.rating > 0
                  ? _store.rating.toStringAsFixed(1)
                  : '—'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _revStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value,
            style: const TextStyle(
              fontSize:   15,
              fontWeight: FontWeight.w700,
              color:      Colors.white,
            )),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(fontSize: 11, color: Colors.white54)),
      ],
    );
  }

  // ── Stats row ─────────────────────────────────────────────────

  Widget _buildStatsRow() {
    return Row(
      children: [
        Expanded(
          child: _statCard(
            icon:  Icons.inventory_2_outlined,
            label: 'Products',
            value: _loadingProductCount ? '—' : '$_productCount',
            sub:   'listed',
          ),
        ),
        const SizedBox(width: PMSpacing.sm),
        Expanded(
          child: _statCard(
            icon:      Icons.star_outline,
            label:     'Reviews',
            value:     _store.reviewCount > 0
                ? '${_store.reviewCount}'
                : '—',
            sub:       _store.reviewCount > 0
                ? '${_store.rating.toStringAsFixed(1)} avg'
                : 'none yet',
            iconColor: PMColors.orange,
          ),
        ),
      ],
    );
  }

  Widget _statCard({
    required IconData icon,
    required String   label,
    required String   value,
    required String   sub,
    Color             iconColor = PMColors.textSecondary,
  }) {
    return Container(
      padding:    const EdgeInsets.all(PMSpacing.md),
      decoration: BoxDecoration(
        color:        PMColors.cardLight,
        borderRadius: BorderRadius.circular(PMRadius.card),
        boxShadow:    PMShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(height: 10),
          Text(value,
              style: const TextStyle(
                fontSize:   22,
                fontWeight: FontWeight.w700,
                color:      PMColors.textPrimary,
              )),
          const SizedBox(height: 2),
          Text(label, style: PMTextStyles.caption),
          const SizedBox(height: 2),
          Text(sub,
              style: PMTextStyles.caption
                  .copyWith(color: PMColors.textTertiary)),
        ],
      ),
    );
  }

  // ── Store manager row ─────────────────────────────────────────

  Widget _buildManagerRow() {
    return SizedBox(
      height: 118,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        children: [
          _ManagerCard(
            icon:     Icons.inventory_2_outlined,
            label:    'My Products',
            sub:      _loadingProductCount ? '—' : '$_productCount listed',
            onTap:    _openMyListings,
          ),
          const SizedBox(width: PMSpacing.sm),
          _ManagerCard(
            icon:  Icons.add_box_outlined,
            label: 'Add Product',
            sub:   'Photos, price, flash sale',
            onTap: _openAddProduct,
          ),
          const SizedBox(width: PMSpacing.sm),
          _ManagerCard(
            icon:  Icons.person_search_outlined,
            label: 'Look for Talents',
            sub:   'Post a job',
            onTap: _openLookForTalents,
          ),
          const SizedBox(width: PMSpacing.sm),
          _ManagerCard(
            icon:  Icons.more_horiz,
            label: 'More',
            sub:   'Settings',
            width: 92,
            onTap: _scrollToSettings,
          ),
        ],
      ),
    );
  }

  // ── Settings group ────────────────────────────────────────────

  Widget _buildSettingsGroup() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(PMRadius.card),
      child: Column(
        children: [
          _StoreStatusTile(
            isActive: _store.isActive,
            storeId:  _store.id,
            onChanged: (v) => setState(() => _store = _store.copyWith(isActive: v)),
          ),
          PMRowTile(
            icon:  Icons.photo_camera_outlined,
            label: 'Edit Banner & Logo',
            onTap: _showEditBannerLogoSheet,
          ),
          PMRowTile(
            icon:     Icons.category_outlined,
            label:    'Store Category',
            trailing: Text(_store.categoryName, style: PMTextStyles.caption),
            onTap:    () {},
          ),
          PMRowTile(
            icon:     Icons.location_on_outlined,
            label:    'Store Location',
            trailing: Text(_store.cityName, style: PMTextStyles.caption),
            onTap:    () {},
          ),
          PMRowTile(
            icon:     Icons.schedule_outlined,
            label:    'Working Hours',
            trailing: Text(
              _hoursLoading
                  ? '—'
                  : (_hours?.todayLabel(DateTime.now()) ?? 'Not set'),
              style: PMTextStyles.caption,
            ),
            onTap:    _openWorkingHours,
          ),
          PMRowTile(
            icon:     Icons.chat_outlined,
            label:    'WhatsApp & Social Links',
            trailing: Text(
              _store.whatsapp ?? 'Not set',
              style: PMTextStyles.caption,
            ),
            isLast: true,
            onTap:  _openPageSettings,
          ),
        ],
      ),
    );
  }
}

// ── Store manager card ────────────────────────────────────────

class _ManagerCard extends StatelessWidget {
  final IconData     icon;
  final String       label;
  final String       sub;
  final double       width;
  final VoidCallback onTap;

  const _ManagerCard({
    required this.icon,
    required this.label,
    required this.sub,
    required this.onTap,
    this.width = 132,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: PMColors.cardLight,
        borderRadius: BorderRadius.circular(PMRadius.card),
        boxShadow: PMShadows.card,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(PMRadius.card),
          child: Container(
            width: width,
            padding: const EdgeInsets.all(PMSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: PMColors.orangeLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: PMColors.orange),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PMTextStyles.bodyMedium.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PMTextStyles.caption,
                  ),
                ],
              ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Store status toggle ───────────────────────────────────────
//
// Persists the toggle to Supabase immediately on change, and
// reports the new value up via onChanged so the parent's local
// _store stays in sync without a full reload.

class _StoreStatusTile extends StatefulWidget {
  final bool isActive;
  final String storeId;
  final ValueChanged<bool> onChanged;

  const _StoreStatusTile({
    required this.isActive,
    required this.storeId,
    required this.onChanged,
  });

  @override
  State<_StoreStatusTile> createState() => _StoreStatusTileState();
}

class _StoreStatusTileState extends State<_StoreStatusTile> {
  late bool _isActive;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _isActive = widget.isActive;
  }

  Future<void> _toggle(bool v) async {
    setState(() { _isActive = v; _saving = true; });
    try {
      await StoreService.instance.updateStore(
        storeId:  widget.storeId,
        isActive: v,
      );
      widget.onChanged(v);
    } catch (e) {
      debugPrint('STORE STATUS TOGGLE ERROR: $e');
      // Revert UI on failure so it doesn't lie about the saved state,
      // and tell the owner why the switch snapped back.
      if (mounted) {
        setState(() => _isActive = !v);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update store status. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: PMColors.cardLight,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: PMSpacing.md, vertical: 14),
            child: Row(
              children: [
                const Icon(Icons.storefront_outlined,
                    size: 20, color: PMColors.textSecondary),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('Store Status', style: PMTextStyles.bodyRegular),
                ),
                if (_saving)
                  const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Switch.adaptive(
                    value:       _isActive,
                    activeColor: PMColors.orange,
                    onChanged:   _toggle,
                  ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(left: 48),
            child:   Divider(height: 1, color: PMColors.divider),
          ),
        ],
      ),
    );
  }
}