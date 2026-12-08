import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lang.dart';
import 'local_db.dart';
import 'models.dart';

/// সার্ভার API ক্লায়েন্ট — সার্ভারই সত্যের উৎস।
/// সার্ভার URL একটাই, কোডে বাঁধা — অ্যাপে কোথাও দেখানো/বদলানো যায় না।
/// দোকান কোড normalize: ফাঁকা বাদ, বড় হাতের অক্ষর, ড্যাশ থাকুক বা
/// না থাকুক — "hg4821" / "HG-4821" / "HG 4821" সব "HG-4821"।
/// ৪ ডিজিট না হলে null (সার্ভারও একই নিয়মে যাচাই করে)।
String? normalizeShopCode(String raw) {
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (!RegExp(r'^\d{4}$').hasMatch(digits)) return null;
  return 'HG-$digits';
}

/// সার্ভারের এরর — স্ট্যাটাস কোডসহ, যাতে সেশন শেষ (401) বা
/// অ্যাকাউন্ট বন্ধ (403) আর নেটওয়ার্ক এরর আলাদা করা যায়।
class ApiException implements Exception {
  final int statusCode;
  final String message;
  const ApiException(this.statusCode, this.message);

  /// সার্ভার স্পষ্টভাবে সেশন বাতিল করেছে — তখনই শুধু লগআউট হবে।
  /// (401: টোকেন নেই/মেয়াদ শেষ/ইউজার নেই; 403 "বন্ধ": ব্লক করা।)
  bool get sessionDead =>
      statusCode == 401 || (statusCode == 403 && message.contains('বন্ধ'));

  @override
  String toString() => message;
}

class ApiClient {
  static const defaultServerUrl = 'https://hisabghor.swaptechbd.com/api';
  static const _kToken = 'jwt_token';
  static const _kUser = 'me_json';

