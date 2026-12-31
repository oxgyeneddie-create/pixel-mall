// lib/view/stays/stay_book_screen.dart
//
// "Book Your Stay": the stay, then one card of rows (room type, check-in,
// check-out, guests, payment) and a bottom bar with the total and
// "Send request".
//
// Nothing is charged here: payment is at the property, and the owner
// confirms the request. The total shown is for display; the database works
// it out again from the room's price when the request is sent.
//
// After sending, the screen is replaced by My bookings (no pop-up), which
// shows the request as "Waiting for owner".

import 'package:flutter/material.dart';

import '../../models/stay_models.dart';
import '../../models/store_model.dart';
import '../../services/stay_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/stay_theme.dart';
import 'my_stay_bookings_screen.dart';
import 'stay_dates_screen.dart';
import 'stay_widgets.dart';

class StayBookScreen extends StatefulWidget {
  const StayBookScreen({
    super.key,
    required this.store,
    required this.rooms,
    required this.initial,
    this.visit = false,
  });

  /// Tour place or venue: no room type or room count to choose.
  final bool visit;

  final StoreModel store;
  final List<StayRoomType> rooms;
  final StayRoomType initial;

  @override
  State<StayBookScreen> createState() => _StayBookScreenState();
}

class _StayBookScreenState extends State<StayBookScreen> {
  late StayRoomType _room = widget.initial;
  DateTimeRange? _dates;
  int _roomCount = 1;
  int _adults = 2;
  bool _sending = false;

  int get _nights =>
      _dates == null ? 0 : (_dates!.duration.inHours / 24).round();

  int get _total => _room.pricePerNight * _nights * _roomCount;

  /// Keep rooms and adults inside what this room type allows.
  void _clampGuests() {
    _roomCount = _roomCount.clamp(1, _room.roomsTotal.clamp(1, 10));
    _adults = _adults.clamp(1, _room.maxGuests * _roomCount);
  }

  Future<void> _pickRoom() async {
    final p = StayPalette.of(context);
    final picked = await showModalBottomSheet<StayRoomType>(
      context: context,
      backgroundColor: p.surface,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final r in widget.rooms)
              ListTile(
                minVerticalPadding: 12,
                title: Text(r.name, style: p.bodyBold),
                subtitle: Text(
                  '${formatUgx(r.pricePerNight)} / night · sleeps ${r.maxGuests}',
                  style: p.meta,
                ),
                trailing: r.id == _room.id
                    ? Icon(Icons.check, color: p.accent)
                    : null,
                onTap: () => Navigator.of(context).pop(r),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked.id == _room.id) return;
    setState(() {
      _room = picked;
      _dates = null; // availability is per room type
      _clampGuests();
    });
  }

  Future<void> _pickDates() async {
    final range = await Navigator.of(context).push<DateTimeRange>(
      MaterialPageRoute(
        builder: (_) => StayDatesScreen(
          room: _room,
          initialStart: _dates?.start,
          initialEnd: _dates?.end,
        ),
      ),
    );
    if (range != null) setState(() => _dates = range);
  }

  Future<void> _pickGuests() async {
    final p = StayPalette.of(context);
    var rooms = _roomCount;
    var adults = _adults;
    final maxRooms = _room.roomsTotal.clamp(1, 10);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: p.surface,
      showDragHandle: true,
      builder: (_) => StatefulBuilder(
        builder: (context, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!widget.visit) _Stepper(
                  label: 'Rooms',
                  value: rooms,
                  min: 1,
                  max: maxRooms,
                  onChanged: (v) => setSheet(() {
                    rooms = v;
                    adults = adults.clamp(1, _room.maxGuests * rooms);
                  }),
                ),
                _Stepper(
                  label: 'Adults',
                  value: adults,
                  min: 1,
                  max: _room.maxGuests * rooms,
                  onChanged: (v) => setSheet(() => adults = v),
                ),
                const SizedBox(height: 12),
                StayButton(
                  label: 'Done',
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved == true) {
      setState(() {
        _roomCount = rooms;
        _adults = adults;
      });
    }
  }

  Future<void> _send() async {
    final dates = _dates;
    if (dates == null) return;
    setState(() => _sending = true);
    try {
      await StayService.instance.requestBooking(
        roomTypeId: _room.id,
        checkIn: dates.start,
        checkOut: dates.end,
        rooms: _roomCount,
        adults: _adults,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => MyStayBookingsScreen(justSentTo: widget.store.name),
        ),
      );
    } on StayException catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      showStaySnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final store = widget.store;
    final dates = _dates;

    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        title: Text(widget.visit ? 'Reserve' : 'Book Your Stay', style: p.h2),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Row(
            children: [
              StayPhoto(url: store.coverUrl, width: 104, height: 80),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(store.name, style: p.h2.copyWith(fontSize: 18)),
                    if (store.cityName.isNotEmpty)
                      Text(store.cityName, style: p.meta),
                  ],
                ),
              ),
              if (store.rating > 0)
                Row(
                  children: [
                    Icon(Icons.star_rounded, size: 18, color: p.accent),
                    const SizedBox(width: 2),
                    Text(
                      store.rating.toStringAsFixed(1),
                      style: p.bodyBold.copyWith(fontSize: 14),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 18),
          StayCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                if (!widget.visit) _Row(
                  label: 'Room type',
                  value: _room.name,
                  onTap: widget.rooms.length > 1 ? _pickRoom : null,
                ),
                _Row(
                  label: 'Check-in',
                  value:
                      dates == null ? 'Select date' : stayDayYear(dates.start),
                  muted: dates == null,
                  onTap: _pickDates,
                ),
                _Row(
                  label: 'Check-out',
                  value: dates == null ? 'Select date' : stayDayYear(dates.end),
                  muted: dates == null,
                  onTap: _pickDates,
                ),
                _Row(
                  label: 'Guests',
                  value: '${widget.visit ? '' : '$_roomCount ${_roomCount == 1 ? 'room' : 'rooms'} · '}'
                      '$_adults ${_adults == 1 ? 'adult' : 'adults'}',
                  onTap: _pickGuests,
                ),
                const _Row(label: 'Payment', value: 'Pay at the hotel'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'The owner confirms your request, usually within a day. '
            'Nothing is charged online.',
            style: p.meta,
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          14 + MediaQuery.of(context).padding.bottom,
        ),
        decoration: BoxDecoration(
          color: p.surface,
          border: Border(top: BorderSide(color: p.border)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  dates == null
                      ? 'Total'
                      : 'Total · ${stayNightsLabel(_nights)}',
                  style: p.bodyBold,
                ),
                Text(
                  dates == null ? 'Choose dates' : formatUgx(_total),
                  style: p.h2.copyWith(fontSize: 19),
                ),
              ],
            ),
            const SizedBox(height: 12),
            StayButton(
              label: 'Send request',
              loading: _sending,
              onPressed: dates == null ? null : _send,
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    this.onTap,
    this.muted = false,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.border)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: p.meta),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: p.bodyBold.copyWith(
                      color: muted ? p.muted : p.text,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null) Icon(Icons.chevron_right, color: p.muted),
          ],
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label, style: p.bodyBold)),
          IconButton(
            tooltip: 'Fewer $label',
            onPressed: value > min ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_circle_outline),
            color: p.accent,
          ),
          SizedBox(
            width: 32,
            child:
                Text('$value', style: p.bodyBold, textAlign: TextAlign.center),
          ),
          IconButton(
            tooltip: 'More $label',
            onPressed: value < max ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add_circle_outline),
            color: p.accent,
          ),
        ],
      ),
    );
  }
}
