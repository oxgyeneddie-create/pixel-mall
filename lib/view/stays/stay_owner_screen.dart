// lib/view/stays/stay_owner_screen.dart
//
// What the owner of a Stays centre sees when they open their own page:
//
//   1. Booking requests: Pending / Confirmed / Past. A pending card shows
//      the guest, room, dates, total and how many rooms are free on those
//      nights, with Confirm and Decline. Confirm is switched off when the
//      dates no longer fit; the database makes the final check either way.
//   2. Rooms: every room type with an on/off switch (off = not bookable,
//      history kept). Tap one to edit it; "Add a room type" makes a new one.
//   3. Property details: type (hotel, lodge ...) and amenities.
//
// New requests arrive live (one realtime channel for the centre).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/stay_models.dart';
import '../../models/store_model.dart';
import '../../services/stay_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/stay_theme.dart';
import '../profile/edit_service_centre_screen.dart';
import '../../widgets/common/confirm_delete.dart';
import 'room_type_editor_screen.dart';
import 'stay_widgets.dart';
import 'tour_places.dart';

class StayOwnerScreen extends ConsumerStatefulWidget {
  const StayOwnerScreen({super.key, required this.store});

  final StoreModel store;

  @override
  ConsumerState<StayOwnerScreen> createState() => _StayOwnerScreenState();
}

