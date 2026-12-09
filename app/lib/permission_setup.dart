import 'dart:io';
import 'package:flutter/material.dart';
import 'app_installer.dart';
import 'lang.dart';
import 'notify_service.dart';
import 'responsive.dart';
import 'sms_service.dart';

/// শুরুর পারমিশন স্ক্রিন — প্রথমবার লগইনের পর, হোমের আগে
/// একবারই দেখায় (SharedPreferences-এ 'permissions_onboarded'
/// চিহ্ন থাকে)। প্রত্যেক পারমিশনের পাশে এক লাইনে বাংলায় লেখা
/// কেন লাগবে। কোনোটা না দিলেও অ্যাপ চলবে — ওই সুবিধা ব্যবহারের
/// সময় আবার চাওয়া হবে। একবার দেখানো হয়ে গেলে আর জ্বালাবে না;
/// পরে Settings → "পারমিশন" থেকে ফোনের সেটিংস খোলা যায়।
class PermissionSetupScreen extends StatefulWidget {
  final VoidCallback onDone;
  const PermissionSetupScreen({super.key, required this.onDone});

  @override
  State<PermissionSetupScreen> createState() => _PermissionSetupScreenState();
}

class _PermissionSetupScreenState extends State<PermissionSetupScreen>
    with WidgetsBindingObserver {
  bool _busy = false;
  // প্রতি সারির অবস্থা: null = এখনো জানা নেই, true/false =
  // দেওয়া/না দেওয়া।
  bool? _notifyGranted;
  bool? _smsGranted;
  bool? _cameraGranted;
  bool? _photosGranted;
  bool? _installGranted;
  // একবার না দিলে পরের বার "সেটিংস খুলুন" বোতাম দেখাও।
  final _denied = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadStatuses();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // সেটিংস থেকে ফিরে এলে অবস্থা আবার দেখো (বিশেষ করে
    // "অজানা অ্যাপ ইনস্টল"-এর ক্ষেত্রে)।
    if (state == AppLifecycleState.resumed) _loadStatuses();
  }

  Future<void> _loadStatuses() async {
    if (!Platform.isAndroid) {
      // ডেস্কটপে এসব পারমিশন লাগে না — সব দেওয়া ধরে নাও।
      if (mounted) {
        setState(() {
          _notifyGranted = true;
          _smsGranted = true;
          _cameraGranted = true;
          _photosGranted = true;
          _installGranted = true;
        });
      }
      return;
    }
    final notify = await NotifyService.areNotificationsEnabled() ?? true;
    final sms = await SmsService.hasPermission();
    final camera = await AppPermissions.hasPermissions(
        ['android.permission.CAMERA']);
    final photoPerm = await AppPermissions.photoPermission();
    final photos = photoPerm.isEmpty
        ? true
        : await AppPermissions.hasPermissions([photoPerm]);
    final install = await AppInstaller.canInstall();
    if (!mounted) return;
    setState(() {
      _notifyGranted = notify;
      _smsGranted = sms;
      _cameraGranted = camera;
      _photosGranted = photos;
      _installGranted = install;
    });
  }

  void _setGranted(String key, bool granted) {
    switch (key) {
      case 'notify':
        _notifyGranted = granted;
      case 'sms':
        _smsGranted = granted;
      case 'camera':
        _cameraGranted = granted;
      case 'photos':
        _photosGranted = granted;
      case 'install':
        _installGranted = granted;
    }
  }

  Future<void> _request(
      String key, Future<bool> Function() request) async {
    if (_busy) return;
    setState(() => _busy = true);
    bool granted = false;
    try {
      granted = await request();
    } catch (_) {
      granted = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _setGranted(key, granted);
      if (!granted) _denied.add(key);
    });
    if (!granted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(Lang.t('perm_denied_settings'))),
      );
    }
  }

  Future<void> _openSettings() async {
    await AppPermissions.openAppSettings();
  }

  Future<void> _openInstallSettings() async {
    await AppInstaller.openInstallSettings();
  }

  Widget _row({
    required IconData icon,
    required String titleKey,
    required String reasonKey,
    required String permKey,
    required bool? granted,
    Future<bool> Function()? onRequest,
    Future<void> Function()? onOpenSettings,
  }) {
    final denied = _denied.contains(permKey);
    // সেটিংসে যাওয়ার পথ থাকলে (ইনস্টল পারমিশন) বা একবার না
    // দিলে — বোতামে "সেটিংস খুলুন" দেখাও।
    final showSettings = onOpenSettings != null || denied;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, size: 30, color: const Color(0xFF0F766E)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(Lang.t(titleKey),
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 8),
              if (granted == true)
                Chip(
                  label: Text(Lang.t('perm_granted'),
                      style: const TextStyle(fontSize: 13)),
                  backgroundColor: Colors.green.shade100,
                  padding: EdgeInsets.zero,
                )
              else if (_busy)
                const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
              else
                FilledButton(
                  onPressed: showSettings
                      ? (onOpenSettings ?? _openSettings)
                      : () => _request(permKey, onRequest!),
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8)),
                  child: Text(
                      Lang.t(showSettings
                          ? 'open_settings'
                          : 'grant_permission'),
                      style: const TextStyle(fontSize: 14)),
                ),
            ]),
            const SizedBox(height: 6),
            Text(Lang.t(reasonKey),
                style: const TextStyle(fontSize: 14, color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('perm_setup_title'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      // বড় ডিসপ্লেতে মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
      body: ResponsiveBody(
        child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(Lang.t('perm_setup_body'),
                style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 20),
            _row(
              icon: Icons.notifications,
              titleKey: 'perm_notify_title',
              reasonKey: 'perm_notify_reason',
              permKey: 'notify',
              granted: _notifyGranted,
              onRequest: () => NotifyService.requestPermission(),
            ),
            // iOS-এ SMS পড়া/পাঠানো যায় না — সারিটাই দেখানো হয় না।
            if (Platform.isAndroid)
            _row(
              icon: Icons.sms,
              titleKey: 'perm_sms_title',
              reasonKey: 'perm_sms_reason',
              permKey: 'sms',
              granted: _smsGranted,
              onRequest: () => SmsService.requestPermission(),
            ),
            _row(
              icon: Icons.camera_alt,
              titleKey: 'perm_camera_title',
              reasonKey: 'perm_camera_reason',
              permKey: 'camera',
              granted: _cameraGranted,
              onRequest: () => AppPermissions.requestPermissions(
                  ['android.permission.CAMERA']),
            ),
            _row(
              icon: Icons.photo_library,
              titleKey: 'perm_photos_title',
              reasonKey: 'perm_photos_reason',
              permKey: 'photos',
              granted: _photosGranted,
              onRequest: () async {
                final p = await AppPermissions.photoPermission();
                if (p.isEmpty) return true;
                return AppPermissions.requestPermissions([p]);
              },
            ),
            // iOS-এ APK ইনস্টল হয় না — এই সারিও শুধু Android-এ।
            if (Platform.isAndroid)
            _row(
              icon: Icons.install_mobile,
              titleKey: 'perm_install_title',
              reasonKey: 'perm_install_reason',
              permKey: 'install',
              granted: _installGranted,
              onOpenSettings: _openInstallSettings,
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: widget.onDone,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(Lang.t('perm_continue'),
                    style: const TextStyle(fontSize: 18)),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}
