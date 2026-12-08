import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'certificate_screen.dart';
import 'day_close_screen.dart';
import 'lang.dart';
import 'local_db.dart';
import 'models.dart';
import 'pdf_share.dart';
import 'printable_views.dart';
import 'profile_photo.dart';
import 'qr_card.dart';
import 'responsive.dart';
import 'score.dart';
import 'sms_service.dart';
import 'utils.dart';

void snack(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

/// চিপের সারির উচ্চতা — ফোনে বড় ফন্ট সেটিং থাকলে চিপ যেন
/// উপর-নিচে কেটে না যায়, উচ্চতা ফন্টের মাপ অনুযায়ী বাড়ে।
double chipRowHeight(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
  return (44 * scale).clamp(44, 64).toDouble();
}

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
        // বড় ডিসপ্লেতে ফর্ম মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
        child: ResponsiveBody(
          maxWidth: 480,
          child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 40),
            const Icon(Icons.book, size: 64, color: Color(0xFF0E7C5B)),
            const SizedBox(height: 12),
            Text(Lang.t('app_name'), textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
            Text(Lang.t('app_tagline'),
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey, fontSize: 15)),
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
          ]),
          ),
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
  final _shopCode = TextEditingController();
  String _role = 'customer';
  bool _busy = false;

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
    // কাস্টমার দোকান কোড দিয়ে দোকানে যুক্ত হয় — কোড ছাড়া রেজিস্টার হবে না।
    String? code;
    if (_role == 'customer') {
      code = normalizeShopCode(_shopCode.text);
      if (code == null) { snack(context, Lang.t('invalid_shop_code')); return; }
    }
    setState(() => _busy = true);
    try {
      final user = await widget.api.register(
        name: name, phone: phone, pin: pin, role: _role,
        shopName: _role == 'shopkeeper' ? _shopName.text.trim() : null,
        shopCode: _role == 'customer' ? code : null,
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
      appBar: AppBar(
          title: Text(Lang.t('create_account'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: SafeArea(
        // বড় ডিসপ্লেতে ফর্ম মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
        child: ResponsiveBody(
          maxWidth: 480,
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
              TextField(
                controller: _shopCode,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: Lang.t('shop_code'),
                  hintText: 'HG-4821',
                  helperText: Lang.t('shop_code_hint'),
                  border: const OutlineInputBorder(),
                ),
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
  // পেমেন্টের ছবি — শুধু বিকাশ/নগদ জমায় (ক্যাশে ছবি লাগে না)।
  // নতুন এন্ট্রিতেই ছবি দেওয়া যায়; এডিটে ছবি বদলানো যায় না।
  XFile? proofImage;
  var saved = false;
  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, setS) => AlertDialog(
          // ছোট ফোনে ডায়ালগ যেন যথেষ্ট চওড়া হয় (লেবেল কেটে না
          // যায়), বড় ডিসপ্লেতে যেন অস্বাভাবিক টেনে না যায়।
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          title: Text(existing == null ? Lang.t('new_entry').replaceAll('{name}', customer.name) : Lang.t('edit_entry'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<String>(
                segments: [
                  // কাস্টমার নিজের প্যানেলে প্রথম পুরুষে দেখবে
                  // ("বাকি নিলাম"), দোকানদার আগের মতোই।
                  ButtonSegment(value: 'baki', label: Text(Lang.t(me.isCustomer ? 'baki_took_me' : 'baki_took'))),
                  ButtonSegment(value: 'joma', label: Text(Lang.t(me.isCustomer ? 'joma_gave_me' : 'joma_gave'))),
                ],
                selected: {type},
                onSelectionChanged: (s) => setS(() {
                  type = s.first;
                  if (type != 'joma') proofImage = null;
                }),
              ),
              const SizedBox(height: 12),
              if (type == 'joma') ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(Lang.t(me.isCustomer ? 'how_paid_me' : 'how_paid'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'cash', label: Text(Lang.t('pay_cash'))),
                    ButtonSegment(value: 'bkash', label: Text(Lang.t('pay_bkash'))),
                    ButtonSegment(value: 'nagad', label: Text(Lang.t('pay_nagad'))),
                  ],
                  selected: {method},
                  onSelectionChanged: (s) => setS(() {
                    method = s.first;
                    if (method == 'cash') proofImage = null;
                  }),
                ),
                const SizedBox(height: 12),
              ],
              // পেমেন্টের ছবি — শুধু বিকাশ/নগদ জমায়; ক্যাশে এই অপশন
              // একদম থাকে না। গ্যালারি থেকে নেয়, 1280px/JPEG 80-এ ছোট হয়।
              if (type == 'joma' && method != 'cash' && existing == null) ...[
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          final picked = await ImagePicker().pickImage(
                            source: ImageSource.gallery,
                            maxWidth: 1280,
                            maxHeight: 1280,
                            imageQuality: 80,
                          );
                          if (picked != null) setS(() => proofImage = picked);
                        } catch (_) {
                          snack(c, Lang.t('proof_pick_failed'));
                        }
                      },
                      icon: const Icon(Icons.photo),
                      label: Text(proofImage == null
                          ? Lang.t('proof_add')
                          : Lang.t('proof_change'),
                          style: const TextStyle(fontSize: 15)),
                    ),
                  ),
                  if (proofImage != null)
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: Lang.t('proof_remove'),
                      onPressed: () => setS(() => proofImage = null),
                    ),
                ]),
                if (proofImage != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(File(proofImage!.path),
                        height: 120, width: double.infinity, fit: BoxFit.cover),
                  ),
                ],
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
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(Lang.t('cancel'), style: const TextStyle(fontSize: 16))),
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
                // পেমেন্টের ছবি — শুধু বিকাশ/নগদ জমায় সার্ভারে যায়।
                if (type == 'joma' && method != 'cash' && proofImage != null) {
                  try {
                    body['proof_image'] = base64Encode(await proofImage!.readAsBytes());
                  } catch (_) {
                    snack(c, Lang.t('proof_pick_failed'));
                    return;
                  }
                }
                try {
                  if (existing == null) {
                    final created = await api.createLedger(body);
                    await LocalDb.insertLedgerLocal(created);
                  } else {
                    await api.updateLedger(existing.id, body);
                    await LocalDb.insertLedgerLocal(LedgerEntry.fromJson({...body, 'id': existing.id, 'customer_name': customer.name, 'created_by': existing.createdBy, 'has_proof': existing.hasProof}));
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
                    hasProof: type == 'joma' && method != 'cash' && proofImage != null,
                  ));
                  await LocalDb.enqueue(existing == null ? 'ledger.create' : 'ledger.update',
                      {...body, 'local_id': localId, 'id': localId});
                  snack(c, Lang.t('saved_offline'));
                }
                // জমা সংরক্ষণ হলে সাথে সাথে রসিদ দেখাও (বাকির ক্ষেত্রে
                // নয়) — রসিদ শুধু দোকানদার দেখবে, কাস্টমার নয়।
                if (type == 'joma' && me.isShopkeeper) {
                  final entries = await LocalDb.ledgerFor(me, customerId: customer.id);
                  final bal = Totals.fromEntries(entries).balance;
                  final shop = await api.shopHeader(me);
                  if (c.mounted) {
                    await showReceiptDialog(c,
                      shop: AppUser(
                        id: me.shopkeeperId ?? me.id,
                        name: shop.name,
                        phone: shop.phone,
                        role: me.role,
                        shopName: shop.name,
                        shopAddress: shop.address,
                        isVerified: shop.verified,
                      ),
                      customer: customer,
                      amount: amount,
                      method: method,
                      date: date,
                      balanceAfter: bal);
                  }
                }
                saved = true;
                if (c.mounted) Navigator.pop(c);
              },
              child: Text(Lang.t('save'), style: const TextStyle(fontSize: 16)),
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
  /// true = কাস্টমারের নিজের হোমের হিরো (বড় বাকি + ছবি);
  /// false = ৩টা সামারি কার্ড (বিস্তারি পেজ)।
  final bool hero;
  const LedgerView({super.key, required this.api, required this.me, required this.customer, this.hero = false});
  @override
  State<LedgerView> createState() => _LedgerViewState();
}

