// lib/view/school/classroom_screen.dart
//
// One classroom.
//
//   Everyone in the room  a feed of notices, homework, notes, results and
//                         research, newest first, with filter chips. A file
//                         opens through a one-hour private link.
//   The school            also gets Post (text and/or one file up to 15 MB:
//                         PDF, Word, Excel, PowerPoint, text, CSV or a
//                         picture), delete on each post, and a menu with
//                         Members, Change password and Delete classroom.
//
// Pull to refresh; there is no live channel, which keeps the cost at one
// query per open.

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/school_models.dart';
import '../../services/school_service.dart';
import '../../widgets/school/school_widgets.dart';
import '../../widgets/talent/talent_cards.dart';

class ClassroomScreen extends StatefulWidget {
  const ClassroomScreen(
      {super.key, required this.room, required this.isSchool});

  final Classroom room;

  /// True for the school that owns the room (it can post and manage).
  final bool isSchool;

  @override
  State<ClassroomScreen> createState() => _ClassroomScreenState();
}

enum _RoomMenu { members, password, delete }

class _ClassroomScreenState extends State<ClassroomScreen> {
  List<ClassroomPost>? _posts;
  String? _error;
  PostKind? _filter;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final posts = await SchoolService.instance.fetchPosts(widget.room.id);
      if (!mounted) return;
      setState(() {
        _posts = posts;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _post() async {
    final posted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: TalentPalette.of(context).background,
      builder: (_) => _ComposerSheet(classroomId: widget.room.id),
    );
    if (posted == true) await _load();
  }

  Future<void> _openFile(ClassroomPost post) async {
    if (!post.hasFile || _busy.contains(post.id)) return;
    setState(() => _busy.add(post.id));
    try {
      final link = await SchoolService.instance.fileLink(post.filePath!);
      final ok = await launchUrl(
        Uri.parse(link),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) {
        schoolSnack(context, "Couldn't open the file. Try again.");
      }
    } catch (e) {
      if (mounted) schoolSnack(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy.remove(post.id));
    }
  }

  Future<bool> _confirm(String title, String message, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final p = TalentPalette.of(ctx);
        return AlertDialog(
          backgroundColor: p.background,
          title: Text(title, style: TextStyle(color: p.textPrimary)),
          content: Text(message, style: TextStyle(color: p.textSecond)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('Cancel', style: TextStyle(color: p.textSecond)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(action, style: TextStyle(color: p.accent)),
            ),
          ],
        );
      },
    );
    return ok == true;
  }

  Future<void> _deletePost(ClassroomPost post) async {
    if (!await _confirm(
      'Delete this post?',
      'It disappears for everyone in the room, along with its file.',
      'Delete',
    )) {
      return;
    }
    setState(() => _busy.add(post.id));
    try {
      await SchoolService.instance.deletePost(post.id);
      await _load();
    } catch (e) {
      if (mounted) schoolSnack(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy.remove(post.id));
    }
  }

  Future<void> _menu(_RoomMenu action) async {
    switch (action) {
      case _RoomMenu.members:
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          backgroundColor: TalentPalette.of(context).background,
          builder: (_) => _MembersSheet(classroomId: widget.room.id),
        );
      case _RoomMenu.password:
        final changed = await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          backgroundColor: TalentPalette.of(context).background,
          builder: (_) => _PasswordSheet(classroomId: widget.room.id),
        );
        if (changed == true && mounted) {
          schoolSnack(context, 'Password changed. Share the new one.');
        }
      case _RoomMenu.delete:
        if (!await _confirm(
          'Delete ${widget.room.name}?',
          'This removes the classroom, everything posted in it and all its '
              'files. It cannot be undone.',
          'Delete',
        )) {
          return;
        }
        try {
          await SchoolService.instance.deleteClassroom(widget.room.id);
          if (mounted) Navigator.of(context).pop();
        } catch (e) {
          if (mounted) schoolSnack(context, e.toString());
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final posts = _posts;

    Widget body;
    if (_error != null && posts == null) {
      body =
          SchoolMessage(text: _error!, actionLabel: 'Retry', onAction: _load);
    } else if (posts == null) {
      body = Center(child: CircularProgressIndicator(color: p.accent));
    } else {
      final shown = [
        for (final x in posts)
          if (_filter == null || x.kind == _filter) x,
      ];
      body = RefreshIndicator(
        color: p.accent,
        onRefresh: _load,
        child: shown.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SchoolMessage(
                    text: posts.isEmpty
                        ? (widget.isSchool
                            ? 'Nothing here yet. Post homework, notes, '
                                'results or a notice.'
                            : 'Nothing posted yet. Check again later.')
                        : 'Nothing under ${_filter!.label} yet.',
                  ),
                ],
              )
            : ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  20,
                  0,
                  20,
                  widget.isSchool ? 96 : 32,
                ),
                itemCount: shown.length,
                itemBuilder: (context, i) => _postCard(p, shown[i]),
              ),
      );
    }

    return Scaffold(
      backgroundColor: p.background,
      appBar: schoolAppBar(
        context,
        widget.room.name,
        actions: [
          if (widget.isSchool)
            PopupMenuButton<_RoomMenu>(
              onSelected: _menu,
              color: p.surface,
              itemBuilder: (_) => const [
                PopupMenuItem(value: _RoomMenu.members, child: Text('Members')),
                PopupMenuItem(
                  value: _RoomMenu.password,
                  child: Text('Change password'),
                ),
                PopupMenuItem(
                  value: _RoomMenu.delete,
                  child: Text('Delete classroom'),
                ),
              ],
            ),
        ],
      ),
      floatingActionButton: widget.isSchool
          ? FloatingActionButton.extended(
              onPressed: _post,
              backgroundColor: p.accent,
              foregroundColor: p.onAccent,
              icon: const Icon(Icons.add),
              label: const Text('Post'),
            )
          : null,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                children: [
                  _chip(p, 'All', _filter == null,
                      () => setState(() => _filter = null)),
                  for (final k in PostKind.values)
                    _chip(p, k.label, _filter == k,
                        () => setState(() => _filter = k)),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _chip(
      TalentPalette p, String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: p.accent,
        backgroundColor: p.surface,
        side: BorderSide(color: selected ? p.accent : p.border),
        showCheckmark: false,
        labelStyle: TextStyle(
          fontWeight: FontWeight.w600,
          color: selected ? p.onAccent : p.textPrimary,
        ),
      ),
    );
  }

  Widget _postCard(TalentPalette p, ClassroomPost post) {
    final busy = _busy.contains(post.id);
    final today = DateTime.now();
    final overdue = post.dueDate != null &&
        post.dueDate!.isBefore(DateTime(today.year, today.month, today.day));

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(post.kind.icon, size: 18, color: p.accent),
              const SizedBox(width: 6),
              Text(
                post.kind.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: p.accent,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                schoolDate(post.createdAt),
                style: TextStyle(fontSize: 12, color: p.textSecond),
              ),
              const Spacer(),
              if (widget.isSchool)
                InkWell(
                  onTap: busy ? null : () => _deletePost(post),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(Icons.delete_outline,
                        size: 20, color: p.textSecond),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            post.title,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: p.textPrimary,
            ),
          ),
          if (post.dueDate != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${overdue ? 'Was due' : 'Due'} ${schoolDate(post.dueDate!)}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: overdue ? p.textSecond : p.accent,
                ),
              ),
            ),
          if (post.body.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                post.body,
                style:
                    TextStyle(fontSize: 15, height: 1.4, color: p.textPrimary),
              ),
            ),
          if (post.hasFile)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: busy ? null : () => _openFile(post),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Icon(_fileIcon(post.fileName), color: p.accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              post.fileName.isEmpty
                                  ? 'Attachment'
                                  : post.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: p.textPrimary,
                              ),
                            ),
                            if (post.sizeLabel.isNotEmpty)
                              Text(
                                post.sizeLabel,
                                style: TextStyle(
                                    fontSize: 12, color: p.textSecond),
                              ),
                          ],
                        ),
                      ),
                      busy
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: p.accent,
                              ),
                            )
                          : Icon(Icons.open_in_new,
                              size: 18, color: p.textSecond),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  IconData _fileIcon(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'pdf' => Icons.picture_as_pdf_outlined,
      'xls' || 'xlsx' || 'csv' => Icons.table_chart_outlined,
      'doc' || 'docx' || 'txt' => Icons.description_outlined,
      'ppt' || 'pptx' => Icons.slideshow_outlined,
      'jpg' || 'jpeg' || 'png' || 'webp' => Icons.image_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
  }
}

