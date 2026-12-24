// lib/view/profile/service_category_picker_screen.dart
//
// Second window of "Open a service centre" (after the welcome screen): the
// person chooses the kind of service they will offer. One photo card per
// kind, two across. The choice opens the centre form with that kind locked
// in. Pops with true once the centre has been created.
//
// Before the form: Food & Beverages and Real Estate & Accommodation go
// straight on as an organization; every other kind asks Individual or
// Organization first. A person can hold one of each per kind, so a kind
// whose slots are all used says so instead of opening the form.
//
// Card photos are the bundled assets/categories/<slug>.webp (no egress); a
// missing photo keeps the category icon. Card proportions follow
// kCategoryCardWidth / kCategoryCardImageHeight so this grid matches the
// Services row on the Market and Talent tabs.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/database_service.dart';
import '../../services/store_service.dart';
import '../../utils/pm_theme.dart';
import '../../utils/provider_type.dart';
import '../../utils/service_type.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import '../../widgets/talent/talent_cards.dart'
    show TalentCategoryVisuals, kCategoryCardWidth, kCategoryCardImageHeight;
import 'provider_type_screen.dart';
import 'service_centre_setup_screen.dart';
import '../../models/stay_models.dart';
import '../store_public_page.dart';

class ServiceCategoryPickerScreen extends StatefulWidget {
  const ServiceCategoryPickerScreen({
    super.key,
    this.initialCategoryName,
    this.initialStayType,
  });

  /// Preselects the property type on the Stays sign-up.
  final StayType? initialStayType;

  /// When set (the start of a category name), that kind is chosen as soon as
  /// the list loads, as if the person had tapped it.
  final String? initialCategoryName;

  @override
  State<ServiceCategoryPickerScreen> createState() =>
      _ServiceCategoryPickerScreenState();
}

class _ServiceCategoryPickerScreenState
    extends State<ServiceCategoryPickerScreen> {
  /// Label height under each photo (gap + two lines of 15 px text).
  static const double _labelSpace = 51;

  List<Map<String, dynamic>> _categories = [];
  bool _loading = true;
  bool _failed = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final rows = await StoreService.instance.fetchServiceCategories();
      if (!mounted) return;
      setState(() {
        _categories = rows;
        _loading = false;
      });
      final wanted = widget.initialCategoryName?.trim().toLowerCase();
      if (wanted == null || wanted.isEmpty) return;
      for (final row in rows) {
        if ((row['name'] as String).trim().toLowerCase().startsWith(wanted)) {
          await _choose(row);
          return;
        }
      }
    } catch (e, st) {
      debugPrint('ServiceCategoryPicker: load failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _choose(Map<String, dynamic> category) async {
    if (_checking) return;
    final categoryId = category['id'] as String;
    final kindName = category['name'] as String;

    // Which types has this person already opened for this kind?
    setState(() => _checking = true);
    var taken = <ProviderType>{};
    String? ownedId;
    try {
      final user = await DatabaseService.instance.fetchCurrentUser();
      if (user == null)
        throw const StoreException('Please sign in to continue.');
      final centres =
          await StoreService.instance.fetchMyServiceCentres(ownerId: user.id);
      for (final c in centres) {
        if (c.categoryId == categoryId) ownedId = c.id;
      }
      taken = {
        for (final c in centres)
          if (c.categoryId == categoryId) providerTypeFrom(c.providerType),
      };
    } catch (e, st) {
      debugPrint('ServiceCategoryPicker: slot check failed: $e\n$st');
      if (!mounted) return;
      setState(() => _checking = false);
      _snack("Couldn't check your centres. Please try again.");
      return;
    }
    if (!mounted) return;
    setState(() => _checking = false);

    final ProviderType type;
    if (organizationOnly(kindName)) {
      if (taken.contains(ProviderType.organization)) {
        await _alreadyOpen('You already have a $kindName centre.', ownedId);
        return;
      }
      type = ProviderType.organization;
    } else if (taken.length >= ProviderType.values.length) {
      await _alreadyOpen(
        'You already have an individual and an organization centre for '
        '$kindName.',
        ownedId,
      );
      return;
    } else {
      final picked = await Navigator.push<ProviderType>(
        context,
        MaterialPageRoute(
          builder: (_) => ProviderTypeScreen(kindName: kindName, taken: taken),
        ),
      );
      if (picked == null || !mounted) return;
      type = picked;
    }

    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceCentreSetupScreen(
          serviceCategoryId: categoryId,
          serviceCategoryName: kindName,
          providerType: type,
          initialStayType: widget.initialStayType,
        ),
      ),
    );
    if (created == true && mounted) Navigator.pop(context, true);
  }

  /// Shown in the middle of the screen so it cannot be missed.
  Future<void> _alreadyOpen(String message, String? storeId) async {
    final open = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: PMColors.background,
        title: const Text('Already registered', style: ServiceType.centreName),
        content: Text(message, style: ServiceType.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Close'),
          ),
          if (storeId != null)
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Open my page'),
            ),
        ],
      ),
    );
    if (open != true || storeId == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StorePublicPage(storeId: storeId)),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: PMColors.primary),
      );
    }
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(PMSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                "Couldn't load the service kinds.",
                style: ServiceType.body,
              ),
              const SizedBox(height: PMSpacing.md),
              PMOrangeButton(label: 'Try Again', onTap: _load),
            ],
          ),
        ),
      );
    }
    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              PMSpacing.md,
              PMSpacing.sm,
              PMSpacing.md,
              PMSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'What kind of service will you offer?',
                  style: ServiceType.screenHeading,
                ),
                SizedBox(height: PMSpacing.xs + 2),
                Text(
                  'Pick one. You can open another centre later, for a '
                  'different kind or as the other account type.',
                  style: ServiceType.body,
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            PMSpacing.md,
            0,
            PMSpacing.md,
            PMSpacing.xl,
          ),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: PMSpacing.md,
              childAspectRatio:
                  kCategoryCardWidth / (kCategoryCardImageHeight + _labelSpace),
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) {
                final category = _categories[i];
                return _KindCard(
                  label: category['name'] as String,
                  slug: category['slug'] as String?,
                  onTap: () => _choose(category),
                );
              },
              childCount: _categories.length,
            ),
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
        title: const Text(
          'Open a service centre',
          style: ServiceType.centreName,
        ),
        centerTitle: false,
        bottom: _checking
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  color: PMColors.primary,
                  backgroundColor: Colors.transparent,
                ),
              )
            : null,
      ),
      body: _body(),
    );
  }
}

// ─────────────────────────────────────────
//  KIND CARD: photo with the name underneath
// ─────────────────────────────────────────

class _KindCard extends StatelessWidget {
  const _KindCard({
    required this.label,
    required this.slug,
    required this.onTap,
  });

  final String label;
  final String? slug;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: PMColors.primaryLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: Icon(
                        TalentCategoryVisuals.iconFor(slug),
                        size: 40,
                        color: PMColors.primary,
                      ),
                    ),
                    Image.asset(
                      TalentCategoryVisuals.imageFor(slug),
                      fit: BoxFit.cover,
                      // A missing photo keeps the icon underneath.
                      errorBuilder: (context, error, stackTrace) =>
                          const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: ServiceType.categoryName,
            ),
          ],
        ),
      ),
    );
  }
}