class _LedgerViewState extends State<LedgerView> {
  List<LedgerEntry> _entries = [];
  bool _loading = true;
  // কাস্টমারের দোকানের অবস্থা (Shop Status) — সার্ভার থেকে একবারই আনা হয়।
  ({String name, bool verified})? _shop;
  // মাসের ফিল্টার: 'all' মানে সব মাস; নাহলে 'yyyy-MM' চাবি।
  String _monthFilter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.me.isCustomer) _loadShop();
  }

  Future<void> _loadShop() async {
    final shop = await widget.api.shopStatus();
    if (mounted) setState(() => _shop = shop);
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
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(Lang.t('delete_entry_title'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text('${e.isBaki ? Lang.t('baki') : Lang.t('joma')} ${taka(e.amount)} — ${bnDate(parseIso(e.date))}',
              style: const TextStyle(fontSize: 16)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(Lang.t('no'), style: const TextStyle(fontSize: 16))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(Lang.t('yes_delete'), style: const TextStyle(fontSize: 16))),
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
        label: Text(Lang.t('add_entry'), style: const TextStyle(fontSize: 16)),
      ),
      // পুরো পর্দা একসাথে স্ক্রল হয় — ছোট ডিসপ্লে বা বড় ফন্টে
      // উপরের কার্ডগুলো জায়গা বেশি নিলেও কিছু কেটে/উপরে উঠে
      // যাবে না; বড় ডিসপ্লেতে মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
      body: ResponsiveBody(
        child: CustomScrollView(slivers: [
        // দোকানদারের অবস্থা (Shop Status) — শুধু কাস্টমার নিজের দোকানেরটা দেখে:
        // দোকানের নাম + ভেরিফাইড হলে নীল টিক, না হলে "ভেরিফাইড নয়"।
        if (widget.me.isCustomer && _shop != null)
          SliverToBoxAdapter(
            child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: BoxDecoration(
                color: const Color(0xFFC9A227).withOpacity(0.12),
                borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              const Icon(Icons.store, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(Lang.t('shop_status'), style: const TextStyle(fontSize: 14, color: Colors.grey)),
                  Row(children: [
                    Flexible(
                      child: Text(_shop!.name,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 6),
                    if (_shop!.verified) ...[
                      const Icon(Icons.verified, color: Color(0xFF1D7BF5), size: 22),
                      const SizedBox(width: 4),
                      Text(Lang.t('verified'),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1D7BF5))),
                    ] else ...[
                      const Icon(Icons.verified_outlined, color: Colors.grey, size: 22),
                      const SizedBox(width: 4),
                      Text(Lang.t('not_verified'), style: const TextStyle(fontSize: 15, color: Colors.grey)),
                    ],
                  ]),
                ]),
              ),
            ]),
          ),
          ),
          ),
        if (widget.hero)
          // কাস্টমারের নিজের হোমের হিরো — নিজের বাকি বড় করে,
          // নিচে ছোট করে মোট বাকি/মোট জমা; বামে নিজের ছবি।
          SliverToBoxAdapter(
            child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(children: [
              UserAvatar(api: widget.api, user: widget.customer, radius: 34, fontSize: 26),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.customer.name,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(Lang.t('your_due'), style: const TextStyle(fontSize: 15)),
                  // বড় অঙ্ক ছোট ডিসপ্লে/বড় ফন্টে যেন কেটে না যায় —
                  // দরকার হলে মাপমতো ছোট হয়ে বসবে।
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(taka(totals.balance),
                        maxLines: 1,
                        style: TextStyle(
                            color: totals.balance > 0 ? Colors.red : Colors.green,
                            fontWeight: FontWeight.bold, fontSize: 36)),
                  ),
                  const SizedBox(height: 6),
                  Text('${Lang.t('total_baki')} ${taka(totals.totalBaki)}  •  ${Lang.t('total_joma')} ${taka(totals.totalJoma)}',
                      style: const TextStyle(fontSize: 15)),
                ]),
              ),
            ]),
          ),
            ),
          )
        else
          SliverToBoxAdapter(
            child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(child: _sumCard(Lang.t('total_baki'), totals.totalBaki, Colors.red)),
            const SizedBox(width: 10),
            Expanded(child: _sumCard(Lang.t('total_joma'), totals.totalJoma, Colors.green)),
            const SizedBox(width: 10),
            Expanded(child: _sumCard(Lang.t('balance_due'), totals.balance, Colors.orange)),
          ]),
            ),
          ),
        if (monthList.length > 1)
          SliverToBoxAdapter(
            child: SizedBox(
              height: chipRowHeight(context),
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(Lang.t('all_months'), style: const TextStyle(fontSize: 15)),
                  selected: _monthFilter == 'all',
                  onSelected: (_) => setState(() => _monthFilter = 'all'),
                ),
              ),
              for (final m in monthList)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(bnMonthYear(DateTime.parse('$m-01')), style: const TextStyle(fontSize: 15)),
                    selected: _monthFilter == m,
                    onSelected: (_) => setState(() => _monthFilter = m),
                  ),
                ),
            ],
          ),
            ),
          ),
        // পুরো হিসাব PDF করে পাঠানো (WhatsApp/শেয়ার)।
        if (_entries.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                final shop = await widget.api.shopHeader(widget.me);
                if (!context.mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CustomerPdfPreviewScreen(
                      customer: widget.customer,
                      entries: _entries,
                      shopName: shop.name,
                      shopPhone: shop.phone,
                      shopAddress: shop.address,
                      shopVerified: shop.verified,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.picture_as_pdf, size: 22),
              label: Text(Lang.t('send_pdf'), style: const TextStyle(fontSize: 16)),
            ),
          ),
            ),
          ),
        if (_loading)
          const SliverToBoxAdapter(child: LinearProgressIndicator()),
        if (visible.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: Text(Lang.t('no_entries'), style: const TextStyle(fontSize: 16))),
          )
        else
          SliverList.builder(
            itemCount: visible.length,
            itemBuilder: (c, i) {
              final e = visible[i];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: CircleAvatar(
                      radius: 28,
                      backgroundColor: e.isBaki ? Colors.red.shade100 : Colors.green.shade100,
                      child: Icon(e.isBaki ? Icons.shopping_bag : Icons.payments,
                          size: 28, color: e.isBaki ? Colors.red : Colors.green),
                    ),
                    title: Text('${e.isBaki ? Lang.t('baki') : Lang.t('joma')}  ${taka(e.amount)}${e.pendingSync ? '  • ${Lang.t('sync_pending')}' : ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${bnDate(parseIso(e.date))}'
                            '${e.paymentMethodBn.isEmpty ? '' : ' • ${e.paymentMethodBn}'}'
                            '${e.note.isEmpty ? '' : ' — ${e.note}'}',
                            style: const TextStyle(fontSize: 15)),
                        // পেমেন্টের ছবি থাকলে থাম্বনেইল — চাপলে পুরো ছবি।
                        if (e.hasProof)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: GestureDetector(
                              onTap: () => showProofImage(context, widget.api, e),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  widget.api.proofImageUrl(e.id),
                                  headers: widget.api.imageHeaders,
                                  width: 72,
                                  height: 72,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    trailing: _canEditEntry(e)
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                                icon: const Icon(Icons.edit, size: 26),
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.all(6),
                                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                                onPressed: () async {
                                  if (await showEntryDialog(context, widget.api, widget.me, widget.customer, existing: e)) _load();
                                }),
                            IconButton(
                                icon: const Icon(Icons.delete, size: 26, color: Colors.red),
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.all(6),
                                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                                onPressed: () => _delete(e)),
                          ])
                        : null,
              );
            },
          ),
        // যোগ করার বোতামের নিচে শেষ এন্ট্রি যেন ঢাকা না পড়ে।
        const SliverToBoxAdapter(child: SizedBox(height: 88)),
        ]),
      ),
    );
  }

  Widget _sumCard(String label, double amount, Color color) => Container(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
        decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(16)),
        // বড় অঙ্ক/বড় ফন্টে লেখা যেন কার্ডের বাইরে কেটে না যায় —
        // দরকার হলে মাপমতো ছোট হয়ে বসবে।
        child: Column(children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(taka(amount), maxLines: 1, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 30)),
          ),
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
    // হিরোসহ — নিজের বাকি বড় করে উপরে দেখায়।
    return LedgerView(api: api, me: me, customer: me, hero: true);
  }
}

