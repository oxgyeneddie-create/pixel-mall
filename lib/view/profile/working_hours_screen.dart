// lib/view/profile/working_hours_screen.dart
//
// Owner screen to set store opening hours. One open/close time per day,
// an optional lunch break, and "Apply Monday to all days" for stores
// with the same hours daily. Buyers see the result on the store page.
//
// First time (nothing saved yet) it starts from Mon–Sat 8 AM – 6 PM,
// Sunday closed, so most sellers only need to adjust a few times.
//
// Loads its own copy from the database, so it never overwrites hours
// with defaults if the dashboard hadn't finished loading.

import 'package:flutter/material.dart';
import '../../models/working_hours.dart';
import '../../services/working_hours_service.dart';
import '../../utils/pm_theme.dart';
import '../../widgets/profile/pm_profile_widgets.dart';

class _DayState {
  bool open;
  int openMin;
  int closeMin;
  bool hasBreak;
  int breakStart;
  int breakEnd;

  _DayState({
    this.open = true,
    this.openMin = 8 * 60,
    this.closeMin = 18 * 60,
    this.hasBreak = false,
    this.breakStart = 13 * 60,
    this.breakEnd = 14 * 60,
  });

  factory _DayState.from(DaySchedule? s) {
    if (s == null) return _DayState(open: false);
    return _DayState(
      open: true,
      openMin: s.open,
      closeMin: s.close,
      hasBreak: s.hasBreak,
      breakStart: s.breakStart ?? 13 * 60,
      breakEnd: s.breakEnd ?? 14 * 60,
    );
  }

  void copyFrom(_DayState o) {
    open = true;
    openMin = o.openMin;
    closeMin = o.closeMin;
    hasBreak = o.hasBreak;
    breakStart = o.breakStart;
    breakEnd = o.breakEnd;
  }
}

class WorkingHoursScreen extends StatefulWidget {
  final String storeId;

  const WorkingHoursScreen({super.key, required this.storeId});

  @override
  State<WorkingHoursScreen> createState() => _WorkingHoursScreenState();
}

