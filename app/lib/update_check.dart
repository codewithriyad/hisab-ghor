import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'app_installer.dart';
import 'lang.dart';
import 'responsive.dart';

/// ফোর্স অটো-আপডেট — নতুন করে বানানো (v1.3.1)।
///
/// আগের ব্যর্থতা: চেক শুধু একবার চলত HomeScreen.initState()-এ,
/// সরাসরি api.github.com-এ। ব্যবহারকারী v1.3.0 প্রকাশের আগে অ্যাপ
/// খুলেছিলেন বলে চেক কিছু পায়নি, আর কখনো চেক হয়নি — হাতে APK
/// নামিয়ে আপডেট করতে হয়েছিল। এখন চেক চলে:
///  * অ্যাপ চালু হলে (লগইন স্ক্রিনেও — auth-gate স্তরে),
///  * ব্যাকগ্রাউন্ড থেকে ফিরলেই (resumed),
///  * অ্যাপ খোলা থাকলে ১৫ মিনিট পরপর টাইমারে,
///  * হোম খুললে, আর Settings-এর "আপডেট চেক করুন" বোতামে।
/// চেক প্রথমে যায় নিজের সার্ভারের GET /api/version-এ (সার্ভার
/// GitHub releases/latest ফেচ করে ৫ মিনিট ক্যাশ রাখে); সার্ভার
/// না পেলে সরাসরি GitHub API ফলব্যাক। একবার চেক ফেইল করলে
/// ~৫ সেকেন্ড পর আরেকবার রিট্রাই হয়।
class UpdateChecker {
  static const _latestUrl =
      'https://api.github.com/repos/codewithriyad/hisab-ghor/releases/latest';

  static List<int> parseVersion(String v) {
    final clean = v.trim().replaceFirst(RegExp(r'^[vV]'), '');
    return clean.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  }

  static bool isNewer(String latest, String current) {
    final l = parseVersion(latest), c = parseVersion(current);
    for (var i = 0; i < l.length && i < c.length; i++) {
      if (l[i] != c[i]) return l[i] > c[i];
    }
    return l.length > c.length;
  }

  /// সার্ভারের /api/version জবাব থেকে {version, url} বানায়।
  /// নতুন না থাকলে, বা apk লিংক না থাকলে null।
  static Map<String, String>? fromServerJson(
      Map<String, dynamic> data, String current) {
    final version = '${data['version'] ?? ''}'.trim();
    if (version.isEmpty || !isNewer(version, current)) return null;
    final url = '${data['apk_url'] ?? ''}'.trim();
    if (url.isEmpty) return null;
    return {'version': 'v$version', 'url': url};
  }

  /// API base URL (…/api) থেকে সার্ভারের origin বের করে
  /// (…/api/version ডাকতে)।
  static String serverOrigin(String baseUrl) {
    var u = baseUrl.trim();
    if (u.endsWith('/')) u = u.substring(0, u.length - 1);
    if (u.endsWith('/api')) u = u.substring(0, u.length - 4);
    return u;
  }

  /// সার্ভার URL একটাই, কোডে বাঁধা — স্টোর করা কাস্টম URL আর পড়া হয় না।
  static Future<String> _storedBaseUrl() async {
    return ApiClient.defaultServerUrl;
  }

