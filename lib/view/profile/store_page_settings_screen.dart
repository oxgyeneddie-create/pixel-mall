// lib/view/profile/store_page_settings_screen.dart
//
// Seller-side settings for the public store page:
//   - WhatsApp on/off: when on (and a number is saved), buyers see a WhatsApp
//     option next to "Message in app".
//   - Social links: YouTube, TikTok, Instagram, Facebook, X, Website.
//
// Opened from the store dashboard. The WhatsApp NUMBER itself is still saved
// where it is today (create / edit store); this screen only controls whether
// it is offered to buyers.
//
// Link rules mirror the store page: https only, at most 200 characters, and
// the host must belong to the platform (a "YouTube" link has to be on
// youtube.com or youtu.be). The database enforces https and length as well.

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/store_page_service.dart';

class StorePageSettingsScreen extends StatefulWidget {
  const StorePageSettingsScreen({
    super.key,
    required this.storeId,
    required this.whatsapp,
  });

  final String storeId;

  /// The number currently saved on the store (may be null or empty).
  final String? whatsapp;

  @override
  State<StorePageSettingsScreen> createState() =>
      _StorePageSettingsScreenState();
}

typedef _Platform = ({
  String key,
  String label,
  String hint,
  List<String> hosts,
});

const List<_Platform> _platforms = [
  (
    key: 'youtube',
    label: 'YouTube',
    hint: 'https://youtube.com/@yourchannel',
    hosts: ['youtube.com', 'youtu.be'],
  ),
  (
    key: 'tiktok',
    label: 'TikTok',
    hint: 'https://tiktok.com/@yourname',
    hosts: ['tiktok.com'],
  ),
  (
    key: 'instagram',
    label: 'Instagram',
    hint: 'https://instagram.com/yourname',
    hosts: ['instagram.com'],
  ),
  (
    key: 'facebook',
    label: 'Facebook',
    hint: 'https://facebook.com/yourpage',
    hosts: ['facebook.com', 'fb.com', 'fb.watch'],
  ),
  (
    key: 'x',
    label: 'X',
    hint: 'https://x.com/yourname',
    hosts: ['x.com', 'twitter.com'],
  ),
  (
    key: 'website',
    label: 'Website',
    hint: 'https://yourshop.com',
    hosts: [], // any https site
  ),
];

class _StorePageSettingsScreenState extends State<StorePageSettingsScreen> {
  final Map<String, TextEditingController> _controllers = {
    for (final p in _platforms) p.key: TextEditingController(),
  };
  final Map<String, String?> _errors = {};

  bool _loading = true;
  bool _saving = false;
  bool _whatsappEnabled = false;
  String? _loadError;

