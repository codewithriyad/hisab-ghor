import 'dart:convert';
import 'dart:io';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'lang.dart';
import 'models.dart';
import 'utils.dart';

/// Google Drive ব্যাকআপ — মালিকানার নিয়ম (অপরিবর্তনীয়):
///
///  * প্রত্যেকের ব্যাকআপ যায় **শুধু তার নিজের** Google Drive-এ।
///    কাস্টমারের ব্যাকআপে শুধু তার নিজের লেজার, দোকানদারের ব্যাকআপে
///    শুধু তার দোকানের কাস্টমার ও তাদের লেজার, মালিকের
///    ব্যাকআপে সব ডাটা।
///  * মালিক সবার ডাটা দেখেন **সার্ভারের প্যানেল থেকে** —
///    অন্য কারো Google Drive খুলে নয়। মালিক কখনো
///    অন্য ব্যবহারকারীর Drive ফাইল দেখতে বা খুলতে পারেন না।
///  * রিস্টোরও একই নিয়ম মানে: ব্যবহারকারী শুধু নিজের দেখার অধিকারের
///    ডাটাই রিস্টোর করতে পারেন; ফাইলে অন্যের ডাটা থাকলেও তা ফিল্টার
///    করে বাদ দেওয়া হয়।
///  * প্রতিদিন রাত ১২টা (০০:০০, Asia/Dhaka) অটো-ব্যাকআপ লগইন করা
///    ব্যবহারকারীর নিজের কানেক্ট করা Drive-এ আপলোড হয়।
///
/// OAuth client এখনো কনফিগার করা না থাকলে signIn() ব্যতিক্রম ছোড়ে —
/// অ্যাপ ক্র্যাশ করে না, Settings-এ সেটআপের ধাপ দেখানো হয়।
class DriveBackupService {
  static const _kDriveEmail = 'drive_email';
  static const _kDriveToken = 'drive_access_token';
  static const _kDriveTokenExp = 'drive_token_expiry_ms';
  static const _kLastBackup = 'last_backup_time';
  static const _kLastBackupStatus = 'last_backup_status';
  static const _kBackupQueued = 'backup_queued';
  static const folderName = 'Hisab Ghor';

  final GoogleSignIn _signIn = GoogleSignIn.instance;
  static const _driveScope = 'https://www.googleapis.com/auth/drive.file';

  /// google_sign_in 7.x: initialize() একবারই ডাকতে হয়। Android-এ
  /// OAuth Client ID অবশ্যই `serverClientId` হিসেবে দিতে হয় —
  /// `clientId` হিসেবে দিলে "serverClientId must be provided on
  /// Android" এরর আসে (google-services.json নেই বলে ফলব্যাকও নেই)।
  /// Settings-এ সংরক্ষিত (বা সার্ভার থেকে আনা) ID-ই দেওয়া হয়।
  static bool _initialized = false;
  static String? _initializedWith;

  Future<void> _ensureInit() async {
    final p = await SharedPreferences.getInstance();
    final clientId = p.getString('google_client_id');
    if (_initialized) {
      if (_initializedWith == clientId) return;
      throw Exception(Lang.t('client_id_changed'));
    }
    await _signIn.initialize(serverClientId: clientId);
    _initialized = true;
    _initializedWith = clientId;
  }

  bool get isConfigured => true; // কনফিগার আছে কি না, signIn চেষ্টায় বোঝা যায়।

