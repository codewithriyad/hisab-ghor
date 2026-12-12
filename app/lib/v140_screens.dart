/// v1.4.0-এর নতুন পর্দা — আমার নোট, একসাথে অনেক কাস্টমার,
/// সাহায্য গাইড (ভিডিও + ধাপে ধাপে লেখা)। নতুন অপশনগুলো
/// নিচের বারের "আরও" প্যানেল থেকে খোলে।
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'api.dart';
import 'entry_search.dart';
import 'lang.dart';
import 'local_db.dart';
import 'models.dart';
import 'responsive.dart';
import 'utils.dart';

void _snack(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

// ---------------- আমার নোট ----------------

/// দোকানদারের নিজের নোট — শুধু নিজের অ্যাকাউন্টে থাকে,
/// অন্য কেউ দেখতে পায় না। অফলাইনেও দেখা/লেখা যায়;
/// ইন্টারনেট এলে সিঙ্ক হয়।
class MyNotesScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const MyNotesScreen({super.key, required this.api, required this.me});

  @override
  State<MyNotesScreen> createState() => _MyNotesScreenState();
}

class _MyNotesScreenState extends State<MyNotesScreen> {
  List<UserNote> _notes = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final local = await LocalDb.notesLocal(widget.me.id);
    if (mounted) {
      setState(() {
        _notes = local;
        _loading = false;
      });
    }
    try {
      final fromServer = await widget.api.listNotes();
      await LocalDb.replaceNotes(widget.me.id, fromServer);
      final fresh = await LocalDb.notesLocal(widget.me.id);
      if (mounted) setState(() => _notes = fresh);
    } catch (_) {/* অফলাইন — ক্যাশই দেখাও */}
  }

  Future<void> _editNote([UserNote? existing]) async {
    final ctrl = TextEditingController(text: existing?.body ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(
            Lang.t(existing == null ? 'new_note' : 'edit_note'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: TextField(
            controller: ctrl,
            autofocus: true,
            minLines: 3,
            maxLines: 8,
            decoration: InputDecoration(
              hintText: Lang.t('note_hint'),
              border: const OutlineInputBorder(),
            ),
            style: const TextStyle(fontSize: 17),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(Lang.t('cancel'),
                  style: const TextStyle(fontSize: 16))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(Lang.t('save'),
                  style: const TextStyle(fontSize: 16))),
        ],
      ),
    );
    if (ok != true) return;
    final body = ctrl.text.trim();
    if (body.isEmpty) {
      if (mounted) _snack(context, Lang.t('write_note_first'));
      return;
    }
    try {
      final saved = existing == null || existing.isLocalOnly
          ? await widget.api.createNote(body)
          : await widget.api.updateNote(existing.id, body);
      if (existing != null && existing.isLocalOnly) {
        await LocalDb.remapNoteId(widget.me.id, existing.id, saved);
      } else {
        await LocalDb.insertNoteLocal(widget.me.id, saved);
      }
      if (mounted) _snack(context, Lang.t('note_saved'));
    } catch (e) {
      if (e is ApiException) {
        if (mounted) _snack(context, e.message);
      } else {
        // অফলাইন: ফোনে জমা, কিউ দিয়ে পরে সার্ভারে যাবে।
        final localId = existing?.id ??
            'local-note-${DateTime.now().millisecondsSinceEpoch}';
        await LocalDb.insertNoteLocal(
            widget.me.id,
            UserNote(
                id: localId,
                body: body,
                updatedAt: DateTime.now().toIso8601String(),
                pendingSync: true));
        await LocalDb.enqueue(
            existing == null ? 'note.create' : 'note.update',
            {'local_id': localId, 'id': localId, 'body': body});
        if (mounted) _snack(context, Lang.t('note_saved_offline'));
      }
    }
    _load();
  }

  Future<void> _deleteNote(UserNote note) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(Lang.t('delete_note_title'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text(note.body, style: const TextStyle(fontSize: 16)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(Lang.t('cancel'),
                  style: const TextStyle(fontSize: 16))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(Lang.t('yes_delete'),
                  style: const TextStyle(fontSize: 16))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      if (!note.isLocalOnly) await widget.api.deleteNote(note.id);
    } catch (_) {
      await LocalDb.enqueue('note.delete', {'id': note.id});
    }
    await LocalDb.deleteNoteLocal(note.id);
    if (mounted) _snack(context, Lang.t('note_deleted'));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('my_notes'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editNote(),
        icon: const Icon(Icons.note_add),
        label: Text(Lang.t('new_note'), style: const TextStyle(fontSize: 16)),
      ),
      body: ResponsiveBody(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _notes.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(Lang.t('my_notes_empty'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 17)),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                        child: Text(Lang.t('my_notes_sub'),
                            style: const TextStyle(
                                fontSize: 15, color: Colors.grey)),
                      ),
                      for (final n in _notes)
                        Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                            child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.sticky_note_2,
                                      size: 28, color: Color(0xFFC9A227)),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(n.body,
                                              style: const TextStyle(
                                                  fontSize: 17)),
                                          if (n.updatedAt != null) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                                bnDate(parseIso(n.updatedAt!)),
                                                style: const TextStyle(
                                                    fontSize: 14,
                                                    color: Colors.grey)),
                                          ],
                                          if (n.pendingSync)
                                            Text(
                                                Lang.t('customer_pending_sync'),
                                                style: const TextStyle(
                                                    fontSize: 14,
                                                    color: Colors.orange,
                                                    fontWeight:
                                                        FontWeight.bold)),
                                        ]),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.edit, size: 26),
                                    tooltip: Lang.t('edit_note'),
                                    onPressed: () => _editNote(n),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete,
                                        size: 26, color: Colors.red),
                                    tooltip: Lang.t('delete_note_title'),
                                    onPressed: () => _deleteNote(n),
                                  ),
                                ]),
                          ),
                        ),
                    ],
                  ),
      ),
    );
  }
}

