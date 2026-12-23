// lib/view/stays/stay_room_screen.dart
//
// One room type: its photos (this is the gallery, stored once), price and
// details. Anyone can browse; booking is a tap away. Monthly rentals have no
// calendar: the person asks the owner for a viewing on WhatsApp.

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/stay_models.dart';
import '../../models/store_model.dart';
import '../../utils/currency_format.dart';
import '../../utils/stay_theme.dart';
import '../../utils/whatsapp_number.dart';
import 'stay_photo_pager.dart';
import 'stay_widgets.dart';

class StayRoomScreen extends StatelessWidget {
  const StayRoomScreen({
    super.key,
    required this.store,
    required this.room,
    required this.onBook,
  });

  final StoreModel store;
  final StayRoomType room;
  final VoidCallback onBook;

  Future<void> _askViewing(BuildContext context) async {
    final number = store.whatsapp?.trim() ?? '';
    if (number.isEmpty) {
      showStaySnack(context, 'The owner has not added a WhatsApp number.');
      return;
    }
    final text = Uri.encodeComponent(
      'Hello, I would like to view the ${room.name} at ${store.name}.',
    );
    final opened = await launchUrl(
      Uri.parse('https://wa.me/${whatsappDigits(number)}?text=$text'),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      showStaySnack(context, "Couldn't open WhatsApp.");
    }
  }

  void _openPhoto(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (dialog) => GestureDetector(
        onTap: () => Navigator.of(dialog).pop(),
        child: InteractiveViewer(
          child: Center(child: Image.network(url, fit: BoxFit.contain)),
        ),
      ),
    );
  }

  Widget _row(StayPalette p, String label, String value) => Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.border)),
        ),
        child: Row(
          children: [
            Expanded(child: Text(label, style: p.meta)),
            Text(value, style: p.bodyBold),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = StayPalette.of(context);
    final photos = room.imageUrls;
    final deposit = room.deposit;

    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(store.name, style: p.h2),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          StayPhotoPager(
            urls: photos,
            aspectRatio: 4 / 3,
            onTap: photos.isEmpty
                ? null
                : () => _openPhoto(context, photos.first),
          ),
          if (photos.length > 1) ...[
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final url in photos)
                  GestureDetector(
                    onTap: () => _openPhoto(context, url),
                    child: StayPhoto(url: url, radius: 12),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          Text(room.name, style: p.h1),
          if (room.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(room.description, style: p.body.copyWith(color: p.muted)),
          ],
          const SizedBox(height: 10),
          _row(
            p,
            room.isMonthly ? 'Rent' : 'Price',
            '${formatUgx(room.pricePerNight)} ${room.unit}',
          ),
          if (deposit != null && deposit > 0)
            _row(p, 'Deposit', formatUgx(deposit)),
          _row(p, 'Sleeps', '${room.maxGuests}'),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: StayButton(
            label: room.isMonthly ? 'Request a viewing' : 'Book this room',
            onPressed: room.isMonthly ? () => _askViewing(context) : onBook,
          ),
        ),
      ),
    );
  }
}
