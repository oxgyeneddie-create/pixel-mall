// lib/widgets/rides/ride_request_panel.dart
//
// The ride-request block on the page of a Rides centre.
//
//   Passenger  a "Request ride" button, or, once they asked, the status line
//              Request sent -> Request under review -> Request confirmed
//              (or declined, with a way back to the list). Fares are
//              negotiated with the rider, so no price is asked or shown.
//   Rider      one row, "Ride requests", with a red dot while some are new.
//
// Other kinds of centre get an empty box. Live updates come from a realtime
// channel that exists only while this page is open.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/directory_models.dart';
import '../../models/ride_request.dart';
import '../../models/store_model.dart';
import '../../services/directory_service.dart';
import '../../services/ride_request_service.dart';
import '../../utils/directory_kind.dart';
import '../../view/rides/ride_requests_screen.dart';
import '../talent/talent_cards.dart';

/// The signed-in passenger's latest request to one rider.
final myRideRequestProvider =
    FutureProvider.autoDispose.family<RideRequest?, String>(
  (ref, storeId) => RideRequestService.instance.fetchMyLatest(storeId),
);

/// How many requests the rider has not opened yet.
final newRideRequestCountProvider =
    FutureProvider.autoDispose.family<int, String>(
  (ref, storeId) => RideRequestService.instance.countNew(storeId),
);

class RideRequestPanel extends ConsumerStatefulWidget {
  const RideRequestPanel({
    super.key,
    required this.store,
    required this.isOwn,
  });

  final StoreModel store;
  final bool isOwn;

  @override
  ConsumerState<RideRequestPanel> createState() => _RideRequestPanelState();
}

class _RideRequestPanelState extends ConsumerState<RideRequestPanel> {
  RealtimeChannel? _channel;
  bool _cancelling = false;

  /// A declined request stays on screen for a while, then gets out of the way.
  static const Duration _declinedVisible = Duration(hours: 6);

  bool get _isRides =>
      directoryKindFor(widget.store.categoryName) == DirectoryKind.rides;

