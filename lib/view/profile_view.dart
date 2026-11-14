import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_model.dart';
import '../models/store_model.dart';
import '../services/database_service.dart';
import '../utils/pm_theme.dart';
import '../widgets/profile/pm_profile_widgets.dart';
import '../widgets/profile/profile_identity_card.dart';
import '../widgets/profile/my_store_card.dart';
import '../widgets/profile/my_cv_card.dart';
import '../widgets/profile/talent_profile_widgets.dart';
import 'profile/my_applications_screen.dart';
import 'profile/messages_screen.dart';
import 'profile/store_dashboard_screen.dart';
import 'profile/edit_profile_screen.dart';
import 'profile/cv_upload_screen.dart';
import 'profile/wishlist_screen.dart';
import 'profile/order_history_screen.dart';
import 'profile/account_settings_screen.dart';
import 'profile/career_screen.dart';
import 'profile/service_manager_screen.dart';
import 'auth_screen.dart';
import 'profile/create_store_screen.dart';
import 'store_public_page.dart';

class ProfileView extends StatefulWidget {
  const ProfileView({super.key});

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  final _db = DatabaseService.instance;

  UserModel? _user;
  StoreModel? _store;
  bool _loading = true;
  String? _error;

  // ── Listen to auth state changes so the view rebuilds on login/logout
  late final Stream<AuthState> _authStream;
  StreamSubscription<AuthState>? _authSub;

  /// The auth uid whose profile is currently loaded (or loading). Lets us
  /// tell "same account again" from "a different account signed in".
  String? _loadedAuthId;

