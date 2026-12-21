// lib/utils/service_layout.dart
//
// Decides how a service centre page is laid out, from the NAME of the
// service category the centre picked when it was opened.
//
// Matching is by category name (case-insensitive, same approach as
// category_fields.dart) because names are stable while ids are not.
//
// Families (one page widget, five specs):
//   hospitality  Food & Beverages, Real Estate & Accommodation
//                (hotels, restaurants, lodges share one style)
//   education    Education
//   health       Health / hospitals / clinics
//                (no such category in the current list of 10; wired for when
//                 it is added)
//   mobile       Transport & Delivery (comes to the customer)
//   workshop     Workshops (carpenters, mechanics, makers): profile photo
//                only, no cover, and the one family that lists products
//   general      everything else: Finance, Technology, Art & Craft,
//                Agriculture, Entertainment
//
// To change a family's page, edit its spec below. Nothing else moves.

enum ServiceLayout {
  hospitality,
  education,
  health,
  mobile,
  workshop,
  general,
}

/// The blocks a service centre page can show, in the order a spec lists them.
/// `products` is used by the workshop spec alone: a workshop sells what it
/// makes, and those products also reach Market. Every other service kind
/// still shows no products.
enum ServiceSection { menu, about, products, hours, location, reviews }

class ServiceLayoutSpec {
  const ServiceLayoutSpec({
    required this.layout,
    required this.coverHeight,
    required this.sections,
    required this.actionLabel,
    this.actionsFirst = false,
    this.showMap = true,
    this.locationTitle = 'Location',
    this.fadeCover = false,
    this.takesOrders = false,
    this.quietLocation = false,
    this.hoursUnderAction = false,
  });

  final ServiceLayout layout;

  /// Height of the cover photo above the logo.
  final double coverHeight;

  /// Blocks under the header, top to bottom.
  final List<ServiceSection> sections;

  /// Label of the main contact button (opens the message sheet).
  final String actionLabel;

  /// True puts the contact buttons right under the header and drops the
  /// pinned bottom bar. Used where contacting the provider is the point of
  /// the page.
  final bool actionsFirst;

  /// False shows the city as text instead of a map pin.
  final bool showMap;

  final String locationTitle;

  /// True blurs the bottom of the cover into the page background instead of
  /// ending it with a hard edge.
  final bool fadeCover;

  /// True for pages that take orders in the app (Food & Beverages). Their
  /// order button is a small pill that appears once something is picked, in
  /// place of the pinned contact bar.
  final bool takesOrders;

  /// True shows a single "Go to store" row; the map opens only when tapped.
  final bool quietLocation;

  /// True puts the open/closed line under the contact button instead of in a
  /// block of its own (Education).
  final bool hoursUnderAction;

  static const _hospitality = ServiceLayoutSpec(
    layout: ServiceLayout.hospitality,
    coverHeight: 260,
    actionLabel: 'Enquire',
    sections: [
      ServiceSection.hours,
      ServiceSection.about,
      ServiceSection.location,
      ServiceSection.reviews,
    ],
  );

  static const _fnb = ServiceLayoutSpec(
    layout: ServiceLayout.hospitality,
    coverHeight: 260,
    actionLabel: 'Order',
    fadeCover: true,
    takesOrders: true,
    quietLocation: true,
    sections: [
      ServiceSection.hours,
      ServiceSection.about,
      ServiceSection.menu,
      ServiceSection.location,
      ServiceSection.reviews,
    ],
  );

  static const _education = ServiceLayoutSpec(
    layout: ServiceLayout.education,
    coverHeight: 220,
    actionLabel: 'Enquire',
    // No store About (the school writes its own in SchoolPanel) and no hours
    // block: the open/closed line sits under the Enquire button instead.
    hoursUnderAction: true,
    sections: [
      ServiceSection.location,
      ServiceSection.reviews,
    ],
  );

  static const _health = ServiceLayoutSpec(
    layout: ServiceLayout.health,
    coverHeight: 220,
    actionLabel: 'Contact',
    sections: [
      ServiceSection.hours,
      ServiceSection.location,
      ServiceSection.about,
      ServiceSection.reviews,
    ],
  );

  static const _mobile = ServiceLayoutSpec(
    layout: ServiceLayout.mobile,
    coverHeight: 180,
    actionLabel: 'Message',
    actionsFirst: true,
    showMap: false,
    locationTitle: 'Service area',
    sections: [
      ServiceSection.about,
      ServiceSection.hours,
      ServiceSection.location,
      ServiceSection.reviews,
    ],
  );

  // No cover photo: coverHeight is unused because the page draws
  // WorkshopHeader (profile photo and name) instead of a cover.
  static const _workshop = ServiceLayoutSpec(
    layout: ServiceLayout.workshop,
    coverHeight: 0,
    actionLabel: 'Message',
    sections: [
      ServiceSection.about,
      ServiceSection.products,
      ServiceSection.location,
      ServiceSection.hours,
      ServiceSection.reviews,
    ],
  );

  static const _general = ServiceLayoutSpec(
    layout: ServiceLayout.general,
    coverHeight: 220,
    actionLabel: 'Message',
    sections: [
      ServiceSection.about,
      ServiceSection.location,
      ServiceSection.hours,
      ServiceSection.reviews,
    ],
  );

  /// The spec for a category name. Unknown or missing names get [_general].
  static ServiceLayoutSpec forCategory(String? categoryName) {
    final n = (categoryName ?? '').trim().toLowerCase();
    bool has(List<String> words) => words.any(n.contains);

    if (has(['food', 'beverage', 'restaurant'])) return _fnb;
    if (has(['real estate', 'accommodation',
        'hotel'])) {
      return _hospitality;
    }
    if (has(['educat', 'school'])) return _education;
    if (has(['health', 'hospital', 'clinic', 'medical'])) return _health;
    if (has(['transport', 'deliver'])) return _mobile;
    // Workshops used to be the Engineering category; the row kept its slug.
    if (has(['workshop', 'engineering'])) return _workshop;
    return _general;
  }
}