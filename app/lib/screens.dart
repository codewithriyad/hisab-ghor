import 'package:flutter/material.dart';
import 'api.dart';
import 'local_db.dart';
import 'models.dart';
import 'utils.dart';

void snack(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

// ---------------- লগইন ----------------

class LoginScreen extends StatefulWidget {
  final ApiClient api;
  final ValueChanged<AppUser> onLoggedIn;
  const LoginScreen({super.key, required this.api, required this.onLoggedIn});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _pin = TextEditingController();
  bool _busy = false;

  Future<void> _login() async {
    final phone = _phone.text.trim();
    final pin = _pin.text.trim();
    if (phone.length < 11 || pin.length != 4) {
      snack(context, 'মোবাইল নম্বর ও ৪ সংখ্যার পিন দিন');
      return;
    }
    setState(() => _busy = true);
    try {
      final user = await widget.api.login(phone, pin);
      await LocalDb.saveUsers([user]);
      widget.onLoggedIn(user);
    } catch (_) {
      // সার্ভার না পেলে লোকাল ক্যাশে লগইন (অফলাইন মোড)
      final user = await LocalDb.localLogin(phone, pin);
      if (user != null) {
        snack(context, 'সার্ভার পাওয়া যায়নি — অফলাইন মোডে ঢুকছেন');
        widget.onLoggedIn(user);
      } else {
        snack(context, 'মোবাইল নম্বর বা পিন ভুল, অথবা সার্ভার বন্ধ আছে');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fill(String phone) {
    _phone.text = phone;
    _pin.text = '1234';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 40),
            const Icon(Icons.book, size: 64, color: Color(0xFF0E7C5B)),
            const SizedBox(height: 12),
            const Text('হিসাব ঘর', textAlign: TextAlign.center,
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
            const Text('দোকানের বাকি খাতা — যার যার হিসাব তার তার',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 32),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'মোবাইল নম্বর', border: OutlineInputBorder(), prefixText: ''),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pin,
              keyboardType: TextInputType.number,
              maxLength: 4,
              obscureText: true,
              decoration: const InputDecoration(labelText: '৪ সংখ্যার পিন', border: OutlineInputBorder(), counterText: ''),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _login,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: _busy
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white))
                    : const Text('লগইন করুন', style: TextStyle(fontSize: 18)),
              ),
            ),
            const SizedBox(height: 24),
            const Text('ডেমো অ্যাকাউন্ট (পিন ১২৩৪) — চাপ দিলে বসে যাবে:',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              ActionChip(label: const Text('সুপার অ্যাডমিন'), onPressed: () => _fill('01700000000')),
              ActionChip(label: const Text('দোকানদার'), onPressed: () => _fill('01711111111')),
              ActionChip(label: const Text('কাস্টমার (রহিম)'), onPressed: () => _fill('01722222222')),
            ]),
            const SizedBox(height: 16),
            Text('সার্ভার: ${widget.api.baseUrl}\nসার্ভার না থাকলে অফলাইন মোডে ডেমো ডাটা দিয়ে চলবে।',
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ]),
        ),
      ),
    );
  }
}

// ---------------- এন্ট্রি যোগ/এডিট ----------------

