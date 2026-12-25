// lib/utils/new_badge.dart
//
// How long a centre is called "New".

const int kNewForDays = 30;

bool isStillNew(DateTime? createdAt) =>
    createdAt != null &&
    DateTime.now().difference(createdAt).inDays < kNewForDays;
