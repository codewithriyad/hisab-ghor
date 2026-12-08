import 'dart:io';
import 'package:flutter/services.dart';

/// ইন-অ্যাপ আপডেটের নিজের ডাউনলোড+ইনস্টল কোড।
///
/// ota_update 7.1.0 সরানো হয়েছে — বাগের আসল কারণ: ওই প্লাগইন
/// README-তে অ্যাপের নিজের AndroidManifest-এ FileProvider বসাতে
/// বলে, কিন্তু আমাদের ম্যানিফেস্টে সেটা ছিল না। তাই ডাউনলোড শেষে
/// FileProvider.getUriForFile() মেইন থ্রেডে IllegalArgumentException
/// ছুড়ত — অ্যাপ ক্র্যাশ করে বন্ধ হয়ে যেত, ইনস্টলের পর্দা আসত না,
/// Dart-এ কোনো এররও পৌঁছাত না। এখন সব নিজের কোডে, সব ধাপে
/// try/catch — কোনো অবস্থাতেই নীরবে বন্ধ হবে না।
class AppInstaller {
  static const _channel = MethodChannel('hisabghor/install');

  static bool get supported => Platform.isAndroid;

  /// "অজানা অ্যাপ ইনস্টল" চালু আছে কি না (Android 8+; তার নিচে
  /// সবসময় true)। নেটিভে না পৌঁছালে false ধরে নাও (নিরাপদ দিক)।
  static Future<bool> canInstall() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('canInstall') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// "অজানা অ্যাপ ইনস্টল"-এর সিস্টেম সেটিংস খোলো।
  static Future<void> openInstallSettings() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('openInstallSettings');
    } catch (_) {}
  }

  /// ডাউনলোড করা APK রাখার পথ (অ্যাপের external files/updates/)।
  static Future<String> apkFilePath() async {
    if (supported) {
      try {
        final p = await _channel.invokeMethod<String>('apkFilePath');
        if (p != null && p.isNotEmpty) return p;
      } catch (_) {}
    }
    // ডেস্কটপ/টেস্টে নেটিভ নেই — সিস্টেমের অস্থায়ী ফোল্ডার।
    return '${Directory.systemTemp.path}/hisab-ghor.apk';
  }

  /// ডাউনলোড করা APK-র ইনস্টল intent চালাও।
  /// true = intent শুরু হয়েছে; false = শুরু হয়নি (ফাইল নেই বা
  /// intent ছোড়া যায়নি) — তখন UI-তে বাংলা মেসেজ + আবার চাপার
  /// সুযোগ দেখাতে হবে, নীরবে কিছু হবে না।
  static Future<bool> installApk([String? path]) async {
    if (!supported) return false;
    final p = path ?? await apkFilePath();
    try {
      return await _channel.invokeMethod<bool>('installApk', {'path': p}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// ডাউনলোড করা APK ফাইল আছে কি না (আবার ইনস্টল চাপার আগে)।
  static Future<bool> downloadedApkExists() async {
    try {
      return await File(await apkFilePath()).exists();
    } catch (_) {
      return false;
    }
  }

  /// APK ডাউনলোড করো — HttpClient, রিডাইরেক্ট নিজে ফলো করে
  /// (GitHub রিলিজ লিংক 302 দেয়)। onProgress-এ 0–100 আসে।
  /// HTTP এরর বা নেট সমস্যায় ব্যতিক্রম ছোড়ে (কলার ধরবে)।
  static Future<String> downloadApk(
    String url, {
    required void Function(int progress) onProgress,
  }) async {
    final path = await apkFilePath();
    final file = File(path);
    await file.parent.create(recursive: true);
    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse(url));
      final resp = await req.close();
      if (resp.statusCode != 200) {
        throw HttpException('HTTP ${resp.statusCode}', uri: Uri.parse(url));
      }
      final total = resp.contentLength;
      var received = 0;
      final sink = file.openWrite();
      await for (final chunk in resp) {
        received += chunk.length;
        sink.add(chunk);
        if (total > 0) {
          onProgress(((received * 100) / total).round().clamp(0, 100));
        }
      }
      await sink.close();
      onProgress(100);
      return path;
    } finally {
      client.close();
    }
  }
}

/// সাধারণ রানটাইম পারমিশন (নেটিভ চ্যানেল "hisabghor/permissions")।
/// শুরুর পারমিশন স্ক্রিন + Settings-এর "পারমিশন" থেকে ব্যবহৃত হয়।
class AppPermissions {
  static const _channel = MethodChannel('hisabghor/permissions');

  static bool get supported => Platform.isAndroid;

  /// দেওয়া পারমিশনগুলো সব আছে কি না।
  static Future<bool> hasPermissions(List<String> permissions) async {
    if (!supported) return true;
    try {
      return await _channel.invokeMethod<bool>(
              'hasPermissions', {'permissions': permissions}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// পারমিশনগুলো চাও (সিস্টেম ডায়ালগ)। সব পেলে true।
  static Future<bool> requestPermissions(List<String> permissions) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>(
              'requestPermissions', {'permissions': permissions}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// ছবি/গ্যালারির সঠিক পারমিশনের নাম (Android সংস্করণ অনুযায়ী)।
  static Future<String> photoPermission() async {
    if (!supported) return '';
    try {
      return await _channel.invokeMethod<String>('photoPermission') ?? '';
    } catch (_) {
      return '';
    }
  }

  /// অ্যাপের সিস্টেম সেটিংস পাতা খোলো (পারমিশন বদলাতে)।
  static Future<void> openAppSettings() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } catch (_) {}
  }
}
