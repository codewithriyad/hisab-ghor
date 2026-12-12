/// v1.3.8-এর নতুন পর্দা — মুছে ফেলা এন্ট্রি, অফলাইন অপেক্ষমাণ
/// তালিকা, আর্কাইভ কাস্টমার, এন্ট্রির ইতিহাস, পিন রিকভারি।
/// নতুন অপশনগুলো নিচের বারের "আরও" প্যানেল থেকে খোলে;
/// এন্ট্রির ইতিহাস এন্ট্রির বিবরণেই থাকে।
import 'package:flutter/material.dart';
import 'api.dart';
import 'lang.dart';
import 'local_db.dart';
import 'models.dart';
import 'profile_photo.dart';
import 'responsive.dart';
import 'utils.dart';

void _snack(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

String _entryLine(LedgerEntry e) =>
    '${e.isBaki ? Lang.t('baki') : Lang.t('joma')}  ${taka(e.amount)}';

String _entrySub(LedgerEntry e) =>
    '${bnDate(parseIso(e.date))}'
    '${e.paymentMethodBn.isEmpty ? '' : ' • ${e.paymentMethodBn}'}'
    '${e.note.isEmpty ? '' : ' — ${e.note}'}';

// ---------------- মুছে ফেলা এন্ট্রি ----------------

/// মুছে ফেলা এন্ট্রির তালিকা — ফেরত আনা যায়, স্থায়ীভাবেও
/// মোছা যায়। অধিকার আগের নিয়মেই (সার্ভার যাচাই করে;
/// কর্মচারীর বোতামই দেখায় না)।
class DeletedEntriesScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const DeletedEntriesScreen({super.key, required this.api, required this.me});

  @override
  State<DeletedEntriesScreen> createState() => _DeletedEntriesScreenState();
}

class _DeletedEntriesScreenState extends State<DeletedEntriesScreen> {
  List<LedgerEntry> _entries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.api.listDeletedLedger();
      if (mounted) {
        setState(() {
          _entries = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        _snack(context, '$e'.replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _restore(LedgerEntry e) async {
    try {
      await widget.api.restoreLedger(e.id);
      if (mounted) _snack(context, Lang.t('entry_restored'));
    } catch (err) {
      if (mounted) _snack(context, '$err'.replaceFirst('Exception: ', ''));
    }
    _load();
  }

  Future<void> _deletePermanent(LedgerEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(Lang.t('entry_delete_permanent_title'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${e.customerName} — ${_entryLine(e)}',
                style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 8),
            Text(Lang.t('entry_delete_permanent_body'),
                style: const TextStyle(fontSize: 16)),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(Lang.t('cancel'),
                  style: const TextStyle(fontSize: 16))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(Lang.t('entry_delete_permanent'),
                  style: const TextStyle(fontSize: 16))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.deleteLedgerPermanent(e.id);
      if (mounted) _snack(context, Lang.t('entry_deleted_permanent'));
    } catch (err) {
      if (mounted) _snack(context, '$err'.replaceFirst('Exception: ', ''));
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('deleted_entries'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ResponsiveBody(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _entries.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(Lang.t('deleted_entries_empty'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 17)),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                        child: Text(Lang.t('deleted_entries_sub'),
                            style: const TextStyle(
                                fontSize: 15, color: Colors.grey)),
                      ),
                      for (final e in _entries)
                        Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    CircleAvatar(
                                      radius: 24,
                                      backgroundColor: e.isBaki
                                          ? Colors.red.shade100
                                          : Colors.green.shade100,
                                      child: Icon(
                                          e.isBaki
                                              ? Icons.shopping_bag
                                              : Icons.payments,
                                          size: 24,
                                          color: e.isBaki
                                              ? Colors.red
                                              : Colors.green),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                                '${e.customerName} — ${_entryLine(e)}',
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 17,
                                                    fontWeight:
                                                        FontWeight.w600)),
                                            Text(_entrySub(e),
                                                style: const TextStyle(
                                                    fontSize: 15)),
                                          ]),
                                    ),
                                  ]),
                                  if (canDeleteEntry(widget.me, e)) ...[
                                    const SizedBox(height: 10),
                                    Wrap(spacing: 8, runSpacing: 8, children: [
                                      OutlinedButton.icon(
                                        onPressed: () => _restore(e),
                                        icon: const Icon(Icons.restore,
                                            size: 22),
                                        label: Text(Lang.t('entry_restore'),
                                            style:
                                                const TextStyle(fontSize: 16)),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () => _deletePermanent(e),
                                        icon: const Icon(Icons.delete_forever,
                                            size: 22, color: Colors.red),
                                        label: Text(
                                            Lang.t('entry_delete_permanent'),
                                            style: const TextStyle(
                                                fontSize: 16,
                                                color: Colors.red)),
                                      ),
                                    ]),
                                  ],
                                ]),
                          ),
                        ),
                    ],
                  ),
      ),
    );
  }
}