class _WorkingHoursScreenState extends State<WorkingHoursScreen> {
  final Map<String, _DayState> _days = {};
  bool _loading = true;
  bool _loadFailed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final saved = await WorkingHoursService.instance.fetch(widget.storeId);
      if (!mounted) return;
      setState(() {
        _days.clear();
        for (final k in kDayKeys) {
          _days[k] = saved == null
              ? _DayState(open: k != 'sun')
              : _DayState.from(saved.days[k]);
        }
        _loading = false;
      });
    } catch (e) {
      debugPrint('WORKING HOURS LOAD ERROR: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _pickTime(int current, ValueChanged<int> onPicked) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked == null) return;
    setState(() => onPicked(picked.hour * 60 + picked.minute));
  }

  void _applyMondayToAll() {
    final monday = _days['mon']!;
    setState(() {
      for (final k in kDayKeys.skip(1)) {
        _days[k]!.copyFrom(monday);
      }
    });
  }

  /// Returns an error message, or null when every day is valid.
  String? _validate() {
    for (final k in kDayKeys) {
      final d = _days[k]!;
      if (!d.open) continue;
      final name = kDayNames[k]!;
      if (d.closeMin <= d.openMin) {
        return '$name: closing time must be after opening time.';
      }
      if (d.hasBreak) {
        if (d.breakStart >= d.breakEnd) {
          return '$name: break must end after it starts.';
        }
        if (d.breakStart < d.openMin || d.breakEnd > d.closeMin) {
          return '$name: break must fall within opening hours.';
        }
      }
    }
    return null;
  }

  Future<void> _save() async {
    final error = _validate();
    if (error != null) {
      _snack(error, isError: true);
      return;
    }
    final hours = WorkingHours({
      for (final k in kDayKeys)
        k: _days[k]!.open
            ? DaySchedule(
                open: _days[k]!.openMin,
                close: _days[k]!.closeMin,
                breakStart: _days[k]!.hasBreak ? _days[k]!.breakStart : null,
                breakEnd: _days[k]!.hasBreak ? _days[k]!.breakEnd : null,
              )
            : null,
    });

    setState(() => _saving = true);
    try {
      await WorkingHoursService.instance.save(widget.storeId, hours);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('WORKING HOURS SAVE ERROR: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('Could not save working hours. Please try again.', isError: true);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: Colors.white)),
        backgroundColor: isError ? PMColors.error : PMColors.orange,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        title: const Text('Working Hours', style: PMTextStyles.headline2),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: PMColors.orange),
      );
    }
    if (_loadFailed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(PMSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load your working hours',
                  style: PMTextStyles.bodyMedium),
              const SizedBox(height: 4),
              Text('Check your connection and try again.',
                  style: PMTextStyles.caption),
              const SizedBox(height: PMSpacing.md),
              ElevatedButton(
                onPressed: _load,
                style: ElevatedButton.styleFrom(
                  backgroundColor: PMColors.orange,
                  foregroundColor: Colors.white,
                  elevation: 0,
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(PMSpacing.md),
      children: [
        Text('Buyers see these hours on your store page.',
            style: PMTextStyles.caption),
        const SizedBox(height: PMSpacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _days['mon']!.open ? _applyMondayToAll : null,
            icon: const Icon(Icons.copy_all_outlined,
                size: 18, color: PMColors.orange),
            label: const Text("Apply Monday's hours to all days",
                style: TextStyle(color: PMColors.orange)),
          ),
        ),
        const SizedBox(height: PMSpacing.xs),
        for (final k in kDayKeys) ...[
          _buildDay(k),
          const SizedBox(height: PMSpacing.sm),
        ],
        const SizedBox(height: PMSpacing.md),
        PMOrangeButton(
          label: _saving ? 'Saving…' : 'Save Working Hours',
          onTap: _saving ? () {} : _save,
        ),
        const SizedBox(height: PMSpacing.xl),
      ],
    );
  }

  Widget _buildDay(String key) {
    final d = _days[key]!;
    return Container(
      padding: const EdgeInsets.all(PMSpacing.md),
      decoration: BoxDecoration(
        color: PMColors.cardLight,
        borderRadius: BorderRadius.circular(PMRadius.card),
        boxShadow: PMShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(kDayNames[key]!, style: PMTextStyles.bodyMedium),
              ),
              Text(d.open ? 'Open' : 'Closed', style: PMTextStyles.caption),
              const SizedBox(width: 8),
              Switch.adaptive(
                value: d.open,
                activeColor: PMColors.orange,
                onChanged: (v) => setState(() => d.open = v),
              ),
            ],
          ),
          if (d.open) ...[
            const SizedBox(height: PMSpacing.sm),
            Row(
              children: [
                _timeChip(d.openMin,
                    (m) => d.openMin = m),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Text('to'),
                ),
                _timeChip(d.closeMin, (m) => d.closeMin = m),
              ],
            ),
            const SizedBox(height: PMSpacing.sm),
            Row(
              children: [
                const Expanded(
                  child: Text('Lunch break', style: PMTextStyles.bodyRegular),
                ),
                Switch.adaptive(
                  value: d.hasBreak,
                  activeColor: PMColors.orange,
                  onChanged: (v) => setState(() => d.hasBreak = v),
                ),
              ],
            ),
            if (d.hasBreak)
              Row(
                children: [
                  _timeChip(d.breakStart, (m) => d.breakStart = m),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Text('to'),
                  ),
                  _timeChip(d.breakEnd, (m) => d.breakEnd = m),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _timeChip(int minutes, ValueChanged<int> onPicked) {
    return GestureDetector(
      onTap: () => _pickTime(minutes, onPicked),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: PMColors.background,
          borderRadius: BorderRadius.circular(PMRadius.badge),
        ),
        child: Text(
          formatMinutes(minutes),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: PMColors.textPrimary,
          ),
        ),
      ),
    );
  }
}