// lib/widgets/common/confirm_delete.dart
//
// The one delete pop-up, centred on the screen, and the one way a property
// is deleted: hidden (is_active = false), so booking records survive.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/directory_service.dart';
import '../../services/stay_service.dart';
import '../../view/service_centres_screen.dart';
import '../service/near_you_row.dart';

Future<bool> confirmDelete(
  BuildContext context,
  String name, [
  String note = "This can't be undone from the app.",
]) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Delete $name?', textAlign: TextAlign.center),
        content: Text(note, textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child:
                const Text('Delete', style: TextStyle(color: Color(0xFFFF3B30))),
          ),
        ],
      ),
    ) ??
    false;

/// Asks, then hides the property everywhere. True when it was deleted.
Future<bool> deleteProperty(
    BuildContext context, String id, String name) async {
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  if (!await confirmDelete(
      context, name, 'It disappears from the app. Booking records are kept.')) {
    return false;
  }
  try {
    final rows = await Supabase.instance.client
        .from('stores')
        .update({
          'is_active': false,
          'deleted_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id)
        .select('id');
    if (rows.isEmpty) throw StateError('no row updated');
    // Cached lists would keep showing it until a manual refresh.
    container
      ..invalidate(stayListingsProvider)
      ..invalidate(serviceCentresProvider)
      ..invalidate(nearYouProvider)
      ..invalidate(ridesProvider)
      ..invalidate(schoolsProvider);
    return true;
  } catch (e, st) {
    debugPrint('deleteProperty failed: $e\n$st');
    messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't delete it. Try again.")));
    return false;
  }
}
