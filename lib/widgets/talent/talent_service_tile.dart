import 'package:flutter/material.dart';

import '../../services/talent_service.dart';
import '../../view/talent/talent_navigation.dart';
import '../market/service_centre_card.dart';
import '../market/service_post_card.dart';

// ─────────────────────────────────────────
//  TALENT SERVICE TILE
//  Draws one service item from the Talent feed with the right card and
//  opens the right screen: a service centre opens its store page, a
//  posted service opens its detail screen. Both cards share one look.
// ─────────────────────────────────────────

class TalentServiceTile extends StatelessWidget {
  const TalentServiceTile({super.key, required this.item});

  final TalentItem item;

  @override
  Widget build(BuildContext context) {
    return switch (item.type) {
      TalentItemType.centre => ServiceCentreCard(
          centre: item.data,
          onTap: () => openServiceCentre(context, item.data),
        ),
      _ => ServicePostCard(
          service: item.data,
          onTap: () => openServiceDetail(context, item.data),
        ),
    };
  }
}
