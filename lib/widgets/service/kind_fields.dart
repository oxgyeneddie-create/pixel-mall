// lib/widgets/service/kind_fields.dart
//
// The extra fields a Rides or Education centre asks for, shared by the
// "Open a service centre" setup (step 1) and the Edit details sheet on the
// centre's page, so the two can never drift apart.
//
//   Rides      what kind of rider (required), vehicle, number plate, area
//   Education  which levels the school teaches (at least one)
//
// The fields must sit inside a Form: the required ones use FormField
// validators. KindFieldsController owns the text controllers and the
// selection; the owner of the controller disposes it.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/directory_models.dart';
import '../../services/directory_service.dart';
import '../../utils/directory_kind.dart';
import '../../utils/pm_theme.dart';

class KindFieldsController extends ChangeNotifier {
  KindFieldsController({RideDetails? ride, EducationDetails? education}) {
    if (ride != null) {
      rideType = ride.type;
      vehicle.text = ride.vehicle;
      plate.text = ride.plate;
      area.text = ride.area;
      available = ride.available;
      delivery = ride.delivery;
    }
    if (education != null) {
      levels.addAll(education.levels);
      if (education.feeMin != null) feeMin.text = '${education.feeMin}';
      if (education.feeMax != null) feeMax.text = '${education.feeMax}';
    }
  }

  RideType? rideType;
  final vehicle = TextEditingController();
  final plate = TextEditingController();
  final area = TextEditingController();
  bool available = true;
  bool delivery = false;

  final Set<SchoolLevel> levels = {};

  /// Fees per term in UGX, digits only. Both optional.
  final feeMin = TextEditingController();
  final feeMax = TextEditingController();

  static int? _digits(String raw) {
    final d = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.isEmpty) return null;
    final n = int.tryParse(d);
    return (n == null || n <= 0) ? null : n;
  }

  void setRideType(RideType type) {
    rideType = type;
    notifyListeners();
  }

  void setDelivery(bool value) {
    delivery = value;
    notifyListeners();
  }

  void toggleLevel(SchoolLevel level) {
    if (!levels.remove(level)) levels.add(level);
    notifyListeners();
  }

  RideDetails get ride => RideDetails(
        type: rideType,
        vehicle: vehicle.text.trim(),
        plate: plate.text.trim().toUpperCase(),
        area: area.text.trim(),
        available: available,
        // Delivery-only riders already are deliveries; the flag is for boda
        // and taxi riders who also carry parcels.
        delivery: rideType == RideType.delivery ? false : delivery,
      );

  EducationDetails get education => EducationDetails(
        levels: {...levels},
        feeMin: _digits(feeMin.text),
        feeMax: _digits(feeMax.text),
      );

  /// Saves the block for [kind] to the centre.
  Future<void> saveFor(DirectoryKind kind, String storeId) {
    switch (kind) {
      case DirectoryKind.rides:
        return DirectoryService.instance.saveRideDetails(storeId, ride);
      case DirectoryKind.education:
        return DirectoryService.instance
            .saveEducationDetails(storeId, education);
    }
  }

  @override
  void dispose() {
    vehicle.dispose();
    plate.dispose();
    area.dispose();
    feeMin.dispose();
    feeMax.dispose();
    super.dispose();
  }
}

class KindFields extends StatelessWidget {
  const KindFields({
    super.key,
    required this.kind,
    required this.controller,
    this.enabled = true,
  });

