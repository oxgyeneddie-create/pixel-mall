import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../utils/pm_theme.dart';
import 'pm_profile_widgets.dart';

class ProfileIdentityCard extends StatelessWidget {
  final UserModel user;
  final VoidCallback onEditTap;

  const ProfileIdentityCard({
    super.key,
    required this.user,
    required this.onEditTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        PMSpacing.md, PMSpacing.md, PMSpacing.md, 0,
      ),
      decoration: BoxDecoration(
        color: PMColors.cardLight,
        borderRadius: BorderRadius.circular(PMRadius.card),
        boxShadow: PMShadows.card,
      ),
      child: Padding(
        padding: const EdgeInsets.all(PMSpacing.md),
        child: Column(
          children: [
            // ── Avatar + Name + Bio
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                PMAvatar(
                  imageUrl: user.avatarUrl,
                  name: user.fullName,
                  size: 62,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.fullName, style: PMTextStyles.headline2),
                      const SizedBox(height: 2),
                      Text(
                        '@${user.username}',
                        style: PMTextStyles.caption.copyWith(
                          color: PMColors.textTertiary,
                        ),
                      ),
                      if (user.bio != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          user.bio!,
                          style: PMTextStyles.caption.copyWith(
                            color: PMColors.textSecondary,
                            fontWeight: FontWeight.w400,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 11,
                            color: PMColors.textTertiary,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            '${user.city}, ${user.country}',
                            style: PMTextStyles.caption.copyWith(
                              color: PMColors.textTertiary,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: PMSpacing.md),

            // ── Stats row
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: PMColors.background,
                borderRadius: BorderRadius.circular(PMRadius.button),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  PMStatItem(
                    value: '${user.reviewsCount}',
                    label: 'Reviews',
                  ),
                  _divider(),
                  PMStatItem(
                    value: '${user.applicationsCount}',
                    label: 'Applied',
                  ),
                  _divider(),
                  PMStatItem(
                    value: '${user.orderCount}',
                    label: 'Orders',
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // ── Edit Profile button
            PMOrangeButton(
              label: 'Edit Profile',
              outlined: true,
              width: double.infinity,
              onTap: onEditTap,
            ),
          ],
        ),
      ),
    );
  }

  Widget _divider() {
    return Container(
      height: 28,
      width: 1,
      color: PMColors.divider,
    );
  }
}