  /// সরাসরি GitHub API থেকে নতুন সংস্করণ — সার্ভার না পেলে ফলব্যাক।
  /// নতুন না থাকলে null; নেট/সার্ভার সমস্যায় ব্যতিক্রম ছোড়ে।
  static Future<Map<String, String>?> _checkGitHub(String current) async {
    final r = await http
        .get(Uri.parse(_latestUrl))
        .timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) throw Exception('GitHub ${r.statusCode}');
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    final tag = (data['tag_name'] as String?) ?? '';
    if (tag.isEmpty || !isNewer(tag, current)) return null;
    String? url;
    final assets = (data['assets'] as List?) ?? [];
    for (final a in assets) {
      final name = (a as Map)['name'] as String? ?? '';
      if (name.endsWith('.apk')) {
        url = a['browser_download_url'] as String?;
        break;
      }
    }
    url ??= data['html_url'] as String?;
    if (url == null) return null;
    return {'version': tag, 'url': url};
  }

  /// বিস্তারিত চেক: (checked, update)।
  /// checked=false মানে চেকটাই করা যায়নি (নেট/সার্ভার/GitHub সব ফেইল)।
  static Future<({bool checked, Map<String, String>? update})> checkDetailed(
      {String? baseUrl}) async {
    // iOS-এ APK ইনস্টল হয় না — আপডেট App Store দিয়েই আসবে,
    // তাই ফোর্স-আপডেট স্ক্রিন সেখানে কখনো দেখানো হবে না।
    if (!Platform.isAndroid) return (checked: true, update: null);
    final info = await PackageInfo.fromPlatform();
    final current = info.version;
    // 1) সার্ভার আগে — GET {origin}/api/version।
    try {
      final origin = serverOrigin(baseUrl ?? await _storedBaseUrl());
      final r = await http
          .get(Uri.parse('$origin/api/version'))
          .timeout(const Duration(seconds: 10));
      if (r.statusCode == 200) {
        final data = jsonDecode(r.body) as Map<String, dynamic>;
        final upd = fromServerJson(data, current);
        if (upd != null) return (checked: true, update: upd);
        final v = '${data['version'] ?? ''}'.trim();
        if (v.isNotEmpty && isNewer(v, current)) {
          // সার্ভারে নতুন আছে কিন্তু apk লিংক নেই — GitHub থেকে লিংক নাও।
          final gh = await _checkGitHub(current);
          return (checked: true, update: gh);
        }
        return (checked: true, update: null);
      }
      // 200 না হলে নিচে GitHub ফলব্যাক।
    } catch (_) {
      // নিচে GitHub ফলব্যাক।
    }
    // 2) সরাসরি GitHub ফলব্যাক।
    try {
      final gh = await _checkGitHub(current);
      return (checked: true, update: gh);
    } catch (_) {
      return (checked: false, update: null);
    }
  }

  /// এক-শট চেক — নতুন সংস্করণ থাকলে {version, url} ফেরায়, না থাকলে null।
  static Future<Map<String, String>?> check({String? baseUrl}) async {
    final r = await checkDetailed(baseUrl: baseUrl);
    return r.update;
  }
}

/// একটাই শেয়ার্ড আপডেট স্টেট — স্টার্টআপ, resume, টাইমার,
/// ম্যানুয়াল চেক সব এখান দিয়ে যায়। HomeScreen এই notifier শুনে
/// ForceUpdateScreen দেখায়; দুইবার প্রম্পট ওঠে না।
class UpdateService with WidgetsBindingObserver {
  static final UpdateService instance = UpdateService._();
  UpdateService._();

  /// নতুন সংস্করণ থাকলে {version, url}, না থাকলে null।
  final ValueNotifier<Map<String, String>?> update = ValueNotifier(null);

  bool _started = false;
  bool _checking = false;
  Timer? _timer;
  Timer? _retryTimer;

  /// অ্যাপ চালুর সময় একবার ডাকলেই হয় (লগইন স্ক্রিনেও চেক চলে)।
  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    checkNow();
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => checkNow());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) checkNow();
  }

  /// এখনই চেক করো। ফেরায় (checked, update) — checked=false মানে
  /// চেক করা যায়নি। ফেইল করলে ~৫ সেকেন্ড পর নিজে আরেকবার চেষ্টা করে।
  Future<({bool checked, Map<String, String>? update})> checkNow(
      {bool allowRetry = true}) async {
    if (_checking) return (checked: true, update: update.value);
    _checking = true;
    try {
      final r = await UpdateChecker.checkDetailed();
      if (r.update != null) {
        if (update.value?['version'] != r.update!['version']) {
          update.value = r.update;
        }
        return (checked: true, update: r.update);
      }
      if (!r.checked && allowRetry) {
        _retryTimer?.cancel();
        _retryTimer = Timer(
            const Duration(seconds: 5), () => checkNow(allowRetry: false));
      }
      return (checked: r.checked, update: update.value);
    } finally {
      _checking = false;
    }
  }

  void dispose() {
    _timer?.cancel();
    _retryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}

