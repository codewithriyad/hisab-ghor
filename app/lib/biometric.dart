/// ফিঙ্গারপ্রিন্ট / ফেস আনলক (v1.3.8) — Settings-এ চালু/বন্ধ
/// সুইচ (ডিফল্ট বন্ধ)। চালু থাকলে অ্যাপ খুললে/ফিরে এলে
/// ফিঙ্গারপ্রিন্ট বা মুখ দিয়ে খুলতে হয়; পিন বিকল্প হিসেবে থাকে
/// (পিন বেছে নিলে লগআউট হয়ে লগইন পর্দায় যায়)।
/// ডিভাইসে বায়োমেট্রিক না থাকলে সুইচ দেখায় না, অ্যাপ আটকায় না।
/// লগইন করা না থাকলে আনলক চায় না।
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lang.dart';

class BiometricUnlock {
  static const _prefKey = 'biometric_unlock';
  static final LocalAuthentication _auth = LocalAuthentication();

  /// শেষ সফল যাচাইয়ের সময় — প্রম্পটের নিজের pause/resume-এ
  /// যেন সাথে সাথে আবার লক না হয়, সেটা দেখতে লাগে।
  static DateTime? lastAuthenticatedAt;

  /// শুধু Android/iOS-এ — ডেস্কটপ/ওয়েবে সুইচই দেখাবে না।
  static bool get platformSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// ডিভাইসে বায়োমেট্রিক আছে কি না (সেট করা ফিঙ্গারপ্রিন্ট/মুখ)।
  /// না থাকলে/এরর হলে false — অ্যাপ কখনো আটকাবে না।
  static Future<bool> available() async {
    if (!platformSupported) return false;
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;
      final types = await _auth.getAvailableBiometrics();
      return types.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> enabled() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_prefKey) ?? false;
  }

  static Future<void> setEnabled(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_prefKey, v);
  }

  /// ফিঙ্গারপ্রিন্ট/মুখ দিয়ে যাচাই — সফল হলে true।
  /// biometricOnly: false — ফোনের নিজের পিন/প্যাটার্নও বিকল্প
  /// হিসেবে আসতে পারে (বায়োমেট্রিক ব্যর্থ হলে আটকে থাকবে না)।
  static Future<bool> authenticate() async {
    if (!platformSupported) return false;
    try {
      final ok = await _auth.authenticate(
        localizedReason: Lang.t('biometric_reason'),
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
      if (ok) lastAuthenticatedAt = DateTime.now();
      return ok;
    } catch (_) {
      return false;
    }
  }
}

/// লক পর্দা — অ্যাপ খুললে/ফিরে এলে দেখায় (চালু থাকলে)।
/// নিজে থেকেই একবার ফিঙ্গারপ্রিন্ট চায়; ব্যর্থ হলে বোতামে
/// আবার চেষ্টা, অথবা পিন দিয়ে লগইন (লগআউট হয়ে লগইন পর্দা)।
class BiometricLockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  final VoidCallback onUsePin;
  const BiometricLockScreen({
    super.key,
    required this.onUnlocked,
    required this.onUsePin,
  });

  @override
  State<BiometricLockScreen> createState() => _BiometricLockScreenState();
}

class _BiometricLockScreenState extends State<BiometricLockScreen> {
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryUnlock());
  }

  Future<void> _tryUnlock() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await BiometricUnlock.authenticate();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      widget.onUnlocked();
    } else {
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.fingerprint,
                    size: 84, color: Color(0xFFC9A227)),
                const SizedBox(height: 16),
                Text(Lang.t('biometric_unlock_title'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                Text(Lang.t('biometric_unlock_body'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16)),
                if (_failed) ...[
                  const SizedBox(height: 12),
                  Text(Lang.t('biometric_failed'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 15, color: Colors.red)),
                ],
                const SizedBox(height: 28),
                FilledButton.icon(
                  onPressed: _busy ? null : _tryUnlock,
                  icon: _busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.fingerprint, size: 26),
                  label: Text(Lang.t('biometric_unlock_btn'),
                      style: const TextStyle(fontSize: 18)),
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 14)),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _busy ? null : widget.onUsePin,
                  child: Text(Lang.t('biometric_use_pin'),
                      style: const TextStyle(fontSize: 16)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
