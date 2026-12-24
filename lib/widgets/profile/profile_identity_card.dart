import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../utils/pm_theme.dart';
import 'pm_profile_widgets.dart';

// ─────────────────────────────────────────────
// PROFILE HEADER
// Name and city on the left, round avatar on the right, straight on the
// page background. Tapping the avatar opens Edit Profile.
// ─────────────────────────────────────────────
class ProfileIdentityCard extends StatelessWidget {
  final UserModel user;
  final VoidCallback onEditTap;

  const ProfileIdentityCard({
    super.key,
    required this.user,
    required this.onEditTap,
  });

  /// City when we have one, otherwise the country.
  String get _place => user.city.isNotEmpty ? user.city : user.country;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PMSpacing.md,
        PMSpacing.lg,
        PMSpacing.md,
        PMSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PMTextStyles.headline1.copyWith(fontSize: 26),
                ),
                if (_place.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    _place,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PMTextStyles.bodyRegular.copyWith(
                      color: PMColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: PMSpacing.md),
          GestureDetector(
            onTap: onEditTap,
            child: PMAvatar(
              imageUrl: user.avatarUrl,
              name: user.fullName,
              size: 56,
            ),
          ),
        ],
      ),
    );
  }
}
