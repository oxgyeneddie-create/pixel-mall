// lib/view/profile/user_details_screen.dart
//
// Opened by tapping the avatar on the Profile header.
// Read-only list of the person's details; the pencil opens Edit profile.
// Pops with the latest UserModel so the Profile header stays in sync.

import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../../utils/pm_theme.dart';
import 'edit_profile_screen.dart';

class UserDetailsScreen extends StatefulWidget {
  const UserDetailsScreen({super.key, required this.user});

  final UserModel user;

  @override
  State<UserDetailsScreen> createState() => _UserDetailsScreenState();
}

class _UserDetailsScreenState extends State<UserDetailsScreen> {
  late UserModel _user = widget.user;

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

  static String _genderLabel(String? gender) => switch (gender) {
        'male' => 'Male',
        'female' => 'Female',
        'other' => 'Other',
        _ => 'Not set',
      };

  Future<void> _edit() async {
    final updated = await Navigator.push<UserModel>(
      context,
      MaterialPageRoute(builder: (_) => EditProfileScreen(user: _user)),
    );
    if (updated != null && mounted) setState(() => _user = updated);
  }

  @override
  Widget build(BuildContext context) {
    final city = _user.city.trim();
    final bio = _user.bio?.trim() ?? '';
    final joined =
        '${_months[_user.joinedAt.month - 1]} ${_user.joinedAt.year}';

    final details = <(String, String)>[
      ('Name', _user.fullName),
      ('Username', '@${_user.username}'),
      ('Gender', _genderLabel(_user.gender)),
      ('Location', city.isEmpty ? _user.country : '$city, ${_user.country}'),
      ('Bio', bio.isEmpty ? 'Not set' : bio),
      ('Member since', joined),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _user);
      },
      child: Scaffold(
        backgroundColor: PMColors.background,
        appBar: AppBar(
          backgroundColor: PMColors.background,
          foregroundColor: PMColors.textPrimary,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          title: const Text('Your details', style: PMTextStyles.headline2),
          actions: [
            IconButton(
              tooltip: 'Edit profile',
              icon: const Icon(Icons.edit_outlined, size: 22),
              onPressed: _edit,
            ),
          ],
        ),
        body: ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: PMSpacing.sm),
          itemCount: details.length,
          separatorBuilder: (_, __) => const Padding(
            padding: EdgeInsets.symmetric(horizontal: PMSpacing.md),
            child: Divider(height: 1, color: PMColors.divider),
          ),
          itemBuilder: (_, i) => Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: PMSpacing.md,
              vertical: 14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(details[i].$1.toUpperCase(),
                    style: PMTextStyles.sectionHeader),
                const SizedBox(height: 4),
                Text(details[i].$2, style: PMTextStyles.bodyRegular),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
