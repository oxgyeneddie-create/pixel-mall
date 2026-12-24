// lib/models/chat_models.dart
//
// Chat v1 (text only). Backed by conversations / messages and the
// my_conversations() RPC.

class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.otherUserId,
    required this.title,
    required this.unreadCount,
    this.avatarUrl,
    this.lastMessage,
    this.lastMessageAt,
  });

  final String id;
  final String otherUserId;
  final String title;
  final String? avatarUrl;
  final String? lastMessage;
  final DateTime? lastMessageAt;
  final int unreadCount;

  bool get hasUnread => unreadCount > 0;

  /// Parses one row of my_conversations().
  factory ChatConversation.fromMap(Map<String, dynamic> map) {
    final at = map['last_message_at'] as String?;
    return ChatConversation(
      id: map['conversation_id'] as String,
      otherUserId: map['other_user_id'] as String,
      title: (map['title'] as String?) ?? 'Pixel Mall user',
      avatarUrl: map['avatar_url'] as String?,
      lastMessage: map['last_message'] as String?,
      lastMessageAt: at == null ? null : DateTime.parse(at).toLocal(),
      unreadCount: (map['unread_count'] as num?)?.toInt() ?? 0,
    );
  }
}

enum ChatSendState { sent, sending, failed }

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.state = ChatSendState.sent,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String body;
  final DateTime createdAt;
  final ChatSendState state;

  /// A message that exists only on this device until the insert returns.
  factory ChatMessage.local({
    required String conversationId,
    required String senderId,
    required String body,
  }) {
    final now = DateTime.now();
    return ChatMessage(
      id: 'local-${now.microsecondsSinceEpoch}',
      conversationId: conversationId,
      senderId: senderId,
      body: body,
      createdAt: now,
      state: ChatSendState.sending,
    );
  }

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: map['id'] as String,
      conversationId: map['conversation_id'] as String,
      senderId: map['sender_id'] as String,
      body: (map['body'] as String?) ?? '',
      createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
    );
  }

  ChatMessage copyWith({ChatSendState? state}) {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      body: body,
      createdAt: createdAt,
      state: state ?? this.state,
    );
  }
}
