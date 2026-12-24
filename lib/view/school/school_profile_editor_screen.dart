// lib/view/school/school_profile_editor_screen.dart
//
// Where a school writes its own page: motto, about, agenda and photos.
// Opened from the "School page" row on the school's own centre page.
//
// Photos upload the moment they are picked (so they appear in the grid at
// once); anything uploaded but never saved is removed again when the screen
// closes. Photos taken out of the grid are deleted from storage only after
// the save goes through, so a failed save never loses a picture.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/school_models.dart';
import '../../services/school_service.dart';
import '../../utils/photo_crop.dart';
import '../../widgets/school/school_widgets.dart';
import '../../widgets/talent/talent_cards.dart';

class SchoolProfileEditorScreen extends ConsumerStatefulWidget {
  const SchoolProfileEditorScreen({
    super.key,
    required this.storeId,
    required this.initial,
  });

  final String storeId;
  final SchoolProfile initial;

  @override
  ConsumerState<SchoolProfileEditorScreen> createState() =>
      _SchoolProfileEditorScreenState();
}

class _SchoolProfileEditorScreenState
    extends ConsumerState<SchoolProfileEditorScreen> {
  static const int _maxPhotos = 12;
  static const int _maxAgenda = 30;

  late final TextEditingController _motto =
      TextEditingController(text: widget.initial.motto);
  late final TextEditingController _about =
      TextEditingController(text: widget.initial.about);
  late final List<AgendaItem> _agenda = [...widget.initial.agenda];
  late final List<String> _gallery = [...widget.initial.gallery];
  late final Set<String> _original = {...widget.initial.gallery};

  bool _uploading = false;
  bool _saving = false;
  bool _saved = false;

  @override
  void dispose() {
    _motto.dispose();
    _about.dispose();
    if (!_saved) {
      // Photos uploaded in this session but never saved.
      for (final url in _gallery) {
        if (!_original.contains(url)) {
          SchoolService.instance.removeGalleryPhoto(url);
        }
      }
    }
    super.dispose();
  }

  Future<void> _addPhoto() async {
    if (_uploading || _gallery.length >= _maxPhotos) return;
    final picked = await pickCropped(PhotoKind.cover);
    if (picked == null) return;
    setState(() => _uploading = true);
    try {
      final url = await SchoolService.instance
          .uploadGalleryPhoto(widget.storeId, picked);
      if (!mounted) {
        SchoolService.instance.removeGalleryPhoto(url);
        return;
      }
      setState(() => _gallery.add(url));
    } catch (e) {
      if (mounted) schoolSnack(context, e.toString());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _editAgenda({int? index}) async {
    final item = await showModalBottomSheet<AgendaItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: TalentPalette.of(context).background,
      builder: (_) =>
          _AgendaSheet(initial: index == null ? null : _agenda[index]),
    );
    if (item == null) return;
    setState(() {
      if (index == null) {
        _agenda.add(item);
      } else {
        _agenda[index] = item;
      }
    });
  }

  Future<void> _save() async {
    if (_saving || _uploading) return;
    setState(() => _saving = true);
    try {
      await SchoolService.instance.saveProfile(
        widget.storeId,
        motto: _motto.text.trim(),
        about: _about.text.trim(),
        agenda: _agenda,
        gallery: _gallery,
      );
      _saved = true;
      // Photos taken out of the grid can go now that the page no longer
      // points at them.
      for (final url in _original) {
        if (!_gallery.contains(url)) {
          SchoolService.instance.removeGalleryPhoto(url);
        }
      }
      ref.invalidate(schoolProfileProvider(widget.storeId));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      schoolSnack(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);

    Widget header(String text) => Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 10),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: p.textPrimary,
            ),
          ),
        );

    return Scaffold(
      backgroundColor: p.background,
      appBar: schoolAppBar(context, 'School page'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            Text(
              'This is what parents see on your page.',
              style: TextStyle(fontSize: 14, color: p.textSecond),
            ),
            header('Motto'),
            TextField(
              controller: _motto,
              enabled: !_saving,
              maxLength: 120,
              textCapitalization: TextCapitalization.sentences,
              decoration: schoolInput(context, 'Motto',
                  hint: 'e.g. Knowledge is light'),
            ),
            header('About the school'),
            TextField(
              controller: _about,
              enabled: !_saving,
              maxLength: 1500,
              minLines: 4,
              maxLines: 10,
              textCapitalization: TextCapitalization.sentences,
              decoration: schoolInput(
                context,
                'About',
                hint:
                    'History, curriculum, boarding or day, fees range, what makes you different',
              ),
            ),
            header('Photos'),
            _photoGrid(p),
            header('Agenda'),
            if (_agenda.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Term dates, open days, exams, sports day. Parents see these on your page.',
                  style: TextStyle(fontSize: 14, color: p.textSecond),
                ),
              ),
            for (var i = 0; i < _agenda.length; i++) _agendaRow(p, i),
            if (_agenda.length < _maxAgenda)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _saving ? null : () => _editAgenda(),
                  icon: Icon(Icons.add, color: p.accent),
                  label: Text(
                    'Add agenda item',
                    style:
                        TextStyle(fontWeight: FontWeight.w600, color: p.accent),
                  ),
                ),
              ),
            const SizedBox(height: 24),
            SchoolButton(
              label: 'Save',
              busy: _saving,
              onPressed: _uploading ? null : _save,
            ),
          ],
        ),
      ),
    );
  }

  Widget _photoGrid(TalentPalette p) {
    final canAdd = _gallery.length < _maxPhotos;
    return GridView.count(
      crossAxisCount: 3,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var i = 0; i < _gallery.length; i++)
          Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: CachedNetworkImage(
                  imageUrl: _gallery[i],
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(color: p.border),
                  errorWidget: (_, __, ___) => Container(
                    color: p.border,
                    child:
                        Icon(Icons.broken_image_outlined, color: p.textSecond),
                  ),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: GestureDetector(
                  onTap: _saving
                      ? null
                      : () => setState(() => _gallery.removeAt(i)),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child:
                        const Icon(Icons.close, size: 16, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        if (canAdd)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: (_uploading || _saving) ? null : _addPhoto,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.border, width: 1.5),
              ),
              child: Center(
                child: _uploading
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: p.accent,
                        ),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_a_photo_outlined, color: p.accent),
                          const SizedBox(height: 4),
                          Text(
                            'Add',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.accent,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _agendaRow(TalentPalette p, int i) {
    final a = _agenda[i];
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: _saving ? null : () => _editAgenda(index: i),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
                    if (a.date.isNotEmpty)
                      Text(
                        a.date,
                        style: TextStyle(fontSize: 13, color: p.accent),
                      ),
                    if (a.note.isNotEmpty)
                      Text(
                        a.note,
                        style: TextStyle(fontSize: 13, color: p.textSecond),
                      ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Remove',
              icon: Icon(Icons.delete_outline, color: p.textSecond),
              onPressed:
                  _saving ? null : () => setState(() => _agenda.removeAt(i)),
            ),
          ],
        ),
      ),
    );
  }
}

