// lib/view/stays/stay_dates_screen.dart
//
// Pick check-in and check-out for one room type. Returns a DateTimeRange
// (start = check-in, end = check-out) or null.
//
// One RPC call fetches every fully booked night for the next year, so
// scrolling months costs nothing more. A night that is full is struck
// through and cannot be a check-in or part of a stay. It CAN be a check-out
// day: leaving on the morning of a full night is fine.
//
// The database re-checks everything when the request is sent; this screen
// only keeps people from picking dates that would be refused.

import 'package:flutter/material.dart';

import '../../models/stay_models.dart';
import '../../services/stay_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/stay_theme.dart';
import 'stay_widgets.dart';

class StayDatesScreen extends StatefulWidget {
  const StayDatesScreen({
    super.key,
    required this.room,
    this.initialStart,
    this.initialEnd,
  });

  final StayRoomType room;
  final DateTime? initialStart;
  final DateTime? initialEnd;

  @override
  State<StayDatesScreen> createState() => _StayDatesScreenState();
}

class _StayDatesScreenState extends State<StayDatesScreen> {
  static const int _maxNights = 30;
  static const int _horizonDays = 365;
  static const int _months = 12;

  late final DateTime _today = stayToday();
  late final DateTime _last = _today.add(const Duration(days: _horizonDays));

  Set<DateTime>? _full;
  String? _error;
  DateTime? _in;
  DateTime? _out;

  @override
  void initState() {
    super.initState();
    _in = widget.initialStart;
    _out = widget.initialEnd;
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final full = await StayService.instance.fetchUnavailableNights(
        widget.room.id,
        _today,
        _last.add(const Duration(days: 1)),
      );
      if (!mounted) return;
      setState(() => _full = full);
    } on StayException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    }
  }

  DateTime _addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

  int _nightsBetween(DateTime a, DateTime b) =>
      (b.difference(a).inHours / 24).round();

  bool _isFull(DateTime d) => _full?.contains(d) ?? false;

  bool _outOfRange(DateTime d) => d.isBefore(_today) || d.isAfter(_last);

  /// True when every night from [from] up to (not including) [to] is free.
  bool _nightsFree(DateTime from, DateTime to) {
    for (var x = from; x.isBefore(to); x = _addDays(x, 1)) {
      if (_isFull(x)) return false;
    }
    return true;
  }

  void _tap(DateTime d) {
    if (_outOfRange(d)) return;
    final start = _in;
    setState(() {
      if (start == null || _out != null) {
        if (_isFull(d)) return;
        _in = d;
        _out = null;
        return;
      }
      if (!d.isAfter(start)) {
        if (!_isFull(d)) _in = d;
        return;
      }
      if (_nightsBetween(start, d) > _maxNights) {
        showStaySnack(context, 'You can book up to $_maxNights nights.');
        return;
      }
      if (_nightsFree(start, d)) {
        _out = d;
      } else if (!_isFull(d)) {
        // The stay would cross a full night: start again from this day.
        _in = d;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text('Select dates', style: p.h2),
      ),
      body: _body(p),
      bottomNavigationBar: _bottomBar(p),
    );
  }

  Widget _body(StayPalette p) {
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: p.meta),
            TextButton(
              onPressed: _load,
              child: Text('Retry', style: TextStyle(color: p.accent)),
            ),
          ],
        ),
      );
    }
    if (_full == null) {
      return Center(child: CircularProgressIndicator(color: p.accent));
    }
    final first = DateTime(_today.year, _today.month, 1);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final d in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                Expanded(
                  child: Center(child: Text(d, style: p.meta)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: _months + 1,
            itemBuilder: (_, i) {
              if (i == _months) {
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Struck-through nights are fully booked. You can still '
                    'check out on those days.',
                    style: p.meta,
                  ),
                );
              }
              return _month(p, DateTime(first.year, first.month + i, 1));
            },
          ),
        ),
      ],
    );
  }

  Widget _month(StayPalette p, DateTime month) {
    final blanks = month.weekday % 7; // Sunday first
    final days = DateTime(month.year, month.month + 1, 0).day;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 6),
          child: Text(stayMonthTitle(month), style: p.h2),
        ),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.1,
          children: [
            for (var i = 0; i < blanks; i++) const SizedBox.shrink(),
            for (var day = 1; day <= days; day++)
              _cell(p, DateTime(month.year, month.month, day)),
          ],
        ),
      ],
    );
  }

  Widget _cell(StayPalette p, DateTime d) {
    final disabled = _outOfRange(d);
    final full = _isFull(d);
    final isIn = _in == d;
    final isOut = _out == d;
    final between = _in != null &&
        _out != null &&
        d.isAfter(_in!) &&
        d.isBefore(_out!);

    Color? fill;
    Color fg = p.text;
    BoxBorder? border;
    if (isIn) {
      fill = p.accent;
      fg = p.onAccent;
    } else if (isOut) {
      border = Border.all(color: p.accent, width: 2);
    } else if (between) {
      fill = p.accent.withValues(alpha: 0.16);
    }
    if (disabled || (full && !isIn && !isOut)) fg = p.muted;

    return Semantics(
      button: !disabled,
      selected: isIn || isOut,
      label: stayDayYear(d) + (full ? ', fully booked' : ''),
      child: InkResponse(
        onTap: disabled ? null : () => _tap(d),
        child: Center(
          child: Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              border: border,
              shape: BoxShape.circle,
            ),
            child: Text(
              '${d.day}',
              style: p.body.copyWith(
                fontSize: 14,
                color: fg,
                decoration: full ? TextDecoration.lineThrough : null,
                decorationColor: p.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomBar(StayPalette p) {
    final ready = _in != null && _out != null;
    final nights = ready ? _nightsBetween(_in!, _out!) : 0;
    return Container(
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
            children: [
              Expanded(
                child: Text(
                  ready
                      ? '${stayNightsLabel(nights)} · ${widget.room.name}'
                      : (_in == null
                          ? 'Choose your check-in day'
                          : 'Now choose your check-out day'),
                  style: p.meta.copyWith(fontSize: 14),
                ),
              ),
              if (ready)
                Text(
                  formatUgx(widget.room.pricePerNight * nights),
                  style: p.bodyBold,
                ),
            ],
          ),
          const SizedBox(height: 12),
          StayButton(
            label: 'Confirm dates',
            onPressed: ready
                ? () => Navigator.of(context)
                    .pop(DateTimeRange(start: _in!, end: _out!))
                : null,
          ),
        ],
      ),
    );
  }
}