// ---------------- অফলাইন অপেক্ষমাণ ----------------

/// সিঙ্কের অপেক্ষায় থাকা এন্ট্রি — কোন কাস্টমার, কত টাকা,
/// বাকি/জমা, কখন দেওয়া (local_db sync queue থেকে)।
class PendingSyncScreen extends StatefulWidget {
  const PendingSyncScreen({super.key});

  @override
  State<PendingSyncScreen> createState() => _PendingSyncScreenState();
}

class _PendingSyncScreenState extends State<PendingSyncScreen> {
  List<PendingSyncEntry> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await LocalDb.pendingEntries();
    if (mounted) {
      setState(() {
        _items = items;
        _loading = false;
      });
    }
  }

  String _when(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return '';
    final local = d.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return Lang.t('pending_when')
        .replaceAll('{time}', '${bnDate(local)} ${bn('$hh:$mm')}');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('pending_sync_list'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ResponsiveBody(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(Lang.t('pending_sync_empty'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 17)),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                        child: Text(
                            '${Lang.t('pending_sync_count').replaceAll('{count}', bn('${_items.length}'))}'
                            ' • ${Lang.t('pending_sync_sub')}',
                            style: const TextStyle(
                                fontSize: 15, color: Colors.grey)),
                      ),
                      for (final p in _items)
                        Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            leading: CircleAvatar(
                              radius: 24,
                              backgroundColor: p.isBaki
                                  ? Colors.red.shade100
                                  : Colors.green.shade100,
                              child: Icon(
                                  p.isBaki
                                      ? Icons.shopping_bag
                                      : Icons.payments,
                                  size: 24,
                                  color:
                                      p.isBaki ? Colors.red : Colors.green),
                            ),
                            title: Text(
                                '${p.customerName.isEmpty ? '—' : p.customerName}'
                                '${p.type.isEmpty ? '' : ' — ${p.isBaki ? Lang.t('baki') : Lang.t('joma')}'}'
                                '${p.amount == null ? '' : '  ${taka(p.amount!)}'}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600)),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p.opLabel,
                                    style: const TextStyle(fontSize: 15)),
                                if (p.date.isNotEmpty)
                                  Text(bnDate(parseIso(p.date)),
                                      style: const TextStyle(fontSize: 15)),
                                if (p.note.isNotEmpty)
                                  Text(p.note,
                                      style: const TextStyle(fontSize: 15)),
                                if (_when(p.queuedAt).isNotEmpty)
                                  Text(_when(p.queuedAt),
                                      style: const TextStyle(
                                          fontSize: 14, color: Colors.grey)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
      ),
    );
  }
}

// ---------------- আর্কাইভ কাস্টমার ----------------

/// আর্কাইভ কাস্টমারের তালিকা — ফেরত আনা যায়। হিসাব/ডাটা
/// সব থাকে, শুধু মূল তালিকা থেকে সরে থাকে।
class ArchivedCustomersScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const ArchivedCustomersScreen(
      {super.key, required this.api, required this.me});

  @override
  State<ArchivedCustomersScreen> createState() =>
      _ArchivedCustomersScreenState();
}

