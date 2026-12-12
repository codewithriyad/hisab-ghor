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
import 'entry_search.dart';
import 'lang.dart';
import 'local_db.dart';
import 'manage_screens.dart';
import 'models.dart';
import 'pdf_share.dart';
import 'printable_views.dart';
import 'profile_photo.dart';
import 'qr_card.dart';
import 'responsive.dart';
import 'score.dart';
import 'sms_service.dart';
import 'utils.dart';
import 'v138_screens.dart';
import 'v140_screens.dart';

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
    } on ApiException catch (e) {
      // সার্ভার স্পষ্ট বার্তা দিলে (অ্যাকাউন্ট বন্ধ / অনুমোদন বাকি /
      // ভুল পিন) সেটাই দেখাও — অফলাইন ক্যাশে ঢোকার চেষ্টা নয়।
      if (mounted) snack(context, e.message);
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
                  builder: (_) => ForgotPinScreen(api: widget.api),
                ),
              ),
              child: Text(Lang.t('forgot_pin'), style: const TextStyle(fontSize: 16)),
            ),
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
    // কাস্টমার/কর্মচারী দোকান কোড দিয়ে দোকানে যুক্ত হয় — কোড ছাড়া নয়।
    String? code;
    if (_role == 'customer' || _role == 'employee') {
      code = normalizeShopCode(_shopCode.text);
      if (code == null) { snack(context, Lang.t('invalid_shop_code')); return; }
    }
    setState(() => _busy = true);
    try {
      final user = await widget.api.register(
        name: name, phone: phone, pin: pin, role: _role,
        shopName: _role == 'shopkeeper' ? _shopName.text.trim() : null,
        shopCode: (_role == 'customer' || _role == 'employee') ? code : null,
      );
      await LocalDb.saveUsers([user]);
      if (!mounted) return;
      Navigator.pop(context);
      widget.onLoggedIn(user);
    } on PendingApprovalException catch (e) {
      // কর্মচারী: অ্যাকাউন্ট তৈরি, দোকানদারের অনুমোদন বাকি।
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(Lang.t('pending_approval_title')),
          content: Text(e.message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(Lang.t('ok')),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context); // লগইন পর্দায় ফিরে যাও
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
                ButtonSegment(value: 'employee', label: Text(Lang.t('employee'))),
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
            if (_role == 'customer' || _role == 'employee') ...[
              const SizedBox(height: 12),
              TextField(
                controller: _shopCode,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: Lang.t('shop_code'),
                  hintText: 'HG-4821',
                  helperText: _role == 'employee'
                      ? Lang.t('employee_register_hint')
                      : Lang.t('shop_code_hint'),
                  helperMaxLines: 3,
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
  // ওজনের হিসাব (বাকিতে) + ভাংতি হিসাব (ক্যাশ জমায়)।
  final weightQtyCtrl = TextEditingController();
  final weightRateCtrl = TextEditingController();
  final givenCtrl = TextEditingController();
  var weightUnit = 'kg';
  var weightOpen = false;
  var changeOpen = false;
  double? parseNum(String v) =>
      double.tryParse(normalizeDigits(v).trim());
  void applyWeight() {
    final qty = parseNum(weightQtyCtrl.text);
    final rate = parseNum(weightRateCtrl.text);
    if (qty == null || rate == null || qty <= 0 || rate <= 0) return;
    final total = weightAmount(qty, weightUnit, rate);
    amountCtrl.text =
        total % 1 == 0 ? total.toStringAsFixed(0) : total.toStringAsFixed(2);
  }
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
                onChanged: (_) => setS(() {}),
              ),
              // ওজন দিয়ে হিসাব — শুধু বাকিতে। পরিমাণ আর দর
              // দিলেই টাকা অঙ্কের ঘরে বসে; নোটে বিবরণ থাকে।
              if (type == 'baki') ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setS(() => weightOpen = !weightOpen),
                    icon: Icon(weightOpen
                        ? Icons.expand_less
                        : Icons.scale),
                    label: Text(Lang.t('weight_calc'),
                        style: const TextStyle(fontSize: 16)),
                  ),
                ),
                if (weightOpen) ...[
                  Row(children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: weightQtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                            labelText: Lang.t('weight_qty'),
                            border: const OutlineInputBorder()),
                        onChanged: (_) => setS(applyWeight),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        initialValue: weightUnit,
                        decoration: const InputDecoration(
                            border: OutlineInputBorder()),
                        items: [
                          DropdownMenuItem(
                              value: 'kg',
                              child: Text(Lang.t('unit_kg'))),
                          DropdownMenuItem(
                              value: 'g',
                              child: Text(Lang.t('unit_gram'))),
                          DropdownMenuItem(
                              value: 'l',
                              child: Text(Lang.t('unit_litre'))),
                          DropdownMenuItem(
                              value: 'ml',
                              child: Text(Lang.t('unit_ml'))),
                        ],
                        onChanged: (v) => setS(() {
                          weightUnit = v ?? 'kg';
                          applyWeight();
                        }),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  TextField(
                    controller: weightRateCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    decoration: InputDecoration(
                        labelText: Lang.t('weight_rate'),
                        border: const OutlineInputBorder(),
                        prefixText: '৳ '),
                    onChanged: (_) => setS(applyWeight),
                  ),
                ],
              ],
              // ভাংতি হিসাব — শুধু ক্যাশ জমায়। কাস্টমার কত
              // টাকার নোট দিলেন দিলেই ফেরত কত দেখায়।
              if (type == 'joma' && method == 'cash') ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setS(() => changeOpen = !changeOpen),
                    icon: Icon(changeOpen
                        ? Icons.expand_less
                        : Icons.payments),
                    label: Text(Lang.t('change_calc'),
                        style: const TextStyle(fontSize: 16)),
                  ),
                ),
                if (changeOpen) ...[
                  TextField(
                    controller: givenCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                        labelText: Lang.t('change_given'),
                        border: const OutlineInputBorder(),
                        prefixText: '৳ '),
                    onChanged: (_) => setS(() {}),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    for (final note in [100, 200, 500, 1000])
                      ChoiceChip(
                        label: Text(taka(note),
                            style: const TextStyle(fontSize: 15)),
                        selected: parseNum(givenCtrl.text) == note,
                        onSelected: (_) => setS(() {
                          givenCtrl.text = '$note';
                        }),
                      ),
                  ]),
                  Builder(builder: (_) {
                    final amount = parseNum(amountCtrl.text);
                    final given = parseNum(givenCtrl.text);
                    if (amount == null || given == null) {
                      return const SizedBox.shrink();
                    }
                    final change = changeDue(amount, given);
                    final text = change > 0
                        ? Lang.t('change_return')
                            .replaceAll('{amount}', taka(change))
                        : change < 0
                            ? Lang.t('change_short')
                                .replaceAll('{amount}', taka(-change))
                            : Lang.t('change_exact');
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(text,
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: change < 0
                                    ? Colors.red
                                    : Colors.green)),
                      ),
                    );
                  }),
                ],
              ],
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
                final amount = parseNum(amountCtrl.text);
                if (amount == null || amount <= 0) {
                  snack(c, Lang.t('enter_amount'));
                  return;
                }
                // ওজনে হিসাব হলে বিবরণ নোটে থাকে।
                var finalNote = noteCtrl.text.trim();
                if (type == 'baki' && weightOpen) {
                  final qty = parseNum(weightQtyCtrl.text);
                  final rate = parseNum(weightRateCtrl.text);
                  if (qty != null && rate != null && qty > 0 && rate > 0) {
                    final detail = weightNote(qty, weightUnit, rate);
                    if (!finalNote.contains(detail)) {
                      finalNote =
                          finalNote.isEmpty ? detail : '$finalNote — $detail';
                    }
                  }
                }
                final body = {
                  'customer_id': customer.id,
                  'type': type,
                  'amount': amount,
                  'date': isoDate(date),
                  'note': finalNote,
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
                  // অফলাইন কাস্টমার এখনো সার্ভারে নেই — এন্ট্রি
                  // কিউতেই যাবে, কাস্টমার উঠলে সাথে যাবে।
                  if (customer.isLocalOnly) {
                    throw Exception('local-customer');
                  }
                  if (existing == null) {
                    final created = await api.createLedger(body);
                    await LocalDb.insertLedgerLocal(created);
                  } else {
                    await api.updateLedger(existing.id, body);
                    await LocalDb.insertLedgerLocal(LedgerEntry.fromJson({...body, 'id': existing.id, 'customer_name': customer.name, 'shop_id': existing.shopId ?? customer.shopId, 'created_by': existing.createdBy, 'created_by_name': existing.createdByName, 'trx_id': existing.trxId, 'has_proof': existing.hasProof}));
                  }
                  snack(c, Lang.t('saved_server'));
                } catch (_) {
                  // অফলাইন: লোকালে রাখো, কিউয়ে দাও — অনলাইনে এলে সিঙ্ক হবে।
                  final localId = existing?.id ?? 'local-${DateTime.now().millisecondsSinceEpoch}';
                  await LocalDb.insertLedgerLocal(LedgerEntry(
                    id: localId, customerId: customer.id, customerName: customer.name,
                    shopId: existing?.shopId ?? customer.shopId,
                    type: type, amount: amount, date: isoDate(date),
                    note: finalNote,
                    createdBy: existing?.createdBy ?? me.id,
                    createdByName: existing?.createdByName ?? me.name,
                    pendingSync: true,
                    paymentMethod: type == 'joma' ? method : null,
                    trxId: existing?.trxId,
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

// ---------------- কাস্টমারের জমা অনুরোধ ----------------

/// কাস্টমার "জমা দিলাম" অনুরোধ পাঠায়: পরিমাণ, মাধ্যম, বিকাশ/নগদ
/// হলে TrxID (ঐচ্ছিক) আর প্রমাণের ছবি (ঐচ্ছিক); ক্যাশে ছবি নেই।
/// দোকানদার অনুমোদন করলেই জমা এন্ট্রি হবে। অফলাইনে পাঠানো যায়
/// না — পরিষ্কার বাংলা বার্তা দেখায়।
Future<bool> showJomaRequestDialog(
    BuildContext context, ApiClient api, AppUser me) async {
  final amountCtrl = TextEditingController();
  final trxCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  var method = 'cash';
  XFile? proofImage;
  var sent = false;
  await showDialog(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, setS) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          title: Text(Lang.t('joma_req_send'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(Lang.t('joma_req_how'),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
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
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: Lang.t('amount'),
                      border: const OutlineInputBorder(),
                      prefixText: '৳ '),
                ),
                if (method != 'cash') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: trxCtrl,
                    decoration: InputDecoration(
                        labelText: Lang.t('joma_req_trxid'),
                        border: const OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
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
                        label: Text(
                            proofImage == null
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
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: InputDecoration(
                      labelText: Lang.t('note_label'),
                      border: const OutlineInputBorder()),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(Lang.t('cancel'), style: const TextStyle(fontSize: 16))),
            FilledButton(
              onPressed: () async {
                final amount = double.tryParse(amountCtrl.text.trim());
                if (amount == null || amount <= 0) {
                  snack(c, Lang.t('enter_amount'));
                  return;
                }
                final body = <String, dynamic>{
                  'amount': amount,
                  'method': method,
                  'note': noteCtrl.text.trim(),
                  if (method != 'cash' && trxCtrl.text.trim().isNotEmpty)
                    'trx_id': trxCtrl.text.trim(),
                };
                if (method != 'cash' && proofImage != null) {
                  try {
                    body['proof_image'] =
                        base64Encode(await proofImage!.readAsBytes());
                  } catch (_) {
                    snack(c, Lang.t('proof_pick_failed'));
                    return;
                  }
                }
                try {
                  await api.createJomaRequest(body);
                  sent = true;
                  if (c.mounted) {
                    snack(c, Lang.t('joma_req_sent'));
                    Navigator.pop(c);
                  }
                } on ApiException catch (e) {
                  snack(c, e.message);
                } catch (_) {
                  // অফলাইন — অনুরোধ কিউয়ে রাখা হয় না, পরে আবার পাঠাতে হবে।
                  snack(c, Lang.t('joma_req_offline'));
                }
              },
              child: Text(Lang.t('joma_req_send'),
                  style: const TextStyle(fontSize: 16)),
            ),
          ],
        )),
  );
  return sent;
}

// ---------------- লেজার ভিউ ----------------

class LedgerView extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  final AppUser customer;
  /// true = কাস্টমারের নিজের হোমের হিরো (বড় বাকি + ছবি);
  /// false = ৩টা সামারি কার্ড (বিস্তারি পেজ)।
  final bool hero;
  /// সিঙ্কের পর বদলালে হিসাব আবার লোড হয় (কাস্টমার হোমে)।
  final int refreshTick;
  const LedgerView({super.key, required this.api, required this.me, required this.customer, this.hero = false, this.refreshTick = 0});
  @override
  State<LedgerView> createState() => _LedgerViewState();
}

