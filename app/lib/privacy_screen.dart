/// গোপনীয়তা পর্দা (v1.4.0) — অ্যাপ পেছনে গেলে (অন্য অ্যাপে
/// গেলে, সাম্প্রতিক অ্যাপের তালিকায়) হিসাবের স্ক্রিন ঢাকা
/// থাকে, ফিরে এলেই খুলে যায়। সেটিংসে চালু/বন্ধের সুইচ
/// (ডিফল্ট চালু)। শুধু দেখার ঢাকনা — ফিঙ্গারপ্রিন্ট আনলকের
/// লক/আনলক যুক্তিতে হাত দেয় না, তাই v1.3.9-এর লুপ বাগ
/// ফিরে আসার পথ নেই।
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lang.dart';

class PrivacyScreen {
  static const _prefKey = 'privacy_screen';

  /// চালু আছে কি না — সেটিংস বদলালে সাথে সাথে কার্যকর হয়।
  static final ValueNotifier<bool> enabledNotifier = ValueNotifier(true);

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    enabledNotifier.value = p.getBool(_prefKey) ?? true;
  }

  static Future<void> setEnabled(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_prefKey, v);
    enabledNotifier.value = v;
  }
}

/// ঢাকনার পর্দা — গাঢ় সবুজে অ্যাপের নাম, হিসাবের কিছুই
/// দেখা যায় না।
class PrivacyCover extends StatelessWidget {
  const PrivacyCover({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF12211D),
      alignment: Alignment.center,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.menu_book, size: 84, color: Color(0xFFC9A227)),
        const SizedBox(height: 16),
        Text(
          Lang.t('app_name'),
          style: const TextStyle(
            color: Color(0xFFC9A227),
            fontSize: 32,
            fontWeight: FontWeight.bold,
          ),
        ),
      ]),
    );
  }
}
