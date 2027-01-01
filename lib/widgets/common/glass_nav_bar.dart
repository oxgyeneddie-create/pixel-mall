// lib/widgets/common/glass_nav_bar.dart
//
// The floating glass bar: ⋮ beside Market, then icons only. Each page's
// header carries its name. Blur 20 and tint 15% are the design limits.

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../services/database_service.dart';
import '../../utils/pm_theme.dart';
import '../../view/profile/account_settings_screen.dart';
import '../../view/profile/order_history_screen.dart';

class Glass extends StatelessWidget {
  const Glass({super.key, required this.dark, required this.child});

  final bool dark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final edge = dark ? Colors.white24 : Colors.black12;
    final radius = BorderRadius.circular(28);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Material(
          color: (dark ? Colors.black : Colors.white).withOpacity(0.15),
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: edge, width: 0.8),
          ),
          child: child,
        ),
      ),
    );
  }
}

class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.dark,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  /// True over the Showroom's dark page, so the icons turn white.
  final bool dark;

  static const profileTab = 4;

  // Order matches the IndexedStack in main.dart. Labels are for screen readers.
  static const _items = [
    (Icons.storefront_outlined, 'Market'),
    (Icons.play_circle_outline, 'Showroom'),
    (Icons.search, 'Search'),
    (Icons.work_outline, 'Talent'),
    (Icons.person_outline, 'Profile'),
  ];

  Future<void> _openMenu(BuildContext context) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom + 80;
    final ink = dark ? Colors.white : PMColors.textPrimary;

    final choice = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close menu',
      barrierColor: Colors.black12,
      transitionDuration: const Duration(milliseconds: 120),
      transitionBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
      pageBuilder: (dialog, _, __) {
        Widget row(String id, IconData icon, String label) => InkWell(
              onTap: () => Navigator.of(dialog).pop(id),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                child: Row(children: [
                  Icon(icon, size: 20, color: ink),
                  const SizedBox(width: 14),
                  Text(label, style: TextStyle(color: ink, fontSize: 15)),
                ]),
              ),
            );
        return Stack(children: [
          Positioned(
            left: 16,
            bottom: bottom,
            width: 200,
            child: Glass(
              dark: dark,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                row('cart', Icons.shopping_cart_outlined, 'Cart'),
                row('orders', Icons.receipt_long_outlined, 'My orders'),
                row('account', Icons.manage_accounts_outlined, 'Account'),
              ]),
            ),
          ),
        ]);
      },
    );
    if (choice == null) return;
    if (choice == 'cart') {
      messenger.showSnackBar(
          const SnackBar(content: Text('Cart is coming soon.')));
      return;
    }
    try {
      final user = await DatabaseService.instance.fetchCurrentUser();
      // Signed out: Profile is where signing in happens.
      if (user == null) return onTap(profileTab);
      await navigator.push(MaterialPageRoute<void>(
        builder: (_) => choice == 'orders'
            ? OrderHistoryScreen(userId: user.id)
            : AccountSettingsScreen(user: user),
      ));
    } catch (e, st) {
      debugPrint('GlassNavBar menu failed: $e\n$st');
      messenger.showSnackBar(const SnackBar(
          content: Text("Couldn't open that. Please try again.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final idle = dark ? Colors.white70 : PMColors.textPrimary;
    return SafeArea(
      top: false,
      child: Padding(
        // Sits 16 px above the system bar and stays clear of both edges.
        padding: const EdgeInsets.fromLTRB(36, 0, 36, 16),
        child: Glass(
          dark: dark,
          child: SizedBox(
            height: 48,
            child: Row(children: [
              IconButton(
                tooltip: 'More',
                iconSize: 21,
                icon: Icon(Icons.more_vert, color: idle),
                onPressed: () => _openMenu(context),
              ),
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: IconButton(
                    tooltip: _items[i].$2,
                    isSelected: i == currentIndex,
                    iconSize: 21,
                    icon: Icon(
                      _items[i].$1,
                      color: i == currentIndex ? PMColors.orange : idle,
                    ),
                    onPressed: () => onTap(i),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
