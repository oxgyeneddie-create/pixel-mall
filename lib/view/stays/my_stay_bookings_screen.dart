// lib/view/stays/my_stay_bookings_screen.dart
//
// "My Bookings": Upcoming / Past / Cancelled, one card per booking. A
// waiting request shows "Waiting for owner"; when the owner answers the
// card updates by itself (one realtime channel while this screen is open).
//
// Upcoming: waiting requests and confirmed stays not yet over.
// Past:     confirmed stays that have ended.
// Cancelled: cancelled by the guest, declined, or expired.
//
// [justSentTo] shows the "request sent" note after a booking is sent. It is
// a line on the page, not a pop-up.
//
// Later this list also feeds the Profile cart screen with orders.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/stay_models.dart';
import '../../services/stay_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/stay_theme.dart';
import '../../utils/whatsapp_number.dart';
import 'stay_widgets.dart';

class MyStayBookingsScreen extends ConsumerStatefulWidget {
  const MyStayBookingsScreen({super.key, this.justSentTo});

  final String? justSentTo;

  @override
  ConsumerState<MyStayBookingsScreen> createState() =>
      _MyStayBookingsScreenState();
}

class _MyStayBookingsScreenState extends ConsumerState<MyStayBookingsScreen> {
  int _tab = 0;
  RealtimeChannel? _channel;

  static const _tabs = ['Upcoming', 'Past', 'Cancelled'];

  @override
  void initState() {
    super.initState();
    _channel = StayService.instance.subscribeMine(
      onChange: () {
        if (mounted) ref.invalidate(stayMyBookingsProvider);
      },
    );
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) unawaited(StayService.instance.unsubscribe(channel));
    super.dispose();
  }

  List<StayBooking> _forTab(List<StayBooking> all) {
    final list = switch (_tab) {
      0 => all.where((b) => b.isUpcoming).toList(),
      1 => all.where((b) => b.isPast).toList(),
      _ => all.where((b) => b.isClosed).toList(),
    };
    if (_tab == 0) list.sort((a, b) => a.checkIn.compareTo(b.checkIn));
    return list;
  }

  Future<void> _cancel(StayBooking b) async {
    final p = StayPalette.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: p.surface,
        title: Text(
          b.status == StayBookingStatus.pending
              ? 'Cancel this request?'
              : 'Cancel this booking?',
          style: p.h2,
        ),
        content: Text(
          '${b.storeName}, ${stayRange(b.checkIn, b.checkOut)}',
          style: p.meta,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Keep it', style: TextStyle(color: p.text)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Cancel it', style: TextStyle(color: p.accent)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await StayService.instance.cancelBooking(b.id);
      if (!mounted) return;
      ref.invalidate(stayMyBookingsProvider);
      showStaySnack(context, 'Cancelled.');
    } on StayException catch (e) {
      if (!mounted) return;
      showStaySnack(context, e.message);
    }
  }

  void _details(StayBooking b) {
    final p = StayPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        Widget line(String k, String v) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 96, child: Text(k, style: p.meta)),
                  Expanded(child: Text(v, style: p.bodyBold)),
                ],
              ),
            );
        final wa = b.storeWhatsapp?.trim() ?? '';
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child:
                          Text(b.storeName, style: p.h2.copyWith(fontSize: 19)),
                    ),
                    StayStatusPill(b.status),
                  ],
                ),
                const SizedBox(height: 4),
                Text('Booking #${b.bookingNo}', style: p.meta),
                const SizedBox(height: 10),
                line('Room', b.roomTypeName),
                line('Check-in', stayDayYear(b.checkIn)),
                line('Check-out', stayDayYear(b.checkOut)),
                line(
                  'Guests',
                  '${b.rooms} ${b.rooms == 1 ? 'room' : 'rooms'} · '
                      '${b.adults} ${b.adults == 1 ? 'adult' : 'adults'}',
                ),
                line('Payment', b.isPayAtHotel ? 'Pay at the hotel' : 'Online'),
                line('Total', formatUgx(b.total)),
                if (b.status == StayBookingStatus.pending) ...[
                  const SizedBox(height: 8),
                  Text(
                    'The owner has until ${stayDay(b.expiresAt)} to reply.',
                    style: p.meta,
                  ),
                ],
                const SizedBox(height: 16),
                if (b.status == StayBookingStatus.confirmed && wa.isNotEmpty)
                  StayButton(
                    label: 'WhatsApp the property',
                    onPressed: () => launchUrl(
                      Uri.parse('https://wa.me/${whatsappDigits(wa)}'),
                      mode: LaunchMode.externalApplication,
                    ),
                  ),
                if (b.canCancel) ...[
                  const SizedBox(height: 8),
                  StayButton(
                    label: b.status == StayBookingStatus.pending
                        ? 'Cancel request'
                        : 'Cancel booking',
                    quiet: true,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _cancel(b);
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final bookings = ref.watch(stayMyBookingsProvider);

    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        title: Text('My Bookings', style: p.h2),
      ),
      body: RefreshIndicator(
        color: p.accent,
        onRefresh: () => ref.refresh(stayMyBookingsProvider.future),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            if (widget.justSentTo != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: p
                      .statusColors(
                        StayBookingStatus.confirmed,
                        Theme.of(context).brightness == Brightness.dark,
                      )
                      .$1,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Request sent. ${widget.justSentTo} will reply soon. '
                  'You will see the answer here.',
                  style: p.body.copyWith(fontSize: 14),
                ),
              ),
              const SizedBox(height: 14),
            ],
            Row(
              children: [
                for (var i = 0; i < _tabs.length; i++) ...[
                  Expanded(
                    child: ChoiceChip(
                      label: SizedBox(
                        width: double.infinity,
                        child: Text(_tabs[i], textAlign: TextAlign.center),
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
                  if (i < _tabs.length - 1) const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 14),
            ...bookings.when(
              loading: () => [
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Center(
                    child: CircularProgressIndicator(color: p.accent),
                  ),
                ),
              ],
              error: (e, _) => [
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Column(
                    children: [
                      Text(
                        e is StayException
                            ? e.message
                            : 'Could not load bookings.',
                        style: p.meta.copyWith(fontSize: 15),
                        textAlign: TextAlign.center,
                      ),
                      TextButton(
                        onPressed: () => ref.invalidate(stayMyBookingsProvider),
                        child: Text('Retry', style: TextStyle(color: p.accent)),
                      ),
                    ],
                  ),
                ),
              ],
              data: (all) {
                final shown = _forTab(all);
                if (shown.isEmpty) {
                  return [
                    Padding(
                      padding: const EdgeInsets.only(top: 48),
                      child: Text(
                        'Nothing here yet.',
                        style: p.meta.copyWith(fontSize: 15),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ];
                }
                return [
                  for (final b in shown) ...[
                    _BookingCard(booking: b, onDetails: () => _details(b)),
                    const SizedBox(height: 12),
                  ],
                ];
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking, required this.onDetails});

  final StayBooking booking;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final b = booking;
    return StayCard(
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StayPhoto(url: b.storeCoverUrl, width: 104, height: 104),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StayStatusPill(b.status),
                    const SizedBox(height: 6),
                    Text(
                      b.storeName,
                      style: p.bodyBold.copyWith(fontSize: 16),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      stayRange(b.checkIn, b.checkOut),
                      style: p.meta,
                    ),
                    Text(
                      '${b.roomTypeName} · ${stayNightsLabel(b.nights)}',
                      style: p.meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(formatUgx(b.total), style: p.bodyBold),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          StayButton(label: 'View Details', quiet: true, onPressed: onDetails),
        ],
      ),
    );
  }
}
