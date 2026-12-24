// lib/widgets/store/fnb_announcement_sheet.dart
//
// Where the owner of a Food & Beverages centre writes the announcement that
// shows at the top of their page. One announcement at a time: posting a new
// one replaces the old. It can stay until removed or expire on its own.
//
// Resolves to true when something was posted or removed, so the caller can
// refresh the banner.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/fnb_announcement.dart';
import '../../services/fnb_announcement_service.dart';

Future<bool?> showFnbAnnouncementSheet(
  BuildContext context, {
  required String storeId,
  required FnbAnnouncement? current,
  required bool isDark,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor:
        isDark ? PixelColors.darkSurface : PixelColors.lightBackground,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _AnnouncementSheet(
      storeId: storeId,
      current: current,
      isDark: isDark,
    ),
  );
}

/// How long an announcement stays up. null days = until the owner removes it.
class _Length {
  const _Length(this.label, this.days);
  final String label;
  final int? days;
}

const List<_Length> _lengths = [
  _Length('Until I remove it', null),
  _Length('1 day', 1),
  _Length('3 days', 3),
  _Length('7 days', 7),
  _Length('30 days', 30),
];

class _AnnouncementSheet extends StatefulWidget {
  const _AnnouncementSheet({
    required this.storeId,
    required this.current,
    required this.isDark,
  });

  final String storeId;
  final FnbAnnouncement? current;
  final bool isDark;

  @override
  State<_AnnouncementSheet> createState() => _AnnouncementSheetState();
}

class _AnnouncementSheetState extends State<_AnnouncementSheet> {
  late final TextEditingController _message =
      TextEditingController(text: widget.current?.message ?? '');
  _Length _length = _lengths.first;
  bool _busy = false;

  bool get isDark => widget.isDark;
  bool get _canPost => _message.text.trim().isNotEmpty && !_busy;

  @override
  void initState() {
    super.initState();
    _message.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String failure) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await action();
      navigator.pop(true);
    } on AnnouncementException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e, st) {
      debugPrint('FnbAnnouncementSheet: $failure: $e\n$st');
      if (!mounted) return;
      setState(() => _busy = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failure)));
    }
  }

  Future<void> _post() => _run(
        () => FnbAnnouncementService.instance
            .post(widget.storeId, _message.text, days: _length.days),
        "Couldn't post your announcement.",
      );

  Future<void> _remove() => _run(
        () => FnbAnnouncementService.instance.clear(widget.storeId),
        "Couldn't remove your announcement.",
      );

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Announcement',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Shown at the top of your page. Posting a new one replaces it.',
              style: TextStyle(fontSize: 13, color: textSecond),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _message,
              maxLines: 3,
              minLines: 2,
              maxLength: kMaxAnnouncementLength,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(fontSize: 15, color: textPrimary),
              decoration: InputDecoration(
                hintText: 'e.g. New lunch menu from Monday',
                hintStyle: TextStyle(color: textSecond),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: PixelColors.primary),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Show it for',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in _lengths)
                  _Chip(
                    label: option.label,
                    selected: option == _length,
                    isDark: isDark,
                    onTap: () => setState(() => _length = option),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _canPost ? _post : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: PixelColors.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: border,
                  disabledForegroundColor: textSecond,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        widget.current == null ? 'Post announcement' : 'Update',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
            if (widget.current != null)
              Center(
                child: TextButton(
                  onPressed: _busy ? null : _remove,
                  child: const Text(
                    'Remove announcement',
                    style: TextStyle(color: PixelColors.error),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final text =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? PixelColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? PixelColors.primary : border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: selected ? Colors.white : text,
            ),
          ),
        ),
      ),
    );
  }
}
