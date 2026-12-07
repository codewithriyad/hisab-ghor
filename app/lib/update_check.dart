import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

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
class ForceUpdateScreen extends StatelessWidget {
  final String version;
  final String url;
  const ForceUpdateScreen(
      {super.key, required this.version, required this.url});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.system_update, size: 72, color: Colors.teal),
          const SizedBox(height: 16),
          const Text('নতুন সংস্করণ এসেছে',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(
            'হিসাব ঘর $version এসেছে। নতুন ফিচার পেতে এখনই আপডেট করুন — আপডেট না করলে অ্যাপ চলবে না।',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () async {
              final uri = Uri.parse(url);
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
            icon: const Icon(Icons.download),
            label: const Text('এখনই আপডেট করুন'),
          ),
        ]),
      ),
    );
  }
}