// ---------------- বাকির রিমাইন্ডার (সবার জন্য) ----------------

/// বাকির রিমাইন্ডার — SMS বা WhatsApp-এ তৈরি মেসেজ খুলে দেয়।
/// [forceChoice] দিলে (sms/wa) ডায়ালগ না দেখিয়ে সরাসরি সেই অ্যাপ খোলে।
/// WhatsApp নম্বর: 880 দিয়ে শুরু (দেশের কোড) — 0 বাদ দিয়ে।
Future<void> showReminder(BuildContext context, AppUser me, AppUser cust,
    double balance, {String? forceChoice}) async {
  final shop = me.shopName ?? me.name;
  final msg = Lang.t('remind_msg')
      .replaceAll('{name}', cust.name)
      .replaceAll('{shop}', shop)
      .replaceAll('{amount}', taka(balance));
  final choice = forceChoice ??
      await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          title: Text(Lang.t('remind_title'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              child: Text(msg, style: const TextStyle(fontSize: 16)),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(Lang.t('cancel'), style: const TextStyle(fontSize: 16))),
            FilledButton(onPressed: () => Navigator.pop(c, 'sms'), child: Text(Lang.t('send_sms'), style: const TextStyle(fontSize: 16))),
            FilledButton(onPressed: () => Navigator.pop(c, 'wa'), child: Text(Lang.t('whatsapp'), style: const TextStyle(fontSize: 16))),
          ],
        ),
      );
  if (choice == null) return;
  final phone = cust.phone.replaceAll(RegExp(r'[^0-9]'), '');
  final encoded = Uri.encodeComponent(msg);
  final uri = choice == 'sms'
      ? Uri.parse('sms:$phone?body=$encoded')
      : Uri.parse(
          'https://wa.me/880${phone.startsWith('0') ? phone.substring(1) : phone}?text=$encoded');
  if (!await launchUrl(uri)) {
    if (context.mounted) snack(context, Lang.t('msg_app_failed'));
  }
}