class _StayOwnerScreenState extends ConsumerState<StayOwnerScreen> {
  int _tab = 0;
  String? _busyId;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _channel = StayService.instance.subscribeStore(
      widget.store.id,
      onChange: () {
        if (mounted) ref.invalidate(stayStoreBookingsProvider(widget.store.id));
      },
    );
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) unawaited(StayService.instance.unsubscribe(channel));
    super.dispose();
  }

  void _refreshRooms() {
    ref.invalidate(stayOwnerRoomTypesProvider(widget.store.id));
    ref.invalidate(stayRoomTypesProvider(widget.store.id));
    ref.invalidate(stayListingsProvider);
  }

  Future<void> _respond(StayBooking b, {required bool confirm}) async {
    setState(() => _busyId = b.id);
    try {
      await StayService.instance.respond(b.id, confirm: confirm);
      if (!mounted) return;
      showStaySnack(
          context, confirm ? 'Booking confirmed.' : 'Request declined.');
    } on StayException catch (e) {
      if (!mounted) return;
      showStaySnack(context, e.message);
    } finally {
      if (mounted) {
        setState(() => _busyId = null);
        ref.invalidate(stayStoreBookingsProvider(widget.store.id));
      }
    }
  }

  Future<void> _openEditor([StayRoomType? room]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            RoomTypeEditorScreen(
          storeId: widget.store.id,
          room: room,
          visit: isVisitType(
              ref.read(stayDetailsProvider(widget.store.id)).valueOrNull?.type),
        ),
      ),
    );
    if (saved == true) _refreshRooms();
  }

  Future<void> _deleteRoom(StayRoomType room) async {
    if (!await confirmDelete(context, room.name)) return;
    try {
      await StayService.instance.deleteRoomType(room);
      _refreshRooms();
    } on StayException catch (e) {
      if (!mounted) return;
      showStaySnack(context, e.message);
    }
  }

  Future<void> _toggleRoom(StayRoomType room, bool active) async {
    try {
      await StayService.instance.setRoomActive(room.id, active);
      _refreshRooms();
    } on StayException catch (e) {
      if (!mounted) return;
      showStaySnack(context, e.message);
    }
  }

  Future<void> _editDetails(StayDetails current) async {
    final p = StayPalette.of(context);
    var type = current.type;
    final amenities = {...current.amenities};
    final saved = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: p.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (context, setSheet) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Property details', style: p.h2),
                const SizedBox(height: 14),
                Text('Type', style: p.meta),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in StayType.values)
                      ChoiceChip(
                        label: Text(t.label),
                        selected: type == t,
                        showCheckmark: false,
                        onSelected: (_) => setSheet(() => type = t),
                        labelStyle: p.bodyBold.copyWith(
                          fontSize: 14,
                          color: type == t ? p.onAccent : p.text,
                        ),
                        backgroundColor: p.chip,
                        selectedColor: p.accent,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text('Amenities', style: p.meta),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in kStayAmenities)
                      FilterChip(
                        label: Text(a),
                        selected: amenities.contains(a),
                        showCheckmark: false,
                        onSelected: (on) => setSheet(() {
                          on ? amenities.add(a) : amenities.remove(a);
                        }),
                        labelStyle: p.bodyBold.copyWith(
                          fontSize: 14,
                          color: amenities.contains(a) ? p.onAccent : p.text,
                        ),
                        backgroundColor: p.chip,
                        selectedColor: p.accent,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                StayButton(
                  label: 'Save',
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved != true) return;
    try {
      // This sheet doesn't edit the video link, so carry it over.
      final current = await StayService.instance.fetchDetails(widget.store.id);
      await StayService.instance.saveDetails(
        widget.store.id,
        StayDetails(
          type: type,
          video: current.video,
          amenities: [
            for (final a in kStayAmenities)
              if (amenities.contains(a)) a
          ],
        ),
      );
      ref.invalidate(stayDetailsProvider(widget.store.id));
      ref.invalidate(stayListingsProvider);
    } on StayException catch (e) {
      if (!mounted) return;
      showStaySnack(context, e.message);
    }
  }

  /// Rooms of this type still free on every night of [b]'s dates, counting
  /// only confirmed bookings (the same rule the database applies).
  int _freeRooms(StayBooking b, StayRoomType? room, List<StayBooking> all) {
    if (room == null) return 0;
    var peak = 0;
    for (var d = b.checkIn;
        d.isBefore(b.checkOut);
        d = DateTime(d.year, d.month, d.day + 1)) {
      var booked = 0;
      for (final o in all) {
        if (o.id != b.id &&
            o.roomTypeId == b.roomTypeId &&
            o.status == StayBookingStatus.confirmed &&
            !o.checkIn.isAfter(d) &&
            o.checkOut.isAfter(d)) {
          booked += o.rooms;
        }
      }
      if (booked > peak) peak = booked;
    }
    return room.roomsTotal - peak;
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final store = widget.store;
    final bookingsAsync = ref.watch(stayStoreBookingsProvider(store.id));
    final roomsAsync = ref.watch(stayOwnerRoomTypesProvider(store.id));
    final details = ref.watch(stayDetailsProvider(store.id)).valueOrNull ??
        StayDetails.empty;
    final rooms = roomsAsync.valueOrNull ?? const <StayRoomType>[];
    final all = bookingsAsync.valueOrNull ?? const <StayBooking>[];

    final pending =
        all.where((b) => b.status == StayBookingStatus.pending).toList();
    final confirmed = all
        .where((b) => b.status == StayBookingStatus.confirmed && !b.isPast)
        .toList()
      ..sort((a, b) => a.checkIn.compareTo(b.checkIn));
    final past = all.where((b) => b.isPast || b.isClosed).toList();
    final shown = switch (_tab) { 0 => pending, 1 => confirmed, _ => past };
    final tabs = ['Pending ${pending.length}', 'Confirmed', 'Past'];

    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(store.name, style: p.h2),
        actions: [
          IconButton(
            tooltip: 'Edit centre',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => EditServiceCentreScreen(centre: store),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: p.accent,
        onRefresh: () {
          _refreshRooms();
          return ref.refresh(stayStoreBookingsProvider(store.id).future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
          children: [
            Text('Booking requests', style: p.h1),
            const SizedBox(height: 12),
            Row(
              children: [
                for (var i = 0; i < tabs.length; i++) ...[
                  Expanded(
                    child: ChoiceChip(
                      label: SizedBox(
                        width: double.infinity,
                        child: Text(tabs[i], textAlign: TextAlign.center),
                      ),
                      selected: _tab == i,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _tab = i),
                      labelStyle: p.bodyBold.copyWith(
                        fontSize: 14,
                        color: _tab == i ? p.onAccent : p.text,
                      ),
                      backgroundColor: p.chip,
                      selectedColor: p.accent,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                    ),
                  ),
                  if (i < tabs.length - 1) const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 14),
            if (bookingsAsync.isLoading && all.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child:
                    Center(child: CircularProgressIndicator(color: p.accent)),
              )
            else if (bookingsAsync.hasError && all.isEmpty)
              Text(
                bookingsAsync.error is StayException
                    ? (bookingsAsync.error as StayException).message
                    : 'Could not load requests.',
                style: p.meta.copyWith(fontSize: 15),
              )
            else if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  _tab == 0 ? 'No requests waiting.' : 'Nothing here yet.',
                  style: p.meta.copyWith(fontSize: 15),
                ),
              )
            else
              for (final b in shown) ...[
                _RequestCard(
                  booking: b,
                  free: b.status == StayBookingStatus.pending
                      ? _freeRooms(
                          b,
                          rooms.where((r) => r.id == b.roomTypeId).firstOrNull,
                          all,
                        )
                      : null,
                  roomsTotal: rooms
                      .where((r) => r.id == b.roomTypeId)
                      .firstOrNull
                      ?.roomsTotal,
                  busy: _busyId == b.id,
                  onConfirm: () => _respond(b, confirm: true),
                  onDecline: () => _respond(b, confirm: false),
                ),
                const SizedBox(height: 12),
              ],
            const SizedBox(height: 20),
            Text(isVisitType(details.type) ? 'Photos and price' : 'Rooms',
                style: p.h1),
            const SizedBox(height: 12),
            for (final r in rooms) ...[
              GestureDetector(
                onLongPress: () => _deleteRoom(r),
                child: StayCard(
                onTap: () => _openEditor(r),
                child: Row(
                  children: [
                    StayPhoto(
                        url: r.coverUrl, width: 56, height: 56, radius: 12),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.name, style: p.bodyBold),
                          Text(
                            isVisitType(details.type)
                                ? '${formatUgx(r.pricePerNight)} per day'
                                : '${formatUgx(r.pricePerNight)} ${r.unit} · '
                                    '${r.roomsTotal} ${r.roomsTotal == 1 ? 'room' : 'rooms'}'
                                    ' · sleeps ${r.maxGuests}',
                            style: p.meta,
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: r.isActive,
                      activeThumbColor: p.accent,
                      onChanged: (v) => _toggleRoom(r, v),
                    ),
                  ],
                ),
              )),
              const SizedBox(height: 10),
            ],
            if (roomsAsync.hasValue && rooms.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  isVisitType(details.type)
                      ? 'Add photos and a price so guests can book.'
                      : 'Add your first room type so guests can book.',
                  style: p.meta.copyWith(fontSize: 15),
                ),
              ),
            if (!isVisitType(details.type) || rooms.isEmpty)
              StayButton(
                label: isVisitType(details.type)
                    ? 'Add photos and price'
                    : 'Add a room type',
                quiet: true,
                onPressed: () => _openEditor(),
              ),
            if (details.type == StayType.tour)
              TourPlacesSection(storeId: widget.store.id, owner: true),
            const SizedBox(height: 24),
            Text('Property details', style: p.h1),
            const SizedBox(height: 12),
            StayCard(
              onTap: () => _editDetails(details),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(details.type?.label ?? 'Choose a type',
                            style: p.bodyBold),
                        Text(
                          details.amenities.isEmpty
                              ? 'No amenities yet'
                              : details.amenities.join(', '),
                          style: p.meta,
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: p.muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.booking,
    required this.free,
    required this.roomsTotal,
    required this.busy,
    required this.onConfirm,
    required this.onDecline,
  });

  final StayBooking booking;

  /// Rooms free on these dates; null for cards that are not waiting.
  final int? free;
  final int? roomsTotal;
  final bool busy;
  final VoidCallback onConfirm;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final b = booking;
    final waiting = b.status == StayBookingStatus.pending;
    final fits = free != null && free! >= b.rooms;
    final phone = b.guestPhone?.trim() ?? '';
    final okColor = p.statusColors(StayBookingStatus.confirmed, isDark).$2;
    const badColor = Color(0xFFC0392B);

    return StayCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child:
                    Text(b.guestName, style: p.bodyBold.copyWith(fontSize: 16)),
              ),
              if (!waiting) StayStatusPill(b.status),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${b.roomTypeName} · ${stayRange(b.checkIn, b.checkOut)}',
            style: p.meta,
          ),
          Text(
            '${b.rooms} ${b.rooms == 1 ? 'room' : 'rooms'} · '
            '${b.adults} ${b.adults == 1 ? 'adult' : 'adults'} · '
            '${stayNightsLabel(b.nights)}',
            style: p.meta,
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: formatUgx(b.total), style: p.bodyBold),
                TextSpan(
                  text:
                      b.isPayAtHotel ? '  ·  pay at the hotel' : '  ·  online',
                  style: p.meta,
                ),
              ],
            ),
          ),
          if (waiting && free != null) ...[
            const SizedBox(height: 4),
            Text(
              fits
                  ? '$free of ${roomsTotal ?? '?'} rooms free on these dates'
                  : 'Fully booked on some of these nights, cannot confirm',
              style: p.meta.copyWith(color: fits ? okColor : badColor),
            ),
          ],
          if (phone.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
                icon: Icon(Icons.call_outlined, size: 18, color: p.accent),
                label: Text('Call $phone', style: TextStyle(color: p.accent)),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(44, 44),
                ),
              ),
            ),
          if (waiting) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: StayButton(
                    label: 'Confirm',
                    loading: busy,
                    onPressed: fits ? onConfirm : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StayButton(
                    label: 'Decline',
                    quiet: true,
                    onPressed: busy ? null : onDecline,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
