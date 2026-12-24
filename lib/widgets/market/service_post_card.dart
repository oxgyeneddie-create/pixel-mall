// lib/widgets/market/service_post_card.dart
//
// A posted service (a row in `services`, offered by a person) drawn
// with the shared ServiceCard, so it looks like a service centre card:
// the first photo is the cover, the provider's avatar is the DP and the
// provider's name sits under the title.

import 'package:flutter/material.dart';

import '../talent/talent_cards.dart' show compactAmount;
import 'service_card.dart';

class ServicePostCard extends StatelessWidget {
  const ServicePostCard({
    super.key,
    required this.service,
    required this.onTap,
  });

  final Map<String, dynamic> service;
  final VoidCallback onTap;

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

  String? get _cover {
    final raw = service['images'];
    if (raw is! List) return null;
    for (final e in raw) {
      if (e is String && e.isNotEmpty) return e;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final provider = service['provider'] as Map<String, dynamic>?;
    final providerName =
        (provider?['display_name'] ?? provider?['username'] ?? '').toString();
    final rating = (service['rating'] as num?)?.toDouble() ?? 0.0;
    final reviews = (service['review_count'] as num?)?.toInt() ?? 0;
    final location = service['is_remote'] == true
        ? 'Remote'
        : service['location']?.toString();

    return ServiceCard(
      title: (service['title'] ?? '').toString(),
      subtitle: providerName.isEmpty ? null : 'by $providerName',
      ratingText: reviews == 0
          ? 'No reviews yet'
          : '${rating.toStringAsFixed(1)} ($reviews)',
      location: location,
      priceText: _price,
      coverUrl: _cover,
      dpUrl: provider?['avatar_url'] as String?,
      onTap: onTap,
    );
  }
}