/// জমার রসিদের ডায়ালগ — জমা সংরক্ষণের পরপরই দেখায়।
/// শেয়ার (লেখা) বা PDF পাঠানো যায়, বন্ধও করা যায়।
Future<void> showReceiptDialog(BuildContext context, {
  required AppUser shop,
  required AppUser customer,
  required double amount,
  required String method,
  required DateTime date,
  required double balanceAfter,
}) async {
  final shopName = shop.shopName ?? shop.name;
  final methodLabel = switch (method) {
    'bkash' => Lang.t('pay_bkash'),
    'nagad' => Lang.t('pay_nagad'),
    _ => Lang.t('pay_cash'),
  };
  final shareText = Lang.t('receipt_share_text')
      .replaceAll('{shop}', shopName)
      .replaceAll('{name}', customer.name)
      .replaceAll('{amount}', taka(amount))
      .replaceAll('{method}', methodLabel)
      .replaceAll('{date}', bnDate(date))
      .replaceAll('{balance}', taka(balanceAfter));
  final view = ReceiptPdfView(
    shopName: shopName,
    shopPhone: shop.phone,
    shopAddress: shop.shopAddress ?? '',
    shopVerified: shop.isVerified,
    customer: customer,
    amount: amount,
    method: method,
    date: date,
    balanceAfter: balanceAfter,
  );
  await showDialog(
    context: context,
    builder: (c) => AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(Lang.t('receipt_title'),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(Lang.t('receipt_shop').replaceAll('{shop}', shopName),
              style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 6),
          Text(Lang.t('receipt_customer').replaceAll('{name}', customer.name),
              style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 6),
          Text(Lang.t('receipt_amount').replaceAll('{amount}', taka(amount)),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(Lang.t('receipt_method').replaceAll('{method}', methodLabel),
              style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 6),
          Text(Lang.t('receipt_date').replaceAll('{date}', bnDate(date)),
              style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 10),
          Text(Lang.t('receipt_balance').replaceAll('{amount}', taka(balanceAfter)),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        ]),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text(Lang.t('close'), style: const TextStyle(fontSize: 16)),
        ),
        FilledButton(
          onPressed: () => SharePlus.instance.share(ShareParams(text: shareText)),
          child: Text(Lang.t('share_receipt'), style: const TextStyle(fontSize: 16)),
        ),
        FilledButton(
          onPressed: () async {
            try {
              await shareWidgetAsPdf(
                context: c,
                content: view,
                fileName: 'receipt-${customer.phone}-${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}.pdf',
                shareText: shareText,
                subject: Lang.t('receipt_pdf_subject').replaceAll('{name}', customer.name),
              );
            } catch (e) {
              if (c.mounted) snack(c, Lang.t('pdf_failed').replaceAll('{error}', '$e'));
            }
          },
          child: Text(Lang.t('send_receipt_pdf'), style: const TextStyle(fontSize: 16)),
        ),
      ],
    ),
  );
}

/// পেমেন্টের প্রমাণের ছবি পুরো দেখানো — থাম্বনেইলে চাপলে খোলে।
/// ছবি সার্ভার থেকে আসে (auth হেডারসহ), জুম করা যায়।
Future<void> showProofImage(BuildContext context, ApiClient api, LedgerEntry e) async {
  await showDialog(
    context: context,
    builder: (c) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(children: [
            Expanded(
              child: Text(Lang.t('proof_image'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: Lang.t('close'),
              onPressed: () => Navigator.pop(c),
            ),
          ]),
        ),
        Flexible(
          child: InteractiveViewer(
            child: Image.network(
              api.proofImageUrl(e.id),
              headers: api.imageHeaders,
              fit: BoxFit.contain,
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : const Padding(
                      padding: EdgeInsets.all(48),
                      child: CircularProgressIndicator(),
                    ),
              errorBuilder: (_, __, ___) => Padding(
                padding: const EdgeInsets.all(24),
                child: Text(Lang.t('proof_load_failed'),
                    style: const TextStyle(fontSize: 16)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ]),
    ),
  );
}

/// একসাথে সবাইকে রিমাইন্ডার — যাদের বাকি আছে তাদের তালিকা,
/// প্রত্যেক সারিতে SMS ও WhatsApp বোতাম।
class BulkRemindScreen extends StatelessWidget {
  final AppUser me;
  final List<({AppUser customer, double balance})> due;
  const BulkRemindScreen({super.key, required this.me, required this.due});

  @override
  Widget build(BuildContext context) {
    final total = due.fold(0.0, (s, e) => s + e.balance);
    return Scaffold(
      appBar: AppBar(
        title: Text(Lang.t('remind_all'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      ),
      body: ResponsiveBody(
        child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            Lang.t('remind_all_header')
                .replaceAll('{count}', bn('${due.length}'))
                .replaceAll('{amount}', taka(total)),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        Expanded(
          child: due.isEmpty
              ? Center(
                  child: Text(Lang.t('no_due'),
                      style: const TextStyle(fontSize: 16)),
                )
              : ListView.builder(
                  itemCount: due.length,
                  itemBuilder: (c, i) {
                    final item = due[i];
                    final cust = item.customer;
                    final avatar = CircleAvatar(
                        radius: 28,
                        child: Text(cust.name.isEmpty ? '?' : cust.name.characters.first,
                            style: const TextStyle(fontSize: 20)));
                    final amount = ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 120),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(taka(item.balance),
                            maxLines: 1,
                            style: const TextStyle(
                                color: Colors.red,
                                fontSize: 18,
                                fontWeight: FontWeight.bold)),
                      ),
                    );
                    final smsBtn = IconButton(
                      icon: const Icon(Icons.sms, size: 26),
                      tooltip: Lang.t('send_sms'),
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.all(6),
                      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                      onPressed: () => showReminder(context, me, cust, item.balance, forceChoice: 'sms'),
                    );
                    final waBtn = IconButton(
                      icon: const Icon(Icons.chat, size: 26, color: Colors.green),
                      tooltip: Lang.t('whatsapp'),
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.all(6),
                      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                      onPressed: () => showReminder(context, me, cust, item.balance, forceChoice: 'wa'),
                    );
                    // ছোট ডিসপ্লেতে নাম/নম্বর যেন চেপে কেটে না যায় —
                    // টাকা আর বোতাম ডানদিকে উপর-নিচে বসে।
                    return LayoutBuilder(builder: (context, constraints) {
                      if (constraints.maxWidth < 400) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: Row(children: [
                            avatar,
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(cust.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 2),
                                    Text(bn(cust.phone),
                                        style: const TextStyle(fontSize: 15)),
                                  ]),
                            ),
                            const SizedBox(width: 8),
                            Column(mainAxisSize: MainAxisSize.min, children: [
                              amount,
                              Row(mainAxisSize: MainAxisSize.min, children: [smsBtn, waBtn]),
                            ]),
                          ]),
                        );
                      }
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        leading: avatar,
                        title: Text(cust.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                        subtitle: Text(bn(cust.phone),
                            style: const TextStyle(fontSize: 15)),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          amount,
                          const SizedBox(width: 4),
                          smsBtn,
                          waBtn,
                        ]),
                      );
                    });
                  },
                ),
        ),
        ]),
      ),
    );
  }
}

// ---------------- দোকানদার হোম ----------------

