// lib/view/stays/stay_detail_screen.dart
//
// The guest's page for one stay: a swipeable photo gallery (the centre's own
// photos, then every room's photos), a curved card with name, rating, place,
// amenities and About, then the rooms. A bar at the bottom shows the lowest
// price and the Book Now button. Tapping any photo opens it full screen.
//
// Rooms and details load here (two small queries). Book Now opens the
// booking screen with the first room selected; tapping a room opens it with
// that room selected.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/stay_models.dart';
import '../../models/store_model.dart';
import '../../services/stay_service.dart';
import '../../utils/currency_format.dart';
import '../../utils/stay_theme.dart';
import 'stay_book_screen.dart';
import 'stay_widgets.dart';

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
          rooms: rooms,
          initial: initial,
        ),
      ),
    );
  }

  /// The centre's cover and profile photos, then every room's photos, with
  /// repeats removed. This is what makes a room's second and third photo
  /// visible to guests.
  List<String> _galleryUrls(StoreModel store, List<StayRoomType> rooms) {
    final seen = <String>{};
    return [
      store.coverUrl,
      store.logoUrl,
      for (final r in rooms) ...r.imageUrls,
    ].whereType<String>().where((u) => u.isNotEmpty && seen.add(u)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final store = widget.store;
    final roomsAsync = ref.watch(stayRoomTypesProvider(store.id));
    final details =
        ref.watch(stayDetailsProvider(store.id)).valueOrNull ??
            StayDetails.empty;
    final rooms = roomsAsync.valueOrNull ?? const <StayRoomType>[];
    final fromPrice = rooms.isEmpty
        ? null
        : rooms.map((r) => r.pricePerNight).reduce((a, b) => a < b ? a : b);

    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Stack(
                children: [
                  StayGallery(
                    urls: _galleryUrls(store, rooms),
                    height: _coverHeight,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: _coverHeight - 28),
                    child: _sheet(p, store, details, roomsAsync, rooms),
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
          _bottomBar(p, rooms, fromPrice),
        ],
      ),
    );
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
              Icon(Icons.star_rounded, size: 20, color: p.accent),
              const SizedBox(width: 4),
              Text(
                rated ? store.rating.toStringAsFixed(1) : 'New',
                style: p.bodyBold,
              ),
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
                ? Text('No rooms are listed yet.', style: p.meta)
                : Column(
                    children: [
                      for (final r in list) ...[
                        _RoomRow(room: r, onTap: () => _book(list, r)),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
          ),
        ],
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
                  fromPrice == null ? 'No rooms yet' : formatUgx(fromPrice),
                  style: p.h2.copyWith(fontSize: 19),
                ),
                if (fromPrice != null) Text('per night', style: p.meta),
              ],
            ),
          ),
          SizedBox(
            width: 170,
            child: StayButton(
              label: 'Book Now',
              onPressed: rooms.isEmpty ? null : () => _book(rooms, rooms.first),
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
    return StayCard(
      onTap: onTap,
      child: Row(
        children: [
          GestureDetector(
            onTap: room.imageUrls.length > 1
                ? () => openStayPhotoViewer(context, room.imageUrls, 0)
                : onTap,
            child: Stack(
              children: [
                StayPhoto(
                  url: room.coverUrl,
                  width: 72,
                  height: 72,
                  radius: 12,
                ),
                if (room.imageUrls.length > 1)
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.photo_library_outlined,
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${room.imageUrls.length}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(room.name, style: p.bodyBold),
                Text('Sleeps ${room.maxGuests}', style: p.meta),
                if (room.description.isNotEmpty)
                  Text(
                    room.description,
                    style: p.meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(formatUgx(room.pricePerNight), style: p.bodyBold),
              Text('/ night', style: p.meta),
            ],
          ),
        ],
      ),
    );
  }
}
