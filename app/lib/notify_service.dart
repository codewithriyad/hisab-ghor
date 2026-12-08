import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'lang.dart';
import 'models.dart';
import 'utils.dart';

/// নতুন এন্ট্রির নোটিফিকেশন (শুধু দোকানদারের জন্য)।
/// WorkManager প্রতি ১৫ মিনিটে সার্ভার দেখে — কাস্টমার নতুন
/// বাকি/জমা দিলে ফোনে জানান আসে। Firebase লাগে না।
class NotifyService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> init() async {
    if (_ready) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(
        settings: const InitializationSettings(android: android));
    _ready = true;
  }

  /// Android 13+ — প্রথমবার নোটিফিকেশনের অনুমতি চায়।
  static Future<bool> requestPermission() async {
    final a = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await a?.requestNotificationsPermission() ?? true;
  }

  /// নোটিফিকেশনের অনুমতি আছে কি না (শুরুর পারমিশন স্ক্রিনের
  /// জন্য)। null = জানা যায়নি (Android নয়) — দেওয়া ধরে নাও।
  static Future<bool?> areNotificationsEnabled() async {
    final a = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await a?.areNotificationsEnabled();
  }

  static Future<void> showNewCustomer(String name) async {
    await init();
    await _plugin.show(
      id: 1002,
      title: Lang.t('new_customer_title'),
      body: Lang.t('new_customer_body').replaceAll('{name}', name),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'hisab-ghor-entries',
          Lang.t('notify_channel'),
          channelDescription: Lang.t('notify_channel_desc'),
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }

  /// অটো রিমাইন্ডারের দিন — অ্যাপ খুলে এক চাপে পাঠাতে বলো।
  /// SMS এখান থেকে পাঠানো হয় না, শুধু জানান দেওয়া হয়।
  static Future<void> showAutoRemindDue() async {
    await init();
    await _plugin.show(
      id: 1003,
      title: Lang.t('auto_remind_notify_title'),
      body: Lang.t('auto_remind_notify_body'),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'hisab-ghor-entries',
          Lang.t('notify_channel'),
          channelDescription: Lang.t('notify_channel_desc'),
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }

  /// নতুন জমা অনুরোধ — দোকানদারের ফোনে জানান।
  static Future<void> showJomaRequest(JomaRequest r) async {
    await init();
    await _plugin.show(
      id: 1004,
      title: Lang.t('notify_joma_req_title'),
      body: Lang.t('notify_joma_req_body')
          .replaceAll('{name}', r.customerName ?? '')
          .replaceAll('{amount}', taka(r.amount)),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'hisab-ghor-entries',
          Lang.t('notify_channel'),
          channelDescription: Lang.t('notify_channel_desc'),
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }

  /// জমা অনুরোধের সিদ্ধান্ত — কাস্টমারের ফোনে জানান।
  static Future<void> showJomaDecision(JomaRequest r) async {
    await init();
    await _plugin.show(
      id: 1005,
      title: Lang.t('notify_joma_decided_title'),
      body: Lang.t(r.isApproved
              ? 'notify_joma_approved_body'
              : 'notify_joma_rejected_body')
          .replaceAll('{amount}', taka(r.amount)),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'hisab-ghor-entries',
          Lang.t('notify_channel'),
          channelDescription: Lang.t('notify_channel_desc'),
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }

  static Future<void> showNewEntries(
      List<LedgerEntry> fresh, String shopName) async {
    await init();
    final byCustomer = <String, List<LedgerEntry>>{};
    for (final e in fresh) {
      byCustomer.putIfAbsent(e.customerName, () => []).add(e);
    }
    final lines = byCustomer.entries.map((kv) {
      final b = kv.value.where((e) => e.isBaki).fold(0.0, (s, e) => s + e.amount);
      final j = kv.value.where((e) => !e.isBaki).fold(0.0, (s, e) => s + e.amount);
      final parts = <String>[];
      if (b > 0) parts.add(Lang.t('notify_baki').replaceAll('{amount}', taka(b)));
      if (j > 0) parts.add(Lang.t('notify_joma').replaceAll('{amount}', taka(j)));
      return '${kv.key}: ${parts.join(', ')}';
    }).join('\n');
    await _plugin.show(
      id: 1001,
      title: Lang.t('notify_title'),
      body: lines,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'hisab-ghor-entries',
          Lang.t('notify_channel'),
          channelDescription: Lang.t('notify_channel_desc'),
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }
}

/// ব্যাকগ্রাউন্ড চেক — WorkManager ডিসপ্যাচার থেকে ডাকা হয়।
/// নতুন এন্ট্রি থাকলে নোটিফিকেশন দেখায়, না থাকলে চুপ থাকে।
Future<bool> checkNewEntries() async {
  try {
    final p = await SharedPreferences.getInstance();
    // ব্যাকগ্রাউন্ডে সেভ করা ভাষা প্রয়োগ করো (নোটিফিকেশনের লেখার জন্য)।
    Lang.code.value = p.getString('app_language') ?? 'bn';
    // ডিফল্ট চালু — শুধু Settings থেকে স্পষ্টভাবে বন্ধ করলেই থামে।
    if (p.getBool('notify_enabled') == false) return true;
    final meJson = p.getString('me_json');
    if (meJson == null) return true;
    final me = AppUser.fromJson(jsonDecode(meJson));
    if (me.isEmployee || me.isOwner) return true;
    final api = ApiClient();
    await api.load();
    if (api.token == null) return true;
    // কাস্টমার: নিজের জমা অনুরোধের সিদ্ধান্ত জানলে জানান।
    if (me.isCustomer) {
      final reqs = await api.listJomaRequests();
      final seen = (p.getStringList('notify_seen_joma_decisions') ?? []).toSet();
      final decided = reqs
          .where((r) => !r.isPending && !seen.contains('${r.id}:${r.status}'))
          .toList();
      for (final r in decided) {
        await NotifyService.showJomaDecision(r);
      }
      final keys = reqs
          .where((r) => !r.isPending)
          .map((r) => '${r.id}:${r.status}')
          .toList();
      await p.setStringList('notify_seen_joma_decisions',
          keys.length > 200 ? keys.sublist(keys.length - 200) : keys);
      return true;
    }
    final entries = await api.listLedger();
    final seen = (p.getStringList('notify_seen_ids') ?? []).toSet();
    final fresh = entries
        .where((e) => !seen.contains(e.id) && e.createdBy != me.id)
        .toList();
    if (fresh.isNotEmpty) {
      await NotifyService.showNewEntries(fresh, me.shopName ?? me.name);
    }
    // দেখা id-গুলো সংরক্ষণ করো (শেষ ৫০০টি), যাতে একই এন্ট্রিতে
    // বারবার নোটিফিকেশন না আসে।
    final ids = entries.map((e) => e.id).toList();
    await p.setStringList(
        'notify_seen_ids', ids.length > 500 ? ids.sublist(ids.length - 500) : ids);
    // নতুন কাস্টমার — দোকানে নতুন অ্যাকাউন্ট খুললে জানান।
    final customers = await api.listCustomers();
    final seenCustomers = p.getStringList('notify_seen_customer_ids');
    if (seenCustomers == null) {
      // প্রথমবার: এখনকার কাস্টমারদের শুধু চিনে রাখো, জানান দিয়ো না —
      // নাহলে পুরনো সব কাস্টমারের নোটিফিকেশন একসাথে আসত।
      await p.setStringList(
          'notify_seen_customer_ids', customers.map((c) => c.id).toList());
    } else {
      final seenSet = seenCustomers.toSet();
      final freshCustomers =
          customers.where((c) => !seenSet.contains(c.id)).toList();
      for (final c in freshCustomers) {
        await NotifyService.showNewCustomer(c.name);
      }
      final cIds = customers.map((c) => c.id).toList();
      await p.setStringList('notify_seen_customer_ids',
          cIds.length > 500 ? cIds.sublist(cIds.length - 500) : cIds);
    }
    // নতুন জমা অনুরোধ — সব দোকানের অপেক্ষমাণ অনুরোধ।
    try {
      final reqs = await api.listJomaRequests();
      final seenReqs = p.getStringList('notify_seen_joma_req_ids');
      if (seenReqs == null) {
        // প্রথমবার শুধু চিনে রাখো — পুরনো অপেক্ষমাণের ঝড় নয়।
        await p.setStringList(
            'notify_seen_joma_req_ids', reqs.map((r) => r.id).toList());
      } else {
        final seenSet = seenReqs.toSet();
        for (final r in reqs.where((r) => !seenSet.contains(r.id))) {
          await NotifyService.showJomaRequest(r);
        }
        final rIds = reqs.map((r) => r.id).toList();
        await p.setStringList('notify_seen_joma_req_ids',
            rIds.length > 200 ? rIds.sublist(rIds.length - 200) : rIds);
      }
    } catch (_) {}
    return true;
  } catch (_) {
    return true; // ব্যাকগ্রাউন্ড চেক ফেইল করলে অ্যাপের কিছু ভাঙে না
  }
}
