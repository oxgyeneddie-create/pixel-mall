// lib/widgets/service/centre_details_card.dart
//
// The details block on the page of a Rides or Education centre.
//
//   Rides      type, vehicle, plate, area; the owner also gets the
//              "Available now" switch
//   Education  the levels the school teaches
//
// Customers see it read-only (and nothing at all while it is empty). The
// owner gets an Edit button that opens the same fields as the setup flow in
// a bottom sheet, so a centre opened before these details existed can still
// fill them in. Flat rows on the page background, like the Profile menu.
//
// One small query per page open (the centre's service_details); saving
// writes only this kind's key and refreshes the lists.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/directory_models.dart';
import '../../models/store_model.dart';
import '../../services/directory_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/directory_kind.dart';
import '../talent/talent_cards.dart';
import 'kind_fields.dart';

class CentreDetailsCard extends ConsumerStatefulWidget {
  const CentreDetailsCard({
    super.key,
    required this.store,
    required this.isOwn,
  });

  final StoreModel store;
  final bool isOwn;

  @override
  ConsumerState<CentreDetailsCard> createState() => _CentreDetailsCardState();
}

class _CentreDetailsCardState extends ConsumerState<CentreDetailsCard> {
  bool _savingAvailability = false;
  bool _savingDelivery = false;

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _refreshLists() {
    ref.invalidate(centreDetailsProvider(widget.store.id));
    ref.invalidate(ridesProvider);
    ref.invalidate(schoolsProvider);
  }

  Future<void> _setAvailable(RideDetails current, bool value) async {
    if (_savingAvailability) return;
    setState(() => _savingAvailability = true);
    try {
      await DirectoryService.instance.saveRideDetails(
        widget.store.id,
        current.copyWith(available: value),
      );
      _refreshLists();
    } catch (e, st) {
      debugPrint('CentreDetailsCard availability failed: $e\n$st');
      if (mounted) {
        _snack(
            e is DirectoryException ? e.message : "Couldn't save. Try again.");
      }
    } finally {
      if (mounted) setState(() => _savingAvailability = false);
    }
  }

  Future<void> _setDelivery(RideDetails current, bool value) async {
    if (_savingDelivery) return;
    setState(() => _savingDelivery = true);
    try {
      await DirectoryService.instance.saveRideDetails(
        widget.store.id,
        current.copyWith(delivery: value),
      );
      _refreshLists();
    } catch (e, st) {
      debugPrint('CentreDetailsCard delivery failed: $e\n$st');
      if (mounted) {
        _snack(
            e is DirectoryException ? e.message : "Couldn't save. Try again.");
      }
    } finally {
      if (mounted) setState(() => _savingDelivery = false);
    }
  }

