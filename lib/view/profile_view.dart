import 'dart:async';

import 'profile/my_properties_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_model.dart';
import '../models/store_model.dart';
import '../services/database_service.dart';
import '../services/store_service.dart';
import '../utils/pm_theme.dart';
import '../utils/service_kind.dart';
import '../widgets/profile/pm_profile_widgets.dart';
import '../widgets/profile/profile_identity_card.dart';
import '../widgets/profile/my_store_card.dart';
import 'profile/my_applications_screen.dart';
import 'profile/messages_screen.dart';
import 'profile/store_dashboard_screen.dart';
import 'profile/edit_profile_screen.dart';
import 'profile/edit_service_centre_screen.dart';
import 'profile/user_details_screen.dart';
import 'profile/wishlist_screen.dart';
import 'profile/order_history_screen.dart';
import 'profile/account_settings_screen.dart';
import 'profile/career_screen.dart';
import 'profile/service_manager_screen.dart';
import 'auth_screen.dart';
import 'profile/create_store_screen.dart';
import 'store_public_page.dart';
import '../widgets/common/confirm_delete.dart';

class ProfileView extends StatefulWidget {
  const ProfileView({super.key});

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  final _db = DatabaseService.instance;

  UserModel? _user;
  StoreModel? _store;
  List<StoreModel> _serviceCentres = const [];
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
          _user = null;
          _store = null;
          _serviceCentres = const [];
          _loading = false;
          _error = null;
        });
        break;

      case AuthChangeEvent.signedIn:
        final id = state.session?.user.id;
        if (id != null && id != _loadedAuthId) {
          setState(() {
            _user = null;
            _store = null;
            _serviceCentres = const [];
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
    if (mounted)
      setState(() {
        _loading = true;
        _error = null;
      });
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

      var serviceCentres = const <StoreModel>[];
      try {
        serviceCentres =
            await StoreService.instance.fetchMyServiceCentres(ownerId: user.id);
      } catch (e, st) {
        debugPrint('[ProfileView] service centre fetch failed: $e\n$st');
      }

      final unread = await _db.fetchUnreadMessageCount(user.id);

      if (!mounted) return;
      setState(() {
        _user = user.copyWith(unreadMessages: unread, hasStore: store != null);
        _store = store;
        _serviceCentres = serviceCentres;
        _loading = false;
      });
    } catch (e, st) {
      debugPrint('[ProfileView] profile load failed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load profile. Please try again.';
        _loading = false;
      });
    }
  }

  void _go(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  /// For screens that can change what Profile shows (a new store, a new
  /// job): reload when the person comes back.
  bool _hasDashboard(StoreModel centre) {
    final kind = serviceKindFor(centre.categoryName);
    return kind == ServiceKind.fnb || kind == ServiceKind.stays;
  }

  void _goThenReload(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
        .then((_) {
      if (mounted) _loadData();
    });
  }

  /// Rows whose screens are not built yet say so, instead of doing nothing.
  void _comingSoon(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$what is coming soon')));
  }

  Future<void> _onEditProfile() async {
    if (_user == null) return;
    final updated = await Navigator.push<UserModel>(
      context,
      MaterialPageRoute(builder: (_) => EditProfileScreen(user: _user!)),
    );
    if (updated != null) setState(() => _user = updated);
  }

  /// Avatar tap: read-only user details (with a pencil to edit).
  Future<void> _onOpenDetails() async {
    if (_user == null) return;
    final updated = await Navigator.push<UserModel>(
      context,
      MaterialPageRoute(builder: (_) => UserDetailsScreen(user: _user!)),
    );
    if (updated != null) setState(() => _user = updated);
  }

  @override
  Widget build(BuildContext context) {
    // ── Rebuild whenever auth state changes (login / logout)
    return StreamBuilder<AuthState>(
      stream: _authStream,
      builder: (context, snapshot) {
        final session = snapshot.data?.session ??
            Supabase.instance.client.auth.currentSession;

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
              bottom: false,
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
          // Space above the header, like the Market and Showroom tabs.
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, PMSpacing.lg, 16, 8),
              child: Text('Profile',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            ),
          ),

          SliverToBoxAdapter(
            child: ProfileIdentityCard(
              user: user,
              onEditTap: _onOpenDetails,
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

          // Each service centre shows on Profile as its own store card.
          for (final centre in _serviceCentres)
            SliverToBoxAdapter(
              child: GestureDetector(
                onLongPress: () async {
                  if (await deleteProperty(context, centre.id, centre.name)) {
                    _loadData();
                  }
                },
                child: MyStoreCard(
                store: centre,
                onTap: () => _go(StorePublicPage(storeId: centre.id)),
                // Food & Beverages centres have no button: tapping the card
                // opens their page, which holds the dashboard, menu, orders
                // and settings. Other kinds of service keep the edit button
                // until they get a dashboard of their own.
                actionLabel: 'Edit service centre',
                onDashboardTap: _hasDashboard(centre)
                    ? null
                    : () => _goThenReload(
                          EditServiceCentreScreen(centre: centre),
                        ),
              )),
            ),

          // ── Management: everything the user creates or edits
          const SliverToBoxAdapter(
            child: PMSectionHeader(title: 'Management'),
          ),
          SliverToBoxAdapter(
            child: PMFlatGroup(
              children: [
                PMFlatRow(
                  icon: Icons.person_outline,
                  label: 'Edit profile',
                  onTap: _onEditProfile,
                ),
                PMFlatRow(
                  icon: Icons.handyman_outlined,
                  label: 'Service management',
                  subtitle: 'Open a store, register a service',
                  onTap: () => _goThenReload(
                    ServiceManagerScreen(
                      userId: user.id,
                      showOpenStore: !user.hasStore,
                    ),
                  ),
                ),
                PMFlatRow(
                  icon: Icons.apartment_outlined,
                  label: 'My properties',
                  subtitle: 'Hotels, rentals, venues and more',
                  onTap: () => _goThenReload(const MyPropertiesScreen()),
                ),
                PMFlatRow(
                  icon: Icons.work_outline,
                  label: 'Careers',
                  subtitle: 'Hiring and open for work',
                  onTap: () => _goThenReload(
                    CareerScreen(userId: user.id, user: user),
                  ),
                ),
              ],
            ),
          ),

          // ── Activity
          const SliverToBoxAdapter(
            child: PMSectionHeader(title: 'My activity'),
          ),
          SliverToBoxAdapter(
            child: PMFlatGroup(
              children: [
                PMFlatRow(
                  icon: Icons.folder_open_outlined,
                  label: 'My Applications',
                  trailing:
                      user.applicationsCount > 0 ? const PMStatusDot() : null,
                  onTap: () => _go(MyApplicationsScreen(userId: user.id)),
                ),
                PMFlatRow(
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
                PMFlatRow(
                  icon: Icons.favorite_border,
                  label: 'Favourites',
                  trailing: user.wishlistCount > 0
                      ? PMCountBadge(count: user.wishlistCount)
                      : null,
                  onTap: () => _go(WishlistScreen(userId: user.id)),
                ),
                PMFlatRow(
                  icon: Icons.receipt_long_outlined,
                  label: 'Order History',
                  trailing: user.orderCount > 0
                      ? PMCountBadge(count: user.orderCount)
                      : null,
                  onTap: () => _go(OrderHistoryScreen(userId: user.id)),
                ),
              ],
            ),
          ),

          // ── Preferences
          const SliverToBoxAdapter(
            child: PMSectionHeader(title: 'Preferences'),
          ),
          SliverToBoxAdapter(
            child: PMFlatGroup(
              children: [
                PMFlatRow(
                  icon: Icons.settings_outlined,
                  label: 'Settings',
                  onTap: () => _go(AccountSettingsScreen(user: user)),
                ),
                PMFlatRow(
                  icon: Icons.help_outline,
                  label: 'Help & support',
                  onTap: () => _comingSoon('Help & support'),
                ),
                PMFlatRow(
                  icon: Icons.lock_outline,
                  label: 'Privacy',
                  onTap: () => _comingSoon('Privacy'),
                ),
                PMFlatRow(
                  icon: Icons.logout,
                  label: 'Log out',
                  destructive: true,
                  onTap: _confirmLogout,
                ),
              ],
            ),
          ),

          SliverToBoxAdapter(
            child: SizedBox(
                height:
                    PMSpacing.xl + MediaQuery.paddingOf(context).bottom),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────
  // SKELETON — header, store card, then the three menu groups
  // ─────────────────────────────────────────────
  Widget _buildSkeleton() {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        children: [
          const SizedBox(height: PMSpacing.lg),
          _SkeletonBox(height: 56, margin: PMSpacing.md, radius: PMRadius.card),
          const SizedBox(height: PMSpacing.md),
          _SkeletonBox(
              height: 220, margin: PMSpacing.md, radius: PMRadius.card),
          const SizedBox(height: PMSpacing.lg),
          _SkeletonBox(
              height: 170, margin: PMSpacing.md, radius: PMRadius.card),
          const SizedBox(height: PMSpacing.lg),
          _SkeletonBox(
              height: 220, margin: PMSpacing.md, radius: PMRadius.card),
          const SizedBox(height: PMSpacing.lg),
          _SkeletonBox(
              height: 220, margin: PMSpacing.md, radius: PMRadius.card),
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
        _user = null;
        _store = null;
        _serviceCentres = const [];
        _loading = false;
        _error = null;
      });
    }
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