Future<bool> showEntryDialog(BuildContext context, ApiClient api, AppUser me,
    AppUser customer, {LedgerEntry? existing}) async {
  final amountCtrl = TextEditingController(text: existing == null ? '' : existing.amount.toStringAsFixed(0));
  final noteCtrl = TextEditingController(text: existing?.note ?? '');
  var type = existing?.type ?? 'baki';
  var date = existing == null ? DateTime.now() : parseIso(existing.date);
  var saved = false;
  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, setS) => AlertDialog(
          title: Text(existing == null ? 'নতুন এন্ট্রি — ${customer.name}' : 'এন্ট্রি এডিট করুন'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'baki', label: Text('বাকি নিলো')),
                  ButtonSegment(value: 'joma', label: Text('জমা দিলো')),
                ],
                selected: {type},
                onSelectionChanged: (s) => setS(() => type = s.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'টাকার পরিমাণ', border: OutlineInputBorder(), prefixText: '৳ '),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('তারিখ'),
                subtitle: Text(bnDate(date)),
                trailing: const Icon(Icons.calendar_today),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: c, initialDate: date,
                    firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (picked != null) setS(() => date = picked);
                },
              ),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'কী বাবদ / নোট', border: OutlineInputBorder()),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('বাতিল')),
            FilledButton(
              onPressed: () async {
                final amount = double.tryParse(amountCtrl.text.trim());
                if (amount == null || amount <= 0) {
                  snack(c, 'সঠিক টাকার পরিমাণ দিন');
                  return;
                }
                final body = {
                  'customer_id': customer.id,
                  'type': type,
                  'amount': amount,
                  'date': isoDate(date),
                  'note': noteCtrl.text.trim(),
                };
                try {
                  if (existing == null) {
                    final created = await api.createLedger(body);
                    await LocalDb.insertLedgerLocal(created);
                  } else {
                    await api.updateLedger(existing.id, body);
                    await LocalDb.insertLedgerLocal(LedgerEntry.fromJson({...body, 'id': existing.id, 'customer_name': customer.name}));
                  }
                  snack(c, 'সার্ভারে সংরক্ষিত হয়েছে');
                } catch (_) {
                  // অফলাইন: লোকালে রাখো, কিউয়ে দাও — অনলাইনে এলে সিঙ্ক হবে।
                  final localId = existing?.id ?? 'local-${DateTime.now().millisecondsSinceEpoch}';
                  await LocalDb.insertLedgerLocal(LedgerEntry(
                    id: localId, customerId: customer.id, customerName: customer.name,
                    type: type, amount: amount, date: isoDate(date),
                    note: noteCtrl.text.trim(), createdBy: me.id, pendingSync: true,
                  ));
                  await LocalDb.enqueue(existing == null ? 'ledger.create' : 'ledger.update',
                      {...body, 'local_id': localId, 'id': localId});
                  snack(c, 'অফলাইনে সংরক্ষিত — অনলাইনে এলে সার্ভারে যাবে');
                }
                saved = true;
                if (c.mounted) Navigator.pop(c);
              },
              child: const Text('সংরক্ষণ করুন'),
            ),
          ],
        )),
  );
  return saved;
}

// ---------------- লেজার ভিউ ----------------

class LedgerView extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  final AppUser customer;
  const LedgerView({super.key, required this.api, required this.me, required this.customer});
  @override
  State<LedgerView> createState() => _LedgerViewState();
}

class _LedgerViewState extends State<LedgerView> {
  List<LedgerEntry> _entries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final local = await LocalDb.ledgerFor(widget.me, customerId: widget.customer.id);
    if (mounted) setState(() { _entries = local; _loading = false; });
    try {
      final fromServer = await widget.api.listLedger(customerId: widget.customer.id);
      await LocalDb.replaceLedger(fromServer);
      final fresh = await LocalDb.ledgerFor(widget.me, customerId: widget.customer.id);
      if (mounted) setState(() => _entries = fresh);
    } catch (_) {/* অফলাইন — ক্যাশই দেখাও */}
  }

  Future<void> _delete(LedgerEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('এন্ট্রি মুছবেন?'),
        content: Text('${e.isBaki ? 'বাকি' : 'জমা'} ${taka(e.amount)} — ${bnDate(parseIso(e.date))}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('না')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('হ্যাঁ, মুছুন')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.deleteLedger(e.id);
    } catch (_) {
      await LocalDb.enqueue('ledger.delete', {'id': e.id});
    }
    await LocalDb.deleteLedgerLocal(e.id);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final totals = Totals.fromEntries(_entries);
    final canEdit = widget.me.isAdmin || widget.me.isShopkeeper || widget.me.id == widget.customer.id;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(child: _sumCard('মোট বাকি', totals.totalBaki, Colors.red)),
          const SizedBox(width: 8),
          Expanded(child: _sumCard('মোট জমা', totals.totalJoma, Colors.green)),
          const SizedBox(width: 8),
          Expanded(child: _sumCard('বাকি আছে', totals.balance, Colors.orange)),
        ]),
      ),
      if (_loading) const LinearProgressIndicator(),
      Expanded(
        child: _entries.isEmpty
            ? const Center(child: Text('কোনো এন্ট্রি নেই'))
            : ListView.builder(
                itemCount: _entries.length,
                itemBuilder: (c, i) {
                  final e = _entries[i];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: e.isBaki ? Colors.red.shade100 : Colors.green.shade100,
                      child: Icon(e.isBaki ? Icons.shopping_bag : Icons.payments,
                          color: e.isBaki ? Colors.red : Colors.green),
                    ),
                    title: Text('${e.isBaki ? 'বাকি' : 'জমা'}  ${taka(e.amount)}${e.pendingSync ? '  • সিঙ্ক বাকি' : ''}'),
                    subtitle: Text('${bnDate(parseIso(e.date))}${e.note.isEmpty ? '' : ' — ${e.note}'}'),
                    trailing: canEdit
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(icon: const Icon(Icons.edit, size: 20), onPressed: () async {
                              if (await showEntryDialog(context, widget.api, widget.me, widget.customer, existing: e)) _load();
                            }),
                            IconButton(icon: const Icon(Icons.delete, size: 20, color: Colors.red), onPressed: () => _delete(e)),
                          ])
                        : null,
                  );
                },
              ),
      ),
    ]);
  }

  Widget _sumCard(String label, double amount, Color color) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          Text(label, style: TextStyle(color: color, fontSize: 12)),
          Text(taka(amount), style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16)),
        ]),
      );
}

