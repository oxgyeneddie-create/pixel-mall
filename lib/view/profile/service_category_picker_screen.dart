// lib/view/profile/service_category_picker_screen.dart
//
// Second window of "Open a service centre" (after the welcome screen): the
// person chooses the kind of service they will offer. One photo card per
// kind, two across. The choice opens the centre form with that kind locked
// in. Pops with true once the centre has been created.
//
// Card photos are the bundled assets/categories/<slug>.webp (no egress); a
// missing photo keeps the category icon. Card proportions follow
// kCategoryCardWidth / kCategoryCardImageHeight so this grid matches the
// Services row on the Market and Talent tabs.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/store_service.dart';
import '../../utils/pm_theme.dart';
import '../../utils/service_type.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import '../../widgets/talent/talent_cards.dart'
    show TalentCategoryVisuals, kCategoryCardWidth, kCategoryCardImageHeight;
import 'service_centre_setup_screen.dart';

class ServiceCategoryPickerScreen extends StatefulWidget {
  const ServiceCategoryPickerScreen({super.key});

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
    } catch (e, st) {
      debugPrint('ServiceCategoryPicker: load failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Future<void> _choose(Map<String, dynamic> category) async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceCentreSetupScreen(
          serviceCategoryId: category['id'] as String,
          serviceCategoryName: category['name'] as String,
        ),
      ),
    );
    if (created == true && mounted) Navigator.pop(context, true);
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
              PMSpacing.md, PMSpacing.sm, PMSpacing.md, PMSpacing.md,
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
                  'Pick one. You can open another centre for a different '
                  'kind later.',
                  style: ServiceType.body,
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            PMSpacing.md, 0, PMSpacing.md, PMSpacing.xl,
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