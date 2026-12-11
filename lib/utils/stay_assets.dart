// lib/utils/stay_assets.dart
//
// The fixed photos of Stays home (hero banner, Popular destinations and the
// Discovery chips). The "more" destinations have no photos. They live in the public `stay-assets` storage bucket
// (sql/stay_assets.sql), not in the app, so they can be changed without a
// release. Upload them under exactly these names.
//
// Building a public URL is string work: no request is made until the image
// is shown, and cached_network_image then keeps it on the phone, so each
// phone downloads each photo once. Keep every file under about 100 KB
// (WebP, 1000 px wide at most). If a file is replaced, give it a new name
// (hero-2.webp) and change it here, because phones keep the old copy.

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/stay_models.dart';

class StayDestination {
  const StayDestination(this.name, this.file);

  final String name;
  final String file;
}

abstract final class StayAssets {
  static const String bucket = 'stay-assets';

  /// 16:9 landscape, about 1000 x 560.
  static const String heroFile = 'hero.webp';

  /// Portrait 4:5, about 600 x 750. Tapping one lists the stays in [name].
  static const List<StayDestination> destinations = [
    StayDestination('Kampala', 'destination-kampala.webp'),
    StayDestination('Wakiso', 'destination-wakiso.webp'),
    StayDestination('Jinja', 'destination-jinja.webp'),
    StayDestination('Entebbe', 'destination-entebbe.webp'),
  ];

  /// Shown as a plain text list under "More areas" (no photos). Tapping one
  /// lists the stays in that town, the same as a photo tile.
  static const List<String> moreDestinations = [
    'Mukono',
    'Masaka',
    'Mbarara',
    'Fort Portal',
    'Kasese',
    'Kabale',
    'Kisoro',
    'Mbale',
    'Gulu',
    'Lira',
    'Arua',
    'Hoima',
  ];

  /// Square, about 200 x 200: group-hotels.webp, group-beaches.webp,
  /// group-spa.webp, group-rentals.webp, group-clubs.webp,
  /// group-tours.webp.
  static String groupFile(StayGroup g) => 'group-${g.key}.webp';

  static String url(String file) =>
      Supabase.instance.client.storage.from(bucket).getPublicUrl(file);
}
