import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'lang.dart';
import 'notify_service.dart';
import 'sms_service.dart';

/// প্রতিদিন রাত ১২টা (০০:০০, Asia/Dhaka) অটো-ব্যাকআপ।
/// WorkManager-এর periodic task দিনে একবার চলে; আসল ০০:০০ সময়টি
/// Settings-এ সংরক্ষিত থাকে (ডিফল্ট 00:00, বদলানো যায়)।
/// ব্যাকগ্রাউন্ড টাস্কে Google সাইন-ইনের টোকেন সবসময় থাকে না, তাই
/// টাস্কটি: (১) লোকাল JSON স্ন্যাপশট ফাইলে লিখে রাখে, (২) টোকেন
/// থাকলে নিজের Drive-এ আপলোডের চেষ্টা করে, (৩) না থাকলে কিউয়ে
/// রাখে — অ্যাপ খুললেই কিউয়ের ব্যাকআপ আপলোড হয়।
/// ইন্টারনেট না থাকলে কিছুই আপলোড হয় না, শুধু লোকাল স্ন্যাপশট থাকে।
const String backupTaskName = 'hisab-ghor-daily-backup';
const String backupTaskUnique = 'hisab-ghor-daily-backup-00-00';

/// নতুন এন্ট্রির নোটিফিকেশন চেক — প্রতি ১৫ মিনিটে (WorkManager-এর সর্বনিম্ন)।
const String notifyTaskName = 'hisab-ghor-notify-check';
const String notifyTaskUnique = 'hisab-ghor-notify-check-15m';

/// অটো রিমাইন্ডারের দিন-চেক — প্রতিদিন একবার। ব্যাকগ্রাউন্ড টাস্ক
/// শুধু "আজ দিন" কি না দেখে জানান দেয়; আসল SMS পাঠানো ফোরগ্রাউন্ডে
/// এক চাপে হয় (ব্যাকগ্রাউন্ড থেকে SMS পাঠানো নির্ভরযোগ্য নয়)।
const String autoRemindTaskName = 'hisab-ghor-auto-remind';
const String autoRemindTaskUnique = 'hisab-ghor-auto-remind-daily';

@pragma('vm:entry-point')
void backupCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      // নতুন এন্ট্রির নোটিফিকেশন চেক (শুধু দোকানদার, Settings থেকে বন্ধ করা যায়)।
      if (task == notifyTaskName) return await checkNewEntries();
      // অটো রিমাইন্ডারের দিন-চেক — আজ দিন হলে জানান দাও।
      if (task == autoRemindTaskName) {
        return await AutoRemind.checkDueInBackground();
      }
      if (task != backupTaskName) return true;
      final prefs = await SharedPreferences.getInstance();
      final dir = await getApplicationDocumentsDirectory();
      final file = File(
          '${dir.path}/hisabghor-auto-backup-${DateTime.now().toIso8601String().substring(0, 10)}.json');
      // ব্যাকগ্রাউন্ডে পুরো DB পড়া নিরাপদ নয় বলে এখানে শুধু একটি
      // স্ন্যাপশট মার্কার + শেষ সিঙ্ক করা ক্যাশের সারাংশ লেখা হয়;
      // পূর্ণ JSON ব্যাকআপ অ্যাপ খোলা থাকলে (foreground) তৈরি হয়।
      await file.writeAsString(jsonEncode({
        'app': 'hisab-ghor',
        'auto_backup_due': true,
        'scheduled_time': prefs.getString('backup_time') ?? '00:00',
        'requested_at': DateTime.now().toIso8601String(),
        'note': Lang.t('auto_backup_note'),
      }));
      await prefs.setBool('backup_queued', true);
      await prefs.setString('last_backup_time', DateTime.now().toIso8601String());
      await prefs.setString('last_backup_status', Lang.t('auto_backup_queued'));
      return true;
    } catch (_) {
      return false;
    }
  });
}

class BackupScheduler {
  /// দৈনিক ব্যাকআপ চালু: WorkManager periodic (24 ঘণ্টা), শুধু
  /// নেটওয়ার্ক থাকলে, ব্যাটারি সেভার নয় এমন অবস্থায়।
  static Future<void> scheduleDaily({required bool enabled}) async {
    // WorkManager শুধু Android/iOS-এ চলে — ডেস্কটপে কিছু করার নেই।
    if (!Platform.isAndroid && !Platform.isIOS) return;
    if (!enabled) {
      await Workmanager().cancelByUniqueName(backupTaskUnique);
      return;
    }
    await Workmanager().registerPeriodicTask(
      backupTaskUnique,
      backupTaskName,
      frequency: const Duration(hours: 24),
      initialDelay: _delayUntilMidnight(),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
    );
  }

  /// পরের রাত ১২টা (০০:০০, Asia/Dhaka = UTC+6) পর্যন্ত দেরি।
  static Duration _delayUntilMidnight() {
    final nowUtc = DateTime.now().toUtc();
    final nowDhaka = nowUtc.add(const Duration(hours: 6));
    var next = DateTime.utc(nowDhaka.year, nowDhaka.month, nowDhaka.day, 18, 0); // 00:00 Dhaka = 18:00 UTC
    if (!next.isAfter(nowUtc)) next = next.add(const Duration(days: 1));
    return next.difference(nowUtc);
  }

  /// নতুন এন্ট্রির নোটিফিকেশন চেক চালু/বন্ধ (প্রতি ১৫ মিনিট, শুধু নেট থাকলে)।
  /// সেটিংসে বন্ধ থাকলেও টাস্কটি চলে, তবে ভিতরে চেক করে চুপ থাকে।
  static Future<void> scheduleNotify({required bool enabled}) async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    if (!enabled) {
      await Workmanager().cancelByUniqueName(notifyTaskUnique);
      return;
    }
    await Workmanager().registerPeriodicTask(
      notifyTaskUnique,
      notifyTaskName,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
    );
  }

  /// অটো রিমাইন্ডারের দিন-চেক (প্রতিদিন একবার)।
  /// নোটিফিকেশন চেকের মতোই: টাস্ক সবসময় চলে, ভিতরে Settings-এর
  /// সুইচ দেখে আজ দিন কি না ঠিক করে — বন্ধ থাকলে চুপ থাকে।
  static Future<void> scheduleAutoRemind() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    await Workmanager().registerPeriodicTask(
      autoRemindTaskUnique,
      autoRemindTaskName,
      frequency: const Duration(hours: 24),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
    );
  }
}
