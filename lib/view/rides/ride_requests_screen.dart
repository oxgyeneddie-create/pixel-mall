// lib/view/rides/ride_requests_screen.dart
//
// The rider's list of ride requests, opened from the "Ride requests" row on
// their own Rides page.
//
//   New (red)      tap it to open: the passenger then sees "under review"
//   Under review   Accept or Decline
//   Confirmed      call the passenger, then mark the ride completed
//   Older          declined, cancelled and completed, newest first
//
// Flat rows with dividers on the page background. One query per load, and a
// realtime channel that lives only while this screen is open.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/ride_request.dart';
import '../../models/store_model.dart';
import '../../services/ride_request_service.dart';
import '../../widgets/talent/talent_cards.dart';

class RideRequestsScreen extends StatefulWidget {
  const RideRequestsScreen({super.key, required this.store});

  final StoreModel store;

  @override
  State<RideRequestsScreen> createState() => _RideRequestsScreenState();
}

class _RideRequestsScreenState extends State<RideRequestsScreen> {
  List<RideRequest>? _requests;
  String? _error;
  RealtimeChannel? _channel;

  /// Ids with a status change in flight, so a double tap sends one call.
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
    _channel = RideRequestService.instance.subscribeStore(
      widget.store.id,
      onChange: _load,
    );
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) RideRequestService.instance.unsubscribe(channel);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows =
          await RideRequestService.instance.fetchForStore(widget.store.id);
      if (!mounted) return;
      setState(() {
        _requests = rows;
        _error = null;
      });
    } catch (e, st) {
      debugPrint('RideRequestsScreen._load failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _error = e is RideRequestException
            ? e.message
            : "Couldn't load your requests.";
      });
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(RideRequest r, Future<void> Function(String) action) async {
    if (!_busy.add(r.id)) return;
    try {
      await action(r.id);
      await _load();
    } catch (e, st) {
      debugPrint('RideRequestsScreen action failed: $e\n$st');
      if (mounted) {
        _snack(e is RideRequestException ? e.message : "Couldn't update it.");
      }
    } finally {
      _busy.remove(r.id);
      if (mounted) setState(() {});
    }
  }

  Future<void> _call(String phone) async {
    final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
    if (!ok && mounted) _snack("Couldn't open the phone app.");
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    return '${d.inDays} d ago';
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final requests = _requests;

    Widget body;
    if (_error != null && requests == null) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: TextStyle(color: p.textSecond)),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    } else if (requests == null) {
      body = Center(child: CircularProgressIndicator(color: p.accent));
    } else if (requests.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(
            'No ride requests yet. Keep "Available now" on so passengers '
            'can ask you for rides.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: p.textSecond),
          ),
        ),
      );
    } else {
      // Open ones first (they need an answer), then confirmed, then the rest.
      int rank(RideRequestStatus s) => switch (s) {
            RideRequestStatus.sent => 0,
            RideRequestStatus.reviewing => 1,
            RideRequestStatus.confirmed => 2,
            _ => 3,
          };
      final sorted = [...requests]..sort((a, b) {
          final byRank = rank(a.status) - rank(b.status);
          return byRank != 0 ? byRank : b.createdAt.compareTo(a.createdAt);
        });
      body = RefreshIndicator(
        color: p.accent,
        onRefresh: _load,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          itemCount: sorted.length,
          separatorBuilder: (_, __) =>
              Divider(height: 1, thickness: 1, color: p.border),
          itemBuilder: (_, i) => _row(p, sorted[i]),
        ),
      );
    }

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        backgroundColor: p.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: p.textPrimary),
        title: Text(
          'Ride requests',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: p.textPrimary,
          ),
        ),
      ),
      body: body,
    );
  }

  Widget _chip(TalentPalette p, RideRequest r) {
    final Color bg;
    final Color fg;
    switch (r.status) {
      case RideRequestStatus.sent:
        bg = const Color(0xFFFF3B30);
        fg = Colors.white;
      case RideRequestStatus.reviewing:
        bg = p.accent;
        fg = p.onAccent;
      case RideRequestStatus.confirmed:
        bg = p.openBg;
        fg = p.openFg;
      default:
        bg = p.border;
        fg = p.textSecond;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        r.status.riderLabel,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }

  Widget _row(TalentPalette p, RideRequest r) {
    final busy = _busy.contains(r.id);

    Widget button(String label, VoidCallback? onTap, {bool primary = false}) =>
        Expanded(
          child: primary
              ? FilledButton(
                  onPressed: onTap,
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: p.onAccent,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(label),
                )
              : OutlinedButton(
                  onPressed: onTap,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.textPrimary,
                    side: BorderSide(color: p.border),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(label),
                ),
        );

    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  r.passengerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _chip(p, r),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${r.pickup}  to  ${r.destination}',
            style: TextStyle(fontSize: 14, color: p.textPrimary),
          ),
          if (r.note != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                r.note!,
                style: TextStyle(fontSize: 13, color: p.textSecond),
              ),
            ),
          const SizedBox(height: 2),
          Text(
            r.status == RideRequestStatus.sent
                ? '${_ago(r.createdAt)} · tap to open'
                : _ago(r.createdAt),
            style: TextStyle(fontSize: 12, color: p.textSecond),
          ),
          if (r.status == RideRequestStatus.reviewing) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                button(
                  'Decline',
                  busy
                      ? null
                      : () => _run(r, RideRequestService.instance.decline),
                ),
                const SizedBox(width: 10),
                button(
                  'Accept',
                  busy
                      ? null
                      : () => _run(r, RideRequestService.instance.accept),
                  primary: true,
                ),
              ],
            ),
          ],
          if (r.status == RideRequestStatus.confirmed) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (r.passengerPhone != null) ...[
                  button('Call passenger', () => _call(r.passengerPhone!)),
                  const SizedBox(width: 10),
                ],
                button(
                  'Mark completed',
                  busy
                      ? null
                      : () => _run(r, RideRequestService.instance.complete),
                  primary: true,
                ),
              ],
            ),
          ],
        ],
      ),
    );

    // A new request opens on tap, which tells the passenger it is being
    // looked at. Every other row has its own buttons.
    if (r.status != RideRequestStatus.sent) return content;
    return InkWell(
      onTap: busy
          ? null
          : () => _run(r, RideRequestService.instance.markReviewing),
      child: content,
    );
  }
}
