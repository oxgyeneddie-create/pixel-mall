import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../utils/pm_theme.dart';
import 'pm_profile_widgets.dart';

class MyCvCard extends StatelessWidget {
  final UserModel user;
  final VoidCallback onUploadTap;
  final VoidCallback? onPreviewTap;

  const MyCvCard({
    super.key,
    required this.user,
    required this.onUploadTap,
    this.onPreviewTap,
  });

  String get _lastUpdated {
    if (user.cvUpdatedAt == null) return '';
    final d = user.cvUpdatedAt!;
    final months = [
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
    return 'Updated ${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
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
      ),
      child: Row(
        children: [
          // Icon
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: user.hasCv
                  ? PMColors.success.withOpacity(0.1)
                  : PMColors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              user.hasCv
                  ? Icons.description_outlined
                  : Icons.description_outlined,
              color: user.hasCv ? PMColors.success : PMColors.textTertiary,
              size: 22,
            ),
          ),

          const SizedBox(width: 14),

          // Label + status
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('My CV', style: PMTextStyles.bodyMedium),
                const SizedBox(height: 3),
                if (user.hasCv)
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: PMColors.success.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Uploaded',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: PMColors.success,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(_lastUpdated, style: PMTextStyles.caption),
                    ],
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: PMColors.error.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'Not uploaded',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: PMColors.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(width: 10),

          // Action buttons
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              PMOrangeButton(
                label: user.hasCv ? 'Update' : 'Upload',
                onTap: onUploadTap,
                outlined: !user.hasCv,
              ),
              if (user.hasCv && onPreviewTap != null) ...[
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: onPreviewTap,
                  child: const Text(
                    'Preview',
                    style: TextStyle(
                      fontSize: 12,
                      color: PMColors.info,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
