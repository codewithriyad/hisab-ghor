import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'lang.dart';
import 'local_db.dart';
import 'models.dart';
import 'notify_service.dart';
import 'sms_payment.dart';
import 'utils.dart';

/// SMS চ্যানেল (নেটিভ, MainActivity.kt) + SMS পড়ে জমা ধরা +
/// অটো রিমাইন্ডারের লজিক। শুধু Android-এ চলে; ডেস্কটপে সব নিরাপদে
/// কিছুই করে না। পারমিশন শুধু ব্যবহারকারী Settings-এ চালু করলেই
/// চাওয়া হয় — ডিফল্টে দুটো সুইচই OFF।
class SmsService {
  static const _channel = MethodChannel('hisabghor/sms');

  static bool get supported => Platform.isAndroid;

  /// READ_SMS + SEND_SMS দুটোই আছে কি না।
  static Future<bool> hasPermission() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('hasSmsPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// তিনটি SMS পারমিশন একসাথে চায় (READ/RECEIVE/SEND)।
  /// ব্যবহারকারী না দিলে false — অ্যাপের কিছু ভাঙে না।
  static Future<bool> requestPermission() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('requestSmsPermissions') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// গত 24 ঘণ্টার ইনবক্স SMS (নতুন আগে) — পারমিশন না থাকলে খালি।
  static Future<List<Map<String, dynamic>>> queryInboxSince(
      DateTime since) async {
    if (!supported) return [];
    try {
      final res = await _channel.invokeMethod<List>('queryInbox',
          {'sinceMs': since.millisecondsSinceEpoch});
      return (res ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// SmsManager দিয়ে সরাসরি SMS পাঠায় (মেসেজ অ্যাপ খোলে না)।
  static Future<bool> sendSms(String phone, String body) async {
    if (!supported) return false;
    try {
      return await _channel
              .invokeMethod<bool>('sendSms', {'phone': phone, 'body': body}) ??
          false;
    } catch (_) {
      return false;
    }
  }
}

/// SMS থেকে ধরা একটা জমা — শুধু মিলেছে এমন পেমেন্টই থাকে।
/// customer একা মিললে সেটাই; Ref-এ একাধিক মিললে candidates-এ সবাই
/// (দোকানদার বাছবে)। কোনো মিল না থাকলে এই অবজেক্টই বানানো হয় না —
/// অচেনা পেমেন্ট সম্পূর্ণ উপেক্ষা করা হয়।
class DetectedPayment {
  final SmsPayment payment;
  final AppUser? customer; // একক মিল (নম্বর বা Ref)
  final List<AppUser> candidates; // Ref-এ একাধিক মিল হলে বাছাইয়ের তালিকা
  final String matchSource; // 'phone' | 'ref'
  const DetectedPayment({
    required this.payment,
    this.customer,
    this.candidates = const [],
    this.matchSource = '',
  });
}

/// গত ২৪ ঘণ্টার SMS স্ক্যান করে bKash/Nagad-এর জমা বের করো।
/// প্রসেস করা SMS (এন্ট্রি হয়েছে বা বাদ দেওয়া হয়েছে) আর দেখাবে না।
class SmsPayments {
  static const _processedKey = 'sms_processed_ids';

  static Future<List<String>> _processedIds() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_processedKey) ?? [];
  }

  static Future<void> markProcessed(String smsId) async {
    final p = await SharedPreferences.getInstance();
    final ids = (p.getStringList(_processedKey) ?? []).toSet();
    ids.add(smsId);
    final list = ids.toList();
    await p.setStringList(
        _processedKey, list.length > 200 ? list.sublist(list.length - 200) : list);
  }

  /// নাম স্বাভাবিক করা: ছোট হাত + বাড়তি ফাঁকা একটা করে
  /// (বাংলা/ইংরেজি দুটোতেই চলে)।
  static String _normName(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  /// নামের সাধারণ শব্দ — প্রথম নাম হিসেবে গোনা যাবে না
  /// (যেমন "মোঃ রহিম"-এর "মোঃ")।
  static const _genericNameWords = {
    'mohammad', 'mohammed', 'mohd', 'মোহাম্মদ', 'মোহাম্মাদ', 'মোঃ', 'মো', 'জনাব',
  };

  /// নামের চেনা যায় এমন শব্দ: ৩ অক্ষরের কম নয়, সাধারণ শব্দ নয়।
  static List<String> _distinctiveWords(String name) => _normName(name)
      .split(' ')
      .where((w) => w.length >= 3 && !_genericNameWords.contains(w))
      .toList();

  /// Ref-এর লেখা দিয়ে কাস্টমার মেলাও।
  /// ১. পুরো নাম হুবহু মিললে শুধু সেই কাস্টমার। ২. না মিললে Ref-এ নামের
  /// কোনো চেনা শব্দ (যেমন প্রথম নাম — "সাকিব" → "সাকিব আল হাসান")
  /// থাকলে মিল ধরা হয়। নাম যে ভাষায় সেভ করা, সেই ভাষাতেই মেলে
  /// (বাংলা Ref বাংলা নামে, ইংরেজি Ref ইংরেজি নামে)। একাধিক মিললে
  /// সবাইকে ফেরায় — দোকানদার বাছবে।
  static List<AppUser> matchCustomersByRef(
      String? ref, List<AppUser> customers) {
    if (ref == null) return [];
    final refNorm = _normName(ref);
    if (refNorm.isEmpty) return [];
    final exact =
        customers.where((c) => _normName(c.name) == refNorm).toList();
    if (exact.isNotEmpty) return exact;
    final refWords = refNorm.split(' ').toSet();
    return customers.where((c) {
      if (_normName(c.name).isEmpty) return false;
      return _distinctiveWords(c.name).any(refWords.contains);
    }).toList();
  }

  /// একটা পার্স করা পেমেন্টকে কাস্টমারের সাথে মেলাও।
  /// ১. নম্বর মিললে সেই কাস্টমার (সবচেয়ে নির্ভরযোগ্য)।
  /// ২. নম্বর না মিললে Ref-এর নাম দিয়ে। কিছুই না মিললে null —
  /// অচেনা পেমেন্ট সম্পূর্ণ উপেক্ষা করা হয়।
  static DetectedPayment? matchPayment(
      SmsPayment parsed, List<AppUser> customers) {
    final byPhone = <String, AppUser>{};
    for (final c in customers) {
      final n = SmsPayment.normalizePhone(c.phone);
      if (n != null) byPhone[n] = c;
    }
    final byPhoneMatch = byPhone[parsed.senderPhone];
    if (byPhoneMatch != null) {
      return DetectedPayment(
          payment: parsed, customer: byPhoneMatch, matchSource: 'phone');
    }
    final refMatches = matchCustomersByRef(parsed.reference, customers);
    if (refMatches.length == 1) {
      return DetectedPayment(
          payment: parsed, customer: refMatches.first, matchSource: 'ref');
    }
    if (refMatches.length > 1) {
      return DetectedPayment(
          payment: parsed, candidates: refMatches, matchSource: 'ref');
    }
    return null;
  }

  /// স্ক্যান করে নতুন জমাগুলো ফেরাও — শুধু মিলেছে এমন (নম্বর বা Ref-এর
  /// নামে)। নম্বর+নাম কিছুই না মিললে পেমেন্ট সম্পূর্ণ উপেক্ষা করা হয়:
  /// ডায়ালগে আসে না, কোনো রেকর্ড নয়, প্রসেসড হিসেবেও চিহ্নিত হয় না
  /// (পরে কাস্টমার যোগ হলে তখন মিলতে পারবে)।
  static Future<List<DetectedPayment>> scan(ApiClient api, AppUser me) async {
    if (!me.isShopkeeper || !await SmsService.hasPermission()) return [];
    final since = DateTime.now().subtract(const Duration(hours: 24));
    final raw = await SmsService.queryInboxSince(since);
    final processed = (await _processedIds()).toSet();
    List<AppUser> customers;
    try {
      customers = await api.listCustomers();
    } catch (_) {
      customers = await LocalDb.customersFor(me);
    }
    final out = <DetectedPayment>[];
    for (final m in raw) {
      final id = '${m['id'] ?? ''}';
      if (id.isEmpty || processed.contains(id)) continue;
      final parsed = SmsPayment.parse(
        address: '${m['address'] ?? ''}',
        body: '${m['body'] ?? ''}',
        dateMs: (m['date'] as num?)?.toInt() ?? 0,
        smsId: id,
      );
      if (parsed == null) continue;
      final matched = matchPayment(parsed, customers);
      if (matched != null) out.add(matched);
    }
    return out;
  }

  /// ধরা জমাগুলো একবারে দেখিয়ে এক চাপে এন্ট্রি করাও।
  /// শুধু মিলেছে এমন পেমেন্টই দেখায় — নম্বর মিলেছে, বা Ref-এর নাম
  /// মিলেছে। Ref-এ একাধিক কাস্টমার মিললে কে পাঠিয়েছে দোকানদার
  /// বেছে নেয়। নম্বর+নাম কিছুই না মিললে পেমেন্ট এখানে আসেই না।
  /// বন্ধ করলেও দেখানো SMS-গুলো প্রসেসড হিসেবে চিহ্নিত হয় —
  /// একই SMS আর দেখাবে না।
  static Future<void> maybeShow(
      BuildContext context, ApiClient api, AppUser me) async {
    final p = await SharedPreferences.getInstance();
    if (p.getBool('sms_detect_enabled') != true) return;
    if (!context.mounted) return;
    final found = await scan(api, me);
    if (found.isEmpty || !context.mounted) return;
    final remaining = List<DetectedPayment>.from(found);
    await showDialog(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, setS) {
            Future<void> confirmFor(AppUser customer, DetectedPayment d) async {
              final ok = await _confirmPayment(api, me, d.payment, customer);
              if (ok && c.mounted) {
                setS(() => remaining.remove(d));
                ScaffoldMessenger.of(c).showSnackBar(SnackBar(
                    content: Text(Lang.t('sms_payment_saved')
                        .replaceAll('{name}', customer.name))));
              }
            }

            String methodLabel(String method) => method == 'bkash'
                ? Lang.t('pay_bkash')
                : Lang.t('pay_nagad');

            Widget payTile(AppUser customer, DetectedPayment d,
                {bool showRef = false}) {
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: Colors.green.shade100,
                  child: const Icon(Icons.payments, color: Colors.green),
                ),
                title: Text(customer.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w600)),
                subtitle: Text(
                    showRef
                        ? "${Lang.t('sms_ref_match').replaceAll('{ref}', d.payment.reference ?? '').replaceAll('{name}', customer.name)}\n${taka(d.payment.amount)} • ${methodLabel(d.payment.method)}"
                        : '${taka(d.payment.amount)} • ${methodLabel(d.payment.method)}',
                    style: const TextStyle(fontSize: 15)),
                isThreeLine: showRef,
                trailing: FilledButton(
                  onPressed: () => confirmFor(customer, d),
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8)),
                  child: Text(Lang.t('sms_confirm_joma'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 15)),
                ),
              );
            }

