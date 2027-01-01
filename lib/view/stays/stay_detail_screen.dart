// lib/view/stays/stay_detail_screen.dart
//
// The guest's page for one stay: cover photo, a curved card with name,
// rating, place, amenities and About, then the rooms. A bar at the bottom
// shows the lowest price and the Book Now button.
//
// Rooms and details load here (two small queries). Book Now opens the
// booking screen with the first room selected; tapping a room opens it with
// that room selected.
//
// Each room shows its own photos: the first is the cover, and any more the
// owner added are swipeable. The stay's cover photo at the top never changes.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/stay_models.dart';
import '../../models/store_model.dart';
import '../../services/chat_service.dart';
import '../../services/stay_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/directions_launcher.dart';
import '../../utils/stay_theme.dart';
import '../../widgets/service/eat_and_drink_button.dart';
import '../chat/chat_screen.dart';
import 'stay_extras.dart';
import 'stay_book_screen.dart';
import 'stay_photo_pager.dart';
import 'stay_room_screen.dart';
import 'stay_widgets.dart';
import 'tour_places.dart';

class StayDetailScreen extends ConsumerStatefulWidget {
  const StayDetailScreen({super.key, required this.store});

  final StoreModel store;

  @override
  ConsumerState<StayDetailScreen> createState() => _StayDetailScreenState();
}

class _StayDetailScreenState extends ConsumerState<StayDetailScreen> {
  static const double _coverHeight = 300;
  bool _aboutOpen = false;