  Future<void> _edit(DirectoryKind kind, Object? raw) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: TalentPalette.of(context).background,
      builder: (_) => _DetailsSheet(
        storeId: widget.store.id,
        kind: kind,
        raw: raw,
      ),
    );
    if (saved == true) _refreshLists();
  }

  @override
  Widget build(BuildContext context) {
    final kind = directoryKindFor(widget.store.categoryName);
    if (kind == null) return const SizedBox.shrink();

    final raw = ref.watch(centreDetailsProvider(widget.store.id)).valueOrNull;
    final p = TalentPalette.of(context);

    final ride = RideDetails.fromServiceDetails(raw);
    final edu = EducationDetails.fromServiceDetails(raw);
    final empty = kind == DirectoryKind.rides ? ride.isEmpty : edu.isEmpty;
    if (empty && !widget.isOwn) return const SizedBox.shrink();

    final title =
        kind == DirectoryKind.rides ? 'Ride details' : 'School details';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(height: 1, thickness: 1, color: p.border),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                ),
                if (widget.isOwn)
                  TextButton(
                    onPressed: () => _edit(kind, raw),
                    child: Text(
                      empty ? 'Add details' : 'Edit',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: p.accent,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (kind == DirectoryKind.rides) ..._rideRows(p, ride),
          if (kind == DirectoryKind.education) ..._educationRows(p, edu),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  List<Widget> _rideRows(TalentPalette p, RideDetails d) {
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 96,
                child: Text(
                  label,
                  style: TextStyle(fontSize: 14, color: p.textSecond),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(fontSize: 14, color: p.textPrimary),
                ),
              ),
            ],
          ),
        );

    return [
      if (d.type != null) row('Offers', d.type!.label),
      if (d.vehicle.isNotEmpty) row('Vehicle', d.vehicle),
      if (d.plate.isNotEmpty) row('Number plate', d.plate),
      if (d.area.isNotEmpty) row('Works in', d.area),
      if (d.delivery && d.type != RideType.delivery)
        row('Also does', 'Deliveries'),
      row('Price', 'Negotiable with the rider'),
      if (widget.isOwn && d.type != null && d.type != RideType.delivery)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            'I also do deliveries',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: p.textPrimary,
            ),
          ),
          subtitle: Text(
            'Shown on your card and under the Delivery filter.',
            style: TextStyle(fontSize: 13, color: p.textSecond),
          ),
          value: d.delivery,
          activeColor: p.onAccent,
          activeTrackColor: p.accent,
          onChanged: _savingDelivery ? null : (v) => _setDelivery(d, v),
        ),
      if (widget.isOwn)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            'Available now',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: p.textPrimary,
            ),
          ),
          subtitle: Text(
            'Available riders are listed first.',
            style: TextStyle(fontSize: 13, color: p.textSecond),
          ),
          value: d.available,
          activeColor: p.onAccent,
          activeTrackColor: p.accent,
          onChanged: (_savingAvailability || d.isEmpty)
              ? null
              : (v) => _setAvailable(d, v),
        )
      else
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: d.available ? p.openBg : p.border,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                d.available ? 'Available now' : 'Not available right now',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: d.available ? p.openFg : p.textSecond,
                ),
              ),
            ),
          ),
        ),
    ];
  }

  List<Widget> _educationRows(TalentPalette p, EducationDetails d) => [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: d.isEmpty
              ? Text(
                  'Tell parents which levels you teach.',
                  style: TextStyle(fontSize: 14, color: p.textSecond),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final l in d.ordered)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          l.label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
        ),
        if (d.hasFees)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.payments_outlined, size: 18, color: p.textSecond),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Fees per term  ',
                          style: TextStyle(color: p.textSecond),
                        ),
                        TextSpan(
                          text: _feeText(d),
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    style: const TextStyle(fontSize: 14, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
      ];

  /// "UGX 450,000 to UGX 1,200,000", or one figure when only one is set.
  static String _feeText(EducationDetails d) {
    final lo = d.feeMin;
    final hi = d.feeMax;
    if (lo != null && hi != null && lo != hi) {
      return '${formatUgx(lo)} to ${formatUgx(hi)}';
    }
    return formatUgx((lo ?? hi)!);
  }
}

/// Bottom sheet that edits one kind's details with the setup fields.
class _DetailsSheet extends StatefulWidget {
  const _DetailsSheet({
    required this.storeId,
    required this.kind,
    required this.raw,
  });

  final String storeId;
  final DirectoryKind kind;
  final Object? raw;

  @override
  State<_DetailsSheet> createState() => _DetailsSheetState();
}

class _DetailsSheetState extends State<_DetailsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final KindFieldsController _fields = KindFieldsController(
    ride: RideDetails.fromServiceDetails(widget.raw),
    education: EducationDetails.fromServiceDetails(widget.raw),
  );
  bool _saving = false;

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await _fields.saveFor(widget.kind, widget.storeId);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e, st) {
      debugPrint('CentreDetailsSheet save failed: $e\n$st');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              e is DirectoryException ? e.message : "Couldn't save. Try again.",
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.kind == DirectoryKind.rides
                    ? 'Ride details'
                    : 'School details',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              KindFields(
                kind: widget.kind,
                controller: _fields,
                enabled: !_saving,
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: p.onAccent,
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: _saving
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: p.onAccent,
                          ),
                        )
                      : const Text('Save'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
