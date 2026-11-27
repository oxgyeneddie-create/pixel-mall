// lib/widgets/store/fnb_qty_stepper.dart
//
// The  -  2  +  control used when choosing how many of a dish, both on the
// dish sheet and in the order list. With [min] 0 the minus button turns into
// a bin at 1, because stepping down from 1 removes the line.

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/fnb_basket.dart';

class FnbQtyStepper extends StatelessWidget {
  const FnbQtyStepper({
    super.key,
    required this.value,
    required this.onChanged,
    required this.isDark,
    this.min = 1,
    this.max = kMaxPerLine,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final bool isDark;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final removes = min == 0 && value == 1;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(
          icon: removes ? Icons.delete_outline : Icons.remove,
          label: removes ? 'Remove' : 'One less',
          enabled: value > min,
          isDark: isDark,
          onTap: () => onChanged(value - 1),
        ),
        SizedBox(
          width: 36,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
        ),
        _StepButton(
          icon: Icons.add,
          label: 'One more',
          enabled: value < max,
          isDark: isDark,
          onTap: () => onChanged(value + 1),
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.isDark,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: InkWell(
        onTap: enabled ? onTap : null,
        customBorder: const CircleBorder(),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: border),
          ),
          child: Icon(
            icon,
            size: 18,
            color: enabled ? textPrimary : border,
          ),
        ),
      ),
    );
  }
}