/// ফোর্স আপডেট স্ক্রিন — নতুন সংস্করণ থাকলে হোমের বদলে এটাই
/// দেখায়। আপডেট না করলে অ্যাপ চালানো যায় না, তাই কেউ নতুন
/// ফিচার মিস করে না। নেট না থাকলে বা রিলিজ না থাকলে এই স্ক্রিন
/// আসে না — অ্যাপ স্বাভাবিকভাবে চলে।
///
/// আপডেট অ্যাপের ভিতরেই হয়: নতুন APK অ্যাপ নিজে ডাউনলোড করে
/// (প্রোগ্রেস দেখায়) তারপর ইনস্টলের পর্দা খোলে — আলাদা করে
/// APK ডাউনলোড দিতে হয় না। ডাউনলোডের আগে "অজানা অ্যাপ
/// ইনস্টল" অনুমতি চেক করা হয়; না থাকলে সেটিংসে নিয়ে যাওয়া
/// হয়, ফিরে এলে ডাউনলোড নিজে শুরু হয়। ইনস্টলের পর্দা নিজে
/// না খুললে ডাউনলোডের স্ক্রিনেই "ইনস্টল করুন" বোতাম থাকে —
/// চাপলেই ডাউনলোড করা APK-র ইনস্টল intent আবার চলবে।
/// কোনো ধাপে ফেইল করলে বাংলা কারণ + আবার চাপার বোতাম দেখায়;
/// অ্যাপ কখনো নীরবে বন্ধ হয় না।
///
/// পুরনো বাগ (v1.3.2, ফোনে প্রমাণিত): ota_update প্লাগইন
/// FileProvider অ্যাপের ম্যানিফেস্টে না থাকায় ডাউনলোডের পর
/// মেইন থ্রেডে ক্র্যাশ করত — অ্যাপ বন্ধ হয়ে যেত, ইনস্টলের
/// পর্দা আসত না। ota_update সরিয়ে নিজের ডাউনলোড+ইনস্টল কোড
/// (AppInstaller) ব্যবহার করা হচ্ছে।
class ForceUpdateScreen extends StatefulWidget {
  final String version;
  final String url;
  const ForceUpdateScreen(
      {super.key, required this.version, required this.url});

  @override
  State<ForceUpdateScreen> createState() => _ForceUpdateScreenState();
}

enum _UpdatePhase {
  /// কিছুই চলছে না — "এখনই আপডেট করুন" বোতাম।
  idle,
  /// "অজানা অ্যাপ ইনস্টল" অনুমতি নেই — সেটিংসে যেতে বলো।
  needPerm,
  /// APK ডাউনলোড হচ্ছে।
  downloading,
  /// ডাউনলোড ১০০% — ইনস্টল intent চালানো হয়েছে; "ইনস্টল
  /// করুন" বোতাম দেখাচ্ছে (অটো না খুললে চাপলেই খুলবে)।
  ready,
  /// কোনো ধাপে ব্যর্থ — বাংলা কারণ + আবার চাপার বোতাম।
  error,
}

