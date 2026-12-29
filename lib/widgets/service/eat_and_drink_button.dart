// Shown on a hotel, beach or venue that is linked to a Kulya place.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../view/store_public_page.dart';

class EatAndDrinkButton extends StatefulWidget {
  const EatAndDrinkButton({super.key, required this.storeId});

  final String storeId;

  @override
  State<EatAndDrinkButton> createState() => _EatAndDrinkButtonState();
}

class _EatAndDrinkButtonState extends State<EatAndDrinkButton> {
  late final Future<String?> _kulya = _find();

  Future<String?> _find() async {
    try {
      final row = await Supabase.instance.client
          .from('stores')
          .select('kulya_id')
          .eq('id', widget.storeId)
          .maybeSingle();
      return row?['kulya_id'] as String?;
    } catch (e, st) {
      debugPrint('EatAndDrinkButton failed: $e\n$st');
      return null;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: _kulya,
        builder: (context, snap) {
          final id = snap.data;
          if (id == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.restaurant),
                label: const Text('Eat & drink'),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => StorePublicPage(storeId: id))),
              ),
            ),
          );
        },
      );
}