class ShopkeeperHome extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  /// 0 = হোম (হিরোসহ), 1 = গ্রাহক ট্যাব (হিরো ছাড়া)।
  final int tab;
  const ShopkeeperHome({super.key, required this.api, required this.me, this.tab = 0});
  @override
  State<ShopkeeperHome> createState() => _ShopkeeperHomeState();
}

class _ShopkeeperHomeState extends State<ShopkeeperHome> {
  List<AppUser> _customers = [];
  Map<String, Totals> _totals = {};
  // পুরো দোকানের মোট বাকি/জমা (সার্ভার থেকে, অফলাইনে লোকাল যোগফল)।
  Totals _shopTotals = const Totals(0, 0);
  // আজকের হিসাব — আজকের (ফোনের Asia/Dhaka তারিখ) লেনদেনের যোগফল।
  Totals _todayTotals = const Totals(0, 0);
  // অন্তত একটা লেনদেন আছে এমন কাস্টমার — "পরিশোধ সম্পন্ন" চিহ্নের জন্য।
  Set<String> _hasTx = {};
  // সবচেয়ে পুরনো বাকির তারিখ — ৩০ দিনের বেশি হলে "পুরনো বকেয়া" চিহ্ন।
  Map<String, DateTime?> _oldestBaki = {};
  // আচরণ স্কোর — লেজার ইতিহাস থেকে (টাইলে চিপ + বিস্তারিতে কার্ড)।
  Map<String, CustomerScore?> _scores = {};
  String _q = '';
  // সাজানো: true = বাকি বেশি যাদের তারা উপরে, false = নাম অনুযায়ী।
  bool _sortByDue = true;
  // বকেয়া ফিল্টার: all = সবাই, due = বাকি আছে, paid = বাকি নেই।
  String _dueFilter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
    // হোম খুললে একবার: SMS-এ ধরা জমা + আজ অটো রিমাইন্ডারের দিন
    // হলে প্রম্পট (দুটোই শুধু Settings-এ চালু থাকলে দেখায়)।
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await SmsPayments.maybeShow(context, widget.api, widget.me);
      if (!mounted) return;
      await AutoRemind.maybePrompt(context, widget.api, widget.me);
    });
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
    final scores = <String, CustomerScore?>{};
    // লোকাল ফলব্যাকের জন্য আজকের হিসাব + লেনদেনের সেট এখানেই জমা করো।
    final localHasTx = <String>{};
    var localTodayB = 0.0, localTodayJ = 0.0;
    final now = DateTime.now();
    final todayKey = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    for (final c in list) {
      final entries = await LocalDb.ledgerFor(widget.me, customerId: c.id);
      totals[c.id] = Totals.fromEntries(entries);
      DateTime? oldest;
      for (final e in entries) {
        if (e.date == todayKey) {
          if (e.isBaki) localTodayB += e.amount; else localTodayJ += e.amount;
        }
        if (!e.isBaki) continue;
        final d = parseIso(e.date);
        if (oldest == null || d.isBefore(oldest)) oldest = d;
      }
      if (entries.isNotEmpty) localHasTx.add(c.id);
      oldestBaki[c.id] = oldest;
      scores[c.id] = CustomerScore.compute(entries);
    }
    // পুরো দোকানের মোট — সার্ভার থেকে একবারে; অফলাইনে লোকাল যোগফল।
    Totals shopTotals;
    Totals todayTotals;
    Set<String> hasTx;
    try {
      final all = await widget.api.listLedger();
      shopTotals = Totals.fromEntries(all);
      var tb = 0.0, tj = 0.0;
      hasTx = <String>{};
      for (final e in all) {
        hasTx.add(e.customerId);
        if (e.date == todayKey) {
          if (e.isBaki) tb += e.amount; else tj += e.amount;
        }
      }
      todayTotals = Totals(tb, tj);
    } catch (_) {
      var b = 0.0, j = 0.0;
      for (final t in totals.values) {
        b += t.totalBaki;
        j += t.totalJoma;
      }
      shopTotals = Totals(b, j);
      todayTotals = Totals(localTodayB, localTodayJ);
      hasTx = localHasTx;
    }
    if (mounted) setState(() { _customers = list; _totals = totals; _oldestBaki = oldestBaki; _scores = scores; _shopTotals = shopTotals; _todayTotals = todayTotals; _hasTx = hasTx; });
  }

  /// বাকি আছে এমন কাস্টমার — বাকি বেশি প্রথমে।
  List<({AppUser customer, double balance})> _dueList() {
    final due = <({AppUser customer, double balance})>[];
    for (final c in _customers) {
      final b = (_totals[c.id] ?? const Totals(0, 0)).balance;
      if (b > 0) due.add((customer: c, balance: b));
    }
    due.sort((a, b) => b.balance.compareTo(a.balance));
    return due;
  }

  Future<void> _openDuePdf() async {
    final due = _dueList();
    if (due.isEmpty) {
      snack(context, Lang.t('no_due'));
      return;
    }
    final shop = await widget.api.shopHeader(widget.me);
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ShopDueListPdfPreviewScreen(
          due: due, shopName: shop.name, shopPhone: shop.phone, shopAddress: shop.address, shopVerified: shop.verified),
      ),
    );
  }

  void _openRemindAll() {
    final due = _dueList();
    if (due.isEmpty) {
      snack(context, Lang.t('no_due'));
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BulkRemindScreen(me: widget.me, due: due),
      ),
    );
  }

  /// ফোন নম্বরে চাপ দিলে ক্লিপবোর্ডে কপি হয়।
  Future<void> _copyPhone(String phone) async {
    await Clipboard.setData(ClipboardData(text: phone));
    if (mounted) snack(context, Lang.t('phone_copied'));
  }

  /// দোকান কোড কপি — কাস্টমারকে কোডটা পাঠাতে সুবিধা।
  Future<void> _copyShopCode() async {
    final code = widget.me.shopCode;
    if (code == null || code.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) snack(context, Lang.t('shop_code_copied'));
  }

  Future<void> _call(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (!await launchUrl(Uri.parse('tel:$digits'))) {
      if (mounted) snack(context, Lang.t('msg_app_failed'));
    }
  }

  Future<void> _createCustomer() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final pinCtrl = TextEditingController(text: '1234');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(Lang.t('new_customer'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        // ছোট ডিসপ্লে/কীবোর্ড খোলা থাকলেও ডায়ালগ স্ক্রল হবে,
        // কিছু কেটে যাবে না।
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: nameCtrl, decoration: InputDecoration(labelText: Lang.t('name'), border: const OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: Lang.t('mobile_number'), border: const OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: pinCtrl, keyboardType: TextInputType.number, maxLength: 4, decoration: InputDecoration(labelText: Lang.t('pin_label'), border: const OutlineInputBorder())),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(Lang.t('cancel'), style: const TextStyle(fontSize: 16))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(Lang.t('create'), style: const TextStyle(fontSize: 16))),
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

  @override
  Widget build(BuildContext context) {
    final filtered = _customers.where((c) {
      if (_q.isNotEmpty && !c.name.contains(_q) && !c.phone.contains(_q)) return false;
      final b = (_totals[c.id] ?? const Totals(0, 0)).balance;
      if (_dueFilter == 'due' && b <= 0) return false;
      if (_dueFilter == 'paid' && b > 0) return false;
      return true;
    }).toList();
    // সাজানো: বাকি বেশি প্রথমে, নাহলে নাম অনুযায়ী।
    if (_sortByDue) {
      filtered.sort((a, b) =>
          ((_totals[b.id] ?? const Totals(0, 0)).balance)
              .compareTo((_totals[a.id] ?? const Totals(0, 0)).balance));
    } else {
      filtered.sort((a, b) => a.name.compareTo(b.name));
    }
    // পুরো পর্দা একসাথে স্ক্রল হয় — ছোট ডিসপ্লে বা বড় ফন্টে
    // উপরের কার্ডগুলো জায়গা বেশি নিলেও কিছু কেটে/উপরে উঠে
    // যাবে না; বড় ডিসপ্লেতে মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
    // গ্রাহক ট্যাব: হিরো ছাড়া — শুধু সার্চ + চিপ + তালিকা + নতুন কাস্টমার।
    if (widget.tab == 1) {
      return Scaffold(
        body: ResponsiveBody(
          child: CustomScrollView(slivers: [
            SliverToBoxAdapter(child: _searchRow()),
            SliverToBoxAdapter(child: _chipsRow()),
            _customerSliver(filtered),
            // নতুন কাস্টমার বোতামের নিচে শেষ সারি যেন ঢাকা না পড়ে।
            const SliverToBoxAdapter(child: SizedBox(height: 88)),
          ]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _createCustomer,
          icon: const Icon(Icons.person_add),
          label: Text(Lang.t('new_customer'), style: const TextStyle(fontSize: 16)),
        ),
      );
    }
    // হোম ট্যাব (ছবির ক্রমে): হিরো → দোকান কার্ড → ৩ বোতাম →
    // সার্চ → চিপ → গ্রাহক তালিকা।
    return Scaffold(
      body: ResponsiveBody(
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(child: _heroCard()),
          SliverToBoxAdapter(child: _shopCardSection()),
          SliverToBoxAdapter(child: _actionButtons()),
          SliverToBoxAdapter(child: _searchRow()),
          SliverToBoxAdapter(child: _chipsRow()),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(Lang.t('customers_list_title'),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            ),
          ),
          _customerSliver(filtered),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ]),
      ),
    );
  }

  /// হিরো কার্ড — নেট বকেয়া (মোট বাকি − মোট জমা) খুব বড় লাল
  /// অক্ষরে, যাতে জমা দিলেই উপরের সংখ্যা কমে; নিচে ছোট করে
  /// মোট জমা আর আজকের জমা।
  Widget _heroCard() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(Lang.t('total_baki'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            // বড় অঙ্ক ছোট ডিসপ্লে/বড় ফন্টে যেন কেটে না যায় —
            // দরকার হলে মাপমতো ছোট হয়ে বসবে।
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(taka(_shopTotals.balance),
                  maxLines: 1,
                  style: const TextStyle(
                      color: Colors.red, fontWeight: FontWeight.bold, fontSize: 44)),
            ),
            const SizedBox(height: 10),
            _heroSubRow(Icons.account_balance_wallet, Lang.t('total_joma'),
                taka(_shopTotals.totalJoma)),
            const SizedBox(height: 6),
            _heroSubRow(Icons.check_circle_outline, Lang.t('today_joma'),
                taka(_todayTotals.totalJoma)),
          ]),
        ),
      );

  /// হিরোর নিচের ছোট সারি (আইকন + লেবেল + টাকা) — টাকা বড় হলেও
  /// লেবেলের উপরে উঠবে না, কেটেও যাবে না।
  Widget _heroSubRow(IconData icon, String label, String amount) => Row(children: [
        Icon(icon, size: 20, color: Colors.grey),
        const SizedBox(width: 8),
        Flexible(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16)),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(amount,
                  maxLines: 1,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ),
      ]);

  /// দোকান কার্ড — দোকানের নাম + নীল টিক + দোকান কোড (সোনালি চিপ) +
  /// কপি বোতাম; বামে দোকানদারের নিজের ছোট ছবি (থাকলে)।
  /// ভেরিফাইড দোকানদারের সার্টিফিকেট বোতামও এখানেই।
  Widget _shopCardSection() {
    // দোকান কোডও নেই, ভেরিফাইডও নয় — কার্ড দেখানোর কিছু নেই।
    if ((widget.me.shopCode == null || widget.me.shopCode!.isEmpty) &&
        !widget.me.isVerified) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
            color: const Color(0xFFC9A227).withOpacity(0.14),
            borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Row(children: [
            UserAvatar(api: widget.api, user: widget.me, radius: 24, fontSize: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Row(children: [
                Flexible(
                  child: Text(widget.me.shopName ?? widget.me.name,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                ),
                if (widget.me.isVerified) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.verified, color: Color(0xFF1D7BF5), size: 24),
                  const SizedBox(width: 4),
                  Text(Lang.t('verified'),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1D7BF5))),
                ],
              ]),
            ),
          ]),
          if (widget.me.shopCode != null && widget.me.shopCode!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.key, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(Lang.t('your_shop_code'),
                      style: const TextStyle(fontSize: 15, color: Colors.grey)),
                  Text(widget.me.shopCode!,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, letterSpacing: 1)),
                ]),
              ),
              IconButton(
                iconSize: 28,
                icon: const Icon(Icons.copy),
                tooltip: Lang.t('shop_code_copied'),
                onPressed: _copyShopCode,
              ),
            ]),
          ],
          // ভেরিফাইড সার্টিফিকেট — শুধু ভেরিফাইড দোকানদার পায়।
          if (widget.me.isVerified) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => CertificateScreen(me: widget.me)),
                ),
                icon: const Icon(Icons.workspace_premium, size: 22),
                label: Text(Lang.t('certificate_title'), style: const TextStyle(fontSize: 16)),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  /// ৩টা ছোট বোতাম এক সারিতে: সব বাকির PDF, সবাইকে রিমাইন্ডার,
  /// দিনের হিসাব (আগে AppBar-এ ছিল)।
  Widget _actionButtons() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        // তিনটা বোতাম সমান উচ্চতার; ছোট ডিসপ্লে/বড় ফন্টে লেবেল
        // কেটে যাবে না — দরকার হলে দুই লাইনে ভেঙে বসবে।
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: _actionButton(Icons.picture_as_pdf,
                  Lang.t('all_due_pdf'), _openDuePdf),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _actionButton(
                  Icons.message, Lang.t('remind_all'), _openRemindAll),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _actionButton(
                Icons.account_balance_wallet,
                Lang.t('day_close_title'),
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          DayCloseScreen(api: widget.api, me: widget.me)),
                ),
              ),
            ),
          ]),
        ),
      );

  Widget _actionButton(IconData icon, String label, VoidCallback onPressed) =>
      OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 18),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(fontSize: 13)),
          ),
        ]),
      );

  /// সার্চ বার + পাশে QR স্ক্যান বোতাম (আগের মতোই)।
  Widget _searchRow() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Row(children: [
          Expanded(
            child: TextField(
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: Lang.t('search_hint'), border: const OutlineInputBorder()),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          const SizedBox(width: 8),
          // QR স্ক্যান — কাস্টমারের QR কার্ড স্ক্যান করলে তার হিসাব খুলবে।
          IconButton(
            iconSize: 32,
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: Lang.t('qr_scan_title'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => QrScanScreen(api: widget.api, me: widget.me)),
            ).then((_) => _load()),
          ),
        ]),
      );

  /// সাজানো + ফিল্টার চিপ এক সারিতে, কমপ্যাক্ট করে
  /// (আড়াআড়ি স্ক্রল হয় — সব চিপ এক লাইনে)।
  Widget _chipsRow() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: SizedBox(
          height: chipRowHeight(context),
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              ChoiceChip(
                label: Text(Lang.t('sort_due'), style: const TextStyle(fontSize: 14)),
                selected: _sortByDue,
                onSelected: (_) => setState(() => _sortByDue = true),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(Lang.t('sort_name'), style: const TextStyle(fontSize: 14)),
                selected: !_sortByDue,
                onSelected: (_) => setState(() => _sortByDue = false),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(Lang.t('filter_all'), style: const TextStyle(fontSize: 14)),
                selected: _dueFilter == 'all',
                onSelected: (_) => setState(() => _dueFilter = 'all'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(Lang.t('filter_due'), style: const TextStyle(fontSize: 14)),
                selected: _dueFilter == 'due',
                onSelected: (_) => setState(() => _dueFilter = 'due'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(Lang.t('filter_paid'), style: const TextStyle(fontSize: 14)),
                selected: _dueFilter == 'paid',
                onSelected: (_) => setState(() => _dueFilter = 'paid'),
              ),
            ],
          ),
        ),
      );

  /// কাস্টমারের তালিকা — ছবি/নামের প্রথম অক্ষরের গোল অবতার, নাম,
  /// নিচে ছোট করে ফোন নম্বর, ডানদিকে বাকির টাকা; আচরণ স্কোর চিপ,
  /// পুরনো বকেয়া চিহ্ন, পরিশোধ সম্পন্ন ব্যাজ — আগের মতোই।
  Widget _customerSliver(List<AppUser> filtered) => filtered.isEmpty
      ? SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
              child: Text(Lang.t('no_customers'),
                  style: const TextStyle(fontSize: 16))),
        )
      : SliverList.builder(
          itemCount: filtered.length,
          itemBuilder: (c, i) => _customerTile(filtered[i]),
        );

  Widget _customerTile(AppUser cust) {
    final t = _totals[cust.id] ?? const Totals(0, 0);
    // পুরনো বকেয়া: বাকি আছে আর সবচেয়ে পুরনো বাকি ৩০ দিনের বেশি আগের।
    final oldest = _oldestBaki[cust.id];
    final oldDays =
        oldest == null ? 0 : DateTime.now().difference(oldest).inDays;
    final isOldDue = t.balance > 0 && oldDays > 30;
    final score = _scores[cust.id];
    // নাম + চিপ একসাথে Wrap-এ — জায়গা না হলে চিপ নামের নিচের
    // লাইনে বসবে, নাম চেপে কেটে যাবে না।
    final nameAndChips = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: [
        Text(cust.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        // আচরণ স্কোর — রঙসহ চিপ (ভালো সবুজ, মোটামুটি কমলা, দেরি লাল)।
        if (score != null)
          _tileChip(
            '${bn('${score.score}')} • ${Lang.t(score.labelKey)}',
            score.labelKey == 'score_good'
                ? Colors.green
                : score.labelKey == 'score_ok'
                    ? Colors.orange
                    : Colors.red,
          ),
        if (isOldDue)
          _tileChip(
            Lang.t('old_due_days').replaceAll('{days}', bn('$oldDays')),
            Colors.red,
          ),
        // বাকি ০ আর অন্তত একটা লেনদেন আছে — পরিশোধ সম্পন্ন।
        if (t.balance == 0 && _hasTx.contains(cust.id))
          _tileChip(Lang.t('paid_off'), Colors.green),
      ],
    );
    final phone = InkWell(
      onTap: () => _copyPhone(cust.phone),
      child: Text(bn(cust.phone), style: const TextStyle(fontSize: 15)),
    );
    // বাকির টাকা বড় অঙ্ক হলেও মাপমতো ছোট হয়ে বসবে, নামের
    // জায়গা পুরোটা খেয়ে ফেলবে না।
    final dueAmount = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 128),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(Lang.t('due_amount').replaceAll('{amount}', taka(t.balance)),
            maxLines: 1,
            style: TextStyle(
                color: t.balance > 0 ? Colors.red : Colors.green,
                fontSize: 20,
                fontWeight: FontWeight.bold)),
      ),
    );
    final callBtn = IconButton(
      icon: const Icon(Icons.call, size: 26),
      tooltip: Lang.t('call_tooltip'),
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(6),
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      onPressed: () => _call(cust.phone),
    );
    void openDetail() => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                CustomerDetailScreen(api: widget.api, me: widget.me, customer: cust),
          ),
        ).then((_) => _load());
    // ছোট ডিসপ্লেতে টাকা আর কল বোতাম ডানদিকে উপর-নিচে বসে,
    // যাতে নাম/নম্বর/চিপের জন্য যথেষ্ট জায়গা থাকে।
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth < 400) {
        return InkWell(
          onTap: openDetail,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(children: [
              UserAvatar(api: widget.api, user: cust, radius: 26, fontSize: 19),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      nameAndChips,
                      const SizedBox(height: 2),
                      phone,
                    ]),
              ),
              const SizedBox(width: 8),
              Column(mainAxisSize: MainAxisSize.min, children: [
                dueAmount,
                callBtn,
              ]),
            ]),
          ),
        );
      }
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: UserAvatar(api: widget.api, user: cust, radius: 28, fontSize: 20),
        title: nameAndChips,
        subtitle: phone,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          dueAmount,
          callBtn,
        ]),
        onTap: openDetail,
      );
    });
  }

  Widget _tileChip(String text, MaterialColor color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
            color: color.shade100, borderRadius: BorderRadius.circular(8)),
        child: Text(text,
            style: TextStyle(
                color: color.shade800,
                fontSize: 13,
                fontWeight: FontWeight.bold)),
      );
}

