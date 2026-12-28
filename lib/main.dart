import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'services/auth_service.dart';
import 'utils/haptics.dart';
import 'utils/pm_theme.dart';
import 'view/profile_view.dart';
import 'view/market_view.dart';
import 'view/showroom_view.dart';
import 'view/talent_view.dart';

const _supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://qxtwvvetwdtnawveprqn.supabase.co',
);
const _supabaseAnon = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue:
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InF4dHd2dmV0d2R0bmF3dmVwcnFuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODAxNTY2MzgsImV4cCI6MjA5NTczMjYzOH0.UwQHuFegRm-BUKNR2WmFHyJSNRlVrIA6QUN8ydNz5cs',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  await Supabase.initialize(
    url: _supabaseUrl,
    anonKey: _supabaseAnon,
  );

  // Ends the session here if the person turned "Remember me" off.
  await AuthService.instance.applyRememberMe();

  await AppHaptics.load();

  runApp(
    const ProviderScope(
      child: PixelMallApp(),
    ),
  );
}

// ─────────────────────────────────────────────
// Root App
// ─────────────────────────────────────────────
class PixelMallApp extends StatelessWidget {
  const PixelMallApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pixel Mall',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: PMColors.background,
        fontFamily: 'SF Pro Display',
        colorScheme: const ColorScheme.light(
          primary: PMColors.orange,
          secondary: PMColors.orange,
          surface: PMColors.cardLight,
          background: PMColors.background,
          error: PMColors.error,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: PMColors.background,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
        ),
        splashColor: PMColors.orange.withOpacity(0.08),
        highlightColor: PMColors.orange.withOpacity(0.04),
      ),
      // ✅ Goes straight to shell — no auth gate blocking Market/Showroom/Talent
      home: const MainShell(),
    );
  }
}

// ─────────────────────────────────────────────
// Main Shell — 4-tab scaffold
// Auth lives inside ProfileView only
// ─────────────────────────────────────────────
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          const MarketView(),
          // isActive lets the feed pause video and defer its first fetch
          // until the tab is actually opened.
          ShowroomView(isActive: _currentIndex == 1),
          TalentView(
            onSwipeToMarket: () => setState(() => _currentIndex = 0),
          ),
          const ProfileView(),
        ],
      ),
      bottomNavigationBar: _PMBottomNav(
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Bottom Navigation Bar
// ─────────────────────────────────────────────
class _PMBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _PMBottomNav({
    required this.currentIndex,
    required this.onTap,
  });

  static const _items = [
    _NavItem(icon: Icons.storefront_outlined, label: 'Market'),
    _NavItem(icon: Icons.play_circle_outline, label: 'Showroom'),
    _NavItem(icon: Icons.work_outline, label: 'Talent'),
    _NavItem(icon: Icons.person_outline, label: 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: PMColors.cardLight,
        border: Border(
          top: BorderSide(color: PMColors.divider, width: 0.5),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: List.generate(_items.length, (i) {
              final item = _items[i];
              final isActive = i == currentIndex;
              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        item.icon,
                        size: 22,
                        color:
                            isActive ? PMColors.orange : PMColors.textTertiary,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight:
                              isActive ? FontWeight.w600 : FontWeight.w400,
                          color: isActive
                              ? PMColors.orange
                              : PMColors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  const _NavItem({required this.icon, required this.label});
}
