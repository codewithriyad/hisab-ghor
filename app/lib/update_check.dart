import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'lang.dart';

/// ফোর্স অটো-আপডেট: GitHub রিলিজে নতুন সংস্করণ থাকলে হোম
/// স্ক্রিনের বদলে আপডেট স্ক্রিন দেখায় — আপডেট না করলে অ্যাপ
/// চলবে না। নতুন সংস্করণ না থাকলে, নেট না থাকলে, বা রিলিজ
/// না থাকলে কিছু হয় না।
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

  /// নতুন সংস্করণ থাকলে {version, url} ফেরায়, না থাকলে null।
  static Future<Map<String, String>?> check() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final r = await http
          .get(Uri.parse(_latestUrl))
          .timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return null;
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      final tag = (data['tag_name'] as String?) ?? '';
      if (tag.isEmpty || !isNewer(tag, info.version)) return null;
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
    } catch (_) {
      return null;
    }
  }

}

/// ফোর্স আপডেট স্ক্রিন — নতুন সংস্করণ থাকলে হোমের বদলে এটাই
/// দেখায়। আপডেট না করলে অ্যাপ চালানো যায় না, তাই কেউ নতুন
/// ফিচার মিস করে না। নেট না থাকলে বা রিলিজ না থাকলে এই স্ক্রিন
/// আসে না — অ্যাপ স্বাভাবিকভাবে চলে।
///
/// আপডেট অ্যাপের ভিতরেই হয়: নতুন APK অ্যাপ নিজে ডাউনলোড করে
/// (প্রোগ্রেস দেখায়) তারপর ইনস্টলের পর্দা খোলে — আলাদা করে
/// APK ডাউনলোড দিতে হয় না। প্রথমবার ফোনে "অজানা অ্যাপ ইনস্টল"
/// অনুমতি চাইতে পারে — সেটা একবার চালু করলেই হয়।
class ForceUpdateScreen extends StatefulWidget {
  final String version;
  final String url;
  const ForceUpdateScreen(
      {super.key, required this.version, required this.url});

  @override
  State<ForceUpdateScreen> createState() => _ForceUpdateScreenState();
}

class _ForceUpdateScreenState extends State<ForceUpdateScreen> {
  bool _busy = false;
  int _progress = 0;
  String? _error;

  void _startUpdate() {
    // APK লিংক না হলে (রিলিজ পাতা) ব্রাউজারে খুলে দাও।
    if (!widget.url.toLowerCase().endsWith('.apk')) {
      launchUrl(Uri.parse(widget.url), mode: LaunchMode.externalApplication);
      return;
    }
    setState(() {
      _busy = true;
      _progress = 0;
      _error = null;
    });
    OtaUpdate()
        .execute(widget.url, destinationFilename: 'hisab-ghor.apk')
        .listen((event) {
      if (!mounted) return;
      switch (event.status) {
        case OtaStatus.DOWNLOADING:
          setState(() => _progress = int.tryParse(event.value ?? '0') ?? 0);
          break;
        case OtaStatus.INSTALLING:
          setState(() {
            _busy = false;
            _progress = 100;
          });
          break;
        case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
          setState(() {
            _busy = false;
            _error = Lang.t('unknown_install_perm');
          });
          break;
        default:
          setState(() {
            _busy = false;
            _error = Lang.t('download_failed');
          });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Center(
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
          if (_busy) ...[
            LinearProgressIndicator(
                value: _progress > 0 ? _progress / 100 : null),
            const SizedBox(height: 8),
            Text(Lang.t('downloading').replaceAll('{progress}', '$_progress'),
                style: const TextStyle(fontSize: 15)),
          ] else
            FilledButton.icon(
              onPressed: _startUpdate,
              icon: const Icon(Icons.download),
              label: Text(Lang.t('update_now'), style: const TextStyle(fontSize: 16)),
            ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red, fontSize: 15)),
          ],
        ]),
      ),
    );
  }
}
