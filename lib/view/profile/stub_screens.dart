import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../utils/pm_theme.dart';

// ─────────────────────────────────────────────
// Messages Screen stub
// ─────────────────────────────────────────────
class MessagesScreen extends StatelessWidget {
  final String userId;
  const MessagesScreen({super.key, required this.userId});

  @override
  Widget build(BuildContext context) {
    return _StubScreen(
      title: 'Messages',
      icon: Icons.chat_bubble_outline,
      message: 'Your conversations will appear here.',
    );
  }
}

// ─────────────────────────────────────────────
// CV Upload Screen stub
// ─────────────────────────────────────────────
class CvUploadScreen extends StatelessWidget {
  final UserModel user;
  const CvUploadScreen({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return _StubScreen(
      title: user.hasCv ? 'Update CV' : 'Upload CV',
      icon: Icons.description_outlined,
      message:
          'PDF upload will be built here.\nYour CV auto-attaches when you apply.',
    );
  }
}

// ─────────────────────────────────────────────
// Wishlist Screen stub
// ─────────────────────────────────────────────
class WishlistScreen extends StatelessWidget {
  final String userId;
  const WishlistScreen({super.key, required this.userId});

  @override
  Widget build(BuildContext context) {
    return _StubScreen(
      title: 'Wishlist',
      icon: Icons.favorite_border,
      message: 'Products you save will appear here.',
    );
  }
}

// ─────────────────────────────────────────────
// Order History Screen stub
// ─────────────────────────────────────────────
class OrderHistoryScreen extends StatelessWidget {
  final String userId;
  const OrderHistoryScreen({super.key, required this.userId});

  @override
  Widget build(BuildContext context) {
    return _StubScreen(
      title: 'Order History',
      icon: Icons.receipt_long_outlined,
      message: 'Your past orders will appear here.',
    );
  }
}

// ─────────────────────────────────────────────
// Account Settings Screen stub
// ─────────────────────────────────────────────
class AccountSettingsScreen extends StatelessWidget {
  final UserModel user;
  const AccountSettingsScreen({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return _StubScreen(
      title: 'Account Settings',
      icon: Icons.person_outline,
      message: 'Phone, password, privacy settings.',
    );
  }
}

// ─────────────────────────────────────────────
// Shared stub shell
// ─────────────────────────────────────────────
class _StubScreen extends StatelessWidget {
  final String title;
  final IconData icon;
  final String message;

  const _StubScreen({
    required this.title,
    required this.icon,
    required this.message,
  });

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
        title: Text(title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: PMColors.textPrimary,
            )),
        centerTitle: false,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 52, color: PMColors.textTertiary),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  color: PMColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Coming in next build',
                style: TextStyle(
                  fontSize: 12,
                  color: PMColors.textTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
