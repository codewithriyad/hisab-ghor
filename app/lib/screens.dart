import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'lang.dart';
import 'local_db.dart';
import 'models.dart';
import 'pdf_share.dart';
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
      snack(context, Lang.t('enter_mobile_pin'));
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
        snack(context, Lang.t('offline_mode'));
        widget.onLoggedIn(user);
      } else {
        snack(context, Lang.t('login_failed'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
            Text(Lang.t('app_name'), textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
            Text(Lang.t('app_tagline'),
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 32),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: Lang.t('mobile_number'), border: const OutlineInputBorder(), prefixText: ''),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pin,
              keyboardType: TextInputType.number,
              maxLength: 4,
              obscureText: true,
              decoration: InputDecoration(labelText: Lang.t('pin_4digit'), border: const OutlineInputBorder(), counterText: ''),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _login,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: _busy
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white))
                    : Text(Lang.t('login'), style: const TextStyle(fontSize: 18)),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => RegisterScreen(api: widget.api, onLoggedIn: widget.onLoggedIn),
                ),
              ),
              child: Text(Lang.t('create_account'), style: const TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 8),
            Text(Lang.t('server_label').replaceAll('{url}', widget.api.baseUrl),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ]),
        ),
      ),
    );
  }
}

// ---------------- নিজে নিজে অ্যাকাউন্ট খোলা ----------------