class _LedgerViewState extends State<LedgerView> {
  List<LedgerEntry> _entries = [];
  bool _loading = true;
  // কাস্টমারের দোকানের অবস্থা (Shop Status) — সার্ভার থেকে একবারই আনা হয়।
  ({String name, bool verified})? _shop;
  // কাস্টমারের নিজের জমা অনুরোধ ও তাদের অবস্থা।
  List<JomaRequest> _requests = [];
  // মাসের ফিল্টার: 'all' মানে সব মাস; নাহলে 'yyyy-MM' চাবি।
  String _monthFilter = 'all';
  // পুরনো এন্ট্রি খোঁজা — অঙ্ক, নোট বা তারিখ (বাংলা/ইংরেজি অঙ্ক)।
  String _entryQuery = '';
  final _entrySearchCtrl = TextEditingController();

  @override
  void dispose() {
    _entrySearchCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.me.isCustomer) {
      _loadShop();
      _loadRequests();
    }
  }

  @override
  void didUpdateWidget(LedgerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // সিঙ্ক শেষ হলে নতুন হিসাব দেখাও।
    if (oldWidget.refreshTick != widget.refreshTick) {
      _load();
      if (widget.me.isCustomer) _loadRequests();
    }
  }

  Future<void> _loadShop() async {
    final shop = await widget.api.shopStatus();
    if (mounted) setState(() => _shop = shop);
  }

  Future<void> _loadRequests() async {
    try {
      final reqs = await widget.api.listJomaRequests();
      if (mounted) setState(() => _requests = reqs);
    } catch (_) {/* অফলাইন — অনুরোধের তালিকা এখন দেখানো যাবে না */}
  }

  Future<void> _load() async {
    final local = await LocalDb.ledgerFor(widget.me, customerId: widget.customer.id);
    if (mounted) setState(() { _entries = local; _loading = false; });
    // অফলাইন কাস্টমার সার্ভারে নেই — ক্যাশই হিসাব।
    if (widget.customer.isLocalOnly) return;
    try {
      final fromServer = await widget.api.listLedger(customerId: widget.customer.id);
      // শুধু এই কাস্টমারের ক্যাশ বদলাও — সবার ক্যাশ মুছলে তালিকায়
      // বাকি থাকলেও ভুল "পরিশোধ" ব্যাজ আসে।
      await LocalDb.replaceLedgerForCustomer(widget.customer.id, fromServer);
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
    if (mounted) snack(context, Lang.t('entry_moved_to_deleted'));
    _load();
  }

  /// একই এন্ট্রি এক চাপে আবার — একই ধরন, অঙ্ক, নোট নিয়ে
  /// আজকের তারিখে নতুন এন্ট্রি (নিশ্চিতকরণসহ)।
  Future<void> _repeatEntry(LedgerEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(Lang.t('repeat_entry_title'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text(
            Lang.t('repeat_entry_body')
                .replaceAll(
                    '{type}', e.isBaki ? Lang.t('baki') : Lang.t('joma'))
                .replaceAll('{amount}', taka(e.amount))
                .replaceAll(
                    '{note}', e.note.isEmpty ? '' : '\n${e.note}'),
            style: const TextStyle(fontSize: 16),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(Lang.t('cancel'),
                  style: const TextStyle(fontSize: 16))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(Lang.t('repeat_entry'),
                  style: const TextStyle(fontSize: 16))),
        ],
      ),
    );
    if (ok != true) return;
    final body = {
      'customer_id': widget.customer.id,
      'type': e.type,
      'amount': e.amount,
      'date': isoDate(DateTime.now()),
      'note': e.note,
      if (e.type == 'joma' && e.paymentMethod != null)
        'payment_method': e.paymentMethod,
    };
    try {
      if (widget.customer.isLocalOnly) throw Exception('local-customer');
      final created = await widget.api.createLedger(body);
      await LocalDb.insertLedgerLocal(created);
    } catch (_) {
      final localId = 'local-${DateTime.now().millisecondsSinceEpoch}';
      await LocalDb.insertLedgerLocal(LedgerEntry(
        id: localId,
        customerId: widget.customer.id,
        customerName: widget.customer.name,
        shopId: e.shopId ?? widget.customer.shopId,
        type: e.type,
        amount: e.amount,
        date: isoDate(DateTime.now()),
        note: e.note,
        createdBy: widget.me.id,
        createdByName: widget.me.name,
        pendingSync: true,
        paymentMethod: e.type == 'joma' ? e.paymentMethod : null,
      ));
      await LocalDb.enqueue(
          'ledger.create', {...body, 'local_id': localId, 'id': localId});
    }
    if (mounted) snack(context, Lang.t('repeat_entry_done'));
    _load();
  }

  // এডিট/মোছার অধিকার models.dart-এর canEditEntry/canDeleteEntry
  // অনুযায়ী (সার্ভারেও একই যাচাই): কর্মচারী নিজের এন্ট্রি এডিট
  // করতে পারে, কিন্তু কোনো এন্ট্রি মুছতে পারে না।
  bool _canEditEntry(LedgerEntry e) => canEditEntry(widget.me, e);
  bool _canDeleteEntry(LedgerEntry e) => canDeleteEntry(widget.me, e);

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
    var visible = _monthFilter == 'all'
        ? _entries
        : _entries.where((e) => monthKey(parseIso(e.date)) == _monthFilter).toList();
    if (_entryQuery.trim().isNotEmpty) {
      visible = visible
          .where((e) => entryMatchesQuery(e, _entryQuery,
              customerName: widget.customer.name,
              customerPhone: widget.customer.phone))
          .toList();
    }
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
                  // অগ্রিম থাকলে "আপনার অগ্রিম" প্লাস অঙ্কে সবুজে —
                  // মাইনাস বাকি কখনো নয়।
                  Text(Lang.t(totals.hasAdvance ? 'your_advance' : 'your_due'),
                      style: const TextStyle(fontSize: 15)),
                  // বড় অঙ্ক ছোট ডিসপ্লে/বড় ফন্টে যেন কেটে না যায় —
                  // দরকার হলে মাপমতো ছোট হয়ে বসবে।
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                        taka(totals.hasAdvance ? totals.advance : totals.balance),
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
            // অগ্রিম থাকলে "অগ্রিম আছে" প্লাস অঙ্কে সবুজ কার্ডে।
            Expanded(
                child: totals.hasAdvance
                    ? _sumCard(Lang.t('advance_due'), totals.advance, Colors.green)
                    : _sumCard(Lang.t('balance_due'), totals.balance, Colors.orange)),
          ]),
            ),
          ),
        // কাস্টমারের জমা অনুরোধ — "জমা দিলাম" পাঠানোর বোতাম আর
        // নিজের অনুরোধের অবস্থা (অপেক্ষমাণ/অনুমোদিত/বাতিল)।
        if (widget.me.isCustomer)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton.icon(
                    onPressed: () async {
                      if (await showJomaRequestDialog(
                          context, widget.api, widget.me)) {
                        _loadRequests();
                      }
                    },
                    icon: const Icon(Icons.send),
                    label: Text(Lang.t('joma_req_send'),
                        style: const TextStyle(fontSize: 17)),
                    style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14)),
                  ),
                  if (_requests.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(Lang.t('joma_req_my'),
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    for (final r in _requests.take(5))
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            r.isApproved
                                ? Icons.check_circle
                                : r.isRejected
                                    ? Icons.cancel
                                    : Icons.hourglass_top,
                            color: r.isApproved
                                ? Colors.green
                                : r.isRejected
                                    ? Colors.red
                                    : Colors.orange,
                            size: 28,
                          ),
                          title: Text('${taka(r.amount)} • ${r.methodLabel}',
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            '${r.statusLabel}'
                            '${r.trxId == null || r.trxId!.isEmpty ? '' : ' • TrxID: ${r.trxId}'}'
                            '${r.note.isEmpty ? '' : ' — ${r.note}'}',
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        // পুরনো এন্ট্রি খোঁজার ঘর — অঙ্ক, নোট বা তারিখ লিখলেই
        // মিলে যাওয়া এন্ট্রিগুলোই দেখায়; মুছলে সব ফিরে আসে।
        if (_entries.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                controller: _entrySearchCtrl,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: Lang.t('entry_search_hint'),
                  border: const OutlineInputBorder(),
                  suffixIcon: _entryQuery.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            _entrySearchCtrl.clear();
                            _entryQuery = '';
                          }),
                        ),
                ),
                onChanged: (v) => setState(() => _entryQuery = v),
              ),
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
        // পুরো হিসাব PDF করে পাঠানো (WhatsApp/শেয়ার) — কর্মচারী নয়।
        if (_entries.isNotEmpty && !widget.me.isEmployee)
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
            child: Center(child: Text(Lang.t(_entryQuery.trim().isEmpty ? 'no_entries' : 'no_search_results'), style: const TextStyle(fontSize: 16))),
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
                            '${e.trxId == null || e.trxId!.isEmpty ? '' : ' • TrxID: ${e.trxId}'}'
                            '${e.note.isEmpty ? '' : ' — ${e.note}'}',
                            style: const TextStyle(fontSize: 15)),
                        // কে এন্ট্রি দিয়েছে — দোকানদার/কর্মচারী দেখতে পায়
                        // (কর্মচারীর দেওয়া এন্ট্রি মালিক চিনতে পারেন)।
                        if (!widget.me.isCustomer &&
                            e.createdByName != null &&
                            e.createdByName!.isNotEmpty)
                          Text(
                              Lang.t('entry_by')
                                  .replaceAll('{name}', e.createdByName!),
                              style: const TextStyle(
                                  fontSize: 14, color: Colors.grey)),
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
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            // একই এন্ট্রি এক চাপে আবার।
                            IconButton(
                                icon: const Icon(Icons.replay, size: 26),
                                tooltip: Lang.t('repeat_entry'),
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.all(6),
                                constraints: const BoxConstraints(minWidth: 36, minHeight: 40),
                                onPressed: () => _repeatEntry(e)),
                            // এন্ট্রির ইতিহাস — বিবরণেই থাকে।
                            if (!e.id.startsWith('local-'))
                              IconButton(
                                  icon: const Icon(Icons.history, size: 26),
                                  tooltip: Lang.t('entry_history'),
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.all(6),
                                  constraints: const BoxConstraints(minWidth: 36, minHeight: 40),
                                  onPressed: () =>
                                      showEntryHistory(context, widget.api, e)),
                            if (_canEditEntry(e))
                              IconButton(
                                  icon: const Icon(Icons.edit, size: 26),
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.all(6),
                                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                                  onPressed: () async {
                                    if (await showEntryDialog(context, widget.api, widget.me, widget.customer, existing: e)) _load();
                                  }),
                            // কর্মচারীর জন্য মোছার বোতাম একদম নেই।
                            if (_canDeleteEntry(e))
                              IconButton(
                                  icon: const Icon(Icons.delete, size: 26, color: Colors.red),
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.all(6),
                                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                                  onPressed: () => _delete(e)),
                          ]),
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
  final int refreshTick;
  const CustomerHome({super.key, required this.api, required this.me, this.refreshTick = 0});
  @override
  Widget build(BuildContext context) {
    // যোগ করার বোতাম LedgerView-এর ভিতরেই আছে (সংরক্ষণের পর সাথে সাথে রিফ্রেশ হয়)।
    // হিরোসহ — নিজের বাকি বড় করে উপরে দেখায়।
    return LedgerView(api: api, me: me, customer: me, hero: true, refreshTick: refreshTick);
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
  // জমার পর অগ্রিম থাকলে রসিদেও "জমার পরের অগ্রিম" প্লাস অঙ্কে।
  final shareText = Lang.t(
          balanceAfter < 0 ? 'receipt_share_text_advance' : 'receipt_share_text')
      .replaceAll('{shop}', shopName)
      .replaceAll('{name}', customer.name)
      .replaceAll('{amount}', taka(amount))
      .replaceAll('{method}', methodLabel)
      .replaceAll('{words}', takaInWords(amount))
      .replaceAll('{date}', bnDate(date))
      .replaceAll(
          '{balance}', taka(balanceAfter < 0 ? -balanceAfter : balanceAfter));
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
          Text(
              Lang.t('amount_in_words')
                  .replaceAll('{words}', takaInWords(amount)),
              style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 6),
          Text(Lang.t('receipt_method').replaceAll('{method}', methodLabel),
              style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 6),
          Text(Lang.t('receipt_date').replaceAll('{date}', bnDate(date)),
              style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 10),
          Text(
              Lang.t(balanceAfter < 0 ? 'receipt_advance' : 'receipt_balance')
                  .replaceAll('{amount}',
                      taka(balanceAfter < 0 ? -balanceAfter : balanceAfter)),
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
  /// সিঙ্কের পর বদলালে তালিকা/হিসাব আবার লোড হয়।
  final int refreshTick;
  const ShopkeeperHome({super.key, required this.api, required this.me, this.tab = 0, this.refreshTick = 0});
  @override
  State<ShopkeeperHome> createState() => _ShopkeeperHomeState();
}

class _ShopkeeperHomeState extends State<ShopkeeperHome> {
  List<AppUser> _customers = [];
  // নিজের দোকানসমূহ — চলতি দোকানের হিসাবই দেখায়; বদলালে
  // পুরো তালিকা/হিসাব ওই দোকানের হয়ে যায়।
  List<Shop> _shops = [];
  // অপেক্ষমাণ জমা অনুরোধ ও কর্মচারীর সংখ্যা (সব দোকান মিলিয়ে)।
  int _pendingJoma = 0;
  int _pendingEmployees = 0;

  Shop? get _currentShop {
    for (final s in _shops) {
      if (s.id == widget.api.currentShopId) return s;
    }
    return _shops.isEmpty ? null : _shops.first;
  }
  Map<String, Totals> _totals = {};
  // পুরো দোকানের মোট বাকি/জমা (সার্ভার থেকে, অফলাইনে লোকাল যোগফল)।
  Totals _shopTotals = const Totals(0, 0);
  // হিরোর মোট বাকি — শুধু যাদের বাকি আছে তাদের যোগফল; কারো
  // অগ্রিম অন্যের বাকি থেকে বাদ যাবে না, মোট ঋণাত্মক হবে না।
  double _shopDueTotal = 0;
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
    // কর্মচারীর জন্য নয় — শুধু দোকানদার।
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !widget.me.isShopkeeper) return;
      await SmsPayments.maybeShow(context, widget.api, widget.me);
      if (!mounted) return;
      await AutoRemind.maybePrompt(context, widget.api, widget.me);
    });
  }

  @override
  void didUpdateWidget(ShopkeeperHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    // সিঙ্ক শেষ হলে নতুন ডাটায় তালিকা/হিসাব হালনাগাদ করো।
    if (oldWidget.refreshTick != widget.refreshTick) _load();
  }

  Future<void> _load() async {
    // দোকানদার: আগে দোকানসমূহ — চলতি দোকান ঠিক করে তবেই
    // কাস্টমার/হিসাব, যাতে অন্য দোকানের হিসাব মিশে না যায়।
    if (widget.me.isShopkeeper) {
      try {
        final shops = await widget.api.listShops();
        await LocalDb.saveShops(shops);
        if (shops.isNotEmpty &&
            !shops.any((s) => s.id == widget.api.currentShopId)) {
          await widget.api.setCurrentShop(shops.first.id);
        }
        if (mounted) setState(() => _shops = shops);
      } catch (_) {
        final shops = await LocalDb.shopsLocal();
        if (mounted) setState(() => _shops = shops);
      }
      _loadPendingCounts();
    }
    List<AppUser> list;
    try {
      list = await widget.api.listCustomers();
      await LocalDb.saveUsers(list);
      // অফলাইনে যোগ করা কাস্টমার (সিঙ্ক বাকি) তালিকায় থাকবে —
      // সার্ভারের তালিকায় সে এখনো নেই বলে হারিয়ে যাবে না।
      final cached = await LocalDb.customersFor(widget.me,
          shopId: widget.api.currentShopId);
      final serverPhones = list.map((c) => c.phone).toSet();
      for (final c in cached) {
        if (c.isLocalOnly && !serverPhones.contains(c.phone)) {
          list = [...list, c];
        }
      }
    } catch (_) {
      list = await LocalDb.customersFor(widget.me,
          shopId: widget.api.currentShopId);
    }
    final now = DateTime.now();
    final todayKey = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    // লোকাল ক্যাশের এন্ট্রি — অফলাইন ফলব্যাকের জন্য, আর অফলাইনে
    // বানানো পেন্ডিং এন্ট্রি সার্ভারের হিসাবের সাথে মেলাতে।
    final localByCustomer = <String, List<LedgerEntry>>{};
    final localPending = <LedgerEntry>[];
    for (final c in list) {
      final entries = await LocalDb.ledgerFor(widget.me, customerId: c.id);
      localByCustomer[c.id] = entries;
      localPending.addAll(entries.where((e) => e.pendingSync));
    }
    // অনলাইনে তালিকার হিসাব সার্ভারের এন্ট্রি থেকেই হবে (ক্যাশও
    // তাজা করে রাখা হয়) — ক্যাশ ফাঁকা/পুরনো থাকলেও বাকি
    // থাকা কাস্টমারের গায়ে ভুল "পরিশোধ" ব্যাজ আসবে না।
    // অফলাইনে লোকাল ক্যাশই ভরসা।
    Map<String, List<LedgerEntry>> byCustomer;
    try {
      final all = await widget.api.listLedger();
      await LocalDb.replaceLedger(all,
          shopId: widget.me.isShopkeeper
              ? widget.api.currentShopId
              : widget.me.shopId);
      byCustomer = entriesByCustomer(all, localPending);
    } catch (_) {
      byCustomer = localByCustomer;
    }
    final totals = <String, Totals>{};
    final oldestBaki = <String, DateTime?>{};
    final scores = <String, CustomerScore?>{};
    final hasTx = <String>{};
    var todayB = 0.0, todayJ = 0.0;
    for (final c in list) {
      final entries = byCustomer[c.id] ?? const <LedgerEntry>[];
      totals[c.id] = Totals.fromEntries(entries);
      DateTime? oldest;
      for (final e in entries) {
        if (e.date == todayKey) {
          if (e.isBaki) todayB += e.amount; else todayJ += e.amount;
        }
        if (!e.isBaki) continue;
        final d = parseIso(e.date);
        if (oldest == null || d.isBefore(oldest)) oldest = d;
      }
      if (entries.isNotEmpty) hasTx.add(c.id);
      oldestBaki[c.id] = oldest;
      scores[c.id] = CustomerScore.compute(entries);
    }
    // পুরো দোকানের মোট — সব এন্ট্রি মিলিয়ে। হিরোর মোট বাকি
    // শুধু ধনাত্মক ব্যালেন্সের যোগফল; অগ্রিম অন্যের বাকি কমাবে না।
    final shopTotals =
        Totals.fromEntries(byCustomer.values.expand((es) => es).toList());
    final shopDueTotal =
        totalDueOf(byCustomer.values.map((es) => Totals.fromEntries(es).balance));
    if (mounted) {
      setState(() {
        _customers = list;
        _totals = totals;
        _oldestBaki = oldestBaki;
        _scores = scores;
        _shopTotals = shopTotals;
        _shopDueTotal = shopDueTotal;
        _todayTotals = Totals(todayB, todayJ);
        _hasTx = hasTx;
      });
    }
  }

  /// অপেক্ষমাণ জমা অনুরোধ ও কর্মচারীর সংখ্যা — হোমের কার্ডে।
  Future<void> _loadPendingCounts() async {
    try {
      final reqs = await widget.api.listJomaRequests();
      if (mounted) setState(() => _pendingJoma = reqs.length);
    } catch (_) {}
    try {
      final emps = await widget.api.listEmployees();
      if (mounted) {
        setState(() =>
            _pendingEmployees = emps.where((e) => !e.isApproved).length);
      }
    } catch (_) {}
  }

  /// দোকান বদলানো — চলতি দোকান বদলে পুরো হিসাব আবার লোড হয়।
  Future<void> _switchShop(Shop shop) async {
    if (shop.id == widget.api.currentShopId) return;
    await widget.api.setCurrentShop(shop.id);
    if (mounted) setState(() {});
    _load();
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
  /// চলতি দোকানের কোডই কপি হয়।
  Future<void> _copyShopCode() async {
    final code = _currentShop?.code ?? widget.me.shopCode;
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
              // ফোনের কন্টাক্ট থেকে নাম-নম্বর বসানো (Android-এ
              // সিস্টেম পিকার — আলাদা পারমিশন লাগে না)।
              if (ContactPicker.supported) ...[
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await ContactPicker.pick();
                    if (picked == null) return;
                    if (picked.name.isNotEmpty) nameCtrl.text = picked.name;
                    if (picked.phone.isNotEmpty) phoneCtrl.text = picked.phone;
                  },
                  icon: const Icon(Icons.contacts),
                  label: Text(Lang.t('add_from_contacts'),
                      style: const TextStyle(fontSize: 16)),
                  style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12)),
                ),
                const SizedBox(height: 12),
              ],
              // একসাথে অনেক কাস্টমার — কন্টাক্ট থেকে বেছে বা
              // তালিকা বসিয়ে।
              OutlinedButton.icon(
                onPressed: () async {
                  Navigator.pop(c, false);
                  final added = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => BulkAddCustomersScreen(
                        api: widget.api,
                        me: widget.me,
                        existingPhones:
                            _customers.map((cu) => cu.phone).toSet(),
                      ),
                    ),
                  );
                  if (added == true) _load();
                },
                icon: const Icon(Icons.group_add),
                label: Text(Lang.t('bulk_add_customers'),
                    style: const TextStyle(fontSize: 16)),
                style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12)),
              ),
              const SizedBox(height: 12),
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
    final name = nameCtrl.text.trim();
    final phone = normalizeBdPhone(phoneCtrl.text.trim());
    final pin = pinCtrl.text.trim();
    if (name.isEmpty ||
        !RegExp(r'^01[3-9]\d{8}$').hasMatch(phone) ||
        pin.length != 4) {
      snack(context, Lang.t('fill_name_phone_pin'));
      return;
    }
    try {
      await widget.api.createUser({
        'name': name, 'phone': phone,
        'pin': pin, 'role': 'customer', 'shopkeeper_id': widget.me.id,
      });
      snack(context, Lang.t('customer_created'));
    } on ApiException catch (e) {
      // সার্ভার বাধা দিয়েছে (যেমন নম্বর আগে থেকে আছে) —
      // সেটা লুকানো হবে না।
      snack(context, e.message);
    } catch (_) {
      // ইন্টারনেট নেই — কাস্টমার ফোনে জমা থাকবে, এন্ট্রিও
      // দেওয়া যাবে; ইন্টারনেট এলেই সার্ভারে উঠে যাবে।
      await queueOfflineCustomer(widget.api, widget.me,
          name: name, phone: phone, pin: pin);
      snack(context, Lang.t('customer_created_offline'));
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
    // কর্মচারীর হোম: শুধু নিজের দোকানের গ্রাহক তালিকা — হিরো,
    // দোকান কার্ড, রিপোর্ট-বোতাম, নতুন কাস্টমার কিছুই নয়।
    if (widget.me.isEmployee) {
      return Scaffold(
        body: ResponsiveBody(
          child: CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Row(children: [
                  const Icon(Icons.store, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(Lang.t('your_shop'),
                              style: const TextStyle(
                                  fontSize: 14, color: Colors.grey)),
                          Text(widget.me.shopName ?? '',
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.bold),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                        ]),
                  ),
                ]),
              ),
            ),
            SliverToBoxAdapter(child: _searchRow(showQr: false)),
            SliverToBoxAdapter(child: _chipsRow()),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(Lang.t('customers_list_title'),
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                ),
              ),
            ),
            _customerSliver(filtered),
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ]),
        ),
      );
    }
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
    // হোম ট্যাব (ছবির ক্রমে): দোকান বদলানো (একাধিক থাকলে) → হিরো
    // → দোকান কার্ড → অপেক্ষমাণ কার্ড → ৩ বোতাম → সার্চ → চিপ →
    // গ্রাহক তালিকা।
    return Scaffold(
      body: ResponsiveBody(
        child: CustomScrollView(slivers: [
          if (_shops.length > 1)
            SliverToBoxAdapter(child: _shopSwitcher()),
          SliverToBoxAdapter(child: _heroCard()),
          SliverToBoxAdapter(child: _shopCardSection()),
          SliverToBoxAdapter(child: _pendingCards()),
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

  /// দোকান বদলানো — একাধিক দোকান/ব্রাঞ্চ/ব্যবসা থাকলে চিপে বাছাই।
  /// প্রতিটা দোকানের হিসাব সম্পূর্ণ আলাদা।
  Widget _shopSwitcher() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(Lang.t('switch_shop'),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          SizedBox(
            height: chipRowHeight(context),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final s in _shops)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: s.isVerified
                          ? const Icon(Icons.verified,
                              size: 18, color: Color(0xFF1D7BF5))
                          : const Icon(Icons.store, size: 18),
                      label: Text(s.name, style: const TextStyle(fontSize: 16)),
                      selected: s.id == widget.api.currentShopId,
                      onSelected: (_) => _switchShop(s),
                    ),
                  ),
              ],
            ),
          ),
        ]),
      );

  /// অপেক্ষমাণ জমা অনুরোধ ও কর্মচারীর কার্ড — সংখ্যাসহ, চাপলেই
  /// তালিকা খোলে (অনুমোদন/বাতিল ওখানেই)।
  Widget _pendingCards() {
    if (_pendingJoma == 0 && _pendingEmployees == 0) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(children: [
        if (_pendingJoma > 0)
          Card(
            color: Colors.orange.withOpacity(0.14),
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const Icon(Icons.payments, size: 30, color: Colors.orange),
              title: Text(
                  Lang.t('joma_req_waiting_count')
                      .replaceAll('{count}', bn('$_pendingJoma')),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => JomaRequestsScreen(
                          api: widget.api, me: widget.me)),
                );
                _load();
              },
            ),
          ),
        if (_pendingEmployees > 0)
          Card(
            color: Colors.blue.withOpacity(0.12),
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.badge, size: 30, color: Colors.blue),
              title: Text(
                  Lang.t('employee_waiting_count')
                      .replaceAll('{count}', bn('$_pendingEmployees')),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          EmployeesScreen(api: widget.api, me: widget.me)),
                );
                _loadPendingCounts();
              },
            ),
          ),
      ]),
    );
  }

  /// হিরো কার্ড — মোট বাকি (শুধু যাদের বাকি আছে তাদের যোগফল;
  /// কারো অগ্রিম অন্যের বাকি কমাবে না, মোট ঋণাত্মক হবে না) খুব
  /// বড় লাল অক্ষরে, যাতে জমা দিলেই উপরের সংখ্যা কমে; নিচে
  /// ছোট করে মোট জমা আর আজকের জমা।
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
              child: Text(taka(_shopDueTotal),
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

  /// দোকান কার্ড — চলতি দোকানের নাম + নীল টিক + দোকান কোড
  /// (সোনালি চিপ) + কপি বোতাম; বামে দোকানদারের নিজের ছোট ছবি।
  /// ভেরিফাইড ব্যাজ/সার্টিফিকেট চলতি দোকানেরই — অন্য দোকানের নয়।
  Widget _shopCardSection() {
    final shop = _currentShop;
    final shopName = shop?.name ?? widget.me.shopName ?? widget.me.name;
    final shopCode = shop?.code ?? widget.me.shopCode;
    final verified = shop?.isVerified ?? widget.me.isVerified;
    // দোকান কোডও নেই, ভেরিফাইডও নয় — কার্ড দেখানোর কিছু নেই।
    if ((shopCode == null || shopCode.isEmpty) && !verified) {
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
                  child: Text(shopName,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                ),
                if (verified) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.verified, color: Color(0xFF1D7BF5), size: 24),
                  const SizedBox(width: 4),
                  Text(Lang.t('verified'),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1D7BF5))),
                ],
              ]),
            ),
          ]),
          if (shopCode != null && shopCode.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.key, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(Lang.t('your_shop_code'),
                      style: const TextStyle(fontSize: 15, color: Colors.grey)),
                  Text(shopCode,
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
          // ভেরিফাইড সার্টিফিকেট — শুধু ভেরিফাইড দোকান পায়,
          // সার্টিফিকেটে এই দোকানেরই নাম/কোড/তারিখ থাকে।
          if (verified) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => CertificateScreen(me: widget.me, shop: shop)),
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
  Widget _searchRow({bool showQr = true}) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Row(children: [
          Expanded(
            child: TextField(
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: Lang.t('search_hint'), border: const OutlineInputBorder()),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          if (showQr) const SizedBox(width: 8),
          // QR স্ক্যান — কাস্টমারের QR কার্ড স্ক্যান করলে তার হিসাব খুলবে।
          if (showQr)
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
        // পরিশোধ সম্পন্ন — শুধু ব্যালেন্স সত্যিই ০ আর লেনদেন
        // থাকলে; বাকি বা অগ্রিম থাকলে কখনো নয়।
        if (showPaidOffBadge(t, _hasTx.contains(cust.id)))
          _tileChip(Lang.t('paid_off'), Colors.green),
        // অফলাইনে যোগ করা — সার্ভারে ওঠা বাকি।
        if (cust.isLocalOnly)
          _tileChip(Lang.t('customer_pending_sync'), Colors.orange),
      ],
    );
    final phone = InkWell(
      onTap: () => _copyPhone(cust.phone),
      child: Text(bn(cust.phone), style: const TextStyle(fontSize: 15)),
    );
    // বাকির টাকা বড় অঙ্ক হলেও মাপমতো ছোট হয়ে বসবে, নামের
    // জায়গা পুরোটা খেয়ে ফেলবে না। অগ্রিম থাকলে মাইনাস বাকি
    // নয় — "অগ্রিম ৳X" সবুজে।
    final dueAmount = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 128),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
            t.hasAdvance
                ? Lang.t('advance_amount').replaceAll('{amount}', taka(t.advance))
                : Lang.t('due_amount').replaceAll('{amount}', taka(t.balance)),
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
  // নম্বর বদলালে পর্দার কাস্টমারও সাথে সাথে বদলায়।
  late AppUser _cust = widget.customer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<LedgerEntry> entries;
    try {
      if (_cust.isLocalOnly) throw Exception('local-customer');
      entries = await widget.api.listLedger(customerId: _cust.id);
    } catch (_) {
      entries = await LocalDb.ledgerFor(widget.me, customerId: _cust.id);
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

  /// কাস্টমারের নম্বর বদলানো — পুরনো হিসাব সব নতুন
  /// নম্বরেই থাকবে; নতুন নম্বর অন্য কারো হলে সার্ভার বাধা দেয়।
  Future<void> _changePhone() async {
    if (_cust.isLocalOnly) {
      snack(context, Lang.t('sync_first'));
      return;
    }
    final ctrl = TextEditingController(text: _cust.phone);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(Lang.t('change_phone_title'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(Lang.t('change_phone_body'),
                  style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 16),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                    labelText: Lang.t('new_mobile_number'),
                    border: const OutlineInputBorder()),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(Lang.t('cancel'),
                  style: const TextStyle(fontSize: 16))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(Lang.t('change_phone'),
                  style: const TextStyle(fontSize: 16))),
        ],
      ),
    );
    if (ok != true) return;
    final phone = normalizeBdPhone(ctrl.text.trim());
    if (!RegExp(r'^01[3-9]\d{8}$').hasMatch(phone)) {
      if (mounted) snack(context, Lang.t('phone_invalid'));
      return;
    }
    try {
      final updated =
          await widget.api.changeCustomerPhone(_cust.id, phone);
      await LocalDb.insertUserLocal(updated);
      if (mounted) {
        setState(() => _cust = updated);
        snack(context, Lang.t('phone_changed'));
      }
    } catch (e) {
      if (mounted) snack(context, '$e'.replaceFirst('Exception: ', ''));
    }
  }

  /// কাস্টমার আর্কাইভ — তালিকা থেকে সরে যাবে, হিসাব থাকবে।
  /// বাকি থাকলে সতর্কবার্তা দেখায়।
  Future<void> _archiveCustomer() async {
    final cust = _cust;
    if (cust.isLocalOnly) {
      snack(context, Lang.t('sync_first'));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(Lang.t('archive_confirm_title'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                Lang.t('archive_confirm_body')
                    .replaceAll('{name}', cust.name),
                style: const TextStyle(fontSize: 16)),
            if (_balance > 0) ...[
              const SizedBox(height: 12),
              Text(
                  Lang.t('archive_due_warning')
                      .replaceAll('{amount}', taka(_balance)),
                  style: const TextStyle(
                      fontSize: 16,
                      color: Colors.red,
                      fontWeight: FontWeight.bold)),
            ],
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(Lang.t('cancel'),
                  style: const TextStyle(fontSize: 16))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(Lang.t('archive_customer'),
                  style: const TextStyle(fontSize: 16))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.archiveCustomer(cust.id, true);
      if (mounted) {
        snack(context, Lang.t('customer_archived'));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) snack(context, '$e'.replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cust = _cust;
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
          // নম্বর বদলানো শুধু দোকানদার করতে পারেন।
          if (widget.me.isShopkeeper)
            IconButton(
              iconSize: 28,
              icon: const Icon(Icons.phone_android),
              tooltip: Lang.t('change_phone'),
              onPressed: _changePhone,
            ),
          // আর্কাইভ শুধু দোকানদার করতে পারেন।
          if (widget.me.isShopkeeper)
            IconButton(
              iconSize: 28,
              icon: const Icon(Icons.archive_outlined),
              tooltip: Lang.t('archive_customer'),
              onPressed: _archiveCustomer,
            ),
          // রিমাইন্ডার শুধু দোকানদার পাঠাবেন — কর্মচারী নয়।
          if (_balance > 0 && !widget.me.isEmployee)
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