  @override
  void initState() {
    super.initState();
    _authStream = Supabase.instance.client.auth.onAuthStateChange;
    _authSub = _authStream.listen(_onAuthChange);
    _loadData();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  /// Keeps the profile in step with the session no matter HOW it changed:
  /// the Log Out button, an expired session, or another account signing in.
  /// Without this, a stale user from the previous session could stay on
  /// screen and the new account's profile would never load.
  void _onAuthChange(AuthState state) {
    if (!mounted) return;

    switch (state.event) {
      case AuthChangeEvent.signedOut:
        _loadedAuthId = null;
        setState(() {
          _user    = null;
          _store   = null;
          _loading = false;
          _error   = null;
        });
        break;

      case AuthChangeEvent.signedIn:
        final id = state.session?.user.id;
        if (id != null && id != _loadedAuthId) {
          setState(() {
            _user  = null;
            _store = null;
            _error = null;
          });
          _loadData();
        }
        break;

      default:
        break;
    }
  }

  Future<void> _loadData() async {
    // Not signed in — nothing to load
    if (!_db.isSignedIn) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    _loadedAuthId = _db.currentAuthId;
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final user = await _db.fetchCurrentUser();
      if (user == null) throw Exception('User not found');

      StoreModel? store;
      try {
        store = await _db.fetchStoreByOwnerId(user.id);
      } catch (e, st) {
        debugPrint('[ProfileView] store fetch failed: $e\n$st');
        store = null;
      }

      final unread = await _db.fetchUnreadMessageCount(user.id);

      if (!mounted) return;
      setState(() {
        _user    = user.copyWith(unreadMessages: unread, hasStore: store != null);
        _store   = store;
        _loading = false;
      });
    } catch (e, st) {
      debugPrint('[ProfileView] profile load failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _error   = 'Failed to load profile. Please try again.';
        _loading = false;
      });
    }
  }

  void _go(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _onEditProfile() async {
    if (_user == null) return;
    final updated = await Navigator.push<UserModel>(
      context,
      MaterialPageRoute(builder: (_) => EditProfileScreen(user: _user!)),
    );
    if (updated != null) setState(() => _user = updated);
  }

  @override
  Widget build(BuildContext context) {
    // ── Rebuild whenever auth state changes (login / logout)
    return StreamBuilder<AuthState>(
      stream: _authStream,
      builder: (context, snapshot) {
        final session = snapshot.data?.session
            ?? Supabase.instance.client.auth.currentSession;

        // ── Not signed in → show auth screen inline
        if (session == null) {
          return const AuthScreen();
        }

        // ── Signed in → load & show profile
        // Trigger load if user data not yet fetched
        if (_user == null && !_loading && _error == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
        }

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark.copyWith(
            statusBarColor: Colors.transparent,
          ),
          child: Scaffold(
            backgroundColor: PMColors.background,
            body: SafeArea(
              child: _loading
                  ? _buildSkeleton()
                  : _error != null
                      ? _buildError()
                      : _buildContent(),
            ),
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────────
  // MAIN CONTENT
  // ─────────────────────────────────────────────
  Widget _buildContent() {
    final user = _user!;

    return RefreshIndicator(
      color: PMColors.orange,
      onRefresh: _loadData,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: _ProfileAppBar(onNotificationsTap: () {}),
          ),

          SliverToBoxAdapter(
            child: ProfileIdentityCard(
              user: user,
              onEditTap: _onEditProfile,
            ),
          ),

          SliverToBoxAdapter(
            child: user.hasStore && _store != null
                ? MyStoreCard(
                    store: _store!,
                    onTap: () => _go(StorePublicPage(storeId: _store!.id)),
                    onDashboardTap: () => _go(
                      StoreDashboardScreen(store: _store!),
                    ),
                  )
                : OpenStoreCard(onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CreateStoreScreen(),
                      ),
                    ).then((_) => _loadData());
                  }),
          ),

          // ── Talent: anyone can post, with or without a store
          SliverToBoxAdapter(
            child: TalentHubCard(
              icon: Icons.work_outline,
              title: 'Career',
              caption: 'Post jobs and manage your listings',
              onTap: () => _go(CareerScreen(userId: user.id)),
            ),
          ),

          SliverToBoxAdapter(
            child: TalentHubCard(
              icon: Icons.handyman_outlined,
              title: 'Service managers',
              caption: 'Offer services and manage them',
              onTap: () => _go(ServiceManagerScreen(userId: user.id)),
            ),
          ),

          SliverToBoxAdapter(
            child: MyCvCard(
              user: user,
              onUploadTap: () async {
                final updated = await Navigator.push<UserModel>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CvUploadScreen(user: user),
                  ),
                );
                if (updated != null) setState(() => _user = updated);
              },
              onPreviewTap: user.hasCv ? () {} : null,
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                PMSpacing.md, PMSpacing.lg, PMSpacing.md, 0,
              ),
              child: _ActionGroup(
                children: [
                  PMRowTile(
                    icon: Icons.folder_open_outlined,
                    label: 'My Applications',
                    trailing: user.applicationsCount > 0
                        ? const PMStatusDot()
                        : null,
                    isFirst: true,
                    onTap: () => _go(MyApplicationsScreen(userId: user.id)),
                  ),
                  PMRowTile(
                    icon: Icons.chat_bubble_outline,
                    label: 'Messages',
                    trailing: user.unreadMessages > 0
                        ? PMCountBadge(
                            count: user.unreadMessages,
                            color: PMColors.error,
                            textColor: Colors.white,
                          )
                        : null,
                    onTap: () => _go(MessagesScreen(userId: user.id)),
                  ),
                  PMRowTile(
                    icon: Icons.favorite_border,
                    label: 'Wishlist',
                    trailing: user.wishlistCount > 0
                        ? PMCountBadge(count: user.wishlistCount)
                        : null,
                    onTap: () => _go(WishlistScreen(userId: user.id)),
                  ),
                  PMRowTile(
                    icon: Icons.receipt_long_outlined,
                    label: 'Order History',
                    trailing: user.orderCount > 0
                        ? PMCountBadge(count: user.orderCount)
                        : null,
                    isLast: true,
                    onTap: () => _go(OrderHistoryScreen(userId: user.id)),
                  ),
                ],
              ),
            ),
          ),

          const SliverToBoxAdapter(
            child: PMSectionHeader(title: 'Settings'),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: PMSpacing.md),
              child: _ActionGroup(
                children: [
                  PMRowTile(
                    icon: Icons.person_outline,
                    label: 'Account Settings',
                    isFirst: true,
                    onTap: () => _go(AccountSettingsScreen(user: user)),
                  ),
                  PMRowTile(
                    icon: Icons.notifications_none_outlined,
                    label: 'Notifications',
                    onTap: () {},
                  ),
                  PMRowTile(
                    icon: Icons.payment_outlined,
                    label: 'Payment Methods',
                    onTap: () {},
                  ),
                  PMRowTile(
                    icon: Icons.access_time_outlined,
                    label: 'Business Hours',
                    onTap: () {},
                  ),
                  PMRowTile(
                    icon: Icons.logout,
                    label: 'Log Out',
                    isLast: true,
                    onTap: _confirmLogout,
                  ),
                ],
              ),
            ),
          ),

          const SliverToBoxAdapter(
            child: SizedBox(height: PMSpacing.xl),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────
  // SKELETON
  // ─────────────────────────────────────────────
  Widget _buildSkeleton() {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        children: [
          _ProfileAppBar(onNotificationsTap: () {}),
          const SizedBox(height: PMSpacing.md),
          _SkeletonBox(height: 180, margin: PMSpacing.md, radius: PMRadius.card),
          const SizedBox(height: PMSpacing.md),
          _SkeletonBox(height: 220, margin: PMSpacing.md, radius: PMRadius.card),
          const SizedBox(height: PMSpacing.md),
          _SkeletonBox(height: 72,  margin: PMSpacing.md, radius: PMRadius.card),
          const SizedBox(height: PMSpacing.lg),
          _SkeletonBox(height: 200, margin: PMSpacing.md, radius: PMRadius.card),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────
  // ERROR
  // ─────────────────────────────────────────────
  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(PMSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.wifi_off_outlined,
              size: 48,
              color: PMColors.textTertiary,
            ),
            const SizedBox(height: PMSpacing.md),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: PMTextStyles.bodyRegular.copyWith(
                color: PMColors.textSecondary,
              ),
            ),
            const SizedBox(height: PMSpacing.lg),
            PMOrangeButton(label: 'Try Again', onTap: _loadData),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────
  // LOGOUT
  // ─────────────────────────────────────────────
  Future<void> _confirmLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PMRadius.card),
        ),
        title: const Text('Log Out', style: PMTextStyles.headline2),
        content: const Text(
          'Are you sure you want to log out?',
          style: PMTextStyles.bodyRegular,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: PMColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Log Out',
              style: TextStyle(
                color: PMColors.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    // Clear the cached Google account too. Otherwise the next Google
    // sign-in can silently reuse it, or fail, instead of showing the
    // account picker. A failure here must never block the real logout.
    try {
      await GoogleSignIn().signOut();
    } catch (e, st) {
      debugPrint('[ProfileView] Google sign-out failed: $e\n$st');
    }

    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e, st) {
      debugPrint('[ProfileView] sign-out failed: $e\n$st');
    }

    // _onAuthChange clears the profile and the stream shows AuthScreen.
    // This is a safety net in case the event is delayed.
    if (mounted) {
      setState(() {
        _user    = null;
        _store   = null;
        _loading = false;
        _error   = null;
      });
    }
  }
}