class _AgendaSheet extends StatefulWidget {
  const _AgendaSheet({this.initial});

  final AgendaItem? initial;

  @override
  State<_AgendaSheet> createState() => _AgendaSheetState();
}

class _AgendaSheetState extends State<_AgendaSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title =
      TextEditingController(text: widget.initial?.title ?? '');
  late final TextEditingController _date =
      TextEditingController(text: widget.initial?.date ?? '');
  late final TextEditingController _note =
      TextEditingController(text: widget.initial?.note ?? '');

  @override
  void dispose() {
    _title.dispose();
    _date.dispose();
    _note.dispose();
    super.dispose();
  }

  void _done() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      AgendaItem(
        title: _title.text.trim(),
        date: _date.text.trim(),
        note: _note.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.initial == null ? 'Add agenda item' : 'Edit agenda item',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _title,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration:
                    schoolInput(context, 'What', hint: 'e.g. Term 1 opens'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a title.' : null,
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _date,
                maxLength: 40,
                decoration:
                    schoolInput(context, 'When', hint: 'e.g. Mon 12 Jan'),
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _note,
                maxLength: 200,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: schoolInput(context, 'Details (optional)'),
              ),
              const SizedBox(height: 12),
              SchoolButton(label: 'Done', onPressed: _done),
            ],
          ),
        ),
      ),
    );
  }
}