// ---------------- কাস্টমার হোম ----------------

class CustomerHome extends StatelessWidget {
  final ApiClient api;
  final AppUser me;
  const CustomerHome({super.key, required this.api, required this.me});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LedgerView(api: api, me: me, customer: me),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          // কাস্টমার নিজের লেজারে এন্ট্রি যোগ করতে পারে; দোকানদারও পরে দেখবে।
          await showEntryDialog(context, api, me, me);
        },
        icon: const Icon(Icons.add),
        label: const Text('বাকি / জমা যোগ করুন'),
      ),
    );
  }
}

// ---------------- দোকানদার হোম ----------------

class ShopkeeperHome extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const ShopkeeperHome({super.key, required this.api, required this.me});
  @override
  State<ShopkeeperHome> createState() => _ShopkeeperHomeState();
}

class _ShopkeeperHomeState extends State<ShopkeeperHome> {
  List<AppUser> _customers = [];
  Map<String, Totals> _totals = {};
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<AppUser> list;
    try {
      list = await widget.api.listCustomers();
      await LocalDb.saveUsers(list);
    } catch (_) {
      list = await LocalDb.customersFor(widget.me);
    }
    final totals = <String, Totals>{};
    for (final c in list) {
      final entries = await LocalDb.ledgerFor(widget.me, customerId: c.id);
      totals[c.id] = Totals.fromEntries(entries);
    }
    if (mounted) setState(() { _customers = list; _totals = totals; });
  }

  Future<void> _createCustomer() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final pinCtrl = TextEditingController(text: '1234');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('নতুন কাস্টমার'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'নাম', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'মোবাইল নম্বর', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: pinCtrl, keyboardType: TextInputType.number, maxLength: 4, decoration: const InputDecoration(labelText: 'পিন (৪ সংখ্যা)', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('তৈরি করুন')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.createUser({
        'name': nameCtrl.text.trim(), 'phone': phoneCtrl.text.trim(),
        'pin': pinCtrl.text.trim(), 'role': 'customer', 'shopkeeper_id': widget.me.id,
      });
      snack(context, 'কাস্টমার তৈরি হয়েছে');
    } catch (e) {
      snack(context, 'সার্ভারে তৈরি হয়নি: $e — অফলাইনে কাস্টমার যোগ করা যায় না, সার্ভার চালু করুন');
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _customers.where((c) =>
        _q.isEmpty || c.name.contains(_q) || c.phone.contains(_q)).toList();
    return Scaffold(
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'কাস্টমারের নাম বা নম্বর খুঁজুন', border: OutlineInputBorder()),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('কোনো কাস্টমার নেই'))
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (c, i) {
                    final cust = filtered[i];
                    final t = _totals[cust.id] ?? const Totals(0, 0);
                    return ListTile(
                      leading: CircleAvatar(child: Text(cust.name.isEmpty ? '?' : cust.name.characters.first)),
                      title: Text(cust.name),
                      subtitle: Text(bn(cust.phone)),
                      trailing: Text('বাকি ${taka(t.balance)}',
                          style: TextStyle(color: t.balance > 0 ? Colors.red : Colors.green, fontWeight: FontWeight.bold)),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: Text(cust.name)),
                            body: LedgerView(api: widget.api, me: widget.me, customer: cust),
                            floatingActionButton: FloatingActionButton.extended(
                              onPressed: () async {
                                await showEntryDialog(context, widget.api, widget.me, cust);
                              },
                              icon: const Icon(Icons.add),
                              label: const Text('বাকি / জমা যোগ করুন'),
                            ),
                          ),
                        ),
                      ).then((_) => _load()),
                    );
                  },
                ),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createCustomer,
        icon: const Icon(Icons.person_add),
        label: const Text('নতুন কাস্টমার'),
      ),
    );
  }
}