  void _book(List<StayRoomType> rooms, StayRoomType initial) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StayBookScreen(
          store: widget.store,
          rooms: rooms.where((r) => !r.isMonthly).toList(),
          initial: initial,
          visit: isVisitType(
              ref.read(stayDetailsProvider(widget.store.id)).valueOrNull?.type),
        ),
      ),
    );
  }

  void _openRoom(List<StayRoomType> rooms, StayRoomType room) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StayRoomScreen(
          store: widget.store,
          room: room,
          onBook: () => _book(rooms, room),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final store = widget.store;
    final roomsAsync = ref.watch(stayRoomTypesProvider(store.id));
    final details = ref.watch(stayDetailsProvider(store.id)).valueOrNull ??
        StayDetails.empty;
    final rooms = roomsAsync.valueOrNull ?? const <StayRoomType>[];
    final nightly = rooms.where((r) => !r.isMonthly).toList();
    final priced = nightly.isEmpty ? rooms : nightly;
    final fromPrice = priced.isEmpty
        ? null
        : priced.map((r) => r.pricePerNight).reduce((a, b) => a < b ? a : b);

    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Stack(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: _coverHeight,
                    child: StayPhoto(
                      url: store.coverUrl,
                      height: _coverHeight,
                      radius: 0,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: _coverHeight - 28),
                    child: _sheet(p, store, details, roomsAsync, rooms),
                  ),
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 8,
                    right: 12,
                    child: SaveHeart(storeId: store.id),
                  ),
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 8,
                    left: 12,
                    child: Material(
                      color: p.surface,
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'Back',
                        icon: Icon(Icons.arrow_back, color: p.text),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (usesPlaces(details.type))
            VisitBar(storeId: store.id, onInquire: _inquire)
          else
            _bottomBar(p, rooms, fromPrice),
        ],
      ),
    );
  }

  Future<void> _directions() async {
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await DirectionsLauncher.openDirections(
          lat: widget.store.lat!, lng: widget.store.lng!);
    } catch (e, st) {
      debugPrint('StayDetail directions failed: $e\n$st');
    }
    if (!ok) {
      messenger.showSnackBar(
          const SnackBar(content: Text("Couldn't open maps.")));
    }
  }

  Future<void> _inquire() async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final store = widget.store;
    try {
      final id = await ChatService.instance.startWithStore(store.id);
      await navigator.push(MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          conversationId: id,
          title: store.name,
          avatarUrl: store.logoUrl,
        ),
      ));
    } on ChatException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e, st) {
      debugPrint('StayDetail inquiry failed: $e\n$st');
      messenger.showSnackBar(
          const SnackBar(content: Text("Couldn't open the chat.")));
    }
  }

  Future<void> _openVideo(String link) async {
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      final uri = Uri.parse(link);
      if (uri.scheme == 'https' || uri.scheme == 'http') {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e, st) {
      debugPrint('StayDetail video failed: $e\n$st');
    }
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't open that video link.")),
      );
    }
  }

  Widget _sheet(
    StayPalette p,
    StoreModel store,
    StayDetails details,
    AsyncValue<List<StayRoomType>> roomsAsync,
    List<StayRoomType> rooms,
  ) {
    final rated = store.rating > 0;
    final about = store.description.trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(store.name, style: p.h1),
          const SizedBox(height: 8),
          Row(
            children: [
              if (rated) ...[
                Icon(Icons.star_rounded, size: 20, color: p.accent),
                const SizedBox(width: 4),
                Text(
                  store.rating.toStringAsFixed(1),
                  style: p.bodyBold,
                ),
              ],
              if (store.reviewCount > 0) ...[
                const SizedBox(width: 6),
                Text('(${store.reviewCount} reviews)', style: p.meta),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.place_outlined, size: 18, color: p.muted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  [
                    if (store.cityName.isNotEmpty) store.cityName,
                    if (details.type != null) details.type!.label,
                  ].join('  ·  '),
                  style: p.meta.copyWith(fontSize: 14),
                ),
              ),
            ],
          ),
          if (details.amenities.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in details.amenities)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: p.chip,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(a, style: p.meta.copyWith(color: p.text)),
                  ),
              ],
            ),
          ],
          if (details.video.isNotEmpty)
            TextButton.icon(
              onPressed: () => _openVideo(details.video),
              icon: Icon(Icons.play_circle_outline, color: p.accent),
              label: Text('Watch video tour',
                  style: p.bodyBold.copyWith(color: p.accent)),
            ),
          const SizedBox(height: 12),
          Builder(builder: (context) {
            final places = usesPlaces(details.type)
                ? ref.watch(pricedPlacesProvider(store.id)).valueOrNull
                : null;
            final amount = usesPlaces(details.type)
                ? (places == null || places.isEmpty
                    ? null
                    : places.first['price'] as int)
                : (rooms.isEmpty
                    ? null
                    : rooms
                        .map((r) => r.pricePerNight)
                        .reduce((a, b) => a < b ? a : b));
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                  amount == null
                      ? 'Ask for price'
                      : 'From ${formatUgx(amount)}',
                  style: p.h2),
            );
          }),
          Wrap(
            spacing: 8,
            children: [
              if (store.lat != null && store.lng != null)
                OutlinedButton.icon(
                  onPressed: _directions,
                  icon: Icon(Icons.directions_outlined, color: p.accent),
                  label: Text('Directions', style: TextStyle(color: p.accent)),
                ),
              if (!usesPlaces(details.type))
              OutlinedButton.icon(
                onPressed: _inquire,
                icon: Icon(Icons.chat_bubble_outline, color: p.accent),
                label: Text('Inquire', style: TextStyle(color: p.accent)),
              ),
            ],
          ),
          if (isVisitType(details.type) &&
              rooms.any((r) => r.imageUrls.isNotEmpty)) ...[
            const SizedBox(height: 22),
            Text('Photos', style: p.h2),
            const SizedBox(height: 10),
            _visitPhotos([for (final r in rooms) ...r.imageUrls]),
          ],
          if (usesPlaces(details.type))
            TourPlacesSection(storeId: store.id, onInquire: _inquire),
          EatAndDrinkButton(storeId: store.id),
          if (about.isNotEmpty) ...[
            const SizedBox(height: 22),
            Text('About this place', style: p.h2),
            const SizedBox(height: 6),
            Text(
              about,
              style: p.body.copyWith(color: p.muted),
              maxLines: _aboutOpen ? null : 3,
              overflow: _aboutOpen ? null : TextOverflow.ellipsis,
            ),
            if (about.length > 140)
              TextButton(
                onPressed: () => setState(() => _aboutOpen = !_aboutOpen),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(44, 44),
                  alignment: Alignment.centerLeft,
                ),
                child: Text(
                  _aboutOpen ? 'Show less' : 'Read more',
                  style: p.bodyBold.copyWith(fontSize: 14, color: p.accent),
                ),
              ),
          ],
          if (!isVisitType(details.type)) ...[
          const SizedBox(height: 22),
          Text('Rooms', style: p.h2),
          const SizedBox(height: 10),
          roomsAsync.when(
            loading: () => Padding(
              padding: const EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(color: p.accent)),
            ),
            error: (e, _) => Text(
              e is StayException ? e.message : 'Could not load rooms.',
              style: p.meta,
            ),
            data: (list) => list.isEmpty
                ? Text('Nothing listed yet. Use Inquire to ask.', style: p.meta)
                : Column(
                    children: [
                      for (var i = 0; i < list.length; i++) ...[
                        if (i > 0)
                          Divider(height: 28, thickness: 1, color: p.border),
                        _RoomRow(
                          room: list[i],
                          onTap: () => _openRoom(list, list[i]),
                        ),
                      ],
                    ],
                  ),
          ),
          ],
        ],
      ),
    );
  }

  /// Tour place and venue gallery. Tapping a photo opens the full-screen
  /// viewer at that photo, where it can be swiped and pinch-zoomed.
  Widget _visitPhotos(List<String> urls) {
    return SizedBox(
      height: 140,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: urls.length > 5 ? 6 : urls.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) => i == 5
            ? OutlinedButton(
                onPressed: () => openStayPhotoViewer(context, urls, 5),
                child: Text('+${urls.length - 5} more'),
              )
            : GestureDetector(
          onTap: () => openStayPhotoViewer(context, urls, i),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              urls[i],
              width: 190,
              fit: BoxFit.cover,
              cacheWidth: 570,
              errorBuilder: (_, __, ___) => const SizedBox(width: 190),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomBar(StayPalette p, List<StayRoomType> rooms, int? fromPrice) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        14 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  fromPrice == null ? 'Ask for price' : formatUgx(fromPrice),
                  style: p.h2.copyWith(fontSize: 19),
                ),
                if (fromPrice != null)
                  Text(
                    isVisitType(ref
                            .watch(stayDetailsProvider(widget.store.id))
                            .valueOrNull
                            ?.type)
                        ? 'per day'
                        : rooms.every((r) => r.isMonthly)
                            ? 'per month'
                            : 'per night',
                    style: p.meta,
                  ),
              ],
            ),
          ),
          SizedBox(
            width: 170,
            child: StayButton(
              label: rooms.isNotEmpty && rooms.every((r) => r.isMonthly)
                  ? 'View rooms'
                  : isVisitType(ref
                          .watch(stayDetailsProvider(widget.store.id))
                          .valueOrNull
                          ?.type)
                      ? 'Reserve'
                      : 'Book Now',
              onPressed: rooms.isEmpty
                  ? null
                  : () {
                      final nightly = rooms.where((r) => !r.isMonthly);
                      if (nightly.isEmpty) {
                        _openRoom(rooms, rooms.first);
                      } else {
                        _book(rooms, nightly.first);
                      }
                    },
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomRow extends StatelessWidget {
  const _RoomRow({required this.room, required this.onTap});

  final StayRoomType room;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StayPhotoPager(urls: room.imageUrls, onTap: onTap),
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(room.name, style: p.bodyBold),
                      const SizedBox(height: 2),
                      Text('Sleeps ${room.maxGuests}', style: p.meta),
                      if (room.description.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          room.description,
                          style: p.meta,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(formatUgx(room.pricePerNight), style: p.bodyBold),
                    Text(room.unit, style: p.meta),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
