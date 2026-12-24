// lib/view/profile/provider_type_screen.dart
//
// Step between choosing the kind of service and the centre form: is this
// centre run by one person or by an organization? A person can hold one of
// each per kind, so a type that is already open is shown as taken and cannot
// be picked again.
//
// Pops the chosen [ProviderType]. It does not open the form itself; the
// category picker does that, so the back button always returns here.

import 'package:flutter/material.dart';

import '../../utils/pm_theme.dart';
import '../../utils/provider_type.dart';
import '../../utils/service_type.dart';
import '../../widgets/profile/pm_profile_widgets.dart';

class ProviderTypeScreen extends StatelessWidget {
  const ProviderTypeScreen({
    super.key,
    required this.kindName,
    required this.taken,
  });

  /// Name of the service kind the person picked, e.g. "Health".
  final String kindName;

  /// Types the person has already opened for this kind.
  final Set<ProviderType> taken;

  Widget _row(BuildContext context, ProviderType type) {
    final isTaken = taken.contains(type);
    final individual = type == ProviderType.individual;

    return PMFlatRow(
      icon: individual ? Icons.person_outline : Icons.apartment_outlined,
      label: type.label,
      subtitle: individual
          ? 'One professional offering this service'
          : 'A business, clinic, school or office',
      trailing: isTaken
          ? const Text('Already opened', style: ServiceType.meta)
          : null,
      onTap: isTaken ? null : () => Navigator.of(context).pop(type),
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
      body: ListView(
        padding: const EdgeInsets.only(bottom: PMSpacing.xl),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PMSpacing.md,
              PMSpacing.sm,
              PMSpacing.md,
              PMSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Who is offering this service?',
                  style: ServiceType.screenHeading,
                ),
                const SizedBox(height: PMSpacing.xs + 2),
                Text(
                  'You are opening a $kindName centre. You can open one as '
                  'an individual and one as an organization.',
                  style: ServiceType.body,
                ),
              ],
            ),
          ),
          PMFlatGroup(
            children: [
              _row(context, ProviderType.individual),
              _row(context, ProviderType.organization),
            ],
          ),
        ],
      ),
    );
  }
}
