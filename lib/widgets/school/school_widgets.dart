// lib/widgets/school/school_widgets.dart
//
// Small pieces shared by the school screens, so they all look and behave the
// same: flat rows with hairlines on the page background (like the Profile
// menu), a Walnut pill button, one field style, one empty/error state.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../talent/talent_cards.dart';

/// Classrooms are parked for now. The screens and tables stay in the project;
/// set this to true to bring every classroom entry point back.
const bool kClassroomsEnabled = false;

PreferredSizeWidget schoolAppBar(
  BuildContext context,
  String title, {
  List<Widget>? actions,
}) {
  final p = TalentPalette.of(context);
  return AppBar(
    backgroundColor: p.background,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    foregroundColor: p.textPrimary,
    centerTitle: false,
    title: Text(
      title,
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: p.textPrimary,
      ),
    ),
    actions: actions,
  );
}

void schoolSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<void> copyText(BuildContext context, String text, String done) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) schoolSnack(context, done);
}

InputDecoration schoolInput(
  BuildContext context,
  String label, {
  String? hint,
  Widget? suffix,
}) {
  final p = TalentPalette.of(context);
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    suffixIcon: suffix,
    filled: true,
    fillColor: p.surface,
    labelStyle: TextStyle(color: p.textSecond),
    hintStyle: TextStyle(color: p.textSecond.withOpacity(0.7)),
    enabledBorder: border(p.border),
    border: border(p.border),
    focusedBorder: border(p.accent, 1.5),
    errorBorder: border(Colors.red.shade400),
    focusedErrorBorder: border(Colors.red.shade400, 1.5),
  );
}

/// Walnut pill button with a spinner while [busy].
class SchoolButton extends StatelessWidget {
  const SchoolButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.icon,
    this.outlined = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final child = busy
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: outlined ? p.accent : p.onAccent,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18),
                const SizedBox(width: 8)
              ],
              Text(label),
            ],
          );
    const text = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);
    return SizedBox(
      height: 52,
      child: outlined
          ? OutlinedButton(
              onPressed: busy ? null : onPressed,
              style: OutlinedButton.styleFrom(
                foregroundColor: p.accent,
                side: BorderSide(color: p.accent),
                shape: const StadiumBorder(),
                textStyle: text,
              ),
              child: child,
            )
          : FilledButton(
              onPressed: busy ? null : onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: p.accent,
                foregroundColor: p.onAccent,
                shape: const StadiumBorder(),
                textStyle: text,
              ),
              child: child,
            ),
    );
  }
}

/// A flat tappable row: icon, title, optional subtitle, optional badge and
/// chevron. [dot] shows a red dot (something new).
class SchoolRow extends StatelessWidget {
  const SchoolRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.badge,
    this.dot = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? badge;
  final bool dot;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 24, color: p.accent),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle!,
                        style: TextStyle(fontSize: 13, color: p.textSecond),
                      ),
                    ),
                ],
              ),
            ),
            if (dot)
              Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.only(right: 8),
                decoration: const BoxDecoration(
                  color: Color(0xFFFF3B30),
                  shape: BoxShape.circle,
                ),
              ),
            if (badge != null && badge!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  badge!,
                  style: TextStyle(fontSize: 14, color: p.textSecond),
                ),
              ),
            if (onTap != null)
              Icon(Icons.chevron_right, size: 22, color: p.textSecond),
          ],
        ),
      ),
    );
  }
}

/// Centred message with an optional action, for empty and error states.
class SchoolMessage extends StatelessWidget {
  const SchoolMessage({
    super.key,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 48, 32, 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.4, color: p.textSecond),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: onAction,
                child: Text(
                  actionLabel!,
                  style:
                      TextStyle(fontWeight: FontWeight.w600, color: p.accent),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Small rounded label: status, kind, "Joined".
class SchoolTag extends StatelessWidget {
  const SchoolTag(this.text, {super.key, this.good = false});

  final String text;
  final bool good;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: good ? p.openBg : p.border,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: good ? p.openFg : p.textSecond,
        ),
      ),
    );
  }
}

/// A child's ID in a tappable chip that copies it.
class SchoolCodeChip extends StatelessWidget {
  const SchoolCodeChip(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => copyText(context, code, 'ID copied'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              code,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.copy_rounded, size: 16, color: p.textSecond),
          ],
        ),
      ),
    );
  }
}

/// Date picker field: shows the chosen date or [hint]; tapping opens the
/// calendar.
class SchoolDateField extends StatelessWidget {
  const SchoolDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onPick,
    required this.firstDate,
    required this.lastDate,
    this.hint = 'Choose a date',
    this.onClear,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onPick;
  final DateTime firstDate;
  final DateTime lastDate;
  final String hint;
  final VoidCallback? onClear;

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final text = value == null
        ? hint
        : '${value!.day} ${_months[value!.month - 1]} ${value!.year}';
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final initial = value ?? DateTime.now();
        final clamped = initial.isBefore(firstDate)
            ? firstDate
            : (initial.isAfter(lastDate) ? lastDate : initial);
        final picked = await showDatePicker(
          context: context,
          initialDate: clamped,
          firstDate: firstDate,
          lastDate: lastDate,
        );
        if (picked != null) onPick(picked);
      },
      child: InputDecorator(
        decoration: schoolInput(
          context,
          label,
          suffix: (value != null && onClear != null)
              ? IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: onClear,
                )
              : const Icon(Icons.calendar_today_outlined, size: 18),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 16,
            color: value == null ? p.textSecond : p.textPrimary,
          ),
        ),
      ),
    );
  }
}
