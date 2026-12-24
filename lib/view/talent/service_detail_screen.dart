import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/talent_service.dart';
import '../../widgets/talent/talent_cards.dart';

// ─────────────────────────────────────────
//  SERVICE DETAIL
//  The feed query already carries everything this screen shows
//  (description, photos, rating), so it opens with no extra request.
// ─────────────────────────────────────────

class ServiceDetailScreen extends StatelessWidget {
  const ServiceDetailScreen({super.key, required this.service});

  final Json service;

  String get _price {
    final price = service['price'];
    if (price is! num) return 'Negotiable';
    final currency = service['currency'] ?? 'UGX';
    final suffix = switch (service['price_type']) {
      'hourly' => '/hr',
      'daily' => '/day',
      _ => '',
    };
    return 'From $currency ${compactAmount(price)}$suffix';
  }

  List<String> get _images {
    final raw = service['images'];
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if (e is String && e.isNotEmpty) e,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final provider = service['provider'] as Map<String, dynamic>?;
    final providerName =
        (provider?['display_name'] ?? provider?['username'] ?? 'Unknown')
            .toString();
    final avatar = provider?['avatar_url'] as String?;
    final category = (service['category'] as Map<String, dynamic>?)?['name'];
    final rating = (service['rating'] as num?)?.toDouble() ?? 0.0;
    final reviewCount = (service['review_count'] as num?)?.toInt() ?? 0;
    final isRemote = service['is_remote'] == true;
    final location = isRemote
        ? 'Remote'
        : (service['location']?.toString() ?? 'Location not set');
    final description = (service['description'] ?? '').toString().trim();
    final images = _images;

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        title: const Text(
          'Service details',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (images.isNotEmpty) ...[
            _Gallery(images: images, palette: p),
            const SizedBox(height: 16),
          ],
          Text(
            (service['title'] ?? '').toString(),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _price,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: PixelColors.orange,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              ...List.generate(5, (i) {
                return Icon(
                  i < rating.floor()
                      ? Icons.star
                      : (i < rating ? Icons.star_half : Icons.star_border),
                  size: 18,
                  color: PixelColors.orange,
                );
              }),
              const SizedBox(width: 8),
              Text(
                reviewCount > 0
                    ? '${rating.toStringAsFixed(1)} ($reviewCount)'
                    : 'No reviews yet',
                style: TextStyle(fontSize: 13, color: p.textSecond),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: p.border,
                  backgroundImage: (avatar != null && avatar.isNotEmpty)
                      ? NetworkImage(avatar)
                      : null,
                  child: (avatar != null && avatar.isNotEmpty)
                      ? null
                      : Icon(Icons.person, color: p.textSecond),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        providerName,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                      ),
                      Text(
                        [
                          if (category != null) category.toString(),
                          location,
                        ].join(' · '),
                        style: TextStyle(fontSize: 12, color: p.textSecond),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'About this service',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description.isEmpty ? 'No description provided.' : description,
            style: TextStyle(
              fontSize: 15,
              height: 1.5,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Posted ${timeAgo(service['created_at'])}',
            style: TextStyle(fontSize: 12, color: p.textSecond),
          ),
        ],
      ),
    );
  }
}

class _Gallery extends StatefulWidget {
  const _Gallery({required this.images, required this.palette});

  final List<String> images;
  final TalentPalette palette;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 240,
        child: Stack(
          children: [
            PageView.builder(
              itemCount: widget.images.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) => CachedNetworkImage(
                imageUrl: widget.images[i],
                fit: BoxFit.cover,
                width: double.infinity,
                placeholder: (_, __) =>
                    ColoredBox(color: widget.palette.border),
                errorWidget: (_, __, ___) => ColoredBox(
                  color: widget.palette.border,
                  child: Icon(
                    Icons.image_not_supported_outlined,
                    color: widget.palette.textSecond,
                  ),
                ),
              ),
            ),
            if (widget.images.length > 1)
              Positioned(
                right: 10,
                bottom: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_page + 1}/${widget.images.length}',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
