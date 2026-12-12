// lib/widgets/service/directory_widgets.dart
//
// Pieces shared by the Rides and Education home screens: header with search,
// chip row, listing card and the centred message for empty / error states.
// The look follows the Stays screens (Walnut + oat, Inter) so the Talent
// banners open into one family.

import 'package:flutter/material.dart';

import '../../models/directory_models.dart';
import '../../utils/stay_theme.dart';
import '../../view/stays/stay_widgets.dart';

/// Back button, title, subtitle and a search field.
class DirectoryHeader extends StatelessWidget {
  const DirectoryHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.searchHint,
    required this.controller,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final String searchHint;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: IconButton(
            tooltip: 'Back',
            icon: Icon(Icons.arrow_back, color: p.text),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: p.h1.copyWith(fontSize: 30)),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: p.h2.copyWith(
                  color: p.muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                onChanged: onChanged,
                textInputAction: TextInputAction.search,
                style: p.body,
                decoration: InputDecoration(
                  hintText: searchHint,
                  hintStyle: p.body.copyWith(color: p.muted),
                  prefixIcon: Icon(Icons.search, color: p.muted),
                  filled: true,
                  fillColor: p.chip,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class DirectoryChip {
  const DirectoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
}

/// One row of pill chips that scrolls sideways.
class DirectoryChipRow extends StatelessWidget {
  const DirectoryChipRow({super.key, required this.chips});

  final List<DirectoryChip> chips;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final c = chips[i];
          final fg = c.selected ? p.onAccent : p.text;
          return Material(
            color: c.selected ? p.accent : p.chip,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: c.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (c.icon != null) ...[
                      Icon(c.icon, size: 18, color: fg),
                      const SizedBox(width: 6),
                    ],
                    Text(c.label, style: p.bodyBold.copyWith(color: fg)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A listing card: profile photo fading into frosted glass with the name and
/// place on it, then rating, who runs it and a few tags.
class DirectoryCard extends StatelessWidget {
  const DirectoryCard({
    super.key,
    required this.listing,
    required this.fallbackIcon,
    required this.tags,
    required this.onTap,
    this.statusLabel,
    this.statusGood = true,
  });

  final DirectoryListing listing;
  final IconData fallbackIcon;

  /// Short facts under the rating: vehicle and area, or the school levels.
  final List<String> tags;
  final VoidCallback onTap;

  /// Optional pill on the photo ("Available" / "Offline").
  final String? statusLabel;
  final bool statusGood;

  static const double _photoHeight = 168;
  static const int _tagsShown = 4;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rated = listing.rating > 0;
    final extra = tags.length - _tagsShown;

    final label = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            listing.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: Colors.white,
            ),
          ),
          if (listing.location.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                children: [
                  const Icon(Icons.place_outlined,
                      size: 15, color: Colors.white70),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      listing.location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    final hasPhoto = listing.photoUrl != null;
    final good = isDark ? const Color(0xFF8FD9A4) : const Color(0xFF1E5B2C);
    final goodBg = isDark ? const Color(0xFF173222) : const Color(0xFFDDF0DF);
    final quiet = isDark ? const Color(0xFFC9BDB1) : const Color(0xFF4A4036);
    final quietBg = isDark ? const Color(0xFF2E2622) : const Color(0xFFE6E0D7);

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Material(
        color: p.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: p.border),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: _photoHeight,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasPhoto)
                      StayFrostedPhoto(url: listing.photoUrl, child: label)
                    else
                      ColoredBox(
                        color: const Color(0xFF3B2A1E),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Center(
                              child: Icon(
                                fallbackIcon,
                                size: 40,
                                color: Colors.white30,
                              ),
                            ),
                            Align(
                              alignment: Alignment.bottomLeft,
                              child: label,
                            ),
                          ],
                        ),
                      ),
                    if (statusLabel != null)
                      Positioned(
                        top: 12,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: statusGood ? goodBg : quietBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: statusGood ? good : quiet,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                statusLabel!,
                                style: p.meta.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: statusGood ? good : quiet,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.star_rounded, size: 18, color: p.accent),
                        const SizedBox(width: 4),
                        Text(
                          rated ? listing.rating.toStringAsFixed(1) : 'New',
                          style: p.bodyBold.copyWith(fontSize: 14),
                        ),
                        if (listing.reviewCount > 0) ...[
                          const SizedBox(width: 6),
                          Text(
                            '${listing.reviewCount} '
                            '${listing.reviewCount == 1 ? 'review' : 'reviews'}',
                            style: p.meta,
                          ),
                        ],
                        const Spacer(),
                        Text(
                          listing.isIndividual ? 'Individual' : 'Organization',
                          style: p.meta,
                        ),
                      ],
                    ),
                    if (tags.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final t in tags.take(_tagsShown))
                            _Tag(label: t),
                          if (extra > 0) _Tag(label: '+$extra'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.border),
      ),
      child: Text(label, style: p.meta.copyWith(fontSize: 12, color: p.text)),
    );
  }
}

/// Centred text with an optional action, for empty and error states.
class DirectoryMessage extends StatelessWidget {
  const DirectoryMessage({
    super.key,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 48, 32, 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center, style: p.body),
          if (actionLabel != null) ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel!,
                style: p.bodyBold.copyWith(color: p.accent),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