class RegisterScreen extends StatefulWidget {
  final ApiClient api;
  final ValueChanged<AppUser> onLoggedIn;
  const RegisterScreen({super.key, required this.api, required this.onLoggedIn});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _pin = TextEditingController();
  final _pin2 = TextEditingController();
  final _shopName = TextEditingController();
  String _role = 'customer';
  List<Map<String, dynamic>> _shops = [];
  String? _shopId;
  bool _shopsLoading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadShops();
  }

  Future<void> _loadShops() async {
    try {
      _shops = await widget.api.listShops();
    } catch (_) {
      _shops = [];
    }
    if (mounted) setState(() => _shopsLoading = false);
  }

  String _err(Object e) => e.toString().replaceFirst('Exception: ', '');

  Future<void> _register() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final pin = _pin.text.trim();
    if (name.isEmpty) { snack(context, Lang.t('enter_name')); return; }
    if (!RegExp(r'^01[3-9]\d{8}$').hasMatch(phone)) { snack(context, Lang.t('enter_valid_mobile')); return; }
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) { snack(context, Lang.t('enter_pin')); return; }
    if (pin != _pin2.text.trim()) { snack(context, Lang.t('pin_mismatch')); return; }
    if (_role == 'shopkeeper' && _shopName.text.trim().isEmpty) { snack(context, Lang.t('enter_shop_name')); return; }
    if (_role == 'customer' && _shopId == null) { snack(context, Lang.t('choose_shop')); return; }
    setState(() => _busy = true);
    try {
      final user = await widget.api.register(
        name: name, phone: phone, pin: pin, role: _role,
        shopName: _role == 'shopkeeper' ? _shopName.text.trim() : null,
        shopkeeperId: _role == 'customer' ? _shopId : null,
      );
      await LocalDb.saveUsers([user]);
      if (!mounted) return;
      Navigator.pop(context);
      widget.onLoggedIn(user);
    } catch (e) {
      snack(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(Lang.t('create_account'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'customer', label: Text(Lang.t('customer'))),
                ButtonSegment(value: 'shopkeeper', label: Text(Lang.t('shopkeeper'))),
              ],
              selected: {_role},
              onSelectionChanged: (s) => setState(() => _role = s.first),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: Lang.t('your_name'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: Lang.t('mobile_number'), border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pin,
              keyboardType: TextInputType.number,
              maxLength: 4,
              obscureText: true,
              decoration: InputDecoration(labelText: Lang.t('pin_4digit'), border: const OutlineInputBorder(), counterText: ''),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pin2,
              keyboardType: TextInputType.number,
              maxLength: 4,
              obscureText: true,
              decoration: InputDecoration(labelText: Lang.t('pin_again'), border: const OutlineInputBorder(), counterText: ''),
            ),
            if (_role == 'shopkeeper') ...[
              const SizedBox(height: 12),
              TextField(
                controller: _shopName,
                decoration: InputDecoration(labelText: Lang.t('shop_name'), border: const OutlineInputBorder()),
              ),
            ],
            if (_role == 'customer') ...[
              const SizedBox(height: 12),
              if (_shopsLoading)
                const Center(child: CircularProgressIndicator())
              else if (_shops.isEmpty)
                Text(Lang.t('no_shops_yet'),
                    style: const TextStyle(color: Colors.grey))
              else
                DropdownButtonFormField<String>(
                  value: _shopId,
                  decoration: InputDecoration(labelText: Lang.t('which_shop'), border: const OutlineInputBorder()),
                  items: _shops.map((s) => DropdownMenuItem<String>(
                    value: '${s['id']}',
                    child: Text('${s['shop_name'] ?? s['name']} — ${s['name']}'),
                  )).toList(),
                  onChanged: (v) => setState(() => _shopId = v),
                ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _register,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: _busy
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white))
                    : Text(Lang.t('open_account'), style: const TextStyle(fontSize: 18)),
              ),
            ),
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
  // জমার মাধ্যম — শুধু জমা দিলে দেখায়: ক্যাশ / বিকাশ / নগদ।
  var method = existing?.paymentMethod ?? 'cash';
  var date = existing == null ? DateTime.now() : parseIso(existing.date);
  var saved = false;
  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, setS) => AlertDialog(
          title: Text(existing == null ? Lang.t('new_entry').replaceAll('{name}', customer.name) : Lang.t('edit_entry')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'baki', label: Text(Lang.t('baki_took'))),
                  ButtonSegment(value: 'joma', label: Text(Lang.t('joma_gave'))),
                ],
                selected: {type},
                onSelectionChanged: (s) => setS(() => type = s.first),
              ),
              const SizedBox(height: 12),
              if (type == 'joma') ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(Lang.t('how_paid'), style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'cash', label: Text(Lang.t('pay_cash'))),
                    ButtonSegment(value: 'bkash', label: Text(Lang.t('pay_bkash'))),
                    ButtonSegment(value: 'nagad', label: Text(Lang.t('pay_nagad'))),
                  ],
                  selected: {method},
                  onSelectionChanged: (s) => setS(() => method = s.first),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: Lang.t('amount'), border: const OutlineInputBorder(), prefixText: '৳ '),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(Lang.t('date')),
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
                decoration: InputDecoration(labelText: Lang.t('note_label'), border: const OutlineInputBorder()),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(Lang.t('cancel'))),
            FilledButton(
              onPressed: () async {
                final amount = double.tryParse(amountCtrl.text.trim());
                if (amount == null || amount <= 0) {
                  snack(c, Lang.t('enter_amount'));
                  return;
                }
                final body = {
                  'customer_id': customer.id,
                  'type': type,
                  'amount': amount,
                  'date': isoDate(date),
                  'note': noteCtrl.text.trim(),
                  if (type == 'joma') 'payment_method': method,
                };
                try {
                  if (existing == null) {
                    final created = await api.createLedger(body);
                    await LocalDb.insertLedgerLocal(created);
                  } else {
                    await api.updateLedger(existing.id, body);
                    await LocalDb.insertLedgerLocal(LedgerEntry.fromJson({...body, 'id': existing.id, 'customer_name': customer.name, 'created_by': existing.createdBy}));
                  }
                  snack(c, Lang.t('saved_server'));
                } catch (_) {
                  // অফলাইন: লোকালে রাখো, কিউয়ে দাও — অনলাইনে এলে সিঙ্ক হবে।
                  final localId = existing?.id ?? 'local-${DateTime.now().millisecondsSinceEpoch}';
                  await LocalDb.insertLedgerLocal(LedgerEntry(
                    id: localId, customerId: customer.id, customerName: customer.name,
                    type: type, amount: amount, date: isoDate(date),
                    note: noteCtrl.text.trim(), createdBy: me.id, pendingSync: true,
                    paymentMethod: type == 'joma' ? method : null,
                  ));
                  await LocalDb.enqueue(existing == null ? 'ledger.create' : 'ledger.update',
                      {...body, 'local_id': localId, 'id': localId});
                  snack(c, Lang.t('saved_offline'));
                }
                saved = true;
                if (c.mounted) Navigator.pop(c);
              },
              child: Text(Lang.t('save')),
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
  // মাসের ফিল্টার: 'all' মানে সব মাস; নাহলে 'yyyy-MM' চাবি।
  String _monthFilter = 'all';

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
        title: Text(Lang.t('delete_entry_title')),
        content: Text('${e.isBaki ? Lang.t('baki') : Lang.t('joma')} ${taka(e.amount)} — ${bnDate(parseIso(e.date))}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(Lang.t('no'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(Lang.t('yes_delete'))),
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

  // দোকানদার/মালিক সব এন্ট্রি এডিট করতে পারে (কাস্টমারের ভুল
  // এন্ট্রিও সঠিক করতে পারে); কাস্টমার শুধু নিজের দেওয়া এন্ট্রি।
  bool _canEditEntry(LedgerEntry e) =>
      widget.me.isOwner || widget.me.isShopkeeper || e.createdBy == widget.me.id;

  @override
  Widget build(BuildContext context) {
    final totals = Totals.fromEntries(_entries);
    // মাসের ফিল্টার — কার্ডগুলো সবসময় মোট (সব মাসের) হিসাব দেখায়,
    // শুধু নিচের তালিকাটা ফিল্টার হয়।
    final months = <String>{};
    for (final e in _entries) {
      months.add(monthKey(parseIso(e.date)));
    }
    final monthList = months.toList()..sort((a, b) => b.compareTo(a));
    final visible = _monthFilter == 'all'
        ? _entries
        : _entries.where((e) => monthKey(parseIso(e.date)) == _monthFilter).toList();
    // যোগ করার বোতাম এখানেই থাকে — সংরক্ষণ হলে সাথে সাথে _load()
    // চলে, তাই নতুন এন্ট্রি দেখতে লগআউট-লগইন লাগে না।
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          if (await showEntryDialog(context, widget.api, widget.me, widget.customer)) _load();
        },
        icon: const Icon(Icons.add),
        label: Text(Lang.t('add_entry')),
      ),
      body: Column(children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Expanded(child: _sumCard(Lang.t('total_baki'), totals.totalBaki, Colors.red)),
          const SizedBox(width: 10),
          Expanded(child: _sumCard(Lang.t('total_joma'), totals.totalJoma, Colors.green)),
          const SizedBox(width: 10),
          Expanded(child: _sumCard(Lang.t('balance_due'), totals.balance, Colors.orange)),
        ]),
      ),
      if (monthList.length > 1)
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(Lang.t('all_months')),
                  selected: _monthFilter == 'all',
                  onSelected: (_) => setState(() => _monthFilter = 'all'),
                ),
              ),
              for (final m in monthList)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(bnMonthYear(DateTime.parse('$m-01'))),
                    selected: _monthFilter == m,
                    onSelected: (_) => setState(() => _monthFilter = m),
                  ),
                ),
            ],
          ),
        ),
      // পুরো হিসাব PDF করে পাঠানো (WhatsApp/শেয়ার)।
      if (_entries.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CustomerPdfPreviewScreen(
                      customer: widget.customer,
                      entries: _entries,
                      shopName: widget.me.shopName ?? widget.me.name,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.picture_as_pdf, size: 20),
              label: Text(Lang.t('send_pdf')),
            ),
          ),
        ),
      if (_loading) const LinearProgressIndicator(),
      Expanded(
        child: visible.isEmpty
            ? Center(child: Text(Lang.t('no_entries')))
            : ListView.builder(
                itemCount: visible.length,
                itemBuilder: (c, i) {
                  final e = visible[i];
                  return ListTile(
                    leading: CircleAvatar(
                      radius: 28,
                      backgroundColor: e.isBaki ? Colors.red.shade100 : Colors.green.shade100,
                      child: Icon(e.isBaki ? Icons.shopping_bag : Icons.payments,
                          size: 28, color: e.isBaki ? Colors.red : Colors.green),
                    ),
                    title: Text('${e.isBaki ? Lang.t('baki') : Lang.t('joma')}  ${taka(e.amount)}${e.pendingSync ? '  • ${Lang.t('sync_pending')}' : ''}'),
                    subtitle: Text('${bnDate(parseIso(e.date))}'
                        '${e.paymentMethodBn.isEmpty ? '' : ' • ${e.paymentMethodBn}'}'
                        '${e.note.isEmpty ? '' : ' — ${e.note}'}'),
                    trailing: _canEditEntry(e)
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(icon: const Icon(Icons.edit, size: 26), onPressed: () async {
                              if (await showEntryDialog(context, widget.api, widget.me, widget.customer, existing: e)) _load();
                            }),
                            IconButton(icon: const Icon(Icons.delete, size: 26, color: Colors.red), onPressed: () => _delete(e)),
                          ])
                        : null,
                  );
                },
              ),
      ),
      ]),
    );
  }

  Widget _sumCard(String label, double amount, Color color) => Container(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
        decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Text(label, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(taka(amount), style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 30)),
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
    // যোগ করার বোতাম LedgerView-এর ভিতরেই আছে (সংরক্ষণের পর সাথে সাথে রিফ্রেশ হয়)।
    return LedgerView(api: api, me: me, customer: me);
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
  // সবচেয়ে পুরনো বাকির তারিখ — ৩০ দিনের বেশি হলে "পুরনো বকেয়া" চিহ্ন।
  Map<String, DateTime?> _oldestBaki = {};
  String _q = '';
  // সাজানো: true = বাকি বেশি যাদের তারা উপরে, false = নাম অনুযায়ী।
  bool _sortByDue = true;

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
    final oldestBaki = <String, DateTime?>{};
    for (final c in list) {
      final entries = await LocalDb.ledgerFor(widget.me, customerId: c.id);
      totals[c.id] = Totals.fromEntries(entries);
      DateTime? oldest;
      for (final e in entries) {
        if (!e.isBaki) continue;
        final d = parseIso(e.date);
        if (oldest == null || d.isBefore(oldest)) oldest = d;
      }
      oldestBaki[c.id] = oldest;
    }
    if (mounted) setState(() { _customers = list; _totals = totals; _oldestBaki = oldestBaki; });
  }

  Future<void> _createCustomer() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final pinCtrl = TextEditingController(text: '1234');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(Lang.t('new_customer')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nameCtrl, decoration: InputDecoration(labelText: Lang.t('name'), border: const OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: Lang.t('mobile_number'), border: const OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: pinCtrl, keyboardType: TextInputType.number, maxLength: 4, decoration: InputDecoration(labelText: Lang.t('pin_label'), border: const OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(Lang.t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(Lang.t('create'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.createUser({
        'name': nameCtrl.text.trim(), 'phone': phoneCtrl.text.trim(),
        'pin': pinCtrl.text.trim(), 'role': 'customer', 'shopkeeper_id': widget.me.id,
      });
      snack(context, Lang.t('customer_created'));
    } catch (e) {
      snack(context, Lang.t('customer_create_failed').replaceAll('{error}', '$e'));
    }
    _load();
  }

  /// বাকির রিমাইন্ডার — SMS বা WhatsApp-এ তৈরি মেসেজ খুলে দেয়।
  Future<void> _remind(BuildContext context, AppUser cust, double balance) async {
    final shop = widget.me.shopName ?? widget.me.name;
    final msg = Lang.t('remind_msg')
        .replaceAll('{name}', cust.name)
        .replaceAll('{shop}', shop)
        .replaceAll('{amount}', taka(balance));
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(Lang.t('remind_title')),
        content: Text(msg),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(Lang.t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, 'sms'), child: Text(Lang.t('send_sms'))),
          FilledButton(onPressed: () => Navigator.pop(c, 'wa'), child: Text(Lang.t('whatsapp'))),
        ],
      ),
    );
    if (choice == null) return;
    final phone = cust.phone.replaceAll(RegExp(r'[^0-9]'), '');
    final encoded = Uri.encodeComponent(msg);
    final uri = choice == 'sms'
        ? Uri.parse('sms:$phone?body=$encoded')
        : Uri.parse(
            'https://wa.me/88${phone.startsWith('0') ? phone.substring(1) : phone}?text=$encoded');
    if (!await launchUrl(uri)) {
      if (context.mounted) snack(context, Lang.t('msg_app_failed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _customers.where((c) =>
        _q.isEmpty || c.name.contains(_q) || c.phone.contains(_q)).toList();
    // সাজানো: বাকি বেশি প্রথমে, নাহলে নাম অনুযায়ী।
    if (_sortByDue) {
      filtered.sort((a, b) =>
          ((_totals[b.id] ?? const Totals(0, 0)).balance)
              .compareTo((_totals[a.id] ?? const Totals(0, 0)).balance));
    } else {
      filtered.sort((a, b) => a.name.compareTo(b.name));
    }
    return Scaffold(
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: Lang.t('search_hint'), border: const OutlineInputBorder()),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(children: [
            ChoiceChip(
              label: Text(Lang.t('sort_due')),
              selected: _sortByDue,
              onSelected: (_) => setState(() => _sortByDue = true),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: Text(Lang.t('sort_name')),
              selected: !_sortByDue,
              onSelected: (_) => setState(() => _sortByDue = false),
            ),
          ]),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(child: Text(Lang.t('no_customers')))
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (c, i) {
                    final cust = filtered[i];
                    final t = _totals[cust.id] ?? const Totals(0, 0);
                    // পুরনো বকেয়া: বাকি আছে আর সবচেয়ে পুরনো বাকি ৩০ দিনের বেশি আগের।
                    final oldest = _oldestBaki[cust.id];
                    final oldDays = oldest == null
                        ? 0
                        : DateTime.now().difference(oldest).inDays;
                    final isOldDue = t.balance > 0 && oldDays > 30;
                    return ListTile(
                      leading: CircleAvatar(radius: 28, child: Text(cust.name.isEmpty ? '?' : cust.name.characters.first, style: const TextStyle(fontSize: 20))),
                      title: Row(children: [
                        Flexible(child: Text(cust.name, overflow: TextOverflow.ellipsis)),
                        if (isOldDue) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                                color: Colors.red.shade100,
                                borderRadius: BorderRadius.circular(8)),
                            child: Text(Lang.t('old_due_days').replaceAll('{days}', bn('$oldDays')),
                                style: TextStyle(color: Colors.red.shade800, fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ]),
                      subtitle: Text(bn(cust.phone)),
                      trailing: Text(Lang.t('due_amount').replaceAll('{amount}', taka(t.balance)),
                          style: TextStyle(color: t.balance > 0 ? Colors.red : Colors.green, fontWeight: FontWeight.bold)),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            appBar: AppBar(
                              title: Text(cust.name),
                              actions: [
                                if (t.balance > 0)
                                  IconButton(
                                    iconSize: 28,
                                    icon: const Icon(Icons.message),
                                    tooltip: Lang.t('remind_tooltip'),
                                    onPressed: () => _remind(context, cust, t.balance),
                                  ),
                              ],
                            ),
                            // যোগ করার বোতাম LedgerView-এর ভিতরেই আছে।
                            body: LedgerView(api: widget.api, me: widget.me, customer: cust),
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
        label: Text(Lang.t('new_customer')),
      ),
    );
  }
}