  Future<String?> connectedEmail() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kDriveEmail);
  }

  /// হোম খুললে: আগে কানেক্ট করা থাকলে সার্ভারে আবার জানাও, যাতে
  /// প্যানেলে দেখা যায় কে গুগল কানেক্ট করেছে। ইমেইল না থাকলে
  /// স্কিপ — অনুমান করে connected=true পাঠানো যাবে না।
  static Future<void> reportGoogleStatus(ApiClient api) async {
    try {
      final p = await SharedPreferences.getInstance();
      final email = p.getString(_kDriveEmail);
      if (email == null || email.isEmpty) return;
      await api.reportGoogleStatus(connected: true, email: email);
    } catch (_) {}
  }

  Future<String?> lastBackupInfo() async {
    final p = await SharedPreferences.getInstance();
    final t = p.getString(_kLastBackup);
    final s = p.getString(_kLastBackupStatus);
    if (t == null) return null;
    return '$t — ${s ?? ''}';
  }

  Future<void> _saveStatus(String status) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kLastBackup, DateTime.now().toIso8601String());
    await p.setString(_kLastBackupStatus, status);
  }

  Future<void> markQueued() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kBackupQueued, true);
  }

  Future<bool> isQueued() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kBackupQueued) ?? false;
  }

  Future<void> clearQueued() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kBackupQueued, false);
  }

  /// নিজের Drive-এ কানেক্ট। OAuth client না থাকলে ব্যতিক্রম ছোড়ে।
  /// Windows/Linux কম্পিউটারে Google সাইন-ইন সমর্থিত নয় — সেখানে
  /// JSON এক্সপোর্ট ব্যবহার করুন (macOS-এ চলে)।
  Future<String> connect() async {
    if (Platform.isWindows || Platform.isLinux) {
      throw Exception(Lang.t('drive_not_supported'));
    }
    await _ensureInit();
    final account = await _signIn.authenticate(scopeHint: [_driveScope]);
    final authz = await account.authorizationClient.authorizationForScopes([_driveScope]);
    final token = authz?.accessToken;
    if (token == null) {
      throw Exception(Lang.t('drive_token_failed'));
    }
    final p = await SharedPreferences.getInstance();
    await p.setString(_kDriveEmail, account.email);
    await p.setString(_kDriveToken, token);
    await p.setInt(_kDriveTokenExp,
        DateTime.now().add(const Duration(minutes: 55)).millisecondsSinceEpoch);
    return account.email;
  }

  Future<void> disconnect() async {
    await _signIn.signOut();
    final p = await SharedPreferences.getInstance();
    await p.remove(_kDriveEmail);
    await p.remove(_kDriveToken);
    await p.remove(_kDriveTokenExp);
  }

  Future<String?> _token() async {
    final p = await SharedPreferences.getInstance();
    final exp = p.getInt(_kDriveTokenExp) ?? 0;
    if (DateTime.now().millisecondsSinceEpoch > exp) return null; // মেয়াদ শেষ
    return p.getString(_kDriveToken);
  }

  Map<String, String> _authHeaders(String token) => {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };

  /// এই ব্যবহারকারীর দেখার অধিকারের ডাটা দিয়ে ব্যাকআপ JSON বানায়।
  /// [visibleCustomers] ও [entries] ইতিমধ্যে role অনুযায়ী ফিল্টার করা
  /// থাকতে হবে — এখানে আবারও customer রোলের জন্য নিজের id-তে ফিল্টার করা হয়।
  Map<String, dynamic> buildBackupJson({
    required AppUser me,
    required List<AppUser> visibleCustomers,
    required List<LedgerEntry> entries,
    required List<AppUser> visibleUsers,
  }) {
    final allowedCustomerIds = me.isCustomer
        ? {me.id}
        : visibleCustomers.map((c) => c.id).toSet();
    final safeEntries = entries.where((e) => allowedCustomerIds.contains(e.customerId)).toList();
    final safeCustomers = visibleCustomers.where((c) => allowedCustomerIds.contains(c.id)).toList();
    final scope = me.isOwner
        ? BackupScope.all
        : me.isShopkeeper
            ? BackupScope.shop
            : BackupScope.ownLedger;
    return {
      'app': 'hisab-ghor',
      'version': 1,
      'owner_phone': me.phone,
      'owner_name': me.name,
      'owner_role': me.role,
      'backup_scope': scope.name,
      'backup_scope_bn': backupScopeBn(scope),
      'created_at': DateTime.now().toIso8601String(),
      'users': visibleUsers.map((u) => u.toJson()).toList(),
      'customers': safeCustomers.map((u) => u.toJson()).toList(),
      'entries': safeEntries.map((e) => e.toJson()).toList(),
    };
  }

  Future<String> _ensureFolder(String token) async {
    final q = Uri.encodeQueryComponent(
        "name = '$folderName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false");
    final r = await http.get(
      Uri.parse('https://www.googleapis.com/drive/v3/files?q=$q&fields=files(id,name)'),
      headers: _authHeaders(token),
    );
    if (r.statusCode != 200) throw Exception(Lang.t('drive_folder_find_failed').replaceAll('{code}', '${r.statusCode}'));
    final files = (jsonDecode(r.body)['files'] as List);
    if (files.isNotEmpty) return files.first['id'] as String;
    final c = await http.post(
      Uri.parse('https://www.googleapis.com/drive/v3/files'),
      headers: _authHeaders(token),
      body: jsonEncode({'name': folderName, 'mimeType': 'application/vnd.google-apps.folder'}),
    );
    if (c.statusCode != 200) throw Exception(Lang.t('drive_folder_create_failed').replaceAll('{code}', '${c.statusCode}'));
    return jsonDecode(c.body)['id'] as String;
  }

  /// নিজের Drive-এ আপলোড। টোকেন না থাকলে/মেয়াদ শেষ হলে কিউয়ে রাখে।
  Future<String> uploadBackup(Map<String, dynamic> backupJson) async {
    final token = await _token();
    if (token == null) {
      await markQueued();
      await _saveStatus(Lang.t('backup_queued_login'));
      return Lang.t('backup_queued_msg');
    }
    final folderId = await _ensureFolder(token);
    final stamp = DateTime.now();
    final fileName =
        'hisabghor-backup-${stamp.year}${stamp.month.toString().padLeft(2, '0')}${stamp.day.toString().padLeft(2, '0')}-${stamp.hour.toString().padLeft(2, '0')}${stamp.minute.toString().padLeft(2, '0')}.json';
    final metadata = jsonEncode({
      'name': fileName,
      'parents': [folderId],
      'description': Lang.t('drive_backup_desc').replaceAll('{scope}', '${backupJson['backup_scope_bn']}').replaceAll('{name}', '${backupJson['owner_name']}').replaceAll('{phone}', '${backupJson['owner_phone']}'),
    });
    final req = http.MultipartRequest(
      'POST',
      Uri.parse('https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart'),
    );
    req.headers['Authorization'] = 'Bearer $token';
    req.fields['metadata'] = metadata;
    req.files.add(http.MultipartFile.fromString(
      'file', jsonEncode(backupJson),
      filename: fileName,
    ));
    final streamed = await req.send();
    final resp = await http.Response.fromStream(streamed);
    if (resp.statusCode != 200) {
      await markQueued();
      throw Exception(Lang.t('drive_upload_failed').replaceAll('{code}', '${resp.statusCode}'));
    }
    await clearQueued();
    await _saveStatus(Lang.t('backup_success_status').replaceAll('{file}', fileName));
    return Lang.t('backup_success_msg');
  }

  /// নিজের Drive-এর ব্যাকআপ ফাইলের তালিকা।
  Future<List<Map<String, dynamic>>> listBackups() async {
    final token = await _token();
    if (token == null) throw Exception(Lang.t('drive_login_expired'));
    final folderId = await _ensureFolder(token);
    final q = Uri.encodeQueryComponent("'$folderId' in parents and trashed = false");
    final r = await http.get(
      Uri.parse('https://www.googleapis.com/drive/v3/files?q=$q&orderBy=createdTime desc&fields=files(id,name,createdTime,size)'),
      headers: _authHeaders(token),
    );
    if (r.statusCode != 200) throw Exception(Lang.t('drive_list_failed').replaceAll('{code}', '${r.statusCode}'));
    return (jsonDecode(r.body)['files'] as List).cast<Map<String, dynamic>>();
  }

  /// Drive থেকে একটি ব্যাকআপ ডাউনলোড করে রিস্টোর-উপযোগী JSON দেয়।
  /// রিস্টোরের সময় কলার অবশ্যই নিজের অধিকারের বাইরের ডাটা ফিল্টার করবে।
  Future<Map<String, dynamic>> downloadBackup(String fileId) async {
    final token = await _token();
    if (token == null) throw Exception(Lang.t('drive_login_expired'));
    final r = await http.get(
      Uri.parse('https://www.googleapis.com/drive/v3/files/$fileId?alt=media'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (r.statusCode != 200) throw Exception(Lang.t('drive_download_failed').replaceAll('{code}', '${r.statusCode}'));
    return jsonDecode(r.body) as Map<String, dynamic>;
  }
}
