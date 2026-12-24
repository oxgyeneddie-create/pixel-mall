// lib/view/profile/messages_screen.dart
//
// Real conversation list (replaces the hard-coded demo list).
// One RPC call per load; pull down to refresh. The list reloads when you
// come back from a chat so unread badges and previews stay accurate,
// without keeping a realtime connection open on this screen.

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../models/chat_models.dart';
import '../../services/chat_service.dart';
import '../../utils/pm_theme.dart';
import '../chat/chat_screen.dart';

class MessagesScreen extends StatefulWidget {
  /// Kept so existing call sites (`MessagesScreen(userId: user.id)`) still
  /// compile. Identity is resolved inside ChatService.
  final String userId;
  const MessagesScreen({super.key, required this.userId});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  List<ChatConversation> _chats = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final chats = await ChatService.instance.fetchConversations();
      if (!mounted) return;
      setState(() {
        _chats = chats;
        _loading = false;
        _error = null;
      });
    } on ChatException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  Future<void> _open(ChatConversation chat) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          conversationId: chat.id,
          title: chat.title,
          avatarUrl: chat.avatarUrl,
        ),
      ),
    );
    if (mounted) unawaited(_load(showSpinner: false));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios,
              size: 18, color: PMColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Messages',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: PMColors.textPrimary,
          ),
        ),
        centerTitle: false,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: PMColors.orange),
      );
    }
    if (_error != null) {
      return _Empty(
        icon: Icons.error_outline,
        title: _error!,
        actionLabel: 'Retry',
        onAction: _load,
      );
    }
    if (_chats.isEmpty) {
      return const _Empty(
        icon: Icons.chat_bubble_outline,
        title: 'No messages yet',
        subtitle: 'When someone messages you,\nit will appear here.',
      );
    }
    return RefreshIndicator(
      color: PMColors.orange,
      onRefresh: () => _load(showSpinner: false),
      child: ListView.separated(
        padding: const EdgeInsets.all(PMSpacing.md),
        itemCount: _chats.length,
        separatorBuilder: (_, __) => const SizedBox(height: PMSpacing.sm),
        itemBuilder: (_, i) => _ChatTile(
          chat: _chats[i],
          onTap: () => _open(_chats[i]),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: PMColors.textTertiary),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: PMColors.textSecondary,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: PMColors.textTertiary,
                ),
              ),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  backgroundColor: PMColors.orange,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({required this.chat, required this.onTap});

  final ChatConversation chat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final avatar = chat.avatarUrl;
    final initial = chat.title.isEmpty
        ? '?'
        : String.fromCharCode(chat.title.runes.first).toUpperCase();

    return Material(
      color: PMColors.cardLight,
      borderRadius: BorderRadius.circular(PMRadius.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(PMRadius.card),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(PMSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(PMRadius.card),
            boxShadow: PMShadows.card,
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: PMColors.orangeLight,
                  shape: BoxShape.circle,
                  image: avatar == null || avatar.isEmpty
                      ? null
                      : DecorationImage(
                          image: CachedNetworkImageProvider(avatar),
                          fit: BoxFit.cover,
                        ),
                ),
                child: avatar == null || avatar.isEmpty
                    ? Center(
                        child: Text(
                          initial,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: PMColors.orange,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      chat.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight:
                            chat.hasUnread ? FontWeight.w600 : FontWeight.w400,
                        color: PMColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      chat.lastMessage ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            chat.hasUnread ? FontWeight.w600 : FontWeight.w400,
                        color: chat.hasUnread
                            ? PMColors.textPrimary
                            : PMColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _listTime(chat.lastMessageAt),
                    style: const TextStyle(
                      fontSize: 11,
                      color: PMColors.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (chat.hasUnread)
                    Container(
                      constraints: const BoxConstraints(minWidth: 20),
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: PMColors.error,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        chat.unreadCount > 99 ? '99+' : '${chat.unreadCount}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  TIME (no intl dependency)
// ─────────────────────────────────────────

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _listTime(DateTime? t) {
  if (t == null) return '';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;

  if (diff <= 0) {
    final hour12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final minute = t.minute.toString().padLeft(2, '0');
    return '$hour12:$minute ${t.hour < 12 ? 'AM' : 'PM'}';
  }
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return _weekdays[t.weekday - 1];
  return '${t.day}/${t.month}/${t.year % 100}';
}
