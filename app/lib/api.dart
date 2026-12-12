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

/// কর্মচারী রেজিস্টার করেছে কিন্তু দোকানদারের অনুমোদন এখনো
/// পায়নি — লগইন হয়নি, পরিষ্কার বাংলা বার্তা দেখাতে হবে।
class PendingApprovalException implements Exception {
  final String message;
  PendingApprovalException(this.message);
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

  /// দোকানদারের চলতি দোকান — সব তালিকা/হিসাব এই দোকানের।
  /// ব্যবহারকারী অনুযায়ী সেভ থাকে, লগইন থাকলে মনে থাকে।
  String? currentShopId;

  static String _shopPrefKey(String userId) => 'current_shop_id_$userId';

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    // সার্ভার URL সবসময় একটাই — আগের কোনো কাস্টম URL থাকলে মুছে দাও।
    baseUrl = defaultServerUrl;
    await p.remove('server_url');
    token = p.getString(_kToken);
    final u = p.getString(_kUser);
    if (u != null) me = AppUser.fromJson(jsonDecode(u));
    currentShopId = me == null ? null : p.getString(_shopPrefKey(me!.id));
  }

  Future<void> setCurrentShop(String? shopId) async {
    currentShopId = shopId;
    final p = await SharedPreferences.getInstance();
    if (me == null) return;
    if (shopId == null) {
      await p.remove(_shopPrefKey(me!.id));
    } else {
      await p.setString(_shopPrefKey(me!.id), shopId);
    }
  }

  Future<void> saveSession(String t, AppUser user) async {
    final p = await SharedPreferences.getInstance();
    token = t;
    me = user;
    await p.setString(_kToken, t);
    await p.setString(_kUser, jsonEncode(user.toJson()));
    currentShopId = p.getString(_shopPrefKey(user.id));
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

  /// পিন ভুলে গেলে কোড পাঠানো — সার্ভার WhatsApp-এ আগে চেষ্টা
  /// করে, না গেলে SMS-এ পাঠায়। নম্বর থাকুক বা না থাকুক, উত্তর
  /// একই (অ্যাকাউন্ট আছে কি না বোঝা যায় না)।
  Future<void> forgotPin(String phone) async {
    await _req('POST', '/auth/forgot-pin', {'phone': phone});
  }

  /// কোড দিয়ে নতুন পিন — সফল হলে পুরনো টোকেন অকার্যকর হয়।
  Future<void> resetPinWithCode(
      String phone, String code, String newPin) async {
    await _req('POST', '/auth/reset-pin-with-code',
        {'phone': phone, 'code': code, 'new_pin': newPin});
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

  /// PDF হেডারের দোকানের তথ্য — চলতি দোকানের (দোকানদার), কাস্টমার/
  /// কর্মচারীর ক্ষেত্রে তার নিজের দোকানের (কোনো তালিকা নয়)।
  Future<({String name, String phone, String address, bool verified})> shopHeader(AppUser me) async {
    if (me.isShopkeeper && currentShopId != null) {
      try {
        final res = await _req('GET', '/my-shop?shop_id=$currentShopId');
        final s = res['shop'];
        if (s is Map<String, dynamic>) {
          return (
            name: '${s['shop_name'] ?? s['name'] ?? ''}',
            phone: '${s['phone'] ?? me.phone}',
            address: '${s['shop_address'] ?? ''}',
            verified: s['is_verified'] == true,
          );
        }
      } catch (_) {}
    }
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
    currentShopId = null;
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

  /// নিজে নিজে অ্যাকাউন্ট খোলা (পাবলিক) — দোকানদার/কাস্টমার সফল
  /// হলে সাথে সাথে লগইন হয়। কাস্টমার/কর্মচারী দোকান কোড
  /// (HG-XXXX) দিয়ে দোকানে যুক্ত হয়; কর্মচারীর ক্ষেত্রে দোকানদারের
  /// অনুমোদন লাগে — তখন PendingApprovalException (লগইন হয় না)।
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
    if (res['pending_approval'] == true) {
      throw PendingApprovalException('${res['message'] ?? ''}');
    }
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

  /// চলতি দোকানের query — দোকানদারই শুধু পাঠায়; কর্মচারী/কাস্টমারের
  /// দোকান সার্ভার নিজেই জানে। না পাঠালে সার্ভার প্রথম দোকান ধরে।
  String get _shopQuery =>
      (me?.isShopkeeper == true && currentShopId != null)
          ? 'shop_id=$currentShopId'
          : '';

  Future<List<AppUser>> listUsers() async {
    final q = _shopQuery;
    final res = await _req('GET', '/users${q.isEmpty ? '' : '?$q'}');
    return (res['users'] as List).map((e) => AppUser.fromJson(e)).toList();
  }

  Future<List<AppUser>> listCustomers({bool archived = false}) async {
    final parts = [
      if (_shopQuery.isNotEmpty) _shopQuery,
      if (archived) 'archived=1',
    ];
    final res = await _req(
        'GET', '/customers${parts.isEmpty ? '' : '?${parts.join('&')}'}');
    return (res['customers'] as List).map((e) => AppUser.fromJson(e)).toList();
  }

  /// কাস্টমার আর্কাইভ/ফেরত — শুধু দোকানদার (নিজের কাস্টমার)।
  Future<AppUser> archiveCustomer(String id, bool archived) async {
    final res = await _req('PUT', '/customers/$id/archive',
        {'archived': archived});
    return AppUser.fromJson(res['user']);
  }

  Future<AppUser> createUser(Map<String, dynamic> body) async {
    final b = {...body};
    // দোকানদার কাস্টমার বানালে চলতি দোকানের কাস্টমার হবে।
    if (me?.isShopkeeper == true && currentShopId != null && b['shop_id'] == null) {
      b['shop_id'] = currentShopId;
    }
    final res = await _req('POST', '/users', b);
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
    final parts = [
      if (customerId != null) 'customer_id=$customerId',
      if (customerId == null && _shopQuery.isNotEmpty) _shopQuery,
    ];
    final res = await _req('GET', '/ledger${parts.isEmpty ? '' : '?${parts.join('&')}'}');
    return (res['entries'] as List).map((e) => LedgerEntry.fromJson(e)).toList();
  }

  /// সব কাস্টমারের এন্ট্রি একসাথে খোঁজা — নাম, নম্বর, অঙ্ক বা নোট
  /// দিয়ে। সার্ভার শুধু নিজের দোকানের এন্ট্রিই ফেরায় (কর্মচারীর
  /// ক্ষেত্রে তার দোকানের)। বাংলা অঙ্ক সার্ভারও বোঝে।
  Future<List<LedgerEntry>> searchLedger(String query) async {
    final parts = [
      'q=${Uri.encodeQueryComponent(query)}',
      if (_shopQuery.isNotEmpty) _shopQuery,
    ];
    final res = await _req('GET', '/ledger?${parts.join('&')}');
    return (res['entries'] as List).map((e) => LedgerEntry.fromJson(e)).toList();
  }

  Future<Totals> totals({String? customerId}) async {
    final parts = [
      if (customerId != null) 'customer_id=$customerId',
      if (customerId == null && _shopQuery.isNotEmpty) _shopQuery,
    ];
    final res = await _req('GET', '/ledger/totals${parts.isEmpty ? '' : '?${parts.join('&')}'}');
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

  /// মুছে ফেলা এন্ট্রির তালিকা (soft delete) — চলতি দোকানের
  /// (কাস্টমারের ক্ষেত্রে নিজের)। অধিকার সার্ভার যাচাই করে।
  Future<List<LedgerEntry>> listDeletedLedger() async {
    final parts = [
      'deleted=1',
      if (_shopQuery.isNotEmpty) _shopQuery,
    ];
    final res = await _req('GET', '/ledger?${parts.join('&')}');
    return (res['entries'] as List).map((e) => LedgerEntry.fromJson(e)).toList();
  }

  /// মুছে ফেলা এন্ট্রি ফেরত আনা।
  Future<void> restoreLedger(String id) async {
    await _req('PUT', '/ledger/$id/restore');
  }

  /// মুছে ফেলা এন্ট্রি স্থায়ীভাবে মোছা — আর ফেরত আসবে না।
  Future<void> deleteLedgerPermanent(String id) async {
    await _req('DELETE', '/ledger/$id/permanent');
  }

  /// এন্ট্রির বদলের ইতিহাস — কে, কখন, আগের/নতুন মান।
  Future<List<EntryHistory>> entryHistory(String entryId) async {
    final res = await _req('GET', '/ledger/$entryId/history');
    return (res['history'] as List)
        .map((e) => EntryHistory.fromJson(e))
        .toList();
  }

  /// খরচের খাতা (শুধু দোকানদার/মালিক) — চলতি দোকানের খরচ।
  Future<List<Expense>> listExpenses() async {
    final q = _shopQuery;
    final res = await _req('GET', '/expenses${q.isEmpty ? '' : '?$q'}');
    return (res['expenses'] as List).map((e) => Expense.fromJson(e)).toList();
  }

  Future<Expense> createExpense(Map<String, dynamic> body) async {
    final b = {...body};
    if (me?.isShopkeeper == true && currentShopId != null && b['shop_id'] == null) {
      b['shop_id'] = currentShopId;
    }
    final res = await _req('POST', '/expenses', b);
    return Expense.fromJson(res['expense']);
  }

  Future<void> deleteExpense(String id) async {
    await _req('DELETE', '/expenses/$id');
  }

  // ----- দোকানসমূহ (এক লগইনে একাধিক দোকান/ব্রাঞ্চ/ব্যবসা) -----

  /// নিজের দোকানসমূহ (কাস্টমার/কর্মচারীর ক্ষেত্রে নিজের দোকানটা)।
  Future<List<Shop>> listShops() async {
    final res = await _req('GET', '/shops');
    return (res['shops'] as List).map((e) => Shop.fromJson(e)).toList();
  }

  /// নতুন দোকান — কোড অটো তৈরি হয়, ভেরিফাইড ছাড়াই শুরু।
  Future<Shop> createShop(String name, {String? address}) async {
    final res = await _req('POST', '/shops', {
      'name': name,
      if (address != null && address.isNotEmpty) 'address': address,
    });
    return Shop.fromJson(res['shop']);
  }

  Future<Shop> updateShop(String id, Map<String, dynamic> body) async {
    final res = await _req('PUT', '/shops/$id', body);
    return Shop.fromJson(res['shop']);
  }

  // ----- কর্মচারী (দোকানদার অনুমোদন/বন্ধ/সরাতে পারেন) -----

  Future<List<AppUser>> listEmployees() async {
    final res = await _req('GET', '/employees');
    return (res['employees'] as List).map((e) => AppUser.fromJson(e)).toList();
  }

  Future<AppUser> approveEmployee(String id, bool approved) async {
    final res = await _req('PUT', '/employees/$id/approve', {'approved': approved});
    return AppUser.fromJson(res['user']);
  }

  Future<AppUser> blockEmployee(String id, bool blocked) async {
    final res = await _req('PUT', '/employees/$id/block', {'blocked': blocked});
    return AppUser.fromJson(res['user']);
  }

  Future<void> deleteEmployee(String id) async {
    await _req('DELETE', '/employees/$id');
  }

  // ----- জমা অনুরোধ -----

  /// কাস্টমার জমা অনুরোধ পাঠায় (অনলাইন লাগবে)।
  Future<JomaRequest> createJomaRequest(Map<String, dynamic> body) async {
    final res = await _req('POST', '/joma-requests', body);
    return JomaRequest.fromJson(res['request']);
  }

  /// কাস্টমার: নিজের সব অনুরোধ। দোকানদার: অপেক্ষমাণ (সব দোকানের,
  /// যাতে অন্য দোকানের অনুরোধ চোখ এড়িয়ে না যায়)।
  Future<List<JomaRequest>> listJomaRequests({bool allShops = true}) async {
    final q = (me?.isShopkeeper == true && allShops) ? '?all_shops=1' : '';
    final res = await _req('GET', '/joma-requests$q');
    return (res['requests'] as List).map((e) => JomaRequest.fromJson(e)).toList();
  }

  Future<JomaRequest> approveJomaRequest(String id) async {
    final res = await _req('PUT', '/joma-requests/$id/approve');
    return JomaRequest.fromJson(res['request']);
  }

  Future<JomaRequest> rejectJomaRequest(String id) async {
    final res = await _req('PUT', '/joma-requests/$id/reject');
    return JomaRequest.fromJson(res['request']);
  }

  String jomaProofUrl(String requestId) =>
      '$baseUrl/joma-requests/$requestId/proof';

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

  // ----- আমার নোট (শুধু নিজের — অন্য কেউ দেখতে পায় না) -----

  Future<List<UserNote>> listNotes() async {
    final res = await _req('GET', '/notes');
    return (res['notes'] as List).map((e) => UserNote.fromJson(e)).toList();
  }

  Future<UserNote> createNote(String body) async {
    final res = await _req('POST', '/notes', {'body': body});
    return UserNote.fromJson(res['note']);
  }

  Future<UserNote> updateNote(String id, String body) async {
    final res = await _req('PUT', '/notes/$id', {'body': body});
    return UserNote.fromJson(res['note']);
  }

  Future<void> deleteNote(String id) async {
    await _req('DELETE', '/notes/$id');
  }

  /// কাস্টমারের নম্বর বদলানো — পুরনো হিসাব সব নতুন নম্বরেই
  /// থাকে। নতুন নম্বর অন্য কারো হলে সার্ভার বাধা দেয় (409)।
  Future<AppUser> changeCustomerPhone(String id, String phone) async {
    final res = await _req('PUT', '/customers/$id/phone', {'phone': phone});
    return AppUser.fromJson(res['user']);
  }
}

/// অফলাইনে নতুন কাস্টমার — ফোনে অস্থায়ী আইডি দিয়ে জমা থাকে,
/// কিউয়ে customer.create যায়; ইন্টারনেট এলে সিঙ্কে সার্ভারে
/// ওঠে আর অস্থায়ী আইডি বদলে আসল আইডি বসে (এন্ট্রিসহ)।
Future<AppUser> queueOfflineCustomer(
  ApiClient api,
  AppUser me, {
  required String name,
  required String phone,
  required String pin,
}) async {
  final localId = 'local-cust-${DateTime.now().millisecondsSinceEpoch}';
  final cust = AppUser(
    id: localId,
    name: name,
    phone: phone,
    role: 'customer',
    shopkeeperId: me.id,
    shopId: api.currentShopId,
  );
  await LocalDb.insertUserLocal(cust);
  await LocalDb.enqueue('customer.create', {
    'local_id': localId,
    'name': name,
    'phone': phone,
    'pin': pin,
    'role': 'customer',
    'shopkeeper_id': me.id,
    if (api.currentShopId != null) 'shop_id': api.currentShopId,
    // সার্ভারকে জানানো: নম্বর আগে থেকে থাকলে (একই দোকানের
    // কাস্টমার হলে) সেই অ্যাকাউন্টেই হিসাব যাবে, ডাটা হারাবে না।
    'offline_sync': true,
  });
  return cust;
}

/// সিঙ্ক: সার্ভার থেকে টানা + কিউয়ে জমা অপারেশন পাঠানো।
/// কনফ্লিক্টে সার্ভার জেতে — লোকাল ক্যাশ সার্ভারের ডাটা দিয়ে বদলে যায়।
class SyncService {
  final ApiClient api;
  SyncService(this.api);

  Future<String> sync(AppUser me) async {
    // 1) কিউ পাঠাও — অফলাইনে জমা কাস্টমার/এন্ট্রি/নোট সার্ভারে যাবে।
    // অফলাইন কাস্টমার সার্ভারে উঠলে অস্থায়ী আইডি → আসল আইডির
    // ম্যাপ থাকে, যাতে তার পরের এন্ট্রিগুলো ঠিক অ্যাকাউন্টে যায়।
    final queue = await LocalDb.pendingQueue();
    var remaining = 0;
    final idMap = <String, String>{};
    String remap(String id) => idMap[id] ?? id;
    for (final row in queue) {
      final payload = jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      // আগের কাস্টমার/নোট সিঙ্কে আইডি বদলে থাকলে payload-এও বসাও।
      if (payload['customer_id'] is String) {
        payload['customer_id'] = remap(payload['customer_id'] as String);
      }
      if (payload['id'] is String) {
        payload['id'] = remap(payload['id'] as String);
      }
      final entryId = payload['id'] as String? ?? '';
      try {
        switch (row['op']) {
          case 'customer.create':
            final localId = payload['local_id'] as String? ?? '';
            // নম্বর আগে থেকে থাকলে সার্ভার একই দোকানের কাস্টমার
            // হলে সেই অ্যাকাউন্টটাই ফেরায় (existing) — এন্ট্রি
            // সেখানেই যাবে, ডাটা হারাবে না। অন্যের নম্বর হলে
            // 409 আসে, কাজটা কিউয়েই থেকে যায় (pending দেখায়)।
            final created = await api.createUser(payload);
            if (localId.isNotEmpty) {
              idMap[localId] = created.id;
              await LocalDb.remapCustomerId(localId, created);
            }
            break;
          case 'note.create':
            final localId = payload['local_id'] as String? ?? '';
            final created = await api.createNote('${payload['body'] ?? ''}');
            if (localId.isNotEmpty) {
              idMap[localId] = created.id;
              await LocalDb.remapNoteId(me.id, localId, created);
            }
            break;
          case 'note.update':
            if (entryId.startsWith('local-note-')) {
              final created = await api.createNote('${payload['body'] ?? ''}');
              idMap[entryId] = created.id;
              await LocalDb.remapNoteId(me.id, entryId, created);
            } else {
              await api.updateNote(entryId, '${payload['body'] ?? ''}');
            }
            break;
          case 'note.delete':
            if (!entryId.startsWith('local-note-')) {
              await api.deleteNote(entryId);
            }
            break;
          case 'ledger.create':
            final created = await api.createLedger(payload);
            await LocalDb.deleteLedgerLocal(payload['local_id'] as String? ?? '');
            await LocalDb.insertLedgerLocal(created);
            break;
          case 'ledger.delete':
            // অফলাইনে বানানো এন্ট্রি (সার্ভারে কখনো যায়নি) মুছলে
            // সার্ভারে মোছার কিছু নেই — কিউ থেকে সরালেই হলো,
            // নাহলে চিরকাল আটকে থাকত।
            if (!entryId.startsWith('local-')) {
              await api.deleteLedger(entryId);
            }
            break;
          case 'ledger.update':
            // অফলাইনে বানানো এন্ট্রির এডিট — সার্ভারে নেই বলে
            // নতুন এন্ট্রি হিসেবে পাঠাও।
            if (entryId.startsWith('local-')) {
              final created = await api.createLedger(payload);
              await LocalDb.deleteLedgerLocal(entryId);
              await LocalDb.insertLedgerLocal(created);
            } else {
              await api.updateLedger(entryId, payload);
            }
            break;
        }
        await LocalDb.dequeue(row['id'] as int);
      } catch (_) {
        // ইন্টারনেট নেই/সার্ভারে নেই/অধিকার নেই — কিউয়ে রেখে
        // পরে আবার চেষ্টা হবে; সংখ্যাটা ব্যবহারকারীকে জানানো হয়।
        remaining++;
      }
    }
    // 2) সার্ভার থেকে টানো (সার্ভার জেতে)
    try {
      // দোকানদার: আগে দোকানসমূহ — চলতি দোকান ঠিক করে ক্যাশে রাখো,
      // তারপর চলতি দোকানের কাস্টমার/হিসাব (অন্য দোকানের ক্যাশ থাকে)।
      String? shopId;
      if (me.isShopkeeper) {
        final shops = await api.listShops();
        await LocalDb.saveShops(shops);
        if (shops.isNotEmpty &&
            !shops.any((s) => s.id == api.currentShopId)) {
          await api.setCurrentShop(shops.first.id);
        }
        shopId = api.currentShopId;
      } else if (me.isEmployee) {
        shopId = me.shopId;
      }
      final users = await api.listUsers();
      await LocalDb.saveUsers(users);
      final entries = await api.listLedger();
      await LocalDb.replaceLedger(entries, shopId: shopId);
      // কিছু এন্ট্রি পাঠানো না গেলে সেটা লুকানো হবে না।
      if (remaining > 0) {
        return Lang.t('sync_done_pending')
            .replaceAll('{count}', '$remaining');
      }
      return Lang.t('sync_done');
    } catch (e) {
      return Lang.t('sync_offline');
    }
  }
}
