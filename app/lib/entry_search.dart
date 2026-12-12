import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'lang.dart';
import 'models.dart';
import 'responsive.dart';
import 'screens.dart' show CustomerDetailScreen, snack;
import 'utils.dart';

/// পুরনো এন্ট্রি খোঁজা — অঙ্ক, নোট, তারিখ, নাম, নম্বর দিয়ে।
/// বাংলা/ইংরেজি অঙ্ক দুটোতেই মেলে (৫০০ লিখলেও 500-এর এন্ট্রি
/// আসবে)। একাধিক শব্দ লিখলে সবগুলোই মিলতে হবে।

/// খোঁজার লেখা এক আকারে: বাংলা অঙ্ক → লাতিন, ছোট হাতের,
/// কমা/৳ বাদ (অঙ্ক মেলাতে সুবিধা)।
String normalizeSearchText(String s) => normalizeDigits(s)
    .toLowerCase()
    .replaceAll(',', '')
    .replaceAll('৳', '')
    .trim();

/// একটা এন্ট্রি খোঁজার লেখার সাথে মেলে কি না।
/// [customerName]/[customerPhone] দিলে সেগুলোতেও খোঁজে
/// (সব কাস্টমারের এন্ট্রি একসাথে খোঁজার সময়)।
bool entryMatchesQuery(
  LedgerEntry e,
  String query, {
  String? customerName,
  String? customerPhone,
}) {
  final q = normalizeSearchText(query);
  if (q.isEmpty) return true;
  final amountInt = e.amount.toStringAsFixed(0);
  final amountDec = e.amount.toStringAsFixed(2);
  final d = parseIso(e.date);
  final haystack = normalizeSearchText([
    amountInt,
    amountDec,
    e.note,
    e.date, // yyyy-MM-dd
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}',
    bnDate(d),
    bnMonthYear(d),
    e.isBaki ? 'baki বাকি' : 'joma জমা',
    e.paymentMethod ?? '',
    e.paymentMethodBn,
    e.trxId ?? '',
    customerName ?? e.customerName,
    customerPhone ?? e.customerPhone ?? '',
    e.createdByName ?? '',
  ].join(' '));
  return q.split(RegExp(r'\s+')).every((token) => haystack.contains(token));
}

/// ফোনের কন্টাক্ট থেকে নাম-নম্বর বাছাই — Android-এর সিস্টেম
/// কন্টাক্ট পিকার (ACTION_PICK), তাই আলাদা কন্টাক্ট পারমিশন
/// লাগে না। শুধু Android-এ; অন্য প্ল্যাটফর্মে supported=false
/// (বোতামই দেখানো হয় না)।
class ContactPicker {
  static const _channel = MethodChannel('hisabghor/contacts');

  static bool get supported => Platform.isAndroid;

  /// কন্টাক্ট বাছলে (name, phone) — নম্বর পরিষ্কার করা (01...);
  /// বাতিল করলে বা ব্যর্থ হলে null, কিছু বদলায় না।
  static Future<({String name, String phone})?> pick() async {
    if (!supported) return null;
    try {
      final res = await _channel.invokeMethod<Map>('pickContact');
      if (res == null) return null;
      final name = '${res['name'] ?? ''}'.trim();
      final phone = normalizeBdPhone('${res['phone'] ?? ''}');
      if (name.isEmpty && phone.isEmpty) return null;
      return (name: name, phone: phone);
    } catch (_) {
      return null;
    }
  }

  /// ফোনের সব কন্টাক্ট (নাম + নম্বর) — একসাথে অনেক কাস্টমার
  /// যোগের জন্য। এখানে READ_CONTACTS অনুমতি লাগে (সিস্টেম
  /// চাইবে); অনুমতি না দিলে/ব্যর্থ হলে ফাঁকা তালিকা।
  /// নম্বর পরিষ্কার করা (01...), ঠিকঠাক মোবাইল না হলে বাদ,
  /// একই নম্বর একবারই।
  static Future<List<({String name, String phone})>> listAll() async {
    if (!supported) return [];
    try {
      final res = await _channel.invokeMethod<List>('listContacts');
      if (res == null) return [];
      final seen = <String>{};
      final out = <({String name, String phone})>[];
      for (final item in res) {
        if (item is! Map) continue;
        final phone = normalizeBdPhone('${item['phone'] ?? ''}');
        if (!RegExp(r'^01[3-9]\d{8}$').hasMatch(phone)) continue;
        if (!seen.add(phone)) continue;
        var name = '${item['name'] ?? ''}'.trim();
        if (name.isEmpty) name = phone;
        out.add((name: name, phone: phone));
      }
      out.sort((a, b) => a.name.compareTo(b.name));
      return out;
    } catch (_) {
      return [];
    }
  }
}

