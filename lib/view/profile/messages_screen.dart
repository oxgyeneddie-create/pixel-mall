import 'package:flutter/material.dart';
import '../../utils/pm_theme.dart';

class MessagesScreen extends StatefulWidget {
  final String userId;
  const MessagesScreen({super.key, required this.userId});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  // TODO: fetch real conversations from DB
  final List<Map<String, dynamic>> _chats = [
    {
      'name': 'Kampala Crafts Store',
      'lastMessage': 'Is the item still available?',
      'time': '2m ago',
      'unread': 2,
      'initial': 'K',
    },
    {
      'name': 'Nakato Sarah',
      'lastMessage': 'Thank you for your order!',
      'time': '1h ago',
      'unread': 0,
      'initial': 'N',
    },
    {
      'name': 'Pixel Agency UG',
      'lastMessage': 'We reviewed your application.',
      'time': '3h ago',
      'unread': 1,
      'initial': 'P',
    },
  ];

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
      body: _chats.isEmpty
          ? _buildEmpty()
          : ListView.separated(
              padding: const EdgeInsets.all(PMSpacing.md),
              itemCount: _chats.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: PMSpacing.sm),
              itemBuilder: (_, i) => _ChatTile(chat: _chats[i]),
            ),
    );
  }

  Widget _buildEmpty() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.chat_bubble_outline,
              size: 52, color: PMColors.textTertiary),
          SizedBox(height: 16),
          Text(
            'No messages yet',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: PMColors.textSecondary,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'When someone messages you,\nit will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: PMColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  final Map<String, dynamic> chat;
  const _ChatTile({required this.chat});

  @override
  Widget build(BuildContext context) {
    final bool hasUnread = chat['unread'] > 0;

    return Container(
      padding: const EdgeInsets.all(PMSpacing.md),
      decoration: BoxDecoration(
        color: PMColors.cardLight,
        borderRadius: BorderRadius.circular(PMRadius.card),
        boxShadow: PMShadows.card,
      ),
      child: Row(
        children: [
          // Avatar
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: PMColors.orangeLight,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                chat['initial'],
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: PMColors.orange,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Name + message
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  chat['name'],
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: hasUnread
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: PMColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  chat['lastMessage'],
                  style: const TextStyle(
                    fontSize: 13,
                    color: PMColors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Time + unread badge
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                chat['time'],
                style: const TextStyle(
                  fontSize: 11,
                  color: PMColors.textTertiary,
                ),
              ),
              const SizedBox(height: 6),
              if (hasUnread)
                Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(
                    color: PMColors.error,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      '${chat['unread']}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}