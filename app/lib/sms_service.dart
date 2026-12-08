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

/// SMS থেকে ধরা একটা জমা — মিললে কাস্টমার, না মিললে অচেনা।
class DetectedPayment {
  final SmsPayment payment;
  final AppUser? customer; // null = অচেনা নম্বর
  const DetectedPayment({required this.payment, this.customer});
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

  /// স্ক্যান করে নতুন জমাগুলো ফেরাও (মিলেছে + অচেনা — দুটোই)।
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
    final byPhone = <String, AppUser>{};
    for (final c in customers) {
      final n = SmsPayment.normalizePhone(c.phone);
      if (n != null) byPhone[n] = c;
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
      out.add(DetectedPayment(
          payment: parsed, customer: byPhone[parsed.senderPhone]));
    }
    return out;
  }

  /// ধরা জমাগুলো একবারে দেখিয়ে এক চাপে এন্ট্রি করাও।
  /// মিলেছে এমন প্রত্যেক সারিতে "জমা করুন" বোতাম; অচেনা নম্বর
  /// শুধু তথ্য হিসেবে দেখায় (এন্ট্রি হয় না)। বন্ধ করলেও SMS-গুলো
  /// প্রসেসড হিসেবে চিহ্নিত হয় — একই SMS আর দেখাবে না।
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
      builder: (c) => StatefulBuilder(builder: (c, setS) => AlertDialog(
            title: Text(Lang.t('sms_detect_title'),
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            content: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(Lang.t('sms_detect_body'),
                        style: const TextStyle(fontSize: 15)),
                    const SizedBox(height: 12),
                    for (final d in remaining) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: d.customer == null
                              ? Colors.grey.shade200
                              : Colors.green.shade100,
                          child: Icon(
                              d.customer == null
                                  ? Icons.person_off
                                  : Icons.payments,
                              color: d.customer == null
                                  ? Colors.grey
                                  : Colors.green),
                        ),
                        title: Text(
                            d.customer == null
                                ? Lang.t('sms_unknown_sender').replaceAll(
                                    '{phone}', bn(d.payment.senderPhone))
                                : d.customer!.name,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w600)),
                        subtitle: Text(
                            '${taka(d.payment.amount)} • ${d.payment.method == 'bkash' ? Lang.t('pay_bkash') : Lang.t('pay_nagad')}',
                            style: const TextStyle(fontSize: 15)),
                        trailing: d.customer == null
                            ? null
                            : FilledButton(
                                onPressed: () async {
                                  final ok = await _confirmPayment(
                                      api, me, d);
                                  if (ok && c.mounted) {
                                    setS(() => remaining.remove(d));
                                    ScaffoldMessenger.of(c).showSnackBar(
                                        SnackBar(
                                            content: Text(Lang.t(
                                                    'sms_payment_saved')
                                                .replaceAll(
                                                    '{name}', d.customer!.name))));
                                  }
                                },
                                child: Text(Lang.t('sms_confirm_joma'),
                                    style: const TextStyle(fontSize: 15)),
                              ),
                      ),
                      const Divider(height: 8),
                    ],
                    if (remaining.isEmpty)
                      Text(Lang.t('sms_all_done'),
                          style: const TextStyle(fontSize: 15)),
                  ]),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(Lang.t('close'),
                    style: const TextStyle(fontSize: 16)),
              ),
            ],
          )),
    );
    // ডায়ালগ বন্ধ হলে দেখানো সব SMS প্রসেসড — আর দেখাবে না।
    for (final d in found) {
      await markProcessed(d.payment.smsId);
    }
  }

  /// একটা ধরা জমা এন্ট্রি করো — অনলাইনে সার্ভারে, অফলাইনে লোকাল+কিউ।
  static Future<bool> _confirmPayment(
      ApiClient api, AppUser me, DetectedPayment d) async {
    final body = {
      'customer_id': d.customer!.id,
      'type': 'joma',
      'amount': d.payment.amount,
      'date': isoDate(DateTime.now()),
      'note': Lang.t('sms_auto_note'),
      'payment_method': d.payment.method,
    };
    try {
      final created = await api.createLedger(body);
      await LocalDb.insertLedgerLocal(created);
      await markProcessed(d.payment.smsId);
      return true;
    } catch (_) {
      final localId = 'local-${DateTime.now().millisecondsSinceEpoch}';
      await LocalDb.insertLedgerLocal(LedgerEntry(
        id: localId,
        customerId: d.customer!.id,
        customerName: d.customer!.name,
        type: 'joma',
        amount: d.payment.amount,
        date: isoDate(DateTime.now()),
        note: Lang.t('sms_auto_note'),
        createdBy: me.id,
        pendingSync: true,
        paymentMethod: d.payment.method,
      ));
      await LocalDb.enqueue('ledger.create', {...body, 'local_id': localId, 'id': localId});
      await markProcessed(d.payment.smsId);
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
            title: Text(Lang.t('auto_remind_today_title'),
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            content: Text(
                Lang.t('auto_remind_today_body')
                    .replaceAll('{count}', bn('$count')),
                style: const TextStyle(fontSize: 16)),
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
