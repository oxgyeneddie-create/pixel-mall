// lib/widgets/service/list_your_service.dart
//
// The "register yours" invite shown on the service screens. It sits flat on
// the page (a rule, words, one button). Tapping it opens the usual
// sign-up for that kind of service, so the same account checks apply.

import 'package:flutter/material.dart';

import '../../models/stay_models.dart';
import '../../utils/stay_theme.dart';
import '../../view/profile/service_category_picker_screen.dart';

class ListYourService extends StatelessWidget {
  const ListYourService({
    super.key,
    required this.categoryName,
    required this.title,
    required this.message,
    required this.button,
    this.onCreated,
    this.stayType,
  })  : compact = false,
        icon = null;

  /// Just the button, for a cover picture or a top bar.
  const ListYourService.button({
    super.key,
    required this.categoryName,
    required this.button,
    this.onCreated,
    this.icon,
  })  : title = '',
        message = '',
        stayType = null,
        compact = true;

  final bool compact;

  /// Compact button only.
  final IconData? icon;

  /// Stays only: the property type to tick on the sign-up.
  final StayType? stayType;

  /// The start of the category name is enough, e.g. 'real estate'.
  final String categoryName;
  final String title;
  final String message;
  final String button;

  /// Called after a centre was created, so the list can reload.
  final VoidCallback? onCreated;

  Future<void> _open(BuildContext context) async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ServiceCategoryPickerScreen(
          initialCategoryName: categoryName,
          initialStayType: stayType,
        ),
      ),
    );
    if (created == true && context.mounted) onCreated?.call();
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    if (compact) {
      // Fixed walnut: the cover pictures are light in both themes.
      return Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Center(
          child: FilledButton(
            onPressed: () => _open(context),
            style: FilledButton.styleFrom(
              backgroundColor: StayPalette.light.accent,
              foregroundColor: StayPalette.light.onAccent,
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              shape: const StadiumBorder(),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[
                Icon(icon, size: 18),
                const SizedBox(width: 8),
              ],
              Text(button),
            ]),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Divider(height: 1, thickness: 1, color: p.border),
          const SizedBox(height: 20),
          Text(title, style: p.h2.copyWith(fontSize: 20)),
          const SizedBox(height: 6),
          Text(message, style: p.meta.copyWith(fontSize: 14)),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => _open(context),
            style: FilledButton.styleFrom(
              backgroundColor: p.accent,
              foregroundColor: p.onAccent,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 24),
              shape: const StadiumBorder(),
            ),
            child: Text(button),
          ),
        ],
      ),
    );
  }
}