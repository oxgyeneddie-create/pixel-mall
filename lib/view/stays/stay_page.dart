// lib/view/stays/stay_page.dart
//
// What opens when a Stays centre is tapped (from the Stays list, Profile or
// anywhere else): the owner gets their management screen, everyone else the
// guest page. Wired in store_public_page.dart.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/store_model.dart';
import '../../services/stay_service.dart';
import '../../utils/stay_theme.dart';
import 'stay_detail_screen.dart';
import 'stay_owner_screen.dart';

class StayPage extends ConsumerWidget {
  const StayPage({super.key, required this.store});

  final StoreModel store;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(stayIsOwnerProvider(store.id));
    return owner.when(
      loading: () => Scaffold(
        backgroundColor: StayPalette.of(context).bg,
        body: Center(
          child: CircularProgressIndicator(
            color: StayPalette.of(context).accent,
          ),
        ),
      ),
      // If ownership cannot be checked, the safe page is the guest page.
      error: (_, __) => StayDetailScreen(store: store),
      data: (isOwner) => isOwner
          ? StayOwnerScreen(store: store)
          : StayDetailScreen(store: store),
    );
  }
}
