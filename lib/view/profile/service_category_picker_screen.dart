// lib/view/profile/service_category_picker_screen.dart
//
// First window of "Open a service centre": the person chooses the kind of
// service they will offer (the service categories: food, delivery and
// transport, and so on). The choice opens the centre form with that kind
// locked in. Pops with true once the centre has been created.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/store_service.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import 'create_store_screen.dart';

class ServiceCategoryPickerScreen extends StatefulWidget {
  const ServiceCategoryPickerScreen({super.key});

  @override
  State<ServiceCategoryPickerScreen> createState() =>
      _ServiceCategoryPickerScreenState();
}

class _ServiceCategoryPickerScreenState
    extends State<ServiceCategoryPickerScreen> {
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
        builder: (_) => CreateStoreScreen(
          serviceCategoryId: category['id'] as String,
          serviceCategoryName: category['name'] as String,
        ),
      ),
    );
    if (created == true && mounted) Navigator.pop(context, true);
  }

  /// Icon by category name; unknown names fall back to a generic one.
  static IconData _iconFor(String name) {
    final n = name.toLowerCase();
    if (n.contains('food') || n.contains('restaurant')) {
      return Icons.restaurant_outlined;
    }
    if (n.contains('transport') || n.contains('deliver')) {
      return Icons.local_shipping_outlined;
    }
    if (n.contains('financ')) return Icons.account_balance_outlined;
    if (n.contains('educat')) return Icons.school_outlined;
    if (n.contains('tech')) return Icons.devices_outlined;
    if (n.contains('art') || n.contains('craft')) return Icons.palette_outlined;
    if (n.contains('real estate') || n.contains('accommodation')) {
      return Icons.apartment_outlined;
    }
    if (n.contains('agri')) return Icons.agriculture_outlined;
    if (n.contains('engineer')) return Icons.engineering_outlined;
    if (n.contains('entertain')) return Icons.theater_comedy_outlined;
    return Icons.handyman_outlined;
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
              Text(
                "Couldn't load the service kinds.",
                style: PMTextStyles.bodyRegular.copyWith(
                  color: PMColors.textSecondary,
                ),
              ),
              const SizedBox(height: PMSpacing.md),
              PMOrangeButton(label: 'Try Again', onTap: _load),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: PMSpacing.xl),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PMSpacing.md, PMSpacing.sm, PMSpacing.md, 0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
        Text(
          'What kind of service will you offer?',
          style: PMTextStyles.headline2,
        ),
        const SizedBox(height: PMSpacing.xs),
        Text(
          'Pick one. You can open another centre for a different kind later.',
          style: PMTextStyles.bodyRegular.copyWith(
            color: PMColors.textSecondary,
          ),
        ),
            ],
          ),
        ),
        const SizedBox(height: PMSpacing.sm),
        PMFlatGroup(
          children: [
            for (final category in _categories)
              PMFlatRow(
                icon: _iconFor(category['name'] as String),
                label: category['name'] as String,
                onTap: () => _choose(category),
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
        title: const Text(
          'Open a service centre',
          style: PMTextStyles.headline2,
        ),
        centerTitle: false,
      ),
      body: _body(),
    );
  }
}