// ---------------- কাস্টমারের বিস্তারিত পেজ ----------------

/// কাস্টমারের বিস্তারিত পেজ — লেজার + আচরণ স্কোর কার্ড + QR কার্ড।
/// দোকানদারের হোমের টাইল আর QR স্ক্যান — দুই জায়গা থেকেই খোলে।
/// বাকি/লেনদেন/স্কোর এখানেই লোড হয় (লোকাল আগে, তারপর সার্ভার)।
class CustomerDetailScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  final AppUser customer;
  const CustomerDetailScreen(
      {super.key, required this.api, required this.me, required this.customer});
  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  double _balance = 0;
  bool _hasTx = false;
  CustomerScore? _score;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<LedgerEntry> entries;
    try {
      entries = await widget.api.listLedger(customerId: widget.customer.id);
    } catch (_) {
      entries =
          await LocalDb.ledgerFor(widget.me, customerId: widget.customer.id);
    }
    if (!mounted) return;
    setState(() {
      _balance = Totals.fromEntries(entries).balance;
      _hasTx = entries.isNotEmpty;
      _score = CustomerScore.compute(entries);
    });
  }

  Future<void> _copyPhone(String phone) async {
    await Clipboard.setData(ClipboardData(text: phone));
    if (mounted) snack(context, Lang.t('phone_copied'));
  }

  Future<void> _call(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (!await launchUrl(Uri.parse('tel:$digits'))) {
      if (mounted) snack(context, Lang.t('msg_app_failed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cust = widget.customer;
    final sc = _score;
    final scoreColor = sc == null
        ? Colors.grey
        : sc.labelKey == 'score_good'
            ? Colors.green
            : sc.labelKey == 'score_ok'
                ? Colors.orange
                : Colors.red;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(cust.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            InkWell(
              onTap: () => _copyPhone(cust.phone),
              child: Text(bn(cust.phone),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14)),
            ),
          ],
        ),
        actions: [
          IconButton(
            iconSize: 28,
            icon: const Icon(Icons.qr_code),
            tooltip: Lang.t('qr_card_title'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => QrCardScreen(
                      api: widget.api, me: widget.me, customer: cust)),
            ),
          ),
          IconButton(
            iconSize: 28,
            icon: const Icon(Icons.call),
            tooltip: Lang.t('call_tooltip'),
            onPressed: () => _call(cust.phone),
          ),
          if (_balance > 0)
            IconButton(
              iconSize: 28,
              icon: const Icon(Icons.message),
              tooltip: Lang.t('remind_tooltip'),
              onPressed: () =>
                  showReminder(context, widget.me, cust, _balance),
            ),
        ],
      ),
      // যোগ করার বোতাম LedgerView-এর ভিতরেই আছে।
      // বড় ডিসপ্লেতে মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
      body: ResponsiveBody(
        child: Column(children: [
        // কাস্টমারের বড় ছবি + নাম + ফোন — বিস্তারির উপরে।
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(children: [
            UserAvatar(api: widget.api, user: cust, radius: 40, fontSize: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(cust.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                InkWell(
                  onTap: () => _copyPhone(cust.phone),
                  child: Text(bn(cust.phone), style: const TextStyle(fontSize: 16)),
                ),
              ]),
            ),
          ]),
        ),
        if (_balance == 0 && _hasTx)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            padding:
                const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: BoxDecoration(
                color: Colors.green.shade100,
                borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Icon(Icons.check_circle, color: Colors.green.shade800),
              const SizedBox(width: 8),
              Flexible(
                child: Text(Lang.t('paid_off'),
                    style: TextStyle(
                        color: Colors.green.shade800,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
        // আচরণ স্কোর — সংখ্যা + লেবেল + ছোট ব্যাখ্যা।
        if (sc != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            padding:
                const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
            decoration: BoxDecoration(
                color: scoreColor.withOpacity(0.10),
                borderRadius: BorderRadius.circular(12)),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ছোট ডিসপ্লে/বড় ফন্টে স্কোরের সংখ্যা নিচের লাইনে
                  // বসবে, শিরোনামের উপরে উঠবে না।
                  Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 2,
                      children: [
                        Text(Lang.t('score_title'),
                            style: TextStyle(
                                color: scoreColor,
                                fontSize: 16,
                                fontWeight: FontWeight.bold)),
                        Text('${bn('${sc.score}')} • ${Lang.t(sc.labelKey)}',
                            style: TextStyle(
                                color: scoreColor,
                                fontSize: 18,
                                fontWeight: FontWeight.bold)),
                      ]),
                  const SizedBox(height: 6),
                  if (sc.avgPayDays >= 0)
                    Text(
                        Lang.t('score_avg_days').replaceAll(
                            '{days}', bn('${sc.avgPayDays.round()}')),
                        style: const TextStyle(fontSize: 15)),
                  Text(
                      Lang.t('score_total_paid')
                          .replaceAll('{amount}', taka(sc.totalPaid)),
                      style: const TextStyle(fontSize: 15)),
                ]),
          ),
        if (cust.address != null && cust.address!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(children: [
              const Icon(Icons.location_on, size: 20, color: Colors.grey),
              const SizedBox(width: 6),
              Expanded(
                  child: Text(cust.address!,
                      style: const TextStyle(fontSize: 15))),
            ]),
          ),
        Expanded(
            child: LedgerView(
                api: widget.api, me: widget.me, customer: cust)),
        ]),
      ),
    );
  }
}