// ---------------- সুপার অ্যাডমিন হোম ----------------

class AdminHome extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const AdminHome({super.key, required this.api, required this.me});
  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  List<AppUser> _users = [];
  Map<String, dynamic> _dash = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _dash = await widget.api.dashboard();
      _users = await widget.api.listUsers();
      await LocalDb.saveUsers(_users);
    } catch (_) {
      _users = await LocalDb.allUsers();
    }
    if (mounted) setState(() {});
  }

  Future<void> _editUser(AppUser u) async {
    final nameCtrl = TextEditingController(text: u.name);
    final phoneCtrl = TextEditingController(text: u.phone);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('এডিট — ${u.roleBn}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'নাম', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'মোবাইল নম্বর', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('সংরক্ষণ')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.updateUser(u.id, {'name': nameCtrl.text.trim(), 'phone': phoneCtrl.text.trim()});
      snack(context, 'আপডেট হয়েছে');
    } catch (e) {
      snack(context, 'সার্ভার ত্রুটি: $e');
    }
    _load();
  }

  Future<void> _resetPin(AppUser u) async {
    try {
      await widget.api.resetPin(u.id, '1234');
      snack(context, '${u.name}-এর পিন ১২৩৪ করা হয়েছে');
    } catch (e) {
      snack(context, 'সার্ভার ত্রুটি: $e');
    }
  }

  Future<void> _deleteUser(AppUser u) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ব্যবহারকারী মুছবেন?'),
        content: Text('${u.name} (${u.roleBn})-এর অ্যাকাউন্ট ও তার লেজার মুছে যাবে।'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('না')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('হ্যাঁ, মুছুন')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.deleteUser(u.id);
      snack(context, 'মুছে ফেলা হয়েছে');
    } catch (e) {
      snack(context, 'সার্ভার ত্রুটি: $e');
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final customers = _users.where((u) => u.isCustomer).toList();
    final shops = _users.where((u) => u.isShopkeeper).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(12), children: [
        Row(children: [
          Expanded(child: _dashCard('কাস্টমার', bn('${_dash['total_customers'] ?? customers.length}'), Colors.blue)),
          const SizedBox(width: 8),
          Expanded(child: _dashCard('দোকানদার', bn('${_dash['total_shopkeepers'] ?? shops.length}'), Colors.purple)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _dashCard('মোট বাকি', taka((_dash['total_baki'] as num?)?.toDouble() ?? 0), Colors.red)),
          const SizedBox(width: 8),
          Expanded(child: _dashCard('মোট জমা', taka((_dash['total_joma'] as num?)?.toDouble() ?? 0), Colors.green)),
        ]),
        const SizedBox(height: 16),
        const Text('সব ব্যবহারকারী (এডিট / পিন রিসেট / ডিলিট)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ..._users.map((u) => ListTile(
              leading: CircleAvatar(child: Text(u.name.isEmpty ? '?' : u.name.characters.first)),
              title: Text('${u.name} — ${u.roleBn}'),
              subtitle: Text(bn(u.phone)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(icon: const Icon(Icons.edit, size: 20), onPressed: () => _editUser(u), tooltip: 'এডিট'),
                IconButton(icon: const Icon(Icons.lock_reset, size: 20), onPressed: () => _resetPin(u), tooltip: 'পিন ১২৩৪ করুন'),
                if (u.id != widget.me.id)
                  IconButton(icon: const Icon(Icons.delete, size: 20, color: Colors.red), onPressed: () => _deleteUser(u), tooltip: 'ডিলিট'),
              ]),
            )),
        const SizedBox(height: 16),
        const Text('কাস্টমারের হিস্ট্রি দেখতে নামে চাপ দিন', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ...customers.map((cust) => ListTile(
              leading: const Icon(Icons.person),
              title: Text(cust.name),
              subtitle: Text(bn(cust.phone)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: Text(cust.name)),
                    body: LedgerView(api: widget.api, me: widget.me, customer: cust),
                  ),
                ),
              ),
            )),
      ]),
    );
  }

  Widget _dashCard(String label, String value, Color color) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          Text(label, style: TextStyle(color: color)),
          Text(value, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 18)),
        ]),
      );
}
