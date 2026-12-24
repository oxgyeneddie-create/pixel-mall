// lib/view/chat/chat_screen.dart
//
// One-to-one chat (text v1).
//
//   * Newest messages sit at the bottom; scroll up to load older ones.
//   * New messages arrive over a realtime channel that lives only while this
//     screen is open. On app resume the latest page is re-fetched, because
//     the socket may have dropped while backgrounded.
//   * Sending is optimistic. A failed message stays in the list with a retry
//     tap, it is never silently dropped.

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/chat_models.dart';
import '../../services/chat_service.dart';
import '../../utils/pm_theme.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.title,
    this.avatarUrl,
  });

  final String conversationId;
  final String title;
  final String? avatarUrl;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _input = TextEditingController();
  final List<ChatMessage> _messages = []; // oldest first

  RealtimeChannel? _channel;
  String? _me;
  bool _loading = true;
  bool _loadingOlder = false;
  bool _hasMore = true;
  String? _error;

  // ── Lifecycle ─────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    unawaited(_init());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_loading && _error == null) {
      unawaited(_syncLatest());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final channel = _channel;
    if (channel != null) unawaited(ChatService.instance.unsubscribe(channel));
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  // ── Loading ───────────────────────────────────────────────────

  Future<void> _init() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final me = await ChatService.instance.currentUserId();
      final page =
          await ChatService.instance.fetchMessages(widget.conversationId);
      if (!mounted) return;
      setState(() {
        _me = me;
        _messages
          ..clear()
          ..addAll(page);
        _hasMore = page.length == ChatService.pageSize;
        _loading = false;
      });
      _channel ??= ChatService.instance.subscribe(
        conversationId: widget.conversationId,
        onMessage: _onIncoming,
      );
      unawaited(ChatService.instance.markRead(widget.conversationId));
    } on ChatException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder || !_hasMore || _messages.isEmpty) return;
    final oldest = _messages.firstWhere(
      (m) => m.state == ChatSendState.sent,
      orElse: () => _messages.first,
    );
    setState(() => _loadingOlder = true);
    try {
      final page = await ChatService.instance
          .fetchMessages(widget.conversationId, before: oldest.createdAt);
      if (!mounted) return;
      final known = _messages.map((m) => m.id).toSet();
      setState(() {
        _messages.insertAll(0, page.where((m) => !known.contains(m.id)));
        _hasMore = page.length == ChatService.pageSize;
      });
    } on ChatException catch (e) {
      debugPrint('Chat: load older failed: ${e.message}');
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  /// Pulls anything missed while the app was in the background.
  Future<void> _syncLatest() async {
    try {
      final page =
          await ChatService.instance.fetchMessages(widget.conversationId);
      if (!mounted) return;
      final known = _messages.map((m) => m.id).toSet();
      final fresh = page.where((m) => !known.contains(m.id)).toList();
      if (fresh.isNotEmpty) setState(() => _messages.addAll(fresh));
      unawaited(ChatService.instance.markRead(widget.conversationId));
    } on ChatException catch (e) {
      debugPrint('Chat: resume sync failed: ${e.message}');
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    // The list is reversed, so "top" is the max scroll extent.
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 240) {
      unawaited(_loadOlder());
    }
  }

  void _onIncoming(ChatMessage message) {
    if (!mounted || _messages.any((m) => m.id == message.id)) return;
    setState(() => _messages.add(message));
    if (message.senderId != _me) {
      unawaited(ChatService.instance.markRead(widget.conversationId));
    }
  }

  // ── Sending ───────────────────────────────────────────────────

  Future<void> _send() async {
    final me = _me;
    final text = _input.text.trim();
    if (me == null || text.isEmpty) return;
    _input.clear();

    final local = ChatMessage.local(
      conversationId: widget.conversationId,
      senderId: me,
      body: text,
    );
    setState(() => _messages.add(local));
    _jumpToLatest();
    await _deliver(local);
  }

  Future<void> _deliver(ChatMessage local) async {
    try {
      final sent = await ChatService.instance.sendMessage(
        conversationId: widget.conversationId,
        body: local.body,
      );
      if (!mounted) return;
      setState(() {
        final at = _messages.indexWhere((m) => m.id == local.id);
        final alreadyThere = _messages.any((m) => m.id == sent.id);
        if (at == -1) return;
        if (alreadyThere) {
          _messages.removeAt(at); // realtime delivered it first
        } else {
          _messages[at] = sent;
        }
      });
    } on ChatException catch (e) {
      if (!mounted) return;
      setState(() {
        final at = _messages.indexWhere((m) => m.id == local.id);
        if (at != -1) {
          _messages[at] = _messages[at].copyWith(state: ChatSendState.failed);
        }
      });
      _toast(e.message);
    }
  }

  void _retry(ChatMessage failed) {
    final at = _messages.indexWhere((m) => m.id == failed.id);
    if (at == -1) return;
    setState(() {
      _messages[at] = failed.copyWith(state: ChatSendState.sending);
    });
    unawaited(_deliver(_messages[at]));
  }

  void _jumpToLatest() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PMColors.background,
      appBar: AppBar(
        backgroundColor: PMColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios,
              size: 18, color: PMColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            _Avatar(url: widget.avatarUrl, name: widget.title, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: PMColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(child: _buildMessages()),
          if (_error == null) _buildComposer(),
        ],
      ),
    );
  }

  Widget _buildMessages() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: PMColors.orange),
      );
    }
    if (_error != null) {
      return _CenteredMessage(
        icon: Icons.error_outline,
        text: _error!,
        actionLabel: 'Retry',
        onAction: _init,
      );
    }
    if (_messages.isEmpty) {
      return const _CenteredMessage(
        icon: Icons.chat_bubble_outline,
        text: 'No messages yet.\nSay hello.',
      );
    }

    final count = _messages.length;
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      itemCount: count + (_loadingOlder ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == count) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: PMColors.orange),
              ),
            ),
          );
        }
        final index = count - 1 - i; // reversed list
        final message = _messages[index];
        final previous = index > 0 ? _messages[index - 1] : null;
        final showDay = previous == null ||
            !_sameDay(previous.createdAt, message.createdAt);
        final mine = message.senderId == _me;
        final sameSenderAsPrevious = previous != null &&
            previous.senderId == message.senderId &&
            !showDay;

        return Column(
          children: [
            if (showDay) _DayLabel(date: message.createdAt),
            Padding(
              padding: EdgeInsets.only(top: sameSenderAsPrevious ? 2 : 8),
              child: _Bubble(
                message: message,
                mine: mine,
                onRetry: message.state == ChatSendState.failed
                    ? () => _retry(message)
                    : null,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildComposer() {
    return Container(
      color: PMColors.cardLight,
      padding: EdgeInsets.fromLTRB(
        12,
        8,
        8,
        8 + MediaQuery.of(context).padding.bottom,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: PMColors.background,
                borderRadius: BorderRadius.circular(22),
              ),
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 5,
                maxLength: ChatService.maxBodyLength,
                textCapitalization: TextCapitalization.sentences,
                style:
                    const TextStyle(fontSize: 15, color: PMColors.textPrimary),
                decoration: const InputDecoration(
                  hintText: 'Message',
                  hintStyle: TextStyle(color: PMColors.textTertiary),
                  border: InputBorder.none,
                  counterText: '',
                  contentPadding: EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _input,
            builder: (context, value, _) {
              final enabled = value.text.trim().isNotEmpty;
              return IconButton(
                tooltip: 'Send',
                onPressed: enabled ? _send : null,
                style: IconButton.styleFrom(
                  backgroundColor:
                      enabled ? PMColors.orange : PMColors.badgeGrey,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: PMColors.textTertiary,
                  disabledBackgroundColor: PMColors.badgeGrey,
                  fixedSize: const Size(42, 42),
                ),
                icon: const Icon(Icons.arrow_upward_rounded, size: 22),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
//  BUBBLE
// ─────────────────────────────────────────

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.onRetry,
  });

  final ChatMessage message;
  final bool mine;
  final VoidCallback? onRetry;

  /// Room kept at the end of the last line for the time stamp, so a short
  /// message keeps its time on the same line (WhatsApp style).
  static const double _timeReserve = 58;

  @override
  Widget build(BuildContext context) {
    final failed = message.state == ChatSendState.failed;
    final sending = message.state == ChatSendState.sending;
    final maxWidth = MediaQuery.of(context).size.width * 0.78;

    final textColor = mine ? Colors.white : PMColors.textPrimary;
    final metaColor = failed
        ? (mine ? Colors.white : PMColors.error)
        : (mine ? const Color(0xCCFFFFFF) : PMColors.textTertiary);

    final bodyStyle = TextStyle(fontSize: 15, height: 1.3, color: textColor);
    final metaStyle = TextStyle(fontSize: 11, color: metaColor);

    final Widget content;
    if (failed || sending) {
      // Rare state: status goes under the text.
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(message.body, style: bodyStyle),
          const SizedBox(height: 2),
          Text(failed ? 'Not sent. Tap to retry' : 'Sending...',
              style: metaStyle),
        ],
      );
    } else {
      // The invisible span reserves space for the time. If the last line is
      // already full it wraps and the time gets its own line.
      content = Stack(
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: message.body),
                const WidgetSpan(child: SizedBox(width: _timeReserve)),
              ],
            ),
            style: bodyStyle,
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Text(_clock(message.createdAt), style: metaStyle),
          ),
        ],
      );
    }

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 5),
      decoration: BoxDecoration(
        color: mine ? PMColors.orange : PMColors.cardLight,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(14),
          topRight: const Radius.circular(14),
          bottomLeft: Radius.circular(mine ? 14 : 4),
          bottomRight: Radius.circular(mine ? 4 : 14),
        ),
      ),
      child: content,
    );

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(onTap: onRetry, child: bubble),
    );
  }
}

