// lib/view/profile/service_manager_screen.dart
//
// "Service management" row on the Profile tab opens this screen:
//   - Open a store          (product store; hidden once the person has one)
//   - Open a service centre (pick the kind of service first; hidden once
//                            the person has one)
//   - Your services         (the list of posted services, behind a tap)
//
// A service centre shows on Profile as a store card.

import 'package:flutter/material.dart';

import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';
import 'create_store_screen.dart';
import 'my_services_screen.dart';
import 'service_category_picker_screen.dart';

class ServiceManagerScreen extends StatelessWidget {
  const ServiceManagerScreen({
    super.key,
    required this.userId,
    this.showOpenStore = true,
    this.showOpenServiceCentre = true,
  });

  /// users.id of the signed-in user.
  final String userId;

  /// False when the person already owns a store.
  final bool showOpenStore;

  /// False when the person already owns a service centre.
  final bool showOpenServiceCentre;

  void _openStore(BuildContext context) {
    // A new product store lands on its dashboard; Profile reloads when the
    // person comes back to it.
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateStoreScreen()),
    );
  }

  Future<void> _openServiceCentre(BuildContext context) async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const ServiceCategoryPickerScreen()),
    );
    if (created == true && context.mounted) {
      // Back to Profile, which reloads and shows the new centre as a card.
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Your service centre is open')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      if (showOpenStore)
        PMFlatRow(
          icon: Icons.storefront_outlined,
          label: 'Open a store',
          subtitle: 'Sell products',
          onTap: () => _openStore(context),
        ),
      if (showOpenServiceCentre)
        PMFlatRow(
          icon: Icons.handyman_outlined,
          label: 'Open a service centre',
          subtitle: 'Offer a service as a business',
          onTap: () => _openServiceCentre(context),
        ),
      PMFlatRow(
        icon: Icons.list_alt_outlined,
        label: 'Your services',
        subtitle: "Services you've posted",
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MyServicesScreen(userId: userId),
          ),
        ),
      ),
    ];

    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        foregroundColor: PMColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text('Service management', style: PMTextStyles.headline2),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.only(top: PMSpacing.sm, bottom: PMSpacing.xl),
        children: [PMFlatGroup(children: rows)],
      ),
    );
  }
}