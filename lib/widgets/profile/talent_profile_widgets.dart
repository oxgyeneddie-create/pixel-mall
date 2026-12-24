// lib/widgets/profile/talent_profile_widgets.dart
//
// TalentHubCard     - the "Career" / "Service managers" cards on the Profile tab
// TalentListingTile - one row in the Career and Service managers lists

import 'package:flutter/material.dart';

import '../../utils/pm_theme.dart';

// ─────────────────────────────────────────
//  HUB CARD
//  Same look as OpenStoreCard so the cards read as a set.
// ─────────────────────────────────────────

class TalentHubCard extends StatelessWidget {
  const TalentHubCard({
    super.key,
    required this.icon,
    required this.title,
    required this.caption,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(
          PMSpacing.md,
          PMSpacing.md,
          PMSpacing.md,
          0,
        ),
        padding: const EdgeInsets.all(PMSpacing.md),
        decoration: BoxDecoration(
          color: PMColors.cardLight,
          borderRadius: BorderRadius.circular(PMRadius.card),
          boxShadow: PMShadows.card,
          border: Border.all(
            color: PMColors.orange.withValues(alpha: 0.2),
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: PMColors.orangeLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: PMColors.orange, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: PMTextStyles.headline2),
                  const SizedBox(height: 2),
                  Text(caption, style: PMTextStyles.caption),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              color: PMColors.textTertiary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  LISTING TILE
// ─────────────────────────────────────────

class TalentListingAction {
  const TalentListingAction(this.value, this.label);

  final String value;
  final String label;
}

class TalentListingTile extends StatelessWidget {
  const TalentListingTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.stats,
    required this.statusLabel,
    required this.statusColor,
    required this.actions,
    required this.onAction,
  });

  final String title;
  final String subtitle;
  final String stats;
  final String statusLabel;
  final Color statusColor;
  final List<TalentListingAction> actions;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        PMSpacing.md,
        0,
        PMSpacing.md,
        10,
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
      decoration: BoxDecoration(
        color: PMColors.cardLight,
        borderRadius: BorderRadius.circular(PMRadius.card),
        boxShadow: PMShadows.card,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PMTextStyles.bodyMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PMTextStyles.caption,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: statusColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        stats,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PMTextStyles.caption,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz, color: PMColors.textSecondary),
            color: PMColors.cardLight,
            onSelected: onAction,
            itemBuilder: (context) => [
              for (final action in actions)
                PopupMenuItem<String>(
                  value: action.value,
                  child: Text(action.label),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
