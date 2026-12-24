// lib/view/profile/my_services_screen.dart
//
// "Your services" row in Service management opens this screen:
//   - Register a service
//   - Your services, with status and view counts
//   - Pause / activate
//
// Anyone can offer a service - no store needed.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/database_service.dart';
import '../../services/talent_posting_service.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import '../../widgets/profile/talent_form_widgets.dart';
import '../../widgets/profile/talent_profile_widgets.dart';
import '../../widgets/talent/talent_cards.dart' show compactAmount;
import 'post_service_screen.dart';

class MyServicesScreen extends StatefulWidget {
  const MyServicesScreen({super.key, required this.userId});

  /// users.id of the signed-in user.
  final String userId;

  @override
  State<MyServicesScreen> createState() => _MyServicesScreenState();
}

class _MyServicesScreenState extends State<MyServicesScreen> {
  static const _activate = 'activate';
  static const _pause = 'pause';

  List<Map<String, dynamic>> _services = [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final rows = await DatabaseService.instance.fetchMyServices(
        widget.userId,
      );
      if (!mounted) return;
      setState(() {
        _services = List<Map<String, dynamic>>.from(rows);
        _loading = false;
        _failed = false;
      });
    } catch (e, st) {
      debugPrint('MyServicesScreen: loading services failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _openPost() async {
    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PostServiceScreen(userId: widget.userId),
      ),
    );
    if (posted == true) _load();
  }

  Future<void> _onAction(Map<String, dynamic> service, String action) async {
    try {
      await TalentPostingService.instance.setServiceActive(
        serviceId: service['id'] as String,
        isActive: action == _activate,
      );
      if (!mounted) return;
      await _load(showSpinner: false);
    } on TalentPostingException catch (e) {
      if (!mounted) return;
      showTalentSnack(context, e.message, isError: true);
    }
  }

  String _priceLabel(Map<String, dynamic> service) {
    final price = service['price'];
    final type = service['price_type'];
    if (type == 'negotiable' || price is! num) return 'Negotiable';
    final currency = service['currency'] ?? 'UGX';
    final suffix = switch (type) {
      'hourly' => '/hr',
      'daily' => '/day',
      _ => '',
    };
    return '$currency ${compactAmount(price)}$suffix';
  }

  Widget _tile(Map<String, dynamic> service) {
    final isActive = service['is_active'] == true;
    final where = service['is_remote'] == true
        ? 'Remote'
        : (service['location']?.toString() ?? 'No location');
    final views = (service['view_count'] as num?)?.toInt() ?? 0;
    final inquiries = (service['inquiry_count'] as num?)?.toInt() ?? 0;

    return TalentListingTile(
      title: (service['title'] ?? '').toString(),
      subtitle: '${_priceLabel(service)} · $where',
      stats: '$views views · $inquiries inquiries',
      statusLabel: isActive ? 'Active' : 'Paused',
      statusColor: isActive ? PMColors.success : PMColors.warning,
      actions: [
        isActive
            ? const TalentListingAction(_pause, 'Pause')
            : const TalentListingAction(_activate, 'Activate'),
      ],
      onAction: (value) => _onAction(service, value),
    );
  }

  List<Widget> _content() {
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.all(PMSpacing.xl),
          child: Center(
            child: CircularProgressIndicator(color: PMColors.orange),
          ),
        ),
      ];
    }
    if (_failed) {
      return [
        Padding(
          padding: const EdgeInsets.all(PMSpacing.lg),
          child: Column(
            children: [
              Text(
                "Couldn't load your services.",
                style: PMTextStyles.bodyRegular.copyWith(
                  color: PMColors.textSecondary,
                ),
              ),
              const SizedBox(height: PMSpacing.md),
              PMOrangeButton(label: 'Try Again', onTap: () => _load()),
            ],
          ),
        ),
      ];
    }
    if (_services.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(PMSpacing.lg),
          child: Text(
            "You haven't offered any services yet.",
            textAlign: TextAlign.center,
            style: PMTextStyles.bodyRegular.copyWith(
              color: PMColors.textSecondary,
            ),
          ),
        ),
      ];
    }
    return [for (final service in _services) _tile(service)];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        title: const Text('Your services', style: PMTextStyles.headline2),
        backgroundColor: PMColors.background,
        foregroundColor: PMColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: RefreshIndicator(
        color: PMColors.primary,
        onRefresh: () => _load(showSpinner: false),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: PMSpacing.xl),
          children: [
            PMFlatGroup(
              children: [
                PMFlatRow(
                  icon: Icons.handyman_outlined,
                  label: 'Register a service',
                  onTap: _openPost,
                ),
              ],
            ),
            const PMSectionHeader(title: 'Your services'),
            ..._content(),
          ],
        ),
      ),
    );
  }
}
