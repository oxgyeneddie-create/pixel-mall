import 'package:flutter/material.dart';

import '../../services/talent_service.dart';
import 'job_detail_screen.dart';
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

void openServiceDetail(BuildContext context, Json service) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ServiceDetailScreen(service: service)),
  );
}
