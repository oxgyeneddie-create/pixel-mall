// lib/models/fnb_announcement.dart
//
// Maps public.store_announcements (sql/fnb_announcements.sql): the one short
// note a Food & Beverages centre shows at the top of its page.

/// Longest announcement, same as the check constraint.
const int kMaxAnnouncementLength = 160;

class FnbAnnouncement {
  const FnbAnnouncement({required this.message, this.expiresAt});

  final String message;

  /// Null = stays until the owner removes it.
  final DateTime? expiresAt;

  factory FnbAnnouncement.fromMap(Map<String, dynamic> m) {
    final raw = m['expires_at'] as String?;
    return FnbAnnouncement(
      message: (m['message'] as String?)?.trim() ?? '',
      expiresAt: raw == null ? null : DateTime.tryParse(raw)?.toLocal(),
    );
  }
}
