// lib/widgets/store/store_message_sheet.dart
//
// "Message" action on the store page.
//
//   - In-app messaging is the default and always listed first.
//   - WhatsApp is offered second, only when the seller enabled it
//     ([whatsappNumber] is non-null).
//   - If WhatsApp is not available, the sheet is skipped and the in-app
//     path runs directly.
//
// The in-app path finds or creates the conversation with the store owner
// and opens the chat screen.

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../services/chat_service.dart';
import '../../view/chat/chat_screen.dart';

Future<void> showStoreMessageSheet(
  BuildContext context, {
  required String storeId,
  required String storeName,
  required bool isDark,
  String? storeLogoUrl,
  String? whatsappNumber,
}) async {
  // Captured before any await so they stay valid after the sheet closes.
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);

  Future<void> openInApp() => _openInApp(
        navigator,
        messenger,
        storeId: storeId,
        storeName: storeName,
        storeLogoUrl: storeLogoUrl,
      );

  if (whatsappNumber == null) {
    await openInApp();
    return;
  }

  final surface = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;

  final choice = await showModalBottomSheet<_MessageChoice>(
    context: context,
    backgroundColor: surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _MessageSheet(storeName: storeName, isDark: isDark),
  );

  switch (choice) {
    case _MessageChoice.inApp:
      await openInApp();
    case _MessageChoice.whatsapp:
      await _openWhatsApp(
        messenger,
        number: whatsappNumber,
        storeName: storeName,
      );
    case null:
      break;
  }
}

Future<void> _openInApp(
  NavigatorState navigator,
  ScaffoldMessengerState messenger, {
  required String storeId,
  required String storeName,
  String? storeLogoUrl,
}) async {
  try {
    final conversationId = await ChatService.instance.startWithStore(storeId);
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          conversationId: conversationId,
          title: storeName,
          avatarUrl: storeLogoUrl,
        ),
      ),
    );
  } on ChatException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

Future<void> _openWhatsApp(
  ScaffoldMessengerState messenger, {
  required String number,
  required String storeName,
}) async {
  final text = Uri.encodeComponent('Hi, I found $storeName on Pixel Mall!');
  final uri = Uri.parse('https://wa.me/${_waNumber(number)}?text=$text');
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not open WhatsApp.')),
    );
  }
}

/// wa.me needs the full international number, digits only.
///   +256 771 234567 -> 256771234567
///   0771234567      -> 256771234567 (Uganda default for local numbers)
String _waNumber(String raw) {
  final trimmed = raw.trim();
  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (trimmed.startsWith('+')) return digits;
  if (digits.startsWith('0')) return '256${digits.substring(1)}';
  return digits;
}

enum _MessageChoice { inApp, whatsapp }

class _MessageSheet extends StatelessWidget {
  const _MessageSheet({required this.storeName, required this.isDark});

  final String storeName;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark
                      ? PixelColors.darkBorder
                      : PixelColors.lightBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Message $storeName',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            _OptionRow(
              icon: Icons.mail_outline,
              color: PixelColors.orange,
              title: 'Message in app',
              subtitle: 'Reply inside Pixel Mall',
              isDark: isDark,
              onTap: () => Navigator.of(context).pop(_MessageChoice.inApp),
            ),
            const SizedBox(height: 8),
            _OptionRow(
              icon: Icons.chat_outlined,
              color: PixelColors.success,
              title: 'Chat on WhatsApp',
              subtitle: 'Opens WhatsApp',
              isDark: isDark,
              onTap: () => Navigator.of(context).pop(_MessageChoice.whatsapp),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.isDark,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: Icon(icon, size: 22, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: textSecond),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: textSecond),
          ],
        ),
      ),
    );
  }
}