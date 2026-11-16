import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_model.dart';
import '../models/store_model.dart';
import '../models/application_model.dart';

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  // ─────────────────────────────────────────────
  // LAZY CLIENT GETTER  ← the only change from the original
  //
  // WHY THIS MATTERS:
  //   final SupabaseClient _db = Supabase.instance.client;   ← OLD (field)
  //
  // A field initializer runs the moment the singleton is constructed,
  // i.e. the first time DatabaseService.instance is accessed — which
  // happens in ProfileView.initState(), which fires before main() has
  // awaited Supabase.initialize().  Result: "_isInitialized" crash.
  //
  //   SupabaseClient get _db => Supabase.instance.client;    ← NEW (getter)
  //
  // A getter is evaluated lazily — only when a method actually calls it.
  // By that point main() has already completed the await, so
  // Supabase.instance is fully initialized and the client is ready.
  // ─────────────────────────────────────────────
  SupabaseClient get _db => Supabase.instance.client;

  // ─────────────────────────────────────────────
  // AUTH
  // ─────────────────────────────────────────────
  String? get currentAuthId => _db.auth.currentUser?.id;
  bool get isSignedIn => _db.auth.currentUser != null;

  // ─────────────────────────────────────────────
  // USERS
  // ─────────────────────────────────────────────
  Future<UserModel?> fetchCurrentUser() async {
    final authId = currentAuthId;
    if (authId == null) return null;
    final response = await _db
        .from('users')
        .select('id, username, display_name, avatar_url, bio, location, phone, is_verified, created_at')
        .eq('auth_id', authId)
        .maybeSingle();
    if (response == null) return null;
    return UserModel.fromMap(response);
  }

  Future<UserModel?> fetchUserById(String userId) async {
    final response = await _db
        .from('users')
        .select('id, username, display_name, avatar_url, bio, location, phone, is_verified, created_at')
        .eq('id', userId)
        .maybeSingle();
    if (response == null) return null;
    return UserModel.fromMap(response);
  }

  Future<void> updateUserProfile({
    required String userId,
    String? displayName,
    String? username,
    String? bio,
    String? location,
    String? avatarUrl,
  }) async {
    final updates = <String, dynamic>{};
    if (displayName != null) updates['display_name'] = displayName;
    if (username != null) updates['username'] = username;
    if (bio != null) updates['bio'] = bio;
    if (location != null) updates['location'] = location;
    if (avatarUrl != null) updates['avatar_url'] = avatarUrl;
    if (updates.isEmpty) return;
    await _db.from('users').update(updates).eq('id', userId);
  }

  // ─────────────────────────────────────────────
  // STORES
  // ─────────────────────────────────────────────
 Future<StoreModel?> fetchStoreByOwnerId(String ownerId) async {
  final response = await _db
      .from('stores')
      .select(
        'id, owner_id, name, description, logo_url, cover_url, '
        'location, whatsapp, is_active, total_sales, rating, '
        'review_count, created_at, store_number, store_slug, '
        'city_code, category_id, follower_count, '
        'categories!category_id(name)',
      )
      .eq('owner_id', ownerId)
       .eq('store_type', 'product')
      .maybeSingle();

  if (response == null) return null;
  return StoreModel.fromMap(
    Map<String, dynamic>.from(response as Map),
  );
}

  Future<StoreModel?> createStore({
    required String ownerId,
    required String name,
    required String slug,
    String? description,
    String? location,
    String? phone,
  }) async {
    final response = await _db
        .from('stores')
        .insert({
          'owner_id': ownerId,
          'name': name,
          'slug': slug,
          'description': description,
          'location': location,
          'phone': phone,
        })
        .select()
        .single();
    return StoreModel.fromMap(response);
  }

  Future<void> updateStore({
    required String storeId,
    String? name,
    String? description,
    String? location,
    String? logoUrl,
    String? coverUrl,
    bool? isActive,
  }) async {
    final updates = <String, dynamic>{};
    if (name != null) updates['name'] = name;
    if (description != null) updates['description'] = description;
    if (location != null) updates['location'] = location;
    if (logoUrl != null) updates['logo_url'] = logoUrl;
    if (coverUrl != null) updates['cover_url'] = coverUrl;
    if (isActive != null) updates['is_active'] = isActive;
    if (updates.isEmpty) return;
    await _db.from('stores').update(updates).eq('id', storeId);
  }

  // ─────────────────────────────────────────────
  // PRODUCTS
  // ─────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchProductsByStore(
    String storeId, {
    bool activeOnly = false,
  }) async {
    if (activeOnly) {
      return await _db
          .from('products')
          .select('id, title, description, price, compare_price, images, stock, is_active, is_featured, view_count, order_count, rating, review_count, created_at')
          .eq('store_id', storeId)
          .eq('is_active', true)
          .order('created_at', ascending: false);
    }
    return await _db
        .from('products')
        .select('id, title, description, price, compare_price, images, stock, is_active, is_featured, view_count, order_count, rating, review_count, created_at')
        .eq('store_id', storeId)
        .order('created_at', ascending: false);
  }

  Future<int> fetchActiveProductCount(String storeId) async {
    final response = await _db
        .from('products')
        .select('id')
        .eq('store_id', storeId)
        .eq('is_active', true);
    return (response as List).length;
  }

  // ─────────────────────────────────────────────
  // ORDERS
  // ─────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchMyOrders(String userId) async {
    return await _db
        .from('orders')
        .select('id, quantity, unit_price, total_price, status, payment_status, payment_method, created_at, products(title, images), stores(name, logo_url)')
        .eq('buyer_id', userId)
        .order('created_at', ascending: false);
  }

  Future<List<Map<String, dynamic>>> fetchSellerOrders(String userId) async {
    return await _db
        .from('orders')
        .select('id, quantity, unit_price, total_price, status, payment_status, delivery_address, created_at, products(title, images)')
        .eq('seller_id', userId)
        .order('created_at', ascending: false);
  }

  Future<double> fetchStoreTotalRevenue(String storeId) async {
    final response = await _db
        .from('orders')
        .select('total_price')
        .eq('store_id', storeId)
        .eq('payment_status', 'paid');
    final list = response as List;
    if (list.isEmpty) return 0.0;
    double total = 0.0;
    for (final row in list) {
      total += (row['total_price'] as num).toDouble();
    }
    return total;
  }

  // ─────────────────────────────────────────────
  // APPLICATIONS
  // ─────────────────────────────────────────────
  Future<List<ApplicationModel>> fetchMyApplications(String userId) async {
    final response = await _db
        .from('applications')
        .select('id, status, cv_url, cover_letter, created_at, viewed_at, jobs(id, title, budget_min, budget_max, currency, location, users!poster_id(display_name, avatar_url))')
        .eq('applicant_id', userId)
        .order('created_at', ascending: false);
    return (response as List)
        .map((row) => ApplicationModel.fromSupabaseMap(row))
        .toList();
  }

  Future<void> applyToJob({
    required String jobId,
    required String applicantId,
    required String cvUrl,
    String? coverLetter,
    String? portfolioUrl,
  }) async {
    await _db.from('applications').insert({
      'job_id': jobId,
      'applicant_id': applicantId,
      'cv_url': cvUrl,
      'cover_letter': coverLetter,
      'portfolio_url': portfolioUrl,
    });
  }

  // ─────────────────────────────────────────────
  // CONVERSATIONS & MESSAGES
  // ─────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchConversations(String userId) async {
    return await _db
        .from('conversations')
        .select('id, last_message, last_message_at, participant_a, participant_b')
        .or('participant_a.eq.$userId,participant_b.eq.$userId')
        .order('last_message_at', ascending: false);
  }

  Future<List<Map<String, dynamic>>> fetchMessages(
      String conversationId) async {
    return await _db
        .from('messages')
        .select('id, body, image_url, is_read, created_at, sender_id')
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true);
  }

  Future<void> sendMessage({
    required String conversationId,
    required String senderId,
    required String body,
    String? imageUrl,
  }) async {
    await _db.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': senderId,
      'body': body,
      'image_url': imageUrl,
    });
    await _db.from('conversations').update({
      'last_message': body,
      'last_message_at': DateTime.now().toIso8601String(),
    }).eq('id', conversationId);
  }

  Future<int> fetchUnreadMessageCount(String userId) async {
    final convos = await _db
        .from('conversations')
        .select('id')
        .or('participant_a.eq.$userId,participant_b.eq.$userId');
    if ((convos as List).isEmpty) return 0;
    final convoIds = convos.map((c) => c['id'] as String).toList();
    final unread = await _db
        .from('messages')
        .select('id')
        .inFilter('conversation_id', convoIds)
        .neq('sender_id', userId)
        .eq('is_read', false);
    return (unread as List).length;
  }

  Future<void> markConversationRead({
    required String conversationId,
    required String userId,
  }) async {
    await _db
        .from('messages')
        .update({'is_read': true})
        .eq('conversation_id', conversationId)
        .neq('sender_id', userId);
  }

  // ─────────────────────────────────────────────
  // NOTIFICATIONS
  // ─────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchNotifications(
      String userId) async {
    return await _db
        .from('notifications')
        .select('id, type, title, body, data, is_read, created_at')
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(50);
  }

  Future<int> fetchUnreadNotificationCount(String userId) async {
    final response = await _db
        .from('notifications')
        .select('id')
        .eq('user_id', userId)
        .eq('is_read', false);
    return (response as List).length;
  }

  Future<void> markNotificationRead(String notificationId) async {
    await _db
        .from('notifications')
        .update({'is_read': true})
        .eq('id', notificationId);
  }

  // ─────────────────────────────────────────────
  // JOBS
  // ─────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchMyPostedJobs(
      String userId) async {
    return await _db
        .from('jobs')
        .select('id, title, description, location, job_type, budget_min, budget_max, currency, status, application_count, view_count, deadline, created_at')
        .eq('poster_id', userId)
        .order('created_at', ascending: false);
  }

  Future<List<Map<String, dynamic>>> fetchOpenJobs({
    String? categoryId,
    String? location,
    int limit = 20,
    int offset = 0,
  }) async {
    if (categoryId != null && location != null) {
      return await _db
          .from('jobs')
          .select('id, title, description, location, job_type, budget_min, budget_max, currency, application_count, deadline, created_at')
          .eq('status', 'open')
          .eq('category_id', categoryId)
          .eq('location', location)
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);
    } else if (categoryId != null) {
      return await _db
          .from('jobs')
          .select('id, title, description, location, job_type, budget_min, budget_max, currency, application_count, deadline, created_at')
          .eq('status', 'open')
          .eq('category_id', categoryId)
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);
    } else if (location != null) {
      return await _db
          .from('jobs')
          .select('id, title, description, location, job_type, budget_min, budget_max, currency, application_count, deadline, created_at')
          .eq('status', 'open')
          .eq('location', location)
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);
    }
    return await _db
        .from('jobs')
        .select('id, title, description, location, job_type, budget_min, budget_max, currency, application_count, deadline, created_at')
        .eq('status', 'open')
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
  }

  // ─────────────────────────────────────────────
  // SERVICES
  // ─────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchMyServices(
      String userId) async {
    return await _db
        .from('services')
        .select('id, title, description, price, price_type, currency, location, is_remote, images, tags, is_active, view_count, inquiry_count, rating, review_count, created_at')
        .eq('provider_id', userId)
        .order('created_at', ascending: false);
  }

  // ─────────────────────────────────────────────
  // REVIEWS
  // ─────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> fetchStoreReviews(
      String storeId) async {
    return await _db
        .from('reviews')
        .select('id, rating, body, images, is_verified, created_at, reviewer_id')
        .eq('store_id', storeId)
        .order('created_at', ascending: false);
  }

  // ─────────────────────────────────────────────
  // REALTIME
  // ─────────────────────────────────────────────
  RealtimeChannel subscribeToMessages({
    required String conversationId,
    required void Function(Map<String, dynamic> message) onMessage,
  }) {
    return _db
        .channel('messages:$conversationId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (payload) => onMessage(payload.newRecord),
        )
        .subscribe();
  }

  RealtimeChannel subscribeToNotifications({
    required String userId,
    required void Function(Map<String, dynamic> notification) onNotification,
  }) {
    return _db
        .channel('notifications:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) => onNotification(payload.newRecord),
        )
        .subscribe();
  }
}