/// সব কাস্টমারের এন্ট্রি একসাথে খোঁজা (দোকানদার/কর্মচারী) —
/// নাম, নম্বর, অঙ্ক বা নোট দিয়ে। সার্ভারে খোঁজে, শুধু নিজের
/// দোকানের এন্ট্রি আসে। ফলাফলে চাপ দিলে ওই কাস্টমারের
/// বিস্তারিতে যায়।
class EntrySearchScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const EntrySearchScreen({super.key, required this.api, required this.me});

  @override
  State<EntrySearchScreen> createState() => _EntrySearchScreenState();
}

class _EntrySearchScreenState extends State<EntrySearchScreen> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<LedgerEntry> _results = [];
  List<AppUser> _customers = [];
  bool _loading = false;
  bool _searched = false;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    // ফলাফল থেকে বিস্তারিতে যেতে কাস্টমারের পুরো তথ্য লাগে।
    widget.api.listCustomers().then((list) {
      if (mounted) setState(() => _customers = list);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    if (v.trim().isEmpty) {
      setState(() {
        _results = [];
        _searched = false;
        _offline = false;
        _loading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(v));
  }

  Future<void> _search(String q) async {
    setState(() => _loading = true);
    try {
      final res = await widget.api.searchLedger(q.trim());
      if (!mounted) return;
      setState(() {
        _results = res;
        _searched = true;
        _offline = false;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _results = [];
        _searched = true;
        _offline = true;
        _loading = false;
      });
    }
  }

  void _openCustomer(LedgerEntry e) {
    AppUser? cust;
    for (final c in _customers) {
      if (c.id == e.customerId) {
        cust = c;
        break;
      }
    }
    cust ??= AppUser(
      id: e.customerId,
      name: e.customerName,
      phone: e.customerPhone ?? '',
      role: 'customer',
      shopId: e.shopId,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerDetailScreen(
            api: widget.api, me: widget.me, customer: cust!),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(Lang.t('entry_search_title'))),
      body: ResponsiveBody(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _ctrl,
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: Lang.t('entry_search_all_hint'),
                border: const OutlineInputBorder(),
                suffixIcon: _ctrl.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _ctrl.clear();
                          _onChanged('');
                        },
                      ),
              ),
              onChanged: (v) {
                setState(() {});
                _onChanged(v);
              },
              onSubmitted: (v) {
                if (v.trim().isNotEmpty) _search(v);
              },
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          Expanded(
            child: _results.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _offline
                            ? Lang.t('entry_search_offline')
                            : _searched
                                ? Lang.t('no_search_results')
                                : Lang.t('entry_search_all_hint'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: _results.length,
                    itemBuilder: (c, i) {
                      final e = _results[i];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 6),
                        leading: CircleAvatar(
                          radius: 28,
                          backgroundColor: e.isBaki
                              ? Colors.red.shade100
                              : Colors.green.shade100,
                          child: Icon(
                              e.isBaki
                                  ? Icons.shopping_bag
                                  : Icons.payments,
                              size: 28,
                              color: e.isBaki ? Colors.red : Colors.green),
                        ),
                        title: Text(
                          '${e.customerName}  •  '
                          '${e.isBaki ? Lang.t('baki') : Lang.t('joma')}  '
                          '${taka(e.amount)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${bnDate(parseIso(e.date))}'
                          '${e.customerPhone == null || e.customerPhone!.isEmpty ? '' : ' • ${bn(e.customerPhone!)}'}'
                          '${e.paymentMethodBn.isEmpty ? '' : ' • ${e.paymentMethodBn}'}'
                          '${e.note.isEmpty ? '' : ' — ${e.note}'}',
                          style: const TextStyle(fontSize: 15),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _openCustomer(e),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

/// কন্টাক্ট বাছাই ব্যর্থ হলে বার্তা (বাতিলে কোনো বার্তা নয়)।
void contactPickFailed(BuildContext context) =>
    snack(context, Lang.t('contact_pick_failed'));