            return AlertDialog(
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              title: Text(Lang.t('sms_detect_title'),
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(Lang.t('sms_detect_body'),
                          style: const TextStyle(fontSize: 15)),
                      const SizedBox(height: 12),
                      for (final d in remaining) ...[
                        if (d.customer != null) ...[
                          payTile(d.customer!, d,
                              showRef: d.matchSource == 'ref'),
                          const Divider(height: 8),
                        ] else ...[
                          // Ref-এ একাধিক মিল — কে পাঠিয়েছে দোকানদার বাছবে।
                          Padding(
                            padding:
                                const EdgeInsets.only(top: 4, bottom: 2),
                            child: Text(
                                "${Lang.t('sms_multi_match')} — Ref: '${d.payment.reference}' (${taka(d.payment.amount)} • ${methodLabel(d.payment.method)})",
                                style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600)),
                          ),
                          for (final cand in d.candidates) ...[
                            payTile(cand, d),
                            const Divider(height: 8),
                          ],
                        ],
                      ],
                      if (remaining.isEmpty)
                        Text(Lang.t('sms_all_done'),
                            style: const TextStyle(fontSize: 15)),
                    ]),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: Text(Lang.t('close'),
                      style: const TextStyle(fontSize: 16)),
                ),
              ],
            );
          }),
    );
    // ডায়ালগ বন্ধ হলে দেখানো সব SMS প্রসেসড — আর দেখাবে না।
    for (final d in found) {
      await markProcessed(d.payment.smsId);
    }
  }

  /// একটা ধরা জমা এন্ট্রি করো — অনলাইনে সার্ভারে, অফলাইনে লোকাল+কিউ।
  static Future<bool> _confirmPayment(ApiClient api, AppUser me,
      SmsPayment payment, AppUser customer) async {
    final body = {
      'customer_id': customer.id,
      'type': 'joma',
      'amount': payment.amount,
      'date': isoDate(DateTime.now()),
      'note': Lang.t('sms_auto_note'),
      'payment_method': payment.method,
    };
    try {
      final created = await api.createLedger(body);
      await LocalDb.insertLedgerLocal(created);
      await markProcessed(payment.smsId);
      return true;
    } catch (_) {
      final localId = 'local-${DateTime.now().millisecondsSinceEpoch}';
      await LocalDb.insertLedgerLocal(LedgerEntry(
        id: localId,
        customerId: customer.id,
        customerName: customer.name,
        type: 'joma',
        amount: payment.amount,
        date: isoDate(DateTime.now()),
        note: Lang.t('sms_auto_note'),
        createdBy: me.id,
        pendingSync: true,
        paymentMethod: payment.method,
      ));
      await LocalDb.enqueue(
          'ledger.create', {...body, 'local_id': localId, 'id': localId});
      await markProcessed(payment.smsId);
      return true;
    }
  }
}

