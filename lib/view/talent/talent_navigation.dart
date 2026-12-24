import 'package:flutter/material.dart';

import '../../services/talent_service.dart';
import '../store_public_page.dart';
import 'job_detail_screen.dart';
import 'person_detail_screen.dart';
import 'service_detail_screen.dart';

// ─────────────────────────────────────────
//  TALENT NAVIGATION
//  One place for "open this card", used by the Talent tab and the list
//  screen so both behave the same.
// ─────────────────────────────────────────

void openJobDetail(BuildContext context, Json job) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => JobDetailScreen(job: job)),
  );
}

/// A service is a service centre, so it opens the store page, the same
/// destination as the Market tab's service cards.
void openServiceCentre(BuildContext context, Json centre) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => StorePublicPage(storeId: centre['id'] as String),
    ),
  );
}

/// A posted service opens its own detail screen.
void openServiceDetail(BuildContext context, Json service) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ServiceDetailScreen(service: service),
    ),
  );
}

/// A person who is open to work opens their profile.
void openPersonDetail(BuildContext context, Json profile) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
        builder: (_) => PersonDetailScreen(profile: profile)),
  );
}