  @override
  void initState() {
    super.initState();
    if (!_isRides) return;
    final service = RideRequestService.instance;
    if (widget.isOwn) {
      _channel = service.subscribeStore(
        widget.store.id,
        onChange: () => ref.invalidate(newRideRequestCountProvider(widget.store.id)),
      );
    } else {
      _channel = service.subscribeMine(
        widget.store.id,
        onChange: () => ref.invalidate(myRideRequestProvider(widget.store.id)),
      );
    }
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) {
      RideRequestService.instance.unsubscribe(channel);
    }
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _request() async {
    if (Supabase.instance.client.auth.currentUser == null) {
      _snack('Sign in to request a ride.');
      return;
    }
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: TalentPalette.of(context).background,
      builder: (_) => _RequestSheet(store: widget.store),
    );
    if (sent == true) {
      ref.invalidate(myRideRequestProvider(widget.store.id));
    }
  }

  Future<void> _cancel(RideRequest r) async {
    if (_cancelling) return;
    setState(() => _cancelling = true);
    try {
      await RideRequestService.instance.cancel(r.id);
      ref.invalidate(myRideRequestProvider(widget.store.id));
    } catch (e, st) {
      debugPrint('RideRequestPanel cancel failed: $e\n$st');
      if (mounted) {
        _snack(e is RideRequestException ? e.message : "Couldn't cancel.");
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _openRequests() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RideRequestsScreen(store: widget.store),
      ),
    );
    ref.invalidate(newRideRequestCountProvider(widget.store.id));
  }

  @override
  Widget build(BuildContext context) {
    if (!_isRides) return const SizedBox.shrink();
    final p = TalentPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(height: 1, thickness: 1, color: p.border),
          const SizedBox(height: 12),
          if (widget.isOwn) _ownerRow(p) else ..._passenger(p),
        ],
      ),
    );
  }

  // ── Rider ─────────────────────────────────────────────────────

  Widget _ownerRow(TalentPalette p) {
    final count =
        ref.watch(newRideRequestCountProvider(widget.store.id)).valueOrNull ??
            0;
    return InkWell(
      onTap: _openRequests,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ride requests',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    count > 0
                        ? '$count new, waiting for you to open'
                        : 'Passengers who ask for a ride appear here.',
                    style: TextStyle(fontSize: 13, color: p.textSecond),
                  ),
                ],
              ),
            ),
            if (count > 0)
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF3B30),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            Icon(Icons.chevron_right, color: p.textSecond),
          ],
        ),
      ),
    );
  }

  // ── Passenger ─────────────────────────────────────────────────

  List<Widget> _passenger(TalentPalette p) {
    final raw = ref.watch(centreDetailsProvider(widget.store.id)).valueOrNull;
    final available = RideDetails.fromServiceDetails(raw).available;
    final latest =
        ref.watch(myRideRequestProvider(widget.store.id)).valueOrNull;

    final showLatest = latest != null &&
        (latest.status.isOpen ||
            latest.status == RideRequestStatus.confirmed ||
            (latest.status == RideRequestStatus.declined &&
                DateTime.now().difference(latest.createdAt) <
                    _declinedVisible));
    final blocking = latest != null &&
        (latest.status.isOpen || latest.status == RideRequestStatus.confirmed);

    return [
      if (showLatest) _statusBlock(p, latest!),
      if (!blocking) ...[
        if (!available)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              'This rider is offline right now. Try another rider, or '
              'message them to ask when they are back.',
              style: TextStyle(fontSize: 14, color: p.textSecond),
            ),
          )
        else
          FilledButton(
            onPressed: _request,
            style: FilledButton.styleFrom(
              backgroundColor: p.accent,
              foregroundColor: p.onAccent,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              'Request ride',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        const SizedBox(height: 6),
        Text(
          'The fare is agreed with the rider. Nothing is paid in the app.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: p.textSecond),
        ),
      ],
    ];
  }

  Widget _statusBlock(TalentPalette p, RideRequest r) {
    final declined = r.status == RideRequestStatus.declined;
    final confirmed = r.status == RideRequestStatus.confirmed;
    final detail = switch (r.status) {
      RideRequestStatus.sent => 'Waiting for the rider to open it.',
      RideRequestStatus.reviewing => 'The rider is looking at your request.',
      RideRequestStatus.confirmed =>
        'Wait a few minutes. The rider will contact you.',
      RideRequestStatus.declined =>
        "This rider can't take your request. Try another rider nearby.",
      _ => '',
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: confirmed
                      ? p.openFg
                      : (declined ? const Color(0xFFFF3B30) : p.accent),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                r.status.passengerLabel,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(detail, style: TextStyle(fontSize: 14, color: p.textSecond)),
          const SizedBox(height: 6),
          Text(
            '${r.pickup}  to  ${r.destination}',
            style: TextStyle(fontSize: 14, color: p.textPrimary),
          ),
          const SizedBox(height: 8),
          if (declined)
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: Text(
                'Find another rider',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: p.accent,
                ),
              ),
            )
          else
            TextButton(
              onPressed: _cancelling ? null : () => _cancel(r),
              child: Text(
                'Cancel request',
                style: TextStyle(color: p.textSecond),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Request form ────────────────────────────────────────────────

class _RequestSheet extends StatefulWidget {
  const _RequestSheet({required this.store});

  final StoreModel store;

  @override
  State<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends State<_RequestSheet> {
  final _form = GlobalKey<FormState>();
  final _pickup = TextEditingController();
  final _destination = TextEditingController();
  final _note = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _pickup.dispose();
    _destination.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await RideRequestService.instance.placeRequest(
        storeId: widget.store.id,
        pickup: _pickup.text.trim(),
        destination: _destination.text.trim(),
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e, st) {
      debugPrint('_RequestSheet._send failed: $e\n$st');
      if (mounted) {
        setState(() {
          _sending = false;
          _error = e is RideRequestException
              ? e.message
              : "Couldn't send the request. Try again.";
        });
      }
    }
  }

  InputDecoration _decoration(TalentPalette p, String label, String hint) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        counterText: '',
        filled: true,
        fillColor: p.border.withOpacity(0.35),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Request ${widget.store.name}',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _pickup,
                enabled: !_sending,
                maxLength: 160,
                textCapitalization: TextCapitalization.words,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Where should the rider pick you up?'
                    : null,
                decoration:
                    _decoration(p, 'Pickup', 'e.g. Kampala city centre'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _destination,
                enabled: !_sending,
                maxLength: 160,
                textCapitalization: TextCapitalization.words,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Where are you going?'
                    : null,
                decoration: _decoration(p, 'Destination', 'e.g. Ntinda'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _note,
                enabled: !_sending,
                maxLength: 200,
                decoration: _decoration(
                  p,
                  'Note to the rider (optional)',
                  'e.g. Gate near the bank',
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'You agree the fare with the rider. Nothing is paid in the app.',
                style: TextStyle(fontSize: 13, color: p.textSecond),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFFFF3B30),
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _sending ? null : _send,
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: p.onAccent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _sending
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: p.onAccent,
                        ),
                      )
                    : const Text(
                        'Send request',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
