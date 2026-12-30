// All my service centres, grouped by business. Tap a row's menu to move it
// into a business or link it to one of my Kulya places.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/database_service.dart';
import '../store_public_page.dart';
import 'service_category_picker_screen.dart';

typedef _Row = Map<String, dynamic>;

class MyPropertiesScreen extends StatefulWidget {
  const MyPropertiesScreen({super.key});

  @override
  State<MyPropertiesScreen> createState() => _MyPropertiesScreenState();
}

class _MyPropertiesScreenState extends State<MyPropertiesScreen> {
  final _db = Supabase.instance.client;
  String? _userId;
  List<_Row> _places = [];
  List<_Row> _businesses = [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final user = await DatabaseService.instance.fetchCurrentUser();
      if (user == null) throw StateError('signed out');
      final places = await _db
          .from('stores')
          .select('id, name, location, business_id, kulya_id, '
              'categories!category_id(name)')
          .eq('owner_id', user.id)
          .eq('store_type', 'service')
          .eq('is_active', true)
          .order('name');
      final businesses = await _db
          .from('businesses')
          .select('id, name')
          .eq('owner_id', user.id)
          .order('name');
      if (!mounted) return;
      setState(() {
        _userId = user.id;
        _places = List<_Row>.from(places);
        _businesses = List<_Row>.from(businesses);
        _loading = false;
        _failed = false;
      });
    } catch (e, st) {
      debugPrint('MyProperties load failed: $e\n$st');
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _save(Future<void> Function() write) async {
    try {
      await write();
      await _load();
    } catch (e, st) {
      debugPrint('MyProperties save failed: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't save. Try again.")));
    }
  }

  Future<void> _newBusiness() async {
    var name = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('New business'),
        content: TextField(
          autofocus: true,
          decoration: const InputDecoration(hintText: 'e.g. Nile Group'),
          onChanged: (v) => name = v.trim(),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Create')),
        ],
      ),
    );
    if (ok != true || name.isEmpty) return;
    await _save(() =>
        _db.from('businesses').insert({'owner_id': _userId, 'name': name}));
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Delete')),
          ],
        ),
      ) ??
      false;

  Future<void> _deleteBusiness(_Row b) async {
    if (!await _confirm('Delete ${b['name']}?',
        'Its properties stay, on their own.')) {
      return;
    }
    await _save(() async {
      await _db
          .from('stores')
          .update({'business_id': null}).eq('business_id', b['id']);
      final gone =
          await _db.from('businesses').delete().eq('id', b['id']).select('id');
      if (gone.isEmpty) throw StateError('business not deleted');
    });
  }

  Future<void> _deletePlace(_Row place) async {
    if (!await _confirm('Delete ${place['name']}?',
        'It disappears from the app. Booking records are kept.')) {
      return;
    }
    await _save(() =>
        _db.from('stores').update({'is_active': false}).eq('id', place['id']));
  }

  bool _isKulya(_Row p) => ((p['categories']?['name'] as String?) ?? '')
      .toLowerCase()
      .startsWith('food');

  Future<void> _manage(_Row place) async {
    void set(BuildContext sheet, String column, Object? value) {
      Navigator.pop(sheet);
      _save(() =>
          _db.from('stores').update({column: value}).eq('id', place['id']));
    }

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (final b in _businesses)
            ListTile(
              title: Text('Move to ${b['name']}'),
              onTap: () => set(sheet, 'business_id', b['id']),
            ),
          if (place['business_id'] != null)
            ListTile(
              title: const Text('Remove from business'),
              onTap: () => set(sheet, 'business_id', null),
            ),
          if (!_isKulya(place))
            for (final k in _places.where(_isKulya))
              ListTile(
                title: Text('Link Eat & drink: ${k['name']}'),
                onTap: () => set(sheet, 'kulya_id', k['id']),
              ),
          if (place['kulya_id'] != null)
            ListTile(
              title: const Text('Unlink Eat & drink'),
              onTap: () => set(sheet, 'kulya_id', null),
            ),
          ListTile(
            title: const Text('Delete property'),
            onTap: () {
              Navigator.pop(sheet);
              _deletePlace(place);
            },
          ),
        ]),
      ),
    );
  }

  Widget _tile(_Row p) => ListTile(
        title: Text(p['name'] as String? ?? 'Property'),
        subtitle: Text([p['categories']?['name'], p['location']]
            .where((v) => v != null && '$v'.isNotEmpty)
            .join(', ')),
        trailing: IconButton(
            icon: const Icon(Icons.more_horiz), onPressed: () => _manage(p)),
        onTap: () async {
          await Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => StorePublicPage(storeId: p['id'] as String)));
          if (mounted) _load();
        },
      );

  List<Widget> _group(String title, Object? businessId) {
    final mine =
        _places.where((p) => p['business_id'] == businessId).toList();
    return [
      if (mine.isNotEmpty || businessId != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 4, 4),
          child: Row(children: [
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            if (businessId != null)
              IconButton(
                tooltip: 'Delete business',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _deleteBusiness(
                    _businesses.firstWhere((b) => b['id'] == businessId)),
              ),
          ]),
        ),
      for (final p in mine) ...[_tile(p), const Divider(height: 1)],
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My properties'), actions: [
        TextButton(
            onPressed: _userId == null ? null : _newBusiness,
            child: const Text('New business')),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => const ServiceCategoryPickerScreen()));
          if (mounted) _load();
        },
        label: const Text('Add property'),
        icon: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
              ? Center(
                  child: TextButton(
                      onPressed: _load,
                      child: const Text("Couldn't load. Retry")))
              : ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    if (_places.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Text('Add your first property.',
                            textAlign: TextAlign.center),
                      ),
                    for (final b in _businesses)
                      ..._group(b['name'] as String, b['id']),
                    ..._group('On their own', null),
                  ],
                ),
    );
  }
}