class _ArchivedCustomersScreenState extends State<ArchivedCustomersScreen> {
  List<AppUser> _customers = [];
  Map<String, double> _balances = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.api.listCustomers(archived: true);
      // বাকি থাকলে দেখাতে — আর্কাইভ তালিকাতেও বাকি লুকানো নয়।
      final balances = <String, double>{};
      try {
        final entries = await widget.api.listLedger();
        for (final c in list) {
          balances[c.id] = Totals.fromEntries(
                  entries.where((e) => e.customerId == c.id).toList())
              .balance;
        }
      } catch (_) {}
      if (mounted) {
        setState(() {
          _customers = list;
          _balances = balances;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        _snack(context, '$e'.replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _unarchive(AppUser cust) async {
    try {
      await widget.api.archiveCustomer(cust.id, false);
      if (mounted) _snack(context, Lang.t('customer_unarchived'));
    } catch (e) {
      if (mounted) _snack(context, '$e'.replaceFirst('Exception: ', ''));
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('archived_customers'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ResponsiveBody(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _customers.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(Lang.t('archived_customers_empty'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 17)),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                    children: [
                      for (final cust in _customers)
                        Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    UserAvatar(
                                        api: widget.api,
                                        user: cust,
                                        radius: 26,
                                        fontSize: 19),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(cust.name,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 18,
                                                    fontWeight:
                                                        FontWeight.w600)),
                                            Text(bn(cust.phone),
                                                style: const TextStyle(
                                                    fontSize: 15)),
                                            if ((_balances[cust.id] ?? 0) > 0)
                                              Text(
                                                  Lang.t('due_amount')
                                                      .replaceAll(
                                                          '{amount}',
                                                          taka(_balances[
                                                              cust.id]!)),
                                                  style: const TextStyle(
                                                      fontSize: 16,
                                                      color: Colors.red,
                                                      fontWeight:
                                                          FontWeight.bold)),
                                          ]),
                                    ),
                                  ]),
                                  const SizedBox(height: 10),
                                  OutlinedButton.icon(
                                    onPressed: () => _unarchive(cust),
                                    icon: const Icon(Icons.unarchive, size: 22),
                                    label: Text(
                                        Lang.t('unarchive_customer'),
                                        style: const TextStyle(fontSize: 16)),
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

// ---------------- এন্ট্রির ইতিহাস ----------------

/// এন্ট্রির বিবরণ থেকে ইতিহাস — কে, কখন, আগের/নতুন মান।
Future<void> showEntryHistory(
    BuildContext context, ApiClient api, LedgerEntry entry) async {
  List<EntryHistory> history = [];
  String? error;
  try {
    history = await api.entryHistory(entry.id);
  } catch (e) {
    error = '$e'.replaceFirst('Exception: ', '');
  }
  if (!context.mounted) return;
  String valueLine(String? type, double? amount, String? note, String? date) {
    final parts = <String>[
      if (type != null)
        '${type == 'baki' ? Lang.t('baki') : Lang.t('joma')}'
            '${amount == null ? '' : ' ${taka(amount)}'}',
      if (date != null && date.isNotEmpty) bnDate(parseIso(date)),
      if (note != null && note.isNotEmpty) note,
    ];
    return parts.join(' • ');
  }

  await showDialog(
    context: context,
    builder: (c) => AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(Lang.t('entry_history'),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${entry.customerName} — ${_entryLine(entry)}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                if (error != null)
                  Text(error, style: const TextStyle(fontSize: 16))
                else if (history.isEmpty)
                  Text(Lang.t('entry_history_empty'),
                      style: const TextStyle(fontSize: 16))
                else
                  for (final h in history) ...[
                    Row(children: [
                      Icon(
                          h.action == 'delete'
                              ? Icons.delete_outline
                              : h.action == 'restore'
                                  ? Icons.restore
                                  : Icons.edit,
                          size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(h.actionLabel,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                    ]),
                    if (h.actorName != null && h.actorName!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 30, top: 2),
                        child: Text(
                            Lang.t('history_by')
                                .replaceAll('{name}', h.actorName!),
                            style: const TextStyle(fontSize: 15)),
                      ),
                    if (h.createdAt != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 30, top: 2),
                        child: Text(
                            bnDate(parseIso(h.createdAt!)),
                            style: const TextStyle(
                                fontSize: 14, color: Colors.grey)),
                      ),
                    if (valueLine(h.oldType, h.oldAmount, h.oldNote, h.oldDate)
                        .isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 30, top: 2),
                        child: Text(
                            Lang.t('history_before').replaceAll(
                                '{value}',
                                valueLine(h.oldType, h.oldAmount, h.oldNote,
                                    h.oldDate)),
                            style: const TextStyle(fontSize: 15)),
                      ),
                    if (valueLine(h.newType, h.newAmount, h.newNote, h.newDate)
                        .isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 30, top: 2),
                        child: Text(
                            Lang.t('history_after').replaceAll(
                                '{value}',
                                valueLine(h.newType, h.newAmount, h.newNote,
                                    h.newDate)),
                            style: const TextStyle(fontSize: 15)),
                      ),
                    const SizedBox(height: 14),
                  ],
              ]),
        ),
      ),
      actions: [
        FilledButton(
            onPressed: () => Navigator.pop(c),
            child: Text(Lang.t('ok'), style: const TextStyle(fontSize: 16))),
      ],
    ),
  );
}