  final DirectoryKind kind;
  final KindFieldsController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => switch (kind) {
        DirectoryKind.rides => _rides(),
        DirectoryKind.education => _education(),
      },
    );
  }

  // ── Rides ─────────────────────────────────────────────────────

  Widget _rides() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FieldLabel('What do you offer?'),
        FormField<RideType>(
          validator: (_) =>
              controller.rideType == null ? 'Choose what you offer' : null,
          builder: (field) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in RideType.values)
                    _Chip(
                      label: t.label,
                      icon: t.icon,
                      selected: controller.rideType == t,
                      onTap: enabled
                          ? () {
                              controller.setRideType(t);
                              field.didChange(t);
                            }
                          : null,
                    ),
                ],
              ),
              if (field.hasError) _FieldError(field.errorText!),
            ],
          ),
        ),
        if (controller.rideType != null &&
            controller.rideType != RideType.delivery)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('I also do deliveries'),
            subtitle: const Text('Parcels and errands, not only passengers.'),
            value: controller.delivery,
            onChanged: enabled ? controller.setDelivery : null,
          ),
        const SizedBox(height: PMSpacing.lg),
        const _FieldLabel('Vehicle (optional)'),
        TextFormField(
          controller: controller.vehicle,
          enabled: enabled,
          textCapitalization: TextCapitalization.words,
          maxLength: 40,
          decoration: _decoration('e.g. Bajaj Boxer, Toyota Premio'),
        ),
        const SizedBox(height: PMSpacing.sm),
        const _FieldLabel('Number plate (optional)'),
        TextFormField(
          controller: controller.plate,
          enabled: enabled,
          textCapitalization: TextCapitalization.characters,
          maxLength: 12,
          decoration: _decoration('e.g. UAX 123B'),
        ),
        const SizedBox(height: PMSpacing.sm),
        const _FieldLabel('Where do you work?'),
        TextFormField(
          controller: controller.area,
          enabled: enabled,
          textCapitalization: TextCapitalization.words,
          maxLength: 60,
          validator: (v) => (v == null || v.trim().isEmpty)
              ? 'Tell customers where to find you'
              : null,
          decoration: _decoration('e.g. Ntinda, Kisaasi and Bukoto'),
        ),
      ],
    );
  }

  // ── Education ─────────────────────────────────────────────────

  Widget _education() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FieldLabel('Levels you teach'),
        FormField<Set<SchoolLevel>>(
          validator: (_) =>
              controller.levels.isEmpty ? 'Choose at least one level' : null,
          builder: (field) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final l in SchoolLevel.values)
                    _Chip(
                      label: l.label,
                      selected: controller.levels.contains(l),
                      onTap: enabled
                          ? () {
                              controller.toggleLevel(l);
                              field.didChange({...controller.levels});
                            }
                          : null,
                    ),
                ],
              ),
              if (field.hasError) _FieldError(field.errorText!),
            ],
          ),
        ),
        const SizedBox(height: PMSpacing.lg),
        const _FieldLabel('Fees per term in UGX (optional)'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: controller.feeMin,
                enabled: enabled,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 9,
                decoration: _decoration('From, e.g. 450000'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextFormField(
                controller: controller.feeMax,
                enabled: enabled,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 9,
                validator: (v) {
                  final lo =
                      KindFieldsController._digits(controller.feeMin.text);
                  final hi = KindFieldsController._digits(v ?? '');
                  if (lo != null && hi != null && hi < lo) {
                    return 'Must be above the first';
                  }
                  return null;
                },
                decoration: _decoration('To, e.g. 1200000'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  InputDecoration _decoration(String hint) => InputDecoration(
        hintText: hint,
        counterText: '',
        filled: true,
        fillColor: PMColors.primaryLight,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: PMColors.textPrimary,
          ),
        ),
      );
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, left: 4),
        child: Text(
          text,
          style: const TextStyle(fontSize: 12, color: PMColors.error),
        ),
      );
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : PMColors.textPrimary;
    return ChoiceChip(
      avatar: icon == null ? null : Icon(icon, size: 18, color: fg),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: onTap == null ? null : (_) => onTap!(),
      labelStyle: TextStyle(fontWeight: FontWeight.w600, color: fg),
      backgroundColor: PMColors.primaryLight,
      selectedColor: PMColors.primary,
      side: BorderSide.none,
      shape: const StadiumBorder(),
    );
  }
}
