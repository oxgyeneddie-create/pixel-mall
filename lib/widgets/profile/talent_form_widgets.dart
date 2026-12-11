// lib/widgets/profile/talent_form_widgets.dart
//
// Form building blocks shared by post_job_screen.dart and
// post_service_screen.dart. Styled with the Profile tab's PM tokens
// so these screens sit next to create_store_screen.dart visually.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/pm_theme.dart';

void showTalentSnack(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: Colors.white)),
        backgroundColor: isError ? PMColors.error : PMColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(PMSpacing.md),
      ),
    );
}

OutlineInputBorder _border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: color, width: width),
    );

// ─────────────────────────────────────────
//  SECTION CARD
// ─────────────────────────────────────────

class TalentFormSection extends StatelessWidget {
  const TalentFormSection({
    super.key,
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PMSpacing.md,
        PMSpacing.lg,
        PMSpacing.md,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: PMColors.textSecondary,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(PMSpacing.md),
            decoration: BoxDecoration(
              color: PMColors.cardLight,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: PMColors.divider, width: 0.8),
            ),
            child: child,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  TEXT FIELD
// ─────────────────────────────────────────

class TalentTextField extends StatelessWidget {
  const TalentTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    this.maxLines = 1,
    this.maxLength,
    this.keyboardType,
    this.inputFormatters,
    this.validator,
    this.suffixText,
    this.onSubmitted,
    this.textInputAction,
  });

  final TextEditingController controller;
  final String label;
  final String hint;

  /// Fixed text after what the person types, e.g. "years".
  final String? suffixText;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final int maxLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: PMColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          maxLength: maxLength,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          validator: validator,
          onFieldSubmitted: onSubmitted,
          textInputAction: textInputAction,
          style: const TextStyle(fontSize: 15, color: PMColors.textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle:
                const TextStyle(color: PMColors.textTertiary, fontSize: 15),
            suffixText: suffixText,
            suffixStyle: const TextStyle(
              color: PMColors.textSecondary,
              fontSize: 15,
            ),
            counterText: '',
            filled: true,
            fillColor: PMColors.background,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: _border(PMColors.divider, 0.8),
            enabledBorder: _border(PMColors.divider, 0.8),
            focusedBorder: _border(PMColors.orange, 1.5),
            errorBorder: _border(PMColors.error, 1.2),
            focusedErrorBorder: _border(PMColors.error, 1.5),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  DROPDOWN
// ─────────────────────────────────────────

class TalentDropdown extends StatelessWidget {
  const TalentDropdown({
    super.key,
    required this.label,
    required this.hint,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final String hint;
  final String? value;
  final List<DropdownMenuItem<String>> items;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: PMColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: PMColors.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: PMColors.divider, width: 0.8),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              hint: Text(
                hint,
                style: const TextStyle(
                  color: PMColors.textTertiary,
                  fontSize: 15,
                ),
              ),
              icon: const Icon(
                Icons.keyboard_arrow_down,
                color: PMColors.textSecondary,
              ),
              style:
                  const TextStyle(fontSize: 15, color: PMColors.textPrimary),
              items: items,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  CHOICE CHIPS (single select)
// ─────────────────────────────────────────

class TalentChoiceChips extends StatelessWidget {
  const TalentChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  /// value -> label
  final Map<String, String> options;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in options.entries)
          GestureDetector(
            onTap: () => onSelected(entry.key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: entry.key == selected
                    ? PMColors.orange
                    : PMColors.background,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: entry.key == selected
                      ? PMColors.orange
                      : PMColors.divider,
                ),
              ),
              child: Text(
                entry.value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: entry.key == selected
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: entry.key == selected
                      ? Colors.white
                      : PMColors.textSecondary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  SWITCH ROW
// ─────────────────────────────────────────

class TalentSwitchRow extends StatelessWidget {
  const TalentSwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: PMColors.textPrimary,
            ),
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          trackColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? PMColors.orange : null,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────
//  SUBMIT BUTTON
// ─────────────────────────────────────────

class TalentSubmitButton extends StatelessWidget {
  const TalentSubmitButton({
    super.key,
    required this.label,
    required this.submitting,
    required this.onPressed,
  });

  final String label;
  final bool submitting;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: PMSpacing.md),
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: ElevatedButton(
          onPressed: submitting ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: PMColors.orange,
            disabledBackgroundColor: PMColors.orange.withValues(alpha: 0.55),
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
            ),
          ),
          child: submitting
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.5,
                  ),
                )
              : Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
        ),
      ),
    );
  }
}