// ---------------- পিন রিকভারি ----------------

/// লগইন পর্দা থেকে "পিন ভুলে গেছেন?" — নম্বর দিলে কোড যায়
/// (WhatsApp primary, না গেলে SMS), কোড বসিয়ে নতুন পিন।
class ForgotPinScreen extends StatefulWidget {
  final ApiClient api;
  const ForgotPinScreen({super.key, required this.api});

  @override
  State<ForgotPinScreen> createState() => _ForgotPinScreenState();
}

class _ForgotPinScreenState extends State<ForgotPinScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _newPin = TextEditingController();
  bool _busy = false;
  bool _codeSent = false;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _newPin.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final phone = _phone.text.trim();
    if (phone.length < 11) {
      _snack(context, Lang.t('enter_mobile_pin'));
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.api.forgotPin(phone);
      if (mounted) {
        setState(() => _codeSent = true);
        _snack(context, Lang.t('forgot_pin_sent'));
      }
    } catch (e) {
      if (mounted) _snack(context, '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    final phone = _phone.text.trim();
    final code = _code.text.trim();
    final pin = _newPin.text.trim();
    if (code.length != 6 || pin.length != 4) {
      _snack(context, Lang.t('enter_mobile_pin'));
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.api.resetPinWithCode(phone, code, pin);
      if (mounted) {
        _snack(context, Lang.t('forgot_pin_done'));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) _snack(context, '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('forgot_pin_title'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ResponsiveBody(
        maxWidth: 480,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.lock_reset,
                    size: 64, color: Color(0xFFC9A227)),
                const SizedBox(height: 16),
                Text(Lang.t('forgot_pin_body'),
                    style: const TextStyle(fontSize: 16)),
                const SizedBox(height: 20),
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                      labelText: Lang.t('mobile_number'),
                      border: const OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _sendCode,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: _busy && !_codeSent
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                                color: Colors.white))
                        : Text(
                            Lang.t(_codeSent
                                ? 'forgot_pin_resend'
                                : 'forgot_pin_send'),
                            style: const TextStyle(fontSize: 18)),
                  ),
                ),
                if (_codeSent) ...[
                  const SizedBox(height: 24),
                  TextField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: InputDecoration(
                        labelText: Lang.t('forgot_pin_code'),
                        border: const OutlineInputBorder(),
                        counterText: ''),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _newPin,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    obscureText: true,
                    decoration: InputDecoration(
                        labelText: Lang.t('forgot_pin_new'),
                        border: const OutlineInputBorder(),
                        counterText: ''),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _reset,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(Lang.t('forgot_pin_reset'),
                          style: const TextStyle(fontSize: 18)),
                    ),
                  ),
                ],
              ]),
        ),
      ),
    );
  }
}