// ─────────────────────────────────────────────
// APP BAR
// ─────────────────────────────────────────────
class _ProfileAppBar extends StatelessWidget {
  final VoidCallback onNotificationsTap;
  const _ProfileAppBar({required this.onNotificationsTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: PMSpacing.md,
        vertical: PMSpacing.sm,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('Pixel Mall', style: PMTextStyles.headline1),
          GestureDetector(
            onTap: onNotificationsTap,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: PMColors.cardLight,
                borderRadius: BorderRadius.circular(12),
                boxShadow: PMShadows.card,
              ),
              child: const Icon(
                Icons.notifications_none_outlined,
                size: 20,
                color: PMColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// ACTION GROUP
// ─────────────────────────────────────────────
class _ActionGroup extends StatelessWidget {
  final List<Widget> children;
  const _ActionGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(PMRadius.card),
      child: Column(children: children),
    );
  }
}

// ─────────────────────────────────────────────
// SKELETON BOX
// ─────────────────────────────────────────────
class _SkeletonBox extends StatefulWidget {
  final double height;
  final double margin;
  final double radius;
  const _SkeletonBox({
    required this.height,
    required this.margin,
    required this.radius,
  });

  @override
  State<_SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<_SkeletonBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    _anim = Tween<double>(begin: 0.4, end: 0.9).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) => Container(
        height: widget.height,
        margin: EdgeInsets.symmetric(horizontal: widget.margin),
        decoration: BoxDecoration(
          color: Colors.grey.withOpacity(_anim.value * 0.15),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}