/// অটো রিমাইন্ডার — ঠিক করা দিন+সময়ে বাকি থাকা কাস্টমারদের SMS।
/// ব্যাকগ্রাউন্ড টাস্ক শুধু "আজ দিন" কি না দেখে জানান দেয়; আসল পাঠানো
/// ফোরগ্রাউন্ডে এক চাপে হয় (ব্যাকগ্রাউন্ড থেকে SMS পাঠানো নির্ভরযোগ্য
/// নয় — প্লাগইন/চ্যানেল ব্যাকগ্রাউন্ড আইসোলেটে নাও চলতে পারে)।
class AutoRemind {
  static const _enabledKey = 'auto_remind_enabled';
  static const _daysKey = 'auto_remind_days';
  static const _timeKey = 'auto_remind_time';
  static const _lastWeekKey = 'auto_remind_last_week';

  /// এই সপ্তাহের সোমবারের তারিখ (yyyy-MM-dd) — সপ্তাহের ডিডুপ চাবি।
  static String weekKey([DateTime? at]) {
    final now = at ?? DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    return isoDate(DateTime(monday.year, monday.month, monday.day));
  }

  /// আজ কি অটো রিমাইন্ডারের দিন+সময়, আর এই সপ্তাহে পাঠানো হয়নি তো?
  static Future<bool> isDue() async {
    final p = await SharedPreferences.getInstance();
    if (p.getBool(_enabledKey) != true) return false;
    final days = (p.getStringList(_daysKey) ?? []).toSet();
    final now = DateTime.now();
    if (!days.contains('${now.weekday}')) return false;
    final time = p.getString(_timeKey) ?? '09:00';
    final parts = time.split(':');
    final hour = int.tryParse(parts[0]) ?? 9;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    if (now.hour < hour || (now.hour == hour && now.minute < minute)) {
      return false;
    }
    return p.getString(_lastWeekKey) != weekKey(now);
  }