  String baseUrl = defaultServerUrl;
  String? token;
  AppUser? me;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    // সার্ভার URL সবসময় একটাই — আগের কোনো কাস্টম URL থাকলে মুছে দাও।
    baseUrl = defaultServerUrl;
    await p.remove('server_url');
    token = p.getString(_kToken);
    final u = p.getString(_kUser);
    if (u != null) me = AppUser.fromJson(jsonDecode(u));
  }

  Future<void> saveSession(String t, AppUser user) async {
    final p = await SharedPreferences.getInstance();
    token = t;
    me = user;
    await p.setString(_kToken, t);
    await p.setString(_kUser, jsonEncode(user.toJson()));
  }

  /// লগইন করা ইউজারের তথ্য আপডেট (টোকেন ছোঁয়া হয় না) —
  /// প্রোফাইল বদলানোর পর me_json তাজা রাখতে।
  Future<void> saveUser(AppUser user) async {
    final p = await SharedPreferences.getInstance();
    me = user;
    await p.setString(_kUser, jsonEncode(user.toJson()));
  }

  /// চলতি অ্যাপের সংস্করণ — লগইনে সার্ভারে পাঠানো হয়, যাতে
  /// প্যানেলে দেখা যায় কে কোন ভার্সন চালাচ্ছে।
  Future<String> appVersion() async {
    try {
      return (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      return '';
    }
  }

  /// Google কানেক্টের অবস্থা সার্ভারে জানানো (প্যানেলে দেখাতে)।
  Future<void> reportGoogleStatus({required bool connected, String? email}) async {
    try {
      await _req('POST', '/auth/google-status', {
        'connected': connected,
        if (email != null) 'email': email,
      });
    } catch (_) {
      // অবস্থা জানাতে না পারলে অ্যাপের কাজ থামবে না — পরেরবার আবার যাবে।
    }
  }

  /// মালিকের ঘোষণা — সর্বশেষ ৫টি, নতুন আগে।
  Future<List<Map<String, dynamic>>> listAnnouncements() async {
    final res = await _req('GET', '/announcements');
    return (res['announcements'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  /// প্রমাণের ছবির URL ও auth হেডার (Image.network-এ লাগে)।
  String proofImageUrl(String entryId) => '$baseUrl/entries/$entryId/proof';
  Map<String, String> get imageHeaders => {
        if (token != null) 'Authorization': 'Bearer $token',
      };

  /// প্রোফাইল ছবির URL (id দিয়ে বানানো হয়; ছবি আছে কি না
  /// AppUser.photoUrl দেখে বোঝা যায়)।
  String profilePhotoUrl(String userId) => '$baseUrl/users/$userId/photo';

  /// নিজের প্রোফাইল ছবি আপলোড (base64 JPEG/PNG, ≤৫০০KB)।
  Future<AppUser> uploadPhoto(String base64) async {
    final res = await _req('POST', '/auth/photo', {'photo': base64});
    final current = me ?? await refreshMe();
    if (current == null) throw Exception(Lang.t('server_error_plain'));
    final user = current.copyWithPhoto(res['photo_url'] as String?);
    await saveUser(user);
    return user;
  }

  /// নিজের প্রোফাইল ছবি সরানো।
  Future<AppUser> deletePhoto() async {
    await _req('DELETE', '/auth/photo');
    final current = me ?? await refreshMe();
    if (current == null) throw Exception(Lang.t('server_error_plain'));
    final user = current.copyWithPhoto(null);
    await saveUser(user);
    return user;
  }

  /// পিন বদলানো — পুরনো পিন মিললে তবেই নতুন পিন বসে।
  Future<void> changePin(String oldPin, String newPin) async {
    await _req('PUT', '/auth/pin', {'old_pin': oldPin, 'new_pin': newPin});
  }

  /// প্রোফাইল বদলানো (নাম / দোকানের নাম / দোকানের ঠিকানা)।
  Future<AppUser> updateProfile(Map<String, dynamic> body) async {
    final res = await _req('PUT', '/auth/profile', body);
    final user = AppUser.fromJson(res['user']);
    await saveUser(user);
    return user;
  }

  /// সার্ভার থেকে নিজের তাজা তথ্য (যেমন দোকান কোড, ভেরিফাইড ব্যাজ)
  /// নিয়ে ক্যাশ আপডেট করো — ক্যাশ করা তথ্যে নতুন ফিল্ড নাও থাকতে পারে।
  Future<AppUser?> refreshMe() async {
    try {
      final res = await _req('GET', '/me');
      final user = AppUser.fromJson(res['user']);
      await saveUser(user);
      return user;
    } catch (_) {
      return null;
    }
  }

  /// চালু হওয়ার সময় সেশন যাচাই — তাজা তথ্য এলে ক্যাশ আপডেট হয়।
  /// dead=true শুধু সার্ভার স্পষ্টভাবে 401/অ্যাকাউন্ট বন্ধ বললে;
  /// নেটওয়ার্ক এররে dead=false, লগইন যেমন আছে তেমনই থাকবে।
  Future<({AppUser? user, bool dead})> checkSession() async {
    try {
      final res = await _req('GET', '/me');
      final user = AppUser.fromJson(res['user']);
      await saveUser(user);
      return (user: user, dead: false);
    } on ApiException catch (e) {
      return (user: null, dead: e.sessionDead);
    } catch (_) {
      return (user: null, dead: false);
    }
  }

  /// PDF হেডারের দোকানের তথ্য — দোকানদারের নিজের, কাস্টমারের
  /// ক্ষেত্রে তার দোকানের (নিজের দোকানটাই — কোনো তালিকা নয়)।
  Future<({String name, String phone, String address, bool verified})> shopHeader(AppUser me) async {
    if (me.isShopkeeper || me.isOwner) {
      return (name: me.shopName ?? me.name, phone: me.phone, address: me.shopAddress ?? '', verified: me.isVerified);
    }
    try {
      final res = await _req('GET', '/my-shop');
      final s = res['shop'];
      if (s is Map<String, dynamic>) {
        return (
          name: '${s['shop_name'] ?? s['name'] ?? ''}',
          phone: '${s['phone'] ?? ''}',
          address: '${s['shop_address'] ?? ''}',
          verified: s['is_verified'] == true,
        );
      }
    } catch (_) {}
    return (name: me.shopName ?? me.name, phone: '', address: '', verified: false);
  }

  /// কাস্টমারের দোকানের অবস্থা (Shop Status) — দোকানের নাম + ভেরিফাইড কি না।
  /// সার্ভারে পৌঁছানো না গেলে null (অফলাইনে ভুল অবস্থা দেখানো যাবে না)।
  Future<({String name, bool verified})?> shopStatus() async {
    try {
      final res = await _req('GET', '/my-shop');
      final s = res['shop'];
      if (s is Map<String, dynamic>) {
        return (
          name: '${s['shop_name'] ?? s['name'] ?? ''}',
          verified: s['is_verified'] == true,
        );
      }
    } catch (_) {}
    return null;
  }

  Future<void> clearSession() async {
    final p = await SharedPreferences.getInstance();
    token = null;
    me = null;
    await p.remove(_kToken);
    await p.remove(_kUser);
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<Map<String, dynamic>> _req(
    String method, String path, [Map<String, dynamic>? body]) async {
    final uri = Uri.parse('$baseUrl$path');
    late http.Response r;
    if (method == 'GET') {
      r = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 15));
    } else if (method == 'POST') {
      r = await http.post(uri, headers: _headers, body: body == null ? null : jsonEncode(body))
          .timeout(const Duration(seconds: 15));
    } else if (method == 'PUT') {
      r = await http.put(uri, headers: _headers, body: body == null ? null : jsonEncode(body))
          .timeout(const Duration(seconds: 15));
    } else {
      r = await http.delete(uri, headers: _headers).timeout(const Duration(seconds: 15));
    }
    final decoded = r.body.isEmpty ? <String, dynamic>{} : jsonDecode(r.body);
    if (r.statusCode >= 400) {
      throw ApiException(
          r.statusCode,
          decoded is Map
              ? '${decoded['error'] ?? Lang.t('server_error').replaceAll('{code}', '${r.statusCode}')}'
              : Lang.t('server_error_plain'));
    }
    return decoded is Map<String, dynamic> ? decoded : {'data': decoded};
  }

  /// লগইন: সার্ভার থেকে JWT নেয়। অফলাইনে/সার্ভার না থাকলে ব্যতিক্রম
  /// ছোড়ে — কলার তখন লোকাল ক্যাশে লগইন চেষ্টা করে।
  Future<AppUser> login(String phone, String pin) async {
    final res = await _req('POST', '/auth/login',
        {'phone': phone, 'pin': pin, 'app_version': await appVersion()});
    final user = AppUser.fromJson(res['user']);
    await saveSession('${res['token']}', user);
    return user;
  }

  /// নিজে নিজে অ্যাকাউন্ট খোলা (পাবলিক) — সফল হলে সাথে সাথে লগইন হয়।
  /// কাস্টমার দোকান কোড (HG-XXXX) দিয়ে দোকানে যুক্ত হয়।
  Future<AppUser> register({
    required String name,
    required String phone,
    required String pin,
    required String role,
    String? shopName,
    String? shopCode,
  }) async {
    final res = await _req('POST', '/auth/register', {
      'name': name, 'phone': phone, 'pin': pin, 'role': role,
      'app_version': await appVersion(),
      if (shopName != null) 'shop_name': shopName,
      if (shopCode != null) 'shop_code': shopCode,
    });
    final user = AppUser.fromJson(res['user']);
    await saveSession('${res['token']}', user);
    return user;
  }

  /// সার্ভার সেটিংস — মালিক প্যানেলে দেওয়া Google OAuth Client ID।
  /// সেটা থাকলে অ্যাপ সেখান থেকেই নেয়, প্রত্যেকের আলাদা করে দেওয়া লাগে না।
  Future<String?> serverGoogleClientId() async {
    try {
      final res = await _req('GET', '/config');
      final v = res['google_client_id'];
      return (v is String && v.isNotEmpty) ? v : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<AppUser>> listUsers() async {
    final res = await _req('GET', '/users');
    return (res['users'] as List).map((e) => AppUser.fromJson(e)).toList();
  }

  Future<List<AppUser>> listCustomers() async {
    final res = await _req('GET', '/customers');
    return (res['customers'] as List).map((e) => AppUser.fromJson(e)).toList();
  }

  Future<AppUser> createUser(Map<String, dynamic> body) async {
    final res = await _req('POST', '/users', body);
    return AppUser.fromJson(res['user']);
  }

  Future<void> updateUser(String id, Map<String, dynamic> body) async {
    await _req('PUT', '/users/$id', body);
  }

  Future<void> deleteUser(String id) async {
    await _req('DELETE', '/users/$id');
  }

  Future<void> resetPin(String id, String pin) async {
    await _req('POST', '/users/$id/reset-pin', {'pin': pin});
  }

  Future<List<LedgerEntry>> listLedger({String? customerId}) async {
    final q = customerId == null ? '' : '?customer_id=$customerId';
    final res = await _req('GET', '/ledger$q');
    return (res['entries'] as List).map((e) => LedgerEntry.fromJson(e)).toList();
  }

  Future<Totals> totals({String? customerId}) async {
    final q = customerId == null ? '' : '?customer_id=$customerId';
    final res = await _req('GET', '/ledger/totals$q');
    return Totals.fromJson(res);
  }

  Future<LedgerEntry> createLedger(Map<String, dynamic> body) async {
    final res = await _req('POST', '/ledger', body);
    return LedgerEntry.fromJson(res['entry']);
  }

  Future<void> updateLedger(String id, Map<String, dynamic> body) async {
    await _req('PUT', '/ledger/$id', body);
  }

  Future<void> deleteLedger(String id) async {
    await _req('DELETE', '/ledger/$id');
  }

  /// খরচের খাতা (শুধু দোকানদার/মালিক)।
  Future<List<Expense>> listExpenses() async {
    final res = await _req('GET', '/expenses');
    return (res['expenses'] as List).map((e) => Expense.fromJson(e)).toList();
  }

  Future<Expense> createExpense(Map<String, dynamic> body) async {
    final res = await _req('POST', '/expenses', body);
    return Expense.fromJson(res['expense']);
  }

  Future<void> deleteExpense(String id) async {
    await _req('DELETE', '/expenses/$id');
  }

  Future<Map<String, dynamic>> dashboard() async {
    return _req('GET', '/dashboard');
  }

  /// সার্ভার থেকে নিজের দেখার অধিকারের ডাটা এক্সপোর্ট (ব্যাকআপের উৎস)।
  Future<Map<String, dynamic>> exportFromServer() async {
    return _req('GET', '/backup/export');
  }

  Future<void> importToServer(Map<String, dynamic> data) async {
    await _req('POST', '/backup/import', data);
  }
}

/// সিঙ্ক: সার্ভার থেকে টানা + কিউয়ে জমা অপারেশন পাঠানো।
/// কনফ্লিক্টে সার্ভার জেতে — লোকাল ক্যাশ সার্ভারের ডাটা দিয়ে বদলে যায়।
class SyncService {
  final ApiClient api;
  SyncService(this.api);

  Future<String> sync(AppUser me) async {
    // 1) কিউ পাঠাও
    final queue = await LocalDb.pendingQueue();
    for (final row in queue) {
      final payload = jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      try {
        switch (row['op']) {
          case 'ledger.create':
            final created = await api.createLedger(payload);
            await LocalDb.deleteLedgerLocal(payload['local_id'] as String? ?? '');
            await LocalDb.insertLedgerLocal(created);
            break;
          case 'ledger.delete':
            await api.deleteLedger(payload['id'] as String);
            break;
          case 'ledger.update':
            await api.updateLedger(payload['id'] as String, payload);
            break;
        }
        await LocalDb.dequeue(row['id'] as int);
      } catch (_) {
        // সার্ভারে নেই/অধিকার নেই — কিউয়ে রেখে পরে আবার চেষ্টা হবে।
      }
    }
    // 2) সার্ভার থেকে টানো (সার্ভার জেতে)
    try {
      final users = await api.listUsers();
      await LocalDb.saveUsers(users);
      final entries = await api.listLedger();
      await LocalDb.replaceLedger(entries);
      return Lang.t('sync_done');
    } catch (e) {
      return Lang.t('sync_offline');
    }
  }
}
