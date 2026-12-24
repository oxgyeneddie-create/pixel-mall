import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../utils/haptics.dart';
import '../../utils/pm_theme.dart';

class AccountSettingsScreen extends StatefulWidget {
  final UserModel user;
  const AccountSettingsScreen({super.key, required this.user});

  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  bool _notificationsEnabled = true;
  bool _businessHoursEnabled = false;
  bool _profileVisible = true;
  bool _vibration = AppHaptics.enabled;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios,
              size: 18, color: PMColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Account Settings',
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: PMColors.textPrimary)),
        centerTitle: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(PMSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Account section
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text('ACCOUNT',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: PMColors.textSecondary,
                      letterSpacing: 0.8)),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(PMRadius.card),
              child: Column(
                children: [
                  _SettingsTile(
                    icon: Icons.phone_outlined,
                    label: 'Phone Number',
                    value: '+256 7** *** ***',
                    isFirst: true,
                    onTap: () {},
                  ),
                  _SettingsTile(
                    icon: Icons.lock_outline,
                    label: 'Change Password',
                    onTap: () {},
                  ),
                  _SettingsTile(
                    icon: Icons.language_outlined,
                    label: 'Language',
                    value: 'English',
                    isLast: true,
                    onTap: () {},
                  ),
                ],
              ),
            ),

            const SizedBox(height: PMSpacing.lg),

            // Preferences section
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text('PREFERENCES',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: PMColors.textSecondary,
                      letterSpacing: 0.8)),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(PMRadius.card),
              child: _SettingsToggle(
                icon: Icons.vibration,
                label: 'Vibration',
                value: _vibration,
                isFirst: true,
                isLast: true,
                onChanged: (v) {
                  setState(() => _vibration = v);
                  AppHaptics.setEnabled(v);
                },
              ),
            ),

            const SizedBox(height: PMSpacing.lg),

            // Privacy section
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text('PRIVACY',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: PMColors.textSecondary,
                      letterSpacing: 0.8)),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(PMRadius.card),
              child: Column(
                children: [
                  _SettingsToggle(
                    icon: Icons.visibility_outlined,
                    label: 'Profile Visible to Everyone',
                    value: _profileVisible,
                    isFirst: true,
                    onChanged: (v) => setState(() => _profileVisible = v),
                  ),
                  _SettingsToggle(
                    icon: Icons.notifications_outlined,
                    label: 'Push Notifications',
                    value: _notificationsEnabled,
                    isLast: true,
                    onChanged: (v) => setState(() => _notificationsEnabled = v),
                  ),
                ],
              ),
            ),

            const SizedBox(height: PMSpacing.lg),

            // Business section
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text('BUSINESS',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: PMColors.textSecondary,
                      letterSpacing: 0.8)),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(PMRadius.card),
              child: Column(
                children: [
                  _SettingsToggle(
                    icon: Icons.access_time_outlined,
                    label: 'Enable Business Hours',
                    value: _businessHoursEnabled,
                    isFirst: true,
                    onChanged: (v) => setState(() => _businessHoursEnabled = v),
                  ),
                  _SettingsTile(
                    icon: Icons.payment_outlined,
                    label: 'Payment Methods',
                    isLast: true,
                    onTap: () {},
                  ),
                ],
              ),
            ),

            const SizedBox(height: PMSpacing.lg),

            // Danger zone
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text('DANGER ZONE',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: PMColors.error,
                      letterSpacing: 0.8)),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(PMRadius.card),
              child: _SettingsTile(
                icon: Icons.delete_outline,
                label: 'Delete Account',
                isFirst: true,
                isLast: true,
                isDestructive: true,
                onTap: () => _confirmDelete(context),
              ),
            ),

            const SizedBox(height: PMSpacing.xl),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(PMRadius.card)),
        title: const Text('Delete Account',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        content: const Text(
            'This will permanently delete your account, store, and all data. This cannot be undone.',
            style: TextStyle(fontSize: 15, height: 1.5)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel',
                  style: TextStyle(color: PMColors.textSecondary))),
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Delete',
                  style: TextStyle(
                      color: PMColors.error, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final bool isFirst;
  final bool isLast;
  final bool isDestructive;
  final VoidCallback? onTap;

  const _SettingsTile({
    required this.icon,
    required this.label,
    this.value,
    this.isFirst = false,
    this.isLast = false,
    this.isDestructive = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: PMColors.cardLight,
      child: Column(
        children: [
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: PMSpacing.md, vertical: 14),
              child: Row(
                children: [
                  Icon(icon,
                      size: 20,
                      color: isDestructive
                          ? PMColors.error
                          : PMColors.textSecondary),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(label,
                          style: TextStyle(
                              fontSize: 15,
                              color: isDestructive
                                  ? PMColors.error
                                  : PMColors.textPrimary))),
                  if (value != null)
                    Text(value!,
                        style: const TextStyle(
                            fontSize: 14, color: PMColors.textTertiary)),
                  const SizedBox(width: 6),
                  Icon(Icons.chevron_right,
                      size: 18,
                      color: isDestructive
                          ? PMColors.error.withOpacity(0.5)
                          : PMColors.textTertiary),
                ],
              ),
            ),
          ),
          if (!isLast)
            const Padding(
                padding: EdgeInsets.only(left: 48),
                child: Divider(height: 1, color: PMColors.divider)),
        ],
      ),
    );
  }
}

class _SettingsToggle extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool value;
  final bool isFirst;
  final bool isLast;
  final ValueChanged<bool> onChanged;

  const _SettingsToggle({
    required this.icon,
    required this.label,
    required this.value,
    this.isFirst = false,
    this.isLast = false,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: PMColors.cardLight,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: PMSpacing.md, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 20, color: PMColors.textSecondary),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(label,
                        style: const TextStyle(
                            fontSize: 15, color: PMColors.textPrimary))),
                Switch.adaptive(
                    value: value,
                    activeColor: PMColors.orange,
                    onChanged: onChanged),
              ],
            ),
          ),
          if (!isLast)
            const Padding(
                padding: EdgeInsets.only(left: 48),
                child: Divider(height: 1, color: PMColors.divider)),
        ],
      ),
    );
  }
}