// ---------------- একসাথে অনেক কাস্টমার ----------------

/// একসাথে অনেক কাস্টমার যোগ — কন্টাক্ট থেকে বেছে (Android)
/// অথবা নাম-নম্বরের তালিকা বসিয়ে। আগে থেকে থাকা নম্বর
/// বাদ যায়; কয়জন যোগ হলো জানানো হয়। অফলাইনে ফোনে
/// জমা থাকে, ইন্টারনেট এলে সার্ভারে ওঠে।
class BulkAddCustomersScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;

  /// চলতি দোকানের কাস্টমারদের নম্বর — আগে থেকে থাকলে বাদ।
  final Set<String> existingPhones;
  const BulkAddCustomersScreen({
    super.key,
    required this.api,
    required this.me,
    this.existingPhones = const {},
  });

  @override
  State<BulkAddCustomersScreen> createState() =>
      _BulkAddCustomersScreenState();
}

class _BulkAddCustomersScreenState extends State<BulkAddCustomersScreen> {
  final _pasteCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _pasteCtrl.dispose();
    super.dispose();
  }

  /// বাছা মানুষগুলো যোগ করো — সার্ভারে গেলে সরাসরি, ইন্টারনেট
  /// না থাকলে অফলাইন কিউতে। ফলাফল সংখ্যাসহ জানায়।
  Future<void> _addPeople(
      List<({String name, String phone})> people) async {
    if (people.isEmpty) {
      _snack(context, Lang.t('bulk_none_found'));
      return;
    }
    setState(() => _busy = true);
    var added = 0;
    var skipped = 0;
    var offline = false;
    final existing = {...widget.existingPhones};
    for (final person in people) {
      if (existing.contains(person.phone)) {
        skipped++;
        continue;
      }
      try {
        await widget.api.createUser({
          'name': person.name,
          'phone': person.phone,
          'pin': '1234',
          'role': 'customer',
          'shopkeeper_id': widget.me.id,
        });
        added++;
        existing.add(person.phone);
      } on ApiException {
        // নম্বর আগে থেকে আছে (অন্য দোকান/অ্যাকাউন্ট) — বাদ।
        skipped++;
      } catch (_) {
        // ইন্টারনেট নেই — ফোনে জমা, পরে সিঙ্ক হবে।
        offline = true;
        await queueOfflineCustomer(widget.api, widget.me,
            name: person.name, phone: person.phone, pin: '1234');
        added++;
        existing.add(person.phone);
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _snack(
        context,
        Lang.t(offline ? 'bulk_result_offline' : 'bulk_result')
            .replaceAll('{added}', bn('$added'))
            .replaceAll('{skipped}', bn('$skipped')));
    if (added > 0) Navigator.pop(context, true);
  }

  Future<void> _fromPaste() async {
    final parsed = parseBulkCustomerLines(_pasteCtrl.text);
    if (parsed.people.isEmpty) {
      _snack(context, Lang.t('bulk_none_found'));
      return;
    }
    await _addPeople(parsed.people);
  }

  Future<void> _fromContacts() async {
    setState(() => _busy = true);
    final contacts = await ContactPicker.listAll();
    if (!mounted) return;
    setState(() => _busy = false);
    if (contacts.isEmpty) {
      _snack(context, Lang.t('contacts_none'));
      return;
    }
    final picked = await Navigator.push<List<({String name, String phone})>>(
      context,
      MaterialPageRoute(
        builder: (_) => _ContactMultiPickScreen(
          contacts: contacts,
          existingPhones: widget.existingPhones,
        ),
      ),
    );
    if (picked != null && picked.isNotEmpty && mounted) {
      await _addPeople(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('bulk_add_customers'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ResponsiveBody(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(Lang.t('bulk_add_sub'),
                    style: const TextStyle(fontSize: 16)),
                const SizedBox(height: 8),
                Text(Lang.t('bulk_pin_note'),
                    style:
                        const TextStyle(fontSize: 15, color: Colors.grey)),
                const SizedBox(height: 20),
                if (ContactPicker.supported) ...[
                  FilledButton.icon(
                    onPressed: _busy ? null : _fromContacts,
                    icon: const Icon(Icons.contacts, size: 26),
                    label: Text(Lang.t('bulk_from_contacts'),
                        style: const TextStyle(fontSize: 17)),
                    style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14)),
                  ),
                  const SizedBox(height: 24),
                ],
                Text(Lang.t('bulk_paste_title'),
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                TextField(
                  controller: _pasteCtrl,
                  minLines: 6,
                  maxLines: 12,
                  decoration: InputDecoration(
                    hintText: Lang.t('bulk_paste_hint'),
                    border: const OutlineInputBorder(),
                  ),
                  style: const TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _fromPaste,
                  icon: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.person_add, size: 26),
                  label: Text(Lang.t('bulk_add_btn'),
                      style: const TextStyle(fontSize: 17)),
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
              ]),
        ),
      ),
    );
  }
}