class _ForceUpdateScreenState extends State<ForceUpdateScreen>
    with WidgetsBindingObserver {
  _UpdatePhase _phase = _UpdatePhase.idle;
  int _progress = 0;
  String? _error;
  String? _apkPath;
  // সেটিংস থেকে ফিরে এলে আবার চেক করতে হবে।
  bool _awaitingSettingsReturn = false;
  // ইনস্টল intent চালানোর পর অ্যাপ pause হলে ইনস্টলার খুলেছে।
  bool _installFired = false;
  bool _pausedAfterInstall = false;
  bool _installHint = false;
  Timer? _watchdog;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (_installFired) {
        // ইনস্টলার খুলেছে — ওয়াচডগ থামাও।
        _pausedAfterInstall = true;
        _watchdog?.cancel();
      }
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    if (_awaitingSettingsReturn) {
      _awaitingSettingsReturn = false;
      // সেটিংস থেকে ফিরে — অনুমতি পেলে ডাউনলোড নিজে শুরু হবে।
      _startUpdate();
      return;
    }
    if (_installFired && _phase == _UpdatePhase.ready) {
      // ইনস্টলার থেকে ফিরে এসেছে, অ্যাপ এখনো পুরনো সংস্করণ —
      // ইনস্টল হয়নি; "ইনস্টল করুন" বোতামটাই দেখাচ্ছে।
      _installFired = false;
      _pausedAfterInstall = false;
    }
  }

  /// "এখনই আপডেট করুন" / "আবার চেষ্টা করুন" — আগে ইনস্টল
  /// পারমিশন চেক, তারপর ডাউনলোড।
  Future<void> _startUpdate() async {
    if (_phase == _UpdatePhase.downloading) return;
    // APK লিংক না হলে (রিলিজ পাতা) ব্রাউজারে খুলে দাও।
    if (!widget.url.toLowerCase().endsWith('.apk')) {
      launchUrl(Uri.parse(widget.url), mode: LaunchMode.externalApplication);
      return;
    }
    setState(() {
      _error = null;
      _progress = 0;
      _installHint = false;
      _installFired = false;
      _pausedAfterInstall = false;
    });
    bool canInstall = false;
    try {
      canInstall = await AppInstaller.canInstall();
    } catch (_) {
      canInstall = false;
    }
    if (!mounted) return;
    if (!canInstall) {
      setState(() => _phase = _UpdatePhase.needPerm);
      return;
    }
    await _downloadAndInstall();
  }

  /// "অনুমতি দিন" — সিস্টেম সেটিংস খোলো; ফিরে এলে resume-এ
  /// আবার চেক করে ডাউনলোড নিজে শুরু হবে।
  Future<void> _openInstallSettings() async {
    _awaitingSettingsReturn = true;
    await AppInstaller.openInstallSettings();
  }

  /// ডাউনলোড → ইনস্টল intent। কোনো ধাপে ফেইল করলে error ফেজ —
  /// নীরবে কিছু হবে না।
  Future<void> _downloadAndInstall() async {
    setState(() => _phase = _UpdatePhase.downloading);
    try {
      final path = await AppInstaller.downloadApk(
        widget.url,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      _apkPath = path;
      await _fireInstall();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _UpdatePhase.error;
        _error = Lang.t('download_failed');
      });
    }
  }

  /// ইনস্টল intent চালাও (ডাউনলোড করা APK-তে)। intent শুরু
  /// হলে ready ফেজ — ডাউনলোডের স্ক্রিনেই "ইনস্টল করুন" বোতাম
  /// থাকে (অটো না খুললে চাপলেই খুলবে)। ৫ সেকেন্ডে অ্যাপ pause
  /// না হলে ইনস্টলার খোলেনি — হিন্ট দেখাও।
  Future<void> _fireInstall() async {
    final path = _apkPath;
    if (path == null) return;
    bool started = false;
    try {
      started = await AppInstaller.installApk(path);
    } catch (_) {
      started = false;
    }
    if (!mounted) return;
    if (!started) {
      setState(() {
        _phase = _UpdatePhase.error;
        _error = Lang.t('install_failed');
      });
      return;
    }
    _installFired = true;
    _pausedAfterInstall = false;
    _installHint = false;
    setState(() => _phase = _UpdatePhase.ready);
    _watchdog?.cancel();
    _watchdog = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      if (_installFired && !_pausedAfterInstall) {
        setState(() => _installHint = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // ছোট ডিসপ্লে/বড় ফন্টে স্ক্রল হবে, কিছু কেটে যাবে না;
    // বড় ডিসপ্লেতে মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
    return Center(
      child: SingleChildScrollView(
        child: ResponsiveBody(
          maxWidth: 480,
          child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.system_update, size: 72, color: Colors.teal),
          const SizedBox(height: 16),
          Text(Lang.t('update_available'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(
            Lang.t('update_body').replaceAll('{version}', widget.version),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 20),
          if (_phase == _UpdatePhase.idle)
            FilledButton.icon(
              onPressed: _startUpdate,
              icon: const Icon(Icons.download),
              label: Text(Lang.t('update_now'), style: const TextStyle(fontSize: 16)),
            ),
          if (_phase == _UpdatePhase.needPerm) ...[
            Text(Lang.t('unknown_install_perm'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _openInstallSettings,
              icon: const Icon(Icons.settings),
              label: Text(Lang.t('grant_permission'),
                  style: const TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _startUpdate,
              child: Text(Lang.t('recheck')),
            ),
          ],
          if (_phase == _UpdatePhase.downloading) ...[
            LinearProgressIndicator(
                value: _progress > 0 ? _progress / 100 : null),
            const SizedBox(height: 8),
            Text(Lang.t('downloading').replaceAll('{progress}', '$_progress'),
                style: const TextStyle(fontSize: 15)),
          ],
          if (_phase == _UpdatePhase.ready) ...[
            Text(Lang.t('install_ready'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(
              _installHint
                  ? Lang.t('install_not_opening')
                  : Lang.t('install_opening'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _fireInstall,
              icon: const Icon(Icons.install_mobile),
              label: Text(Lang.t('install_now'),
                  style: const TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _downloadAndInstall,
              child: Text(Lang.t('redownload')),
            ),
          ],
          if (_phase == _UpdatePhase.error) ...[
            Text(_error ?? Lang.t('download_failed'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red, fontSize: 15)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _startUpdate,
              icon: const Icon(Icons.refresh),
              label: Text(Lang.t('try_again'),
                  style: const TextStyle(fontSize: 16)),
            ),
            if (_apkPath != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _fireInstall,
                icon: const Icon(Icons.install_mobile),
                label: Text(Lang.t('install_now')),
              ),
            ],
          ],
        ]),
          ),
        ),
      ),
    );
  }
}
