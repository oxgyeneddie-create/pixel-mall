// lib/services/chat_service.dart
//
// Data access for in-app chat (text v1).
//
// Identity: conversations / messages reference public.users.id, which is NOT
// the auth uid (users.auth_id holds that). The id is resolved once and cached.
//
// Everything that needs to bypass RLS (finding or creating a conversation,
// the list with unread counts, marking read) is a SECURITY DEFINER RPC from
// sql/003_chat_and_follow.sql. The tables have no UPDATE policy.
//
// Cost: one RPC for the list, 50 messages per page, and a realtime channel
// that only exists while a chat screen is open.

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat_models.dart';

class ChatException implements Exception {
  const ChatException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ChatService {
  ChatService._();
  static final ChatService instance = ChatService._();

  static const int pageSize = 50;
  static const int maxBodyLength = 2000;

  SupabaseClient get _db => Supabase.instance.client;

  String? _cachedAuthId;
  String? _cachedUserId;

  bool get isSignedIn => _db.auth.currentUser != null;

  // ── Identity ──────────────────────────────────────────────────

  Future<String> currentUserId() async {
    final authId = _db.auth.currentUser?.id;
    if (authId == null) {
      _cachedAuthId = null;
      _cachedUserId = null;
      throw const ChatException('Sign in to use messages.');
    }
    if (_cachedAuthId == authId && _cachedUserId != null) {
      return _cachedUserId!;
    }
    try {
      final row = await _db
          .from('users')
          .select('id')
          .eq('auth_id', authId)
          .maybeSingle();
      final id = row?['id'] as String?;
      if (id == null) {
        throw const ChatException('Could not find your account.');
      }
      _cachedAuthId = authId;
      _cachedUserId = id;
      return id;
    } on PostgrestException catch (e, st) {
      debugPrint('ChatService.currentUserId failed: ${e.message}\n$st');
      throw const ChatException('Could not load your account. Try again.');
    }
  }

  // ── Starting a conversation ───────────────────────────────────

  /// Finds or creates the conversation with a store's owner.
  Future<String> startWithStore(String storeId) =>
      _startRpc('start_store_conversation', {'p_store_id': storeId});

  /// Finds or creates the conversation with another user.
  Future<String> startWithUser(String userId) =>
      _startRpc('start_conversation', {'p_other_user_id': userId});

  Future<String> _startRpc(String fn, Map<String, dynamic> params) async {
    try {
      final id = await _db.rpc(fn, params: params);
      return id as String;
    } on PostgrestException catch (e, st) {
      debugPrint('ChatService.$fn failed: ${e.message}\n$st');
      throw ChatException(_translate(e, 'Could not open the chat.'));
    }
  }

  // ── List ──────────────────────────────────────────────────────

  Future<List<ChatConversation>> fetchConversations() async {
    if (!isSignedIn) throw const ChatException('Sign in to use messages.');
    try {
      final rows = await _db.rpc('my_conversations');
      return (rows as List)
          .cast<Map<String, dynamic>>()
          .map(ChatConversation.fromMap)
          .toList();
    } on PostgrestException catch (e, st) {
      debugPrint('ChatService.fetchConversations failed: ${e.message}\n$st');
      throw ChatException(_translate(e, 'Could not load your messages.'));
    }
  }

  // ── Messages ──────────────────────────────────────────────────

  /// Newest [pageSize] messages (older than [before] when paging back),
  /// returned oldest-first so they can be appended to a list directly.
  Future<List<ChatMessage>> fetchMessages(
    String conversationId, {
    DateTime? before,
  }) async {
    try {
      var query = _db
          .from('messages')
          .select('id, conversation_id, sender_id, body, created_at')
          .eq('conversation_id', conversationId);
      if (before != null) {
        query = query.lt('created_at', before.toUtc().toIso8601String());
      }
      final rows =
          await query.order('created_at', ascending: false).limit(pageSize);
      return (rows as List)
          .cast<Map<String, dynamic>>()
          .map(ChatMessage.fromMap)
          .toList()
          .reversed
          .toList();
    } on PostgrestException catch (e, st) {
      debugPrint('ChatService.fetchMessages failed: ${e.message}\n$st');
      throw ChatException(_translate(e, 'Could not load messages.'));
    }
  }

  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String body,
  }) async {
    final text = body.trim();
    if (text.isEmpty) throw const ChatException('Type a message first.');
    if (text.length > maxBodyLength) {
      throw const ChatException('That message is too long.');
    }
    final senderId = await currentUserId();
    try {
      final row = await _db
          .from('messages')
          .insert({
            'conversation_id': conversationId,
            'sender_id': senderId,
            'body': text,
          })
          .select('id, conversation_id, sender_id, body, created_at')
          .single();
      return ChatMessage.fromMap(row);
    } on PostgrestException catch (e, st) {
      debugPrint('ChatService.sendMessage failed: ${e.message}\n$st');
      throw ChatException(_translate(e, 'Message not sent. Tap to retry.'));
    } catch (e, st) {
      debugPrint('ChatService.sendMessage failed: $e\n$st');
      throw const ChatException('Message not sent. Tap to retry.');
    }
  }

  /// Best effort: a failed read receipt must never block the chat.
  Future<void> markRead(String conversationId) async {
    try {
      await _db.rpc('mark_conversation_read',
          params: {'p_conversation_id': conversationId});
    } catch (e, st) {
      debugPrint('ChatService.markRead failed: $e\n$st');
    }
  }

  // ── Realtime ──────────────────────────────────────────────────

  RealtimeChannel subscribe({
    required String conversationId,
    required void Function(ChatMessage message) onMessage,
  }) {
    return _db
        .channel('chat:$conversationId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (payload) {
            try {
              onMessage(ChatMessage.fromMap(payload.newRecord));
            } catch (e, st) {
              debugPrint('ChatService realtime parse failed: $e\n$st');
            }
          },
        )
        .subscribe();
  }

  Future<void> unsubscribe(RealtimeChannel channel) async {
    try {
      await _db.removeChannel(channel);
    } catch (e, st) {
      debugPrint('ChatService.unsubscribe failed: $e\n$st');
    }
  }

  // ── Errors ────────────────────────────────────────────────────

  String _translate(PostgrestException e, String fallback) {
    final msg = e.message.toLowerCase();
    if (msg.contains('not authenticated') || e.code == '401') {
      return 'Sign in to use messages.';
    }
    if (msg.contains('your own store')) {
      return "This is your own store, so there's no one to message.";
    }
    if (msg.contains('yourself')) {
      return "You can't message yourself.";
    }
    if (msg.contains('store not found') || msg.contains('user not found')) {
      return 'That account is no longer available.';
    }
    if (msg.contains('function') && msg.contains('does not exist')) {
      return 'Chat is not set up yet. Run the chat SQL migration.';
    }
    return fallback;
  }
}