// ── Post composer ───────────────────────────────────────────────

class _ComposerSheet extends StatefulWidget {
  const _ComposerSheet({required this.classroomId});

  final String classroomId;

  @override
  State<_ComposerSheet> createState() => _ComposerSheetState();
}

class _ComposerSheetState extends State<_ComposerSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();

  PostKind _kind = PostKind.homework;
  DateTime? _due;
  String? _filePath;
  String? _fileName;
  int _fileSize = 0;
  bool _posting = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: SchoolService.fileTypes.keys.toList(),
    );
    if (result == null || result.files.isEmpty) return;
    final f = result.files.single;
    if (f.path == null) {
      if (mounted)
        schoolSnack(context, "Couldn't read that file. Try another.");
      return;
    }
    if (f.size > 15 * 1024 * 1024) {
      if (mounted)
        schoolSnack(context, 'That file is too big. The limit is 15 MB.');
      return;
    }
    setState(() {
      _filePath = f.path;
      _fileName = f.name;
      _fileSize = f.size;
      if (_title.text.trim().isEmpty) {
        final dot = f.name.lastIndexOf('.');
        _title.text = dot > 0 ? f.name.substring(0, dot) : f.name;
      }
    });
  }

  Future<void> _submit() async {
    if (_posting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _posting = true);
    try {
      await SchoolService.instance.post(
        classroomId: widget.classroomId,
        kind: _kind,
        title: _title.text.trim(),
        body: _body.text.trim(),
        dueDate: _kind == PostKind.homework ? _due : null,
        filePath: _filePath,
        fileName: _fileName,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _posting = false);
      schoolSnack(context, e.toString());
    }
  }

  String get _sizeLabel {
    if (_fileSize >= 1024 * 1024) {
      return '${(_fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(_fileSize / 1024).ceil()} KB';
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final now = DateTime.now();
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
                'New post',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in PostKind.values)
                    ChoiceChip(
                      label: Text(k.label),
                      selected: _kind == k,
                      onSelected:
                          _posting ? null : (_) => setState(() => _kind = k),
                      selectedColor: p.accent,
                      backgroundColor: p.surface,
                      side: BorderSide(color: _kind == k ? p.accent : p.border),
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _kind == k ? p.onAccent : p.textPrimary,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _title,
                enabled: !_posting,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                decoration: schoolInput(context, 'Title',
                    hint: 'e.g. Chemistry: acids and bases'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Give the post a title.'
                    : null,
              ),
              TextFormField(
                controller: _body,
                enabled: !_posting,
                maxLength: 2000,
                minLines: 3,
                maxLines: 8,
                textCapitalization: TextCapitalization.sentences,
                decoration: schoolInput(context, 'Message (optional)'),
              ),
              if (_kind == PostKind.homework) ...[
                const SizedBox(height: 6),
                SchoolDateField(
                  label: 'Due date (optional)',
                  value: _due,
                  firstDate: DateTime(now.year, now.month, now.day),
                  lastDate: DateTime(now.year + 2),
                  onPick: (d) => setState(() => _due = d),
                  onClear: () => setState(() => _due = null),
                ),
              ],
              const SizedBox(height: 14),
              if (_filePath == null)
                SchoolButton(
                  label: 'Attach a file',
                  icon: Icons.attach_file,
                  outlined: true,
                  onPressed: _posting ? null : _pickFile,
                )
              else
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.insert_drive_file_outlined, color: p.accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _fileName ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: p.textPrimary,
                              ),
                            ),
                            Text(
                              _sizeLabel,
                              style:
                                  TextStyle(fontSize: 12, color: p.textSecond),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close, color: p.textSecond),
                        onPressed: _posting
                            ? null
                            : () => setState(() {
                                  _filePath = null;
                                  _fileName = null;
                                  _fileSize = 0;
                                }),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Text(
                'PDF, Word, Excel, PowerPoint, text, CSV or a picture. Up to 15 MB.',
                style: TextStyle(fontSize: 12, color: p.textSecond),
              ),
              const SizedBox(height: 16),
              SchoolButton(label: 'Post', busy: _posting, onPressed: _submit),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Members ─────────────────────────────────────────────────────

