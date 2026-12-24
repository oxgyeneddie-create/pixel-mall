import 'package:flutter/material.dart';
import '../../utils/pm_theme.dart';

// ─────────────────────────────────────────────
// AVATAR — shows photo or initials fallback
// ─────────────────────────────────────────────
class PMAvatar extends StatelessWidget {
  final String? imageUrl;
  final String name;
  final double size;

  const PMAvatar({
    super.key,
    this.imageUrl,
    required this.name,
    this.size = 64,
  });

  String get _initials {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: PMColors.orangeLight,
        boxShadow: PMShadows.avatar,
        image: imageUrl != null
            ? DecorationImage(
                image: NetworkImage(imageUrl!),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: imageUrl == null
          ? Center(
              child: Text(
                _initials,
                style: TextStyle(
                  fontSize: size * 0.35,
                  fontWeight: FontWeight.w700,
                  color: PMColors.orange,
                  letterSpacing: 0.5,
                ),
              ),
            )
          : null,
    );
  }
}

// ─────────────────────────────────────────────
// STAT ITEM — number + label
// ─────────────────────────────────────────────
class PMStatItem extends StatelessWidget {
  final String value;
  final String label;

  const PMStatItem({
    super.key,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: PMTextStyles.statNumber),
        const SizedBox(height: 2),
        Text(label.toUpperCase(), style: PMTextStyles.statLabel),
      ],
    );
  }
}

// ─────────────────────────────────────────────
// SECTION HEADER — grey uppercase label
// ─────────────────────────────────────────────
class PMSectionHeader extends StatelessWidget {
  final String title;

  const PMSectionHeader({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PMSpacing.md,
        PMSpacing.lg,
        PMSpacing.md,
        PMSpacing.sm,
      ),
      child: Text(title.toUpperCase(), style: PMTextStyles.sectionHeader),
    );
  }
}

// ─────────────────────────────────────────────
// ROW TILE — icon · label · badge · chevron
// ─────────────────────────────────────────────
class PMRowTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool isFirst;
  final bool isLast;

  const PMRowTile({
    super.key,
    required this.icon,
    required this.label,
    this.trailing,
    this.onTap,
    this.isFirst = false,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: PMColors.cardLight,
        borderRadius: BorderRadius.vertical(
          top: isFirst ? const Radius.circular(PMRadius.card) : Radius.zero,
          bottom: isLast ? const Radius.circular(PMRadius.card) : Radius.zero,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.vertical(
              top: isFirst ? const Radius.circular(PMRadius.card) : Radius.zero,
              bottom:
                  isLast ? const Radius.circular(PMRadius.card) : Radius.zero,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: PMSpacing.md,
                vertical: 14,
              ),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: PMColors.textSecondary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(label, style: PMTextStyles.bodyRegular),
                  ),
                  if (trailing != null) trailing!,
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: PMColors.textTertiary,
                  ),
                ],
              ),
            ),
          ),
          if (!isLast)
            const Padding(
              padding: EdgeInsets.only(left: 48),
              child: Divider(height: 1, color: PMColors.divider),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// COUNT BADGE — grey pill with number
// ─────────────────────────────────────────────
class PMCountBadge extends StatelessWidget {
  final int count;
  final Color? color;
  final Color? textColor;

  const PMCountBadge({
    super.key,
    required this.count,
    this.color,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color ?? PMColors.badgeGrey,
        borderRadius: BorderRadius.circular(PMRadius.badge),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: textColor ?? PMColors.textSecondary,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// STATUS DOT — for new activity
// ─────────────────────────────────────────────
class PMStatusDot extends StatelessWidget {
  final Color color;

  const PMStatusDot({super.key, this.color = PMColors.info});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
    );
  }
}

// ─────────────────────────────────────────────
// ORANGE BUTTON — primary CTA
// ─────────────────────────────────────────────
class PMOrangeButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool outlined;
  final double? width;

  const PMOrangeButton({
    super.key,
    required this.label,
    this.onTap,
    this.outlined = false,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
          decoration: BoxDecoration(
            color: outlined ? Colors.transparent : PMColors.orange,
            border: outlined
                ? Border.all(color: PMColors.orange, width: 1.5)
                : null,
            borderRadius: BorderRadius.circular(PMRadius.button),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: outlined ? PMColors.orange : Colors.white,
              letterSpacing: 0.1,
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// FLAT ROW — icon · label · badge · chevron, sitting directly on the
// page background (no card). Used by the Profile menu.
// ─────────────────────────────────────────────
class PMFlatRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Red label and no chevron, for actions such as Log Out.
  final bool destructive;

  const PMFlatRow({
    super.key,
    required this.icon,
    required this.label,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = destructive ? PMColors.error : PMColors.textPrimary;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: PMSpacing.md,
          vertical: 13,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 22,
              color: destructive ? PMColors.error : PMColors.textSecondary,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: PMTextStyles.bodyRegular.copyWith(color: color),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: PMTextStyles.caption),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!,
            if (!destructive) ...[
              const SizedBox(width: 6),
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: PMColors.textTertiary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// FLAT GROUP — rows separated by thin divider lines, no box around them
// ─────────────────────────────────────────────
class PMFlatGroup extends StatelessWidget {
  final List<Widget> children;

  const PMFlatGroup({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          children[i],
          if (i < children.length - 1)
            const Divider(
              height: 1,
              thickness: 1,
              indent: 52,
              endIndent: PMSpacing.md,
              color: PMColors.divider,
            ),
        ],
      ],
    );
  }
}