  bool get _hasNumber => (widget.whatsapp?.trim().isNotEmpty ?? false);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final extras =
          await StorePageService.instance.fetchExtras(widget.storeId);
      if (!mounted) return;
      setState(() {
        _whatsappEnabled = extras.whatsappEnabled && _hasNumber;
        for (final p in _platforms) {
          _controllers[p.key]!.text = extras.socialLinks[p.key] ?? '';
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _loading = false;
      });
    }
  }

  // ── Validation ────────────────────────────────────────────────

  /// Turns what the seller typed into an https URL. Empty input stays empty.
  String _normalize(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return '';
    if (value.startsWith('http://')) {
      value = 'https://${value.substring(7)}';
    } else if (!value.startsWith('https://')) {
      value = 'https://$value';
    }
    return value;
  }

  String? _validate(_Platform platform, String url) {
    if (url.isEmpty) return null;
    if (url.length > 200) return 'Link is too long (200 characters max).';

    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) {
      return 'Enter a valid link.';
    }
    if (platform.hosts.isNotEmpty) {
      final host = uri.host.toLowerCase();
      final ok = platform.hosts.any((h) => host == h || host.endsWith('.$h'));
      if (!ok) return 'This must be a ${platform.label} link.';
    }
    return null;
  }

  // ── Save ──────────────────────────────────────────────────────

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();

    final links = <String, String>{};
    final errors = <String, String?>{};

    for (final p in _platforms) {
      final url = _normalize(_controllers[p.key]!.text);
      final error = _validate(p, url);
      if (error != null) {
        errors[p.key] = error;
      } else if (url.isNotEmpty) {
        links[p.key] = url;
        _controllers[p.key]!.text = url; // show the cleaned-up link
      }
    }

    if (errors.isNotEmpty) {
      setState(() {
        _errors
          ..clear()
          ..addAll(errors);
      });
      return;
    }

    setState(() {
      _errors.clear();
      _saving = true;
    });

    try {
      await StorePageService.instance.saveStorePageSettings(
        storeId: widget.storeId,
        whatsappEnabled: _whatsappEnabled && _hasNumber,
        socialLinks: links,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Saved.')));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background =
        isDark ? PixelColors.darkBackground : PixelColors.lightBackground;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: textPrimary),
        title: Text(
          'Store page settings',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
      ),
      body: _buildBody(isDark),
    );
  }

  Widget _buildBody(bool isDark) {
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: PixelColors.orange),
      );
    }
    if (_loadError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Couldn't load your settings.",
              style: TextStyle(fontSize: 14, color: textSecond),
            ),
            TextButton(
              onPressed: _load,
              style: TextButton.styleFrom(foregroundColor: PixelColors.orange),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          _SectionTitle('WhatsApp', isDark: isDark),
          _buildWhatsAppCard(isDark),
          const SizedBox(height: 24),
          _SectionTitle('Social links', isDark: isDark),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Shown as icons on your store page. Leave a field empty to hide it.',
              style: TextStyle(fontSize: 13, color: textSecond),
            ),
          ),
          for (final p in _platforms) _buildLinkField(p, isDark),
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: PixelColors.orange,
                foregroundColor: Colors.white,
                disabledBackgroundColor: PixelColors.orange.withOpacity(0.5),
                disabledForegroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Save',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWhatsAppCard(bool isDark) {
    final surface = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: SwitchListTile(
        value: _whatsappEnabled && _hasNumber,
        onChanged: _hasNumber
            ? (value) => setState(() => _whatsappEnabled = value)
            : null,
        activeTrackColor: PixelColors.orange,
        title: Text(
          'Let buyers chat on WhatsApp',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: textPrimary,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            _hasNumber
                ? 'Number: ${widget.whatsapp!.trim()}. Buyers always see '
                    '"Message in app" first.'
                : 'Add a WhatsApp number to your store first.',
            style: TextStyle(fontSize: 12.5, color: textSecond),
          ),
        ),
      ),
    );
  }

  Widget _buildLinkField(_Platform platform, bool isDark) {
    final border = isDark ? PixelColors.darkBorder : PixelColors.lightBorder;
    final surface = isDark ? PixelColors.darkSurface : PixelColors.lightSurface;
    final textPrimary =
        isDark ? PixelColors.darkTextPrimary : PixelColors.lightTextPrimary;
    final textSecond =
        isDark ? PixelColors.darkTextSecond : PixelColors.lightTextSecond;

    OutlineInputBorder outline(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color),
        );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _controllers[platform.key],
        keyboardType: TextInputType.url,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.next,
        maxLength: 200,
        style: TextStyle(fontSize: 14, color: textPrimary),
        onChanged: (_) {
          if (_errors[platform.key] != null) {
            setState(() => _errors[platform.key] = null);
          }
        },
        decoration: InputDecoration(
          labelText: platform.label,
          hintText: platform.hint,
          hintStyle: TextStyle(color: textSecond, fontSize: 13),
          labelStyle: TextStyle(color: textSecond),
          errorText: _errors[platform.key],
          counterText: '',
          filled: true,
          fillColor: surface,
          border: outline(border),
          enabledBorder: outline(border),
          focusedBorder: outline(PixelColors.orange),
          errorBorder: outline(PixelColors.error),
          focusedErrorBorder: outline(PixelColors.error),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {required this.isDark});

  final String text;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: isDark
              ? PixelColors.darkTextPrimary
              : PixelColors.lightTextPrimary,
        ),
      ),
    );
  }
}
