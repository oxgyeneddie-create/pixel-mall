// lib/view/talent/person_detail_screen.dart
//
// A person who is open to work: who they are, what they do, their skills,
// and a Message button that opens an in-app chat with them. The CV file is
// not shown here; the person shares it when they apply or reply.

import 'package:flutter/material.dart';

import '../../services/chat_service.dart';
import '../../services/talent_service.dart' show Json;
import '../../widgets/talent/talent_cards.dart';
import '../chat/chat_screen.dart';

class PersonDetailScreen extends StatefulWidget {
  const PersonDetailScreen({super.key, required this.profile});

  /// A row from `talent_profiles` with `person` and `category` embedded.
  final Json profile;

  @override
  State<PersonDetailScreen> createState() => _PersonDetailScreenState();
}

class _PersonDetailScreenState extends State<PersonDetailScreen> {
  bool _opening = false;

  Future<void> _message() async {
    final userId = widget.profile['user_id'] as String?;
    if (userId == null || _opening) return;

    // Captured before the await so they stay valid afterwards.
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    setState(() => _opening = true);
    try {
      final conversationId = await ChatService.instance.startWithUser(userId);
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => ChatScreen(
            conversationId: conversationId,
            title: personName(widget.profile),
            avatarUrl: personAvatar(widget.profile),
          ),
        ),
      );
    } on ChatException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final profile = widget.profile;
    final name = personName(profile);
    final profession = (profile['profession'] ?? '').toString();
    final category = (profile['category'] as Map<String, dynamic>?)?['name'];
    final meta = personMeta(profile);
    final summary = (profile['summary'] ?? '').toString().trim();
    final skills = [
      for (final s in (profile['skills'] as List? ?? const []))
        if (s.toString().trim().isNotEmpty) s.toString().trim(),
    ];

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Row(
            children: [
              TalentAvatar(profile: profile, size: 76),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      profession,
                      style: TextStyle(fontSize: 15, color: p.textPrimary),
                    ),
                    const SizedBox(height: 8),
                    const TalentOpenPill(),
                  ],
                ),
              ),
            ],
          ),
          if (meta.isNotEmpty || category != null) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (category != null) _Chip(label: category.toString()),
                if (meta.isNotEmpty) _Chip(label: meta, muted: true),
              ],
            ),
          ],
          if (summary.isNotEmpty) ...[
            const SizedBox(height: 24),
            _Heading('About'),
            const SizedBox(height: 8),
            Text(
              summary,
              style: TextStyle(
                fontSize: 15,
                height: 1.5,
                color: p.textPrimary,
              ),
            ),
          ],
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 24),
            _Heading('Skills'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final s in skills) _Chip(label: s)],
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: ElevatedButton.icon(
            onPressed: _opening ? null : _message,
            icon: _opening
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: p.onAccent,
                    ),
                  )
                : const Icon(Icons.chat_bubble_outline, size: 20),
            label: const Text('Message'),
            style: ElevatedButton.styleFrom(
              backgroundColor: p.accent,
              foregroundColor: p.onAccent,
              disabledBackgroundColor: p.accent.withValues(alpha: 0.55),
              disabledForegroundColor: p.onAccent,
              minimumSize: const Size.fromHeight(50),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(25),
              ),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return Text(
      text,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: p.textPrimary,
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, this.muted = false});

  final String label;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final color = muted ? p.textSecond : p.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
    );
  }
}