  static Future<void> markSent() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_lastWeekKey, weekKey());
  }

  /// বাকি আছে এমন কাস্টমারদের SMS পাঠাও (সর্বোচ্চ ৫০ জন, বাকি বেশি আগে)।
  /// ফেরায় (পাঠানো, ব্যর্থ, মোট)। সফল পাঠানো থাকলে সপ্তাহ চিহ্নিত হয়।
  static Future<({int sent, int failed, int total})> sendAll(
      ApiClient api, AppUser me) async {
    var sent = 0, failed = 0;
    List<AppUser> customers;
    try {
      customers = await api.listCustomers();
    } catch (_) {
      customers = await LocalDb.customersFor(me);
    }
    final due = <({AppUser customer, double balance})>[];
    List<LedgerEntry> all;
    try {
      all = await api.listLedger();
    } catch (_) {
      all = await LocalDb.ledgerFor(me);
    }
    final totals = <String, Totals>{};
    for (final e in all) {
      final t = totals[e.customerId] ?? const Totals(0, 0);
      totals[e.customerId] = e.isBaki
          ? Totals(t.totalBaki + e.amount, t.totalJoma)
          : Totals(t.totalBaki, t.totalJoma + e.amount);
    }
    for (final c in customers) {
      final b = (totals[c.id] ?? const Totals(0, 0)).balance;
      if (b > 0) due.add((customer: c, balance: b));
    }
    due.sort((a, b) => b.balance.compareTo(a.balance));
    final targets = due.take(50).toList();
    final shop = me.shopName ?? me.name;
    for (final item in targets) {
      final msg = Lang.t('remind_msg')
          .replaceAll('{name}', item.customer.name)
          .replaceAll('{shop}', shop)
          .replaceAll('{amount}', taka(item.balance));
      final ok = await SmsService.sendSms(item.customer.phone, msg);
      if (ok) {
        sent++;
      } else {
        failed++;
      }
    }
    if (sent > 0) await markSent();
    return (sent: sent, failed: failed, total: targets.length);
  }

  /// আজ দিন হলে দোকানদারকে এক চাপে পাঠানোর প্রম্পট দেখাও।
  static Future<void> maybePrompt(
      BuildContext context, ApiClient api, AppUser me) async {
    if (!me.isShopkeeper) return;
    if (!await isDue()) return;
    if (!await SmsService.hasPermission()) return;
    if (!context.mounted) return;
    List<AppUser> customers;
    try {
      customers = await api.listCustomers();
    } catch (_) {
      customers = await LocalDb.customersFor(me);
    }
    List<LedgerEntry> all;
    try {
      all = await api.listLedger();
    } catch (_) {
      all = await LocalDb.ledgerFor(me);
    }
    var count = 0;
    final totals = <String, Totals>{};
    for (final e in all) {
      final t = totals[e.customerId] ?? const Totals(0, 0);
      totals[e.customerId] = e.isBaki
          ? Totals(t.totalBaki + e.amount, t.totalJoma)
          : Totals(t.totalBaki, t.totalJoma + e.amount);
    }
    for (final c in customers) {
      if ((totals[c.id] ?? const Totals(0, 0)).balance > 0) count++;
    }
    if (count == 0 || !context.mounted) return;
    var sending = false;
    final send = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, setS) => AlertDialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            title: Text(Lang.t('auto_remind_today_title'),
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                child: Text(
                    Lang.t('auto_remind_today_body')
                        .replaceAll('{count}', bn('$count')),
                    style: const TextStyle(fontSize: 16)),
              ),
            ),
            actions: [
              TextButton(
                onPressed: sending ? null : () => Navigator.pop(c, false),
                child: Text(Lang.t('later'),
                    style: const TextStyle(fontSize: 16)),
              ),
              FilledButton(
                onPressed: sending
                    ? null
                    : () async {
                        setS(() => sending = true);
                        final res = await sendAll(api, me);
                        if (c.mounted) {
                          Navigator.pop(c, true);
                          ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(Lang.t('auto_remind_sent')
                                      .replaceAll('{sent}', bn('${res.sent}'))
                                      .replaceAll(
                                          '{total}', bn('${res.total}')))));
                        }
                      },
                child: sending
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(color: Colors.white))
                    : Text(Lang.t('auto_remind_send'),
                        style: const TextStyle(fontSize: 16)),
              ),
            ],
          )),
    );
    if (send == true) await markSent();
  }

  /// ব্যাকগ্রাউন্ড চেক (Workmanager) — আজ দিন হলে শুধু জানান দাও,
  /// অ্যাপ খুলে এক চাপে পাঠাতে বলো। SMS এখান থেকে পাঠানো হয় না।
  static Future<bool> checkDueInBackground() async {
    try {
      Lang.code.value =
          (await SharedPreferences.getInstance()).getString('app_language') ??
              'bn';
      if (!await isDue()) return true;
      await NotifyService.showAutoRemindDue();
      return true;
    } catch (_) {
      return true;
    }
  }
}
