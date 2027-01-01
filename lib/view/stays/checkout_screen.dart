// Checkout: summary and payment on their own screen, plus the date and
// people step for visiting a place.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../utils/currency_format.dart';
import '../../utils/stay_theme.dart';
import 'my_stay_bookings_screen.dart';
import 'stay_widgets.dart';

Widget _line(StayPalette p, String label, String value) => Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          Expanded(child: Text(label, style: p.meta)),
          Text(value, style: p.bodyBold),
        ]),
      ),
      Divider(height: 1, color: p.border),
    ]);

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({
    super.key,
    required this.storeName,
    required this.lines,
    required this.total,
    required this.onConfirm,
  });

  final String storeName;
  final Map<String, String> lines;
  final int total;

  /// Sends the request. Throws with a readable message when refused.
  final Future<void> Function() onConfirm;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  bool _sending = false;

  Future<void> _confirm() async {
    setState(() => _sending = true);
    try {
      await widget.onConfirm();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
            builder: (_) =>
                MyStayBookingsScreen(justSentTo: widget.storeName)),
        (route) => route.isFirst,
      );
    } catch (e, st) {
      debugPrint('Checkout failed: $e\n$st');
      if (!mounted) return;
      setState(() => _sending = false);
      showStaySnack(
          context,
          e is PostgrestException
              ? e.message
              : "Couldn't send your request. $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
          backgroundColor: p.bg,
          foregroundColor: p.text,
          title: const Text('Checkout')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Summary', style: p.h2),
          for (final e in widget.lines.entries) _line(p, e.key, e.value),
          _line(p, 'Total', formatUgx(widget.total)),
          const SizedBox(height: 24),
          Text('Payment', style: p.h2),
          _line(p, 'Pay on arrival', '✓'),
          const SizedBox(height: 10),
          Text('The owner confirms your request. Nothing is charged online.',
              style: p.meta),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(20),
        child: StayButton(
            label: 'Confirm request',
            loading: _sending,
            onPressed: _sending ? null : _confirm),
      ),
    );
  }
}

class PlaceVisitScreen extends StatefulWidget {
  const PlaceVisitScreen({super.key, required this.place});

  /// Row of tour_places with a price.
  final Map<String, dynamic> place;

  @override
  State<PlaceVisitScreen> createState() => _PlaceVisitScreenState();
}

class _PlaceVisitScreenState extends State<PlaceVisitScreen> {
  DateTime? _date;
  int _people = 2;

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  void _next() {
    final date = _date!;
    final price = widget.place['price'] as int;
    final name = widget.place['name'] as String;
    final shown = MaterialLocalizations.of(context).formatMediumDate(date);
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CheckoutScreen(
        storeName: name,
        lines: {
          'Place': name,
          'Visit date': shown,
          'People': '$_people × ${formatUgx(price)}',
        },
        total: price * _people,
        onConfirm: () => Supabase.instance.client.rpc(
          'request_place_visit',
          params: {
            'p_place_id': widget.place['id'],
            'p_date': date.toIso8601String().substring(0, 10),
            'p_people': _people,
          },
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
          backgroundColor: p.bg,
          foregroundColor: p.text,
          title: Text(widget.place['name'] as String)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Visit date', style: p.meta),
            subtitle: Text(
                _date == null
                    ? 'Select date'
                    : MaterialLocalizations.of(context)
                        .formatMediumDate(_date!),
                style: p.bodyBold),
            trailing: const Icon(Icons.chevron_right),
            onTap: _pickDate,
          ),
          Divider(height: 1, color: p.border),
          Row(children: [
            Expanded(child: Text('People', style: p.bodyBold)),
            IconButton(
                onPressed:
                    _people > 1 ? () => setState(() => _people--) : null,
                icon: const Icon(Icons.remove_circle_outline)),
            Text('$_people', style: p.bodyBold),
            IconButton(
                onPressed:
                    _people < 40 ? () => setState(() => _people++) : null,
                icon: const Icon(Icons.add_circle_outline)),
          ]),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(20),
        child: StayButton(
            label: 'Continue', onPressed: _date == null ? null : _next),
      ),
    );
  }
}