/// কন্টাক্টের তালিকা থেকে অনেকজন বাছাই — খোঁজা যায়, আগে
/// থেকে থাকা কাস্টমার বাছাই করা যায় না।
class _ContactMultiPickScreen extends StatefulWidget {
  final List<({String name, String phone})> contacts;
  final Set<String> existingPhones;
  const _ContactMultiPickScreen({
    required this.contacts,
    required this.existingPhones,
  });

  @override
  State<_ContactMultiPickScreen> createState() =>
      _ContactMultiPickScreenState();
}

class _ContactMultiPickScreenState extends State<_ContactMultiPickScreen> {
  final Set<String> _selected = {};
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = normalizeDigits(_q).toLowerCase();
    final visible = widget.contacts.where((c) {
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) || c.phone.contains(q);
    }).toList();
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('bulk_from_contacts'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _selected.isEmpty
            ? null
            : () => Navigator.pop(
                  context,
                  widget.contacts
                      .where((c) => _selected.contains(c.phone))
                      .toList(),
                ),
        icon: const Icon(Icons.person_add),
        label: Text(
            '${Lang.t('bulk_add_btn')} (${bn('${_selected.length}')})',
            style: const TextStyle(fontSize: 16)),
      ),
      body: ResponsiveBody(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: Lang.t('contacts_search_hint'),
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                  Lang.t('contacts_selected')
                      .replaceAll('{count}', bn('${_selected.length}')),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: visible.length,
              itemBuilder: (c, i) {
                final person = visible[i];
                final already = widget.existingPhones.contains(person.phone);
                return CheckboxListTile(
                  value: already || _selected.contains(person.phone),
                  onChanged: already
                      ? null
                      : (v) => setState(() {
                            if (v == true) {
                              _selected.add(person.phone);
                            } else {
                              _selected.remove(person.phone);
                            }
                          }),
                  title: Text(person.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17)),
                  subtitle: Text(
                      '${bn(person.phone)}'
                      '${already ? ' • ${Lang.t('already_customer')}' : ''}',
                      style: const TextStyle(fontSize: 15)),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------------- সাহায্য গাইড ----------------

/// সাহায্যের ভিডিওগুলো ওয়েবসাইটে থাকে, অ্যাপ স্ট্রিম করে
/// চালায় — অ্যাপের আকার বাড়ে না। ভিডিও না চললে নিচের
/// ধাপে ধাপে লেখা পড়েই বোঝা যাবে।
const _helpVideoBase = 'https://codewithriyad.github.io/hisab-ghor/help/';

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static const _topics = [
    ('help_customer_title', 'customer-add.mp4', 'help_customer_steps'),
    ('help_entry_title', 'entry.mp4', 'help_entry_steps'),
    ('help_reminder_title', 'reminder.mp4', 'help_reminder_steps'),
    ('help_backup_title', 'backup.mp4', 'help_backup_steps'),
    ('help_report_title', 'report.mp4', 'help_report_steps'),
    ('help_update_title', 'update.mp4', 'help_update_steps'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('help_guide'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ResponsiveBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(Lang.t('help_sub'),
                  style: const TextStyle(fontSize: 15, color: Colors.grey)),
            ),
            for (final (titleKey, videoFile, stepsKey) in _topics)
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ExpansionTile(
                  leading: const Icon(Icons.play_circle_fill,
                      size: 32, color: Color(0xFFC9A227)),
                  title: Text(Lang.t(titleKey),
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                  childrenPadding:
                      const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HelpVideo(url: '$_helpVideoBase$videoFile'),
                    const SizedBox(height: 14),
                    for (final step in Lang.t(stepsKey).split('\n'))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(step,
                            style: const TextStyle(fontSize: 16, height: 1.4)),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// সাহায্যের ভিডিও — বোতাম চাপলে স্ট্রিম হয়ে চলে; না চললে
/// পরিষ্কার বার্তা (নিচের লেখা তো আছেই)।
class _HelpVideo extends StatefulWidget {
  final String url;
  const _HelpVideo({required this.url});

  @override
  State<_HelpVideo> createState() => _HelpVideoState();
}

class _HelpVideoState extends State<_HelpVideo> {
  VideoPlayerController? _controller;
  bool _loading = false;
  bool _failed = false;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _play() async {
    if (_controller != null) {
      if (_controller!.value.isPlaying) {
        await _controller!.pause();
      } else {
        await _controller!.play();
      }
      if (mounted) setState(() {});
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    final controller =
        VideoPlayerController.networkUrl(Uri.parse(widget.url));
    try {
      await controller.initialize();
      controller.addListener(() {
        if (mounted) setState(() {});
      });
      await controller.play();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _loading = false;
      });
    } catch (_) {
      await controller.dispose();
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (controller != null && controller.value.isInitialized) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: controller.value.aspectRatio == 0
                ? 16 / 9
                : controller.value.aspectRatio,
            child: Stack(alignment: Alignment.center, children: [
              VideoPlayer(controller),
              if (!controller.value.isPlaying)
                const Icon(Icons.play_circle_fill,
                    size: 64, color: Colors.white70),
            ]),
          ),
        ),
        VideoProgressIndicator(controller, allowScrubbing: true),
        const SizedBox(height: 8),
      ],
      FilledButton.icon(
        onPressed: _loading ? null : _play,
        icon: _loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(
                controller != null && controller.value.isPlaying
                    ? Icons.pause
                    : Icons.play_arrow,
                size: 26),
        label: Text(Lang.t('help_watch_video'),
            style: const TextStyle(fontSize: 17)),
        style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12)),
      ),
      if (_failed) ...[
        const SizedBox(height: 8),
        Text(Lang.t('help_video_failed'),
            style: const TextStyle(fontSize: 15, color: Colors.red)),
      ],
    ]);
  }
}