class _DayLabel extends StatelessWidget {
  const _DayLabel({required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        _dayText(date),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: PMColors.textSecondary,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
//  SHARED PIECES
// ─────────────────────────────────────────

class _Avatar extends StatelessWidget {
  const _Avatar({required this.url, required this.name, required this.size});
  final String? url;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = name.isEmpty
        ? '?'
        : String.fromCharCode(name.runes.first).toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: PMColors.orangeLight,
        image: url == null || url!.isEmpty
            ? null
            : DecorationImage(
                image: CachedNetworkImageProvider(url!),
                fit: BoxFit.cover,
              ),
      ),
      child: url == null || url!.isEmpty
          ? Center(
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: size * 0.42,
                  fontWeight: FontWeight.w700,
                  color: PMColors.orange,
                ),
              ),
            )
          : null,
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String text;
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
            Icon(icon, size: 48, color: PMColors.textTertiary),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                height: 1.4,
                color: PMColors.textSecondary,
              ),
            ),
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

// ─────────────────────────────────────────
//  TIME HELPERS (no intl dependency)
// ─────────────────────────────────────────

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _clock(DateTime t) {
  final hour12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final minute = t.minute.toString().padLeft(2, '0');
  return '$hour12:$minute ${t.hour < 12 ? 'AM' : 'PM'}';
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _dayText(DateTime d) {
  final now = DateTime.now();
  if (_sameDay(d, now)) return 'Today';
  if (_sameDay(d, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  final year = d.year == now.year ? '' : ' ${d.year}';
  return '${d.day} ${_months[d.month - 1]}$year';
}