class _MembersSheet extends StatefulWidget {
  const _MembersSheet({required this.classroomId});

  final String classroomId;

  @override
  State<_MembersSheet> createState() => _MembersSheetState();
}

class _MembersSheetState extends State<_MembersSheet> {
  List<ClassroomMember>? _members;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await SchoolService.instance.fetchMembers(widget.classroomId);
      if (!mounted) return;
      setState(() {
        _members = m;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = TalentPalette.of(context);
    final members = _members;

    Widget body;
    if (_error != null && members == null) {
      body =
          SchoolMessage(text: _error!, actionLabel: 'Retry', onAction: _load);
    } else if (members == null) {
      body = Padding(
        padding: const EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator(color: p.accent)),
      );
    } else if (members.isEmpty) {
      body = const SchoolMessage(
        text: 'Nobody has entered this classroom yet. Give your pupils and '
            'students their IDs and the classroom password.',
      );
    } else {
      body = Column(
        children: [
          for (final m in members)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      m.fullName,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
                  ),
                  Text(m.code,
                      style: TextStyle(fontSize: 13, color: p.textSecond)),
                ],
              ),
            ),
        ],
      );
    }

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.7,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            members == null ? 'Members' : 'Members (${members.length})',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: p.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          body,
        ],
      ),
    );
  }
}

// ── Change password ─────────────────────────────────────────────

class _PasswordSheet extends StatefulWidget {
  const _PasswordSheet({required this.classroomId});

  final String classroomId;

  @override
  State<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<_PasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _show = false;
  bool _saving = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await SchoolService.instance
          .setClassroomPassword(widget.classroomId, _password.text);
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
                'Change password',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Children already inside stay inside. Only new entries need '
                'the new password.',
                style:
                    TextStyle(fontSize: 14, height: 1.4, color: p.textSecond),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _password,
                enabled: !_saving,
                obscureText: !_show,
                maxLength: 40,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: schoolInput(
                  context,
                  'New password',
                  suffix: IconButton(
                    icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _show = !_show),
                  ),
                ),
                validator: (v) => (v == null || v.length < 4)
                    ? 'Use at least 4 characters.'
                    : null,
              ),
              const SizedBox(height: 8),
              SchoolButton(
                  label: 'Save password', busy: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
