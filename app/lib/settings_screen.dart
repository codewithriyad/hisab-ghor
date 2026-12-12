import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'app_installer.dart';
import 'backup_scheduler.dart';
import 'biometric.dart';
import 'certificate_screen.dart';
import 'drive_backup.dart';
import 'lang.dart';
import 'local_db.dart';
import 'manage_screens.dart';
import 'models.dart';
import 'notify_service.dart';
import 'privacy_screen.dart';
import 'profile_photo.dart';
import 'responsive.dart';
import 'sms_service.dart';
import 'update_check.dart';
import 'utils.dart';
import 'v140_screens.dart';

/// সেটিংস: সার্ভার URL, অটো-ব্যাকআপ (রাত ১২টা), Google Drive ব্যাকআপ,
/// এক্সপোর্ট/ইমপোর্ট। ব্যাকআপের মালিকানা এখানে বাংলায় পরিষ্কার করে লেখা।
class SettingsScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  final bool darkMode;
  final ValueChanged<bool> onDarkModeChanged;
  final ValueChanged<AppUser>? onProfileChanged;
  const SettingsScreen({super.key, required this.api, required this.me, required this.darkMode, required this.onDarkModeChanged, this.onProfileChanged});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // প্রোফাইল (নাম / দোকানের নাম / দোকানের ঠিকানা)।
  final _nameCtrl = TextEditingController();
  final _shopNameCtrl = TextEditingController();
  final _shopAddressCtrl = TextEditingController();
  // কাস্টমারের নিজের ঠিকানা (দোকানের ঠিকানা থেকে আলাদা)।
  final _addressCtrl = TextEditingController();
  // পিন বদলানো।
  final _oldPinCtrl = TextEditingController();
  final _newPinCtrl = TextEditingController();
  final _newPin2Ctrl = TextEditingController();
  bool _profileBusy = false;
  bool _pinBusy = false;
  // প্রোফাইল ছবি — আপলোড হচ্ছে কি না + এখনকার ছবির URL।
  bool _photoBusy = false;
  String? _photoUrl;
  final _drive = DriveBackupService();
  String _backupTime = '00:00';
  bool _autoBackup = true;
  String? _driveEmail;
  String? _lastBackup;
  bool _queued = false;
  String _driveMsg = '';
  bool _busy = false;
  // নতুন এন্ট্রির নোটিফিকেশন (শুধু দোকানদার) — ডিফল্ট চালু।
  bool _notifyEnabled = true;
  // অ্যাপ আপডেট — বর্তমান সংস্করণ ও ম্যানুয়াল চেক।
  String _appVersion = '';
  bool _checkingUpdate = false;
  // স্বয়ংক্রিয় সুবিধা — SMS পড়ে জমা ধরা + অটো রিমাইন্ডার (ডিফল্ট OFF)।
  bool _smsDetectEnabled = false;
  bool _autoRemindEnabled = false;
  // অটো রিমাইন্ডারের দিন (DateTime.weekday: সোম=1..রবি=7) ও সময়।
  Set<int> _remindDays = {5}; // ডিফল্ট: শুক্রবার
  String _remindTime = '09:00';
  // ফিঙ্গারপ্রিন্ট আনলক — ডিভাইসে বায়োমেট্রিক থাকলেই সুইচ দেখায়।
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  // নিজের দোকানসমূহ (শুধু দোকানদার) — চলতি দোকানের নাম/ঠিকানা/
  // ব্যাজ এখান থেকেই; প্রতিটা দোকান সম্পূর্ণ আলাদা।
  List<Shop> _shops = [];

  Shop? get _currentShop {
    for (final s in _shops) {
      if (s.id == widget.api.currentShopId) return s;
    }
    return _shops.isEmpty ? null : _shops.first;
  }

  Future<void> _loadShops() async {
    if (!widget.me.isShopkeeper) return;
    try {
      final shops = await widget.api.listShops();
      await LocalDb.saveShops(shops);
      if (shops.isNotEmpty &&
          !shops.any((s) => s.id == widget.api.currentShopId)) {
        await widget.api.setCurrentShop(shops.first.id);
      }
      if (mounted) {
        setState(() {
          _shops = shops;
          final cur = _currentShop;
          if (cur != null) {
            _shopNameCtrl.text = cur.name;
            _shopAddressCtrl.text = cur.address ?? '';
          }
        });
      }
    } catch (_) {
      final shops = await LocalDb.shopsLocal();
      if (mounted) setState(() => _shops = shops);
    }
  }

  Future<void> _loadBiometric() async {
    final available = await BiometricUnlock.available();
    final enabled = await BiometricUnlock.enabled();
    if (mounted) {
      setState(() {
        _biometricAvailable = available;
        _biometricEnabled = enabled;
      });
    }
  }

  /// ফিঙ্গারপ্রিন্ট আনলক চালু/বন্ধ — চালু করার সময় একবার
  /// যাচাই করে নেয়, যাতে কাজ না করলে চালুই না হয়।
  Future<void> _toggleBiometric(bool v) async {
    if (v) {
      final ok = await BiometricUnlock.authenticate();
      if (!ok) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(Lang.t('biometric_failed'))));
        }
        return;
      }
    }
    await BiometricUnlock.setEnabled(v);
    if (mounted) {
      setState(() => _biometricEnabled = v);
      if (v) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(Lang.t('biometric_enabled_msg'))));
      }
    }
  }

  /// নতুন দোকান যোগ — নাম দিলেই নতুন কোড অটো তৈরি হয়,
  /// ভেরিফাইড ছাড়াই শুরু হয় (নিজের সময় নিজে গোনে)।
  Future<void> _addShop() async {
    final nameCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(Lang.t('add_shop'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                    labelText: Lang.t('shop_name'),
                    border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: addrCtrl,
                decoration: InputDecoration(
                    labelText: Lang.t('shop_address'),
                    border: const OutlineInputBorder()),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(Lang.t('cancel'), style: const TextStyle(fontSize: 16))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(Lang.t('create'), style: const TextStyle(fontSize: 16))),
        ],
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    try {
      final shop = await widget.api
          .createShop(nameCtrl.text.trim(), address: addrCtrl.text.trim());
      await widget.api.setCurrentShop(shop.id);
      await _loadShops();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(Lang.t('shop_added')
                .replaceAll('{code}', shop.code))));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$e'.replaceFirst('Exception: ', ''))));
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = widget.me.name;
    _shopNameCtrl.text = widget.me.shopName ?? '';
    _shopAddressCtrl.text = widget.me.shopAddress ?? '';
    _addressCtrl.text = widget.me.address ?? '';
    _photoUrl = widget.me.photoUrl;
    _loadPrefs();
    _loadShops();
    _loadBiometric();
  }

  /// প্রোফাইল সংরক্ষণ — নাম (সবাই), দোকানের নাম + ঠিকানা (শুধু দোকানদার)।
  Future<void> _saveProfile() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Lang.t('enter_name'))));
      return;
    }
    setState(() => _profileBusy = true);
    try {
      // দোকানের নাম/ঠিকানা চলতি দোকানের — অন্য দোকানে ছড়াবে না।
      if (widget.me.isShopkeeper && _currentShop != null) {
        await widget.api.updateShop(_currentShop!.id, {
          'name': _shopNameCtrl.text.trim(),
          'address': _shopAddressCtrl.text.trim(),
        });
      }
      final updated = await widget.api.updateProfile({
        'name': name,
        if (widget.me.isShopkeeper && _currentShop == null)
          'shop_name': _shopNameCtrl.text.trim(),
        if (widget.me.isShopkeeper && _currentShop == null)
          'shop_address': _shopAddressCtrl.text.trim(),
        if (widget.me.isCustomer) 'address': _addressCtrl.text.trim(),
      });
      await LocalDb.saveUsers([updated]);
      widget.onProfileChanged?.call(updated);
      await _loadShops();
      if (mounted) {
        setState(() {
          _nameCtrl.text = updated.name;
          if (_currentShop == null) {
            _shopNameCtrl.text = updated.shopName ?? '';
            _shopAddressCtrl.text = updated.shopAddress ?? '';
          }
          _addressCtrl.text = updated.address ?? '';
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Lang.t('profile_saved'))));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$e'.replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _profileBusy = false);
    }
  }

  /// প্রোফাইল ছবি বদলানো — ক্যামেরা/গ্যালারি বেছে নেওয়া, ৫১২px/JPEG ৮০-তে
  /// ছোট করে আপলোড (প্রুফ ছবির মতোই)।
  Future<void> _changePhoto() async {
    final source = await showDialog<ImageSource>(
      context: context,
      builder: (c) => SimpleDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(Lang.t('photo_choose')),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, ImageSource.camera),
            child: ListTile(
                leading: const Icon(Icons.camera_alt),
                title: Text(Lang.t('photo_camera'))),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, ImageSource.gallery),
            child: ListTile(
                leading: const Icon(Icons.photo),
                title: Text(Lang.t('photo_gallery'))),
          ),
        ],
      ),
    );
    if (source == null) return;
    XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(Lang.t('photo_pick_failed'))));
      }
      return;
    }
    if (picked == null) return;
    setState(() => _photoBusy = true);
    try {
      final bytes = await File(picked.path).readAsBytes();
      final updated = await widget.api.uploadPhoto(base64Encode(bytes));
      await LocalDb.saveUsers([updated]);
      widget.onProfileChanged?.call(updated);
      if (mounted) {
        setState(() => _photoUrl = updated.photoUrl);
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(Lang.t('photo_uploaded'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(Lang.t('photo_upload_failed'))));
      }
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  /// প্রোফাইল ছবি সরানো — কনফার্ম চেয়ে সার্ভার থেকে মুছে ফেলা।
  Future<void> _removePhoto() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(Lang.t('photo_remove_confirm'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(Lang.t('cancel'), style: const TextStyle(fontSize: 16))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(Lang.t('remove_photo'), style: const TextStyle(fontSize: 16))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _photoBusy = true);
    try {
      final updated = await widget.api.deletePhoto();
      await LocalDb.saveUsers([updated]);
      widget.onProfileChanged?.call(updated);
      if (mounted) {
        setState(() => _photoUrl = null);
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(Lang.t('photo_removed'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(Lang.t('photo_upload_failed'))));
      }
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  /// পিন বদলানো — পুরনো পিন মিললে তবেই নতুন পিন বসে।
  Future<void> _changePin() async {
    final oldPin = _oldPinCtrl.text.trim();
    final newPin = _newPinCtrl.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(oldPin) || !RegExp(r'^\d{4}$').hasMatch(newPin)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Lang.t('enter_pin'))));
      return;
    }
    if (newPin != _newPin2Ctrl.text.trim()) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Lang.t('pin_mismatch'))));
      return;
    }
    setState(() => _pinBusy = true);
    try {
      await widget.api.changePin(oldPin, newPin);
      _oldPinCtrl.clear();
      _newPinCtrl.clear();
      _newPin2Ctrl.clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Lang.t('pin_changed'))));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$e'.replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => _pinBusy = false);
    }
  }

  Future<void> _loadPrefs() async {
    final p = await SharedPreferences.getInstance();
    _driveEmail = await _drive.connectedEmail();
    _lastBackup = await _drive.lastBackupInfo();
    _queued = await _drive.isQueued();
    try {
      _appVersion = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}
    if (mounted) {
      setState(() {
        _backupTime = p.getString('backup_time') ?? '00:00';
        _autoBackup = p.getBool('auto_backup') ?? true;
        _notifyEnabled = p.getBool('notify_enabled') ?? true;
        _smsDetectEnabled = p.getBool('sms_detect_enabled') ?? false;
        _autoRemindEnabled = p.getBool('auto_remind_enabled') ?? false;
        _remindDays = (p.getStringList('auto_remind_days') ?? ['5'])
            .map((e) => int.tryParse(e) ?? 5)
            .toSet();
        _remindTime = p.getString('auto_remind_time') ?? '09:00';
      });
    }
  }

  /// SMS পড়ে জমা ধরা চালু/বন্ধ — চালু করলেই SMS পারমিশন চাইবে
  /// (কারণসহ)। না দিলে সুইচ বন্ধই থাকবে।
  Future<void> _toggleSmsDetect(bool v) async {
    if (v) {
      final ok = await SmsService.requestPermission();
      if (!ok) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(Lang.t('sms_perm_needed'))));
        }
        return;
      }
      final p = await SharedPreferences.getInstance();
      await p.setBool('sms_detect_enabled', true);
      if (mounted) setState(() => _smsDetectEnabled = true);
      // চালু হলেই এখনকার SMS একবার চেক করো।
      if (mounted) {
        await SmsPayments.maybeShow(context, widget.api, widget.me);
      }
    } else {
      final p = await SharedPreferences.getInstance();
      await p.setBool('sms_detect_enabled', false);
      if (mounted) setState(() => _smsDetectEnabled = false);
    }
  }

  /// অটো রিমাইন্ডার চালু/বন্ধ — চালু করলেই SMS পাঠানোর পারমিশন চাইবে।
  Future<void> _toggleAutoRemind(bool v) async {
    if (v && !widget.me.isShopkeeper) return;
    if (v) {
      final ok = await SmsService.requestPermission();
      if (!ok) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(Lang.t('sms_perm_needed'))));
        }
        return;
      }
    }
    final p = await SharedPreferences.getInstance();
    await p.setBool('auto_remind_enabled', v);
    if (mounted) setState(() => _autoRemindEnabled = v);
  }

  Future<void> _pickRemindTime() async {
    final parts = _remindTime.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
          hour: int.tryParse(parts[0]) ?? 9,
          minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0),
    );
    if (picked == null) return;
    final p = await SharedPreferences.getInstance();
    final v =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    await p.setString('auto_remind_time', v);
    setState(() => _remindTime = v);
  }

  Future<void> _toggleRemindDay(int day) async {
    final days = Set<int>.from(_remindDays);
    if (days.contains(day)) {
      if (days.length == 1) {
        // অন্তত একটা দিন থাকতে হবে — শেষ দিনটা বাদ দেওয়া যায় না।
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(Lang.t('remind_day_min'))));
        return;
      }
      days.remove(day);
    } else {
      days.add(day);
    }
    final p = await SharedPreferences.getInstance();
    await p.setStringList(
        'auto_remind_days', days.map((d) => '$d').toList());
    setState(() => _remindDays = days);
  }

  /// "আপডেট চেক করুন" — সাথে সাথে চেক করে ফল জানায়।
  /// নতুন থাকলে হোমে গেলে আপডেট স্ক্রিন দেখাবে।
  Future<void> _checkUpdate() async {
    setState(() => _checkingUpdate = true);
    final res = await UpdateService.instance.checkNow();
    if (!mounted) return;
    setState(() => _checkingUpdate = false);
    final msg = !res.checked
        ? Lang.t('update_check_failed')
        : res.update != null
            ? Lang.t('update_found').replaceAll('{version}', res.update!['version']!)
            : Lang.t('update_latest');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pickTime() async {
    final parts = _backupTime.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
    );
    if (picked == null) return;
    final p = await SharedPreferences.getInstance();
    final v = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    await p.setString('backup_time', v);
    await BackupScheduler.scheduleDaily(enabled: _autoBackup);
    setState(() => _backupTime = v);
  }

  Future<Map<String, dynamic>> _buildBackupJson() async {
    final customers = await LocalDb.customersFor(widget.me);
    final entries = await LocalDb.ledgerFor(widget.me);
    final users = widget.me.isOwner
        ? await LocalDb.allUsers()
        : [widget.me, ...customers];
    return _drive.buildBackupJson(
        me: widget.me, visibleCustomers: customers, entries: entries, visibleUsers: users);
  }

  Future<void> _backupNow() async {
    setState(() { _busy = true; _driveMsg = ''; });
    try {
      final json = await _buildBackupJson();
      final msg = await _drive.uploadBackup(json);
      setState(() => _driveMsg = msg);
    } catch (e) {
      setState(() => _driveMsg = Lang.t('backup_failed').replaceAll('{error}', '$e'));
    } finally {
      await _loadPrefs();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connectDrive() async {
    setState(() { _busy = true; _driveMsg = ''; });
    try {
      // Client ID সার্ভার থেকে নীরবে নেওয়া হয় — পর্দায় কখনো দেখানো
      // হয় না, টাইপও করতে হয় না। না থাকলে মালিকের সেটআপ লাগবে।
      final serverId = await widget.api.serverGoogleClientId();
      if (serverId == null) {
        setState(() => _driveMsg = Lang.t('google_not_setup'));
        return;
      }
      final p = await SharedPreferences.getInstance();
      await p.setString('google_client_id', serverId);
      final email = await _drive.connect();
      setState(() => _driveMsg = Lang.t('drive_connected_msg').replaceAll('{email}', email));
      // গুগল কানেক্ট হলো — সার্ভারে জানাও (প্যানেলে দেখাতে)।
      await widget.api.reportGoogleStatus(connected: true, email: email);
      // কিউয়ে থাকা ব্যাকআপ থাকলে এখনই আপলোড করো
      if (await _drive.isQueued()) await _backupNow();
    } catch (e) {
      setState(() => _driveMsg =
          Lang.t('drive_connect_failed').replaceAll('{error}', '$e'));
    } finally {
      await _loadPrefs();
      if (mounted) setState(() => _busy = false);
    }
  }

  /// রিস্টোর — নিজের দেখার অধিকারের বাইরের ডাটা ফিল্টার করে বাদ দেওয়া হয়।
  Future<void> _restoreFromDrive() async {
    setState(() => _busy = true);
    try {
      final files = await _drive.listBackups();
      if (files.isEmpty) {
        setState(() => _driveMsg = Lang.t('no_backups_found'));
        return;
      }
      if (!mounted) return;
      final picked = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (c) => SimpleDialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          title: Text(Lang.t('which_backup_restore')),
          children: files.map((f) => SimpleDialogOption(
                onPressed: () => Navigator.pop(c, f),
                child: Text('${f['name']}  (${f['createdTime'] ?? ''})'),
              )).toList(),
        ),
      );
      if (picked == null) return;
      final data = await _drive.downloadBackup(picked['id'] as String);
      await _applyRestore(data);
      setState(() => _driveMsg = Lang.t('restore_done'));
    } catch (e) {
      setState(() => _driveMsg = Lang.t('restore_failed').replaceAll('{error}', '$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _applyRestore(Map<String, dynamic> data) async {
    final me = widget.me;
    final entries = (data['entries'] as List? ?? [])
        .map((e) => LedgerEntry.fromJson(e as Map<String, dynamic>))
        .where((e) => me.isOwner || me.isShopkeeper
            ? true
            : e.customerId == me.id)
        .toList();
    // দোকানদারের ক্ষেত্রে শুধু নিজের দোকানের কাস্টমারের এন্ট্রি রাখো
    List<LedgerEntry> safe = entries;
    if (me.isShopkeeper) {
      final mine = (await LocalDb.customersFor(me)).map((c) => c.id).toSet();
      safe = entries.where((e) => mine.contains(e.customerId)).toList();
    }
    await LocalDb.replaceLedger(safe);
    try {
      await widget.api.importToServer({
        'entries': safe.map((e) => e.toJson()).toList(),
        'customers': (data['customers'] as List? ?? []),
      });
    } catch (_) {/* অফলাইনে সার্ভার ইমপোর্ট পরে সিঙ্কে যাবে */}
    await SyncService(widget.api).sync(me);
  }

  Future<void> _exportJsonFile() async {
    final json = await _buildBackupJson();
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/hisabghor-backup-${DateTime.now().toIso8601String().substring(0, 10)}.json');
    await file.writeAsString(jsonEncode(json));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Lang.t('file_saved').replaceAll('{path}', file.path))));
    }
  }

  Future<void> _importJsonFile() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
    if (res == null || res.files.single.path == null) return;
    final data = jsonDecode(await File(res.files.single.path!).readAsString()) as Map<String, dynamic>;
    await _applyRestore(data);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Lang.t('json_restore_done'))));
  }

  @override
  Widget build(BuildContext context) {
    final scopeText = widget.me.isOwner
        ? Lang.t('scope_owner')
        : widget.me.isShopkeeper
            ? Lang.t('scope_shopkeeper')
            : Lang.t('scope_customer');
    // অটো রিমাইন্ডারের দিনের চিপ — শনি থেকে শুক্র (বাংলাদেশের সপ্তাহ)।
    const dayOrder = [6, 7, 1, 2, 3, 4, 5];
    const dayKeys = {
      6: 'weekday_sat',
      7: 'weekday_sun',
      1: 'weekday_mon',
      2: 'weekday_tue',
      3: 'weekday_wed',
      4: 'weekday_thu',
      5: 'weekday_fri',
    };
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('settings_backup'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      // বড় ডিসপ্লেতে মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
      body: ResponsiveBody(
        child: ListView(padding: const EdgeInsets.all(16), children: [
        // ১. ভাষা / Language
        _sectionTitle(Lang.t('language_section')),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'bn', label: Text('বাংলা')),
            ButtonSegment(value: 'en', label: Text('English')),
          ],
          selected: {Lang.code.value},
          onSelectionChanged: (s) async {
            final p = await SharedPreferences.getInstance();
            await p.setString('app_language', s.first);
            Lang.code.value = s.first;
            setState(() {});
          },
        ),
        // ২. দেখতে কেমন (ডার্ক মোড)
        const Divider(height: 32),
        _sectionTitle(Lang.t('appearance')),
        SwitchListTile(
          title: Text(Lang.t('dark_mode')),
          subtitle: Text(Lang.t('dark_mode_sub')),
          value: widget.darkMode,
          onChanged: (v) async {
            widget.onDarkModeChanged(v);
            setState(() {});
          },
        ),
        // ফিঙ্গারপ্রিন্ট / ফেস আনলক — ডিভাইসে বায়োমেট্রিক
        // থাকলেই দেখায়; না থাকলে সুইচই নেই, অ্যাপ আটকায় না।
        if (_biometricAvailable)
          SwitchListTile(
            secondary: const Icon(Icons.fingerprint, size: 28),
            title: Text(Lang.t('biometric_title')),
            subtitle: Text(Lang.t('biometric_sub')),
            value: _biometricEnabled,
            onChanged: _toggleBiometric,
          ),
        // গোপনীয়তা পর্দা — অন্য অ্যাপে গেলে হিসাবের স্ক্রিন
        // ঢাকা থাকে (ডিফল্ট চালু)।
        ValueListenableBuilder<bool>(
          valueListenable: PrivacyScreen.enabledNotifier,
          builder: (context, enabled, _) => SwitchListTile(
            secondary: const Icon(Icons.visibility_off, size: 28),
            title: Text(Lang.t('privacy_screen')),
            subtitle: Text(Lang.t('privacy_screen_sub')),
            value: enabled,
            onChanged: (v) => PrivacyScreen.setEnabled(v),
          ),
        ),
        // ৩. অ্যাকাউন্ট (প্রোফাইল + পিন বদলানো)
        const Divider(height: 32),
        _sectionTitle(Lang.t('profile_section')),
        // প্রোফাইল ছবি — নিজের ছবি ক্যামেরা/গ্যালারি থেকে বদলানো যায়।
        Row(children: [
          UserAvatar(
              api: widget.api,
              user: widget.me.copyWithPhoto(_photoUrl),
              radius: 40,
              fontSize: 30),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              OutlinedButton.icon(
                onPressed: _photoBusy ? null : _changePhoto,
                icon: const Icon(Icons.photo_camera, size: 22),
                label: Text(Lang.t('change_photo'), style: const TextStyle(fontSize: 16)),
              ),
              if (_photoUrl != null) ...[
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: _photoBusy ? null : _removePhoto,
                  icon: const Icon(Icons.delete_outline, size: 22),
                  label: Text(Lang.t('remove_photo'), style: const TextStyle(fontSize: 15)),
                ),
              ],
            ]),
          ),
          if (_photoBusy)
            const SizedBox(
                height: 24, width: 24, child: CircularProgressIndicator()),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: _nameCtrl,
          decoration: InputDecoration(labelText: Lang.t('your_name'), border: const OutlineInputBorder()),
        ),
        if (widget.me.isShopkeeper) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _shopNameCtrl,
            decoration: InputDecoration(labelText: Lang.t('shop_name'), border: const OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _shopAddressCtrl,
            decoration: InputDecoration(labelText: Lang.t('shop_address'), border: const OutlineInputBorder()),
          ),
        ],
        if (widget.me.isCustomer) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _addressCtrl,
            decoration: InputDecoration(labelText: Lang.t('address_label'), border: const OutlineInputBorder()),
          ),
        ],
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _profileBusy ? null : _saveProfile,
          child: Text(Lang.t('save'), style: const TextStyle(fontSize: 16)),
        ),
        // ভেরিফাইড ব্যাজ — চলতি দোকানের; টানা ৬ মাস ব্যবহারে মেলে।
        // এক দোকানের ব্যাজ অন্য দোকানে ছড়ায় না।
        if (widget.me.isShopkeeper) ...[
          const SizedBox(height: 16),
          if (_currentShop?.isVerified ?? widget.me.isVerified) ...[
            Row(children: [
              const Icon(Icons.verified, color: Color(0xFF1D7BF5), size: 24),
              const SizedBox(width: 8),
              Text(Lang.t('verified_shop'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1D7BF5))),
            ]),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => CertificateScreen(me: widget.me, shop: _currentShop)),
                ),
                icon: const Icon(Icons.workspace_premium, size: 22),
                label: Text(Lang.t('certificate_title'), style: const TextStyle(fontSize: 16)),
              ),
            ),
          ] else
            Row(children: [
              const Icon(Icons.verified_outlined, color: Colors.grey, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  (_currentShop?.monthsToVerified ?? widget.me.monthsToVerified) > 0
                      ? Lang.t('verified_in_months').replaceAll('{n}', bn('${_currentShop?.monthsToVerified ?? widget.me.monthsToVerified}'))
                      : Lang.t('verified_keep_active'),
                  style: const TextStyle(fontSize: 15, color: Colors.grey),
                ),
              ),
            ]),
        ],
        const SizedBox(height: 16),
        Text(Lang.t('change_pin_title'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        const SizedBox(height: 8),
        TextField(
          controller: _oldPinCtrl,
          keyboardType: TextInputType.number,
          maxLength: 4,
          obscureText: true,
          decoration: InputDecoration(labelText: Lang.t('old_pin'), border: const OutlineInputBorder(), counterText: ''),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _newPinCtrl,
          keyboardType: TextInputType.number,
          maxLength: 4,
          obscureText: true,
          decoration: InputDecoration(labelText: Lang.t('new_pin'), border: const OutlineInputBorder(), counterText: ''),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _newPin2Ctrl,
          keyboardType: TextInputType.number,
          maxLength: 4,
          obscureText: true,
          decoration: InputDecoration(labelText: Lang.t('new_pin_again'), border: const OutlineInputBorder(), counterText: ''),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _pinBusy ? null : _changePin,
          child: Text(Lang.t('change_pin_title'), style: const TextStyle(fontSize: 16)),
        ),
        // আমার দোকানসমূহ + কর্মচারী (শুধু দোকানদার) — প্রতিটা
        // দোকানের হিসাব, কোড, ব্যাজ সম্পূর্ণ আলাদা।
        if (widget.me.isShopkeeper) ...[
          const Divider(height: 32),
          _sectionTitle(Lang.t('shops_section')),
          for (final shop in _shops)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(
                  shop.isVerified ? Icons.verified : Icons.store,
                  color: shop.isVerified
                      ? const Color(0xFF1D7BF5)
                      : null,
                  size: 28,
                ),
                title: Text(shop.name,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '${shop.code}'
                  '${shop.customers == null ? '' : ' • ${Lang.t('shop_customers_count').replaceAll('{count}', bn('${shop.customers}'))}'}'
                  '${shop.id == widget.api.currentShopId ? ' • ${Lang.t('current_shop')}' : ''}',
                  style: const TextStyle(fontSize: 14),
                ),
                trailing: shop.id == widget.api.currentShopId
                    ? const Icon(Icons.check_circle, color: Colors.green)
                    : const Icon(Icons.chevron_right),
                onTap: () async {
                  await widget.api.setCurrentShop(shop.id);
                  await _loadShops();
                },
              ),
            ),
          OutlinedButton.icon(
            onPressed: _addShop,
            icon: const Icon(Icons.add_business),
            label: Text(Lang.t('add_shop'),
                style: const TextStyle(fontSize: 16)),
          ),
          const SizedBox(height: 16),
          _sectionTitle(Lang.t('employees_section')),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.badge, size: 28),
              title: Text(Lang.t('employees_section'),
                  style: const TextStyle(fontSize: 17)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        EmployeesScreen(api: widget.api, me: widget.me)),
              ),
            ),
          ),
        ],
        // ৪. গুগল ব্যাকআপ (কানেক্ট, এখনই ব্যাকআপ, অটো-ব্যাকআপ সময়)
        // কর্মচারীর জন্য ব্যাকআপ নেই।
        if (!widget.me.isEmployee) ...[
        const Divider(height: 32),
        _sectionTitle(Lang.t('backup_ownership_title')),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(12)),
          child: Text(
            Lang.t('backup_ownership_body').replaceAll('{scope}', scopeText),
            style: const TextStyle(fontSize: 15),
          ),
        ),
        const SizedBox(height: 16),
        Text(Lang.t('drive_backup'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        ListTile(
          title: Text(_driveEmail == null
              ? Lang.t('drive_not_connected')
              : Lang.t('drive_connected').replaceAll('{email}', _driveEmail!)),
          subtitle: Text(_lastBackup == null
              ? Lang.t('last_backup_none')
              : Lang.t('last_backup').replaceAll('{info}', '$_lastBackup${_queued ? '  • ${Lang.t('backup_queued')}' : ''}')),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: FilledButton(
              onPressed: _busy ? null : _connectDrive,
              child: Text(_driveEmail == null ? Lang.t('connect_gmail') : Lang.t('change_gmail')),
            ),
          ),
          const SizedBox(width: 8),
          if (_driveEmail != null)
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      await _drive.disconnect();
                      // ডিসকানেক্ট হলো — সার্ভারে জানাও (প্যানেলে দেখাতে)।
                      await widget.api.reportGoogleStatus(connected: false);
                      await _loadPrefs();
                    },
              child: Text(Lang.t('disconnect')),
            ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: _busy ? null : _backupNow, child: Text(Lang.t('backup_now')))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(onPressed: _busy ? null : _restoreFromDrive, child: Text(Lang.t('restore_drive')))),
        ]),
        if (_driveMsg.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_driveMsg, style: const TextStyle(fontSize: 15, color: Colors.red)),
          ),
        const SizedBox(height: 12),
        ExpansionTile(
          title: Text(Lang.t('drive_setup_title')),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                Lang.t('drive_setup_body'),
                style: const TextStyle(fontSize: 15),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(Lang.t('daily_backup'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        SwitchListTile(
          title: Text(Lang.t('auto_backup_daily')),
          subtitle: Text(Lang.t('auto_backup_sub').replaceAll('{time}', bn(_backupTime))),
          value: _autoBackup,
          onChanged: (v) async {
            final p = await SharedPreferences.getInstance();
            await p.setBool('auto_backup', v);
            await BackupScheduler.scheduleDaily(enabled: v);
            setState(() => _autoBackup = v);
          },
        ),
        ListTile(
          title: Text(Lang.t('change_backup_time')),
          subtitle: Text(Lang.t('current_time').replaceAll('{time}', bn(_backupTime))),
          trailing: const Icon(Icons.access_time),
          onTap: _pickTime,
        ),
        ],
        // ৫. নোটিফিকেশন (দোকানদার + কাস্টমার; কর্মচারী নয়)
        if (widget.me.isShopkeeper || widget.me.isCustomer) ...[
          const Divider(height: 32),
          _sectionTitle(Lang.t('notifications')),
          SwitchListTile(
            title: Text(Lang.t('notify_new_entries')),
            subtitle: Text(Lang.t('notify_new_entries_sub')),
            value: _notifyEnabled,
            onChanged: (v) async {
              final p = await SharedPreferences.getInstance();
              await p.setBool('notify_enabled', v);
              if (v) {
                await NotifyService.requestPermission();
                await BackupScheduler.scheduleNotify(enabled: true);
              } else {
                await BackupScheduler.scheduleNotify(enabled: false);
              }
              setState(() => _notifyEnabled = v);
            },
          ),
        ],
        // ৬. স্বয়ংক্রিয় সুবিধা (SMS পড়ে জমা ধরা + অটো রিমাইন্ডার)
        // কর্মচারীর জন্য নয়। iOS-এ SMS পড়া/পাঠানো যায় না —
        // সেখানে এই সেকশনই দেখানো হয় না।
        if (!widget.me.isEmployee && SmsService.supported) ...[
        const Divider(height: 32),
        _sectionTitle(Lang.t('auto_features_section')),
        SwitchListTile(
          title: Text(Lang.t('sms_detect_title')),
          subtitle: Text(Lang.t('sms_detect_sub')),
          value: _smsDetectEnabled,
          onChanged: _toggleSmsDetect,
        ),
        if (widget.me.isShopkeeper) ...[
          SwitchListTile(
            title: Text(Lang.t('auto_remind_title')),
            subtitle: Text(Lang.t('auto_remind_sub')),
            value: _autoRemindEnabled,
            onChanged: _toggleAutoRemind,
          ),
          if (_autoRemindEnabled) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(Lang.t('auto_remind_days_label'),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: dayOrder
                    .map((d) => ChoiceChip(
                          label: Text(Lang.t(dayKeys[d]!)),
                          selected: _remindDays.contains(d),
                          onSelected: (_) => _toggleRemindDay(d),
                        ))
                    .toList(),
              ),
            ),
            ListTile(
              title: Text(Lang.t('auto_remind_time_label')),
              subtitle: Text(bn(_remindTime)),
              trailing: const Icon(Icons.access_time),
              onTap: _pickRemindTime,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(Lang.t('auto_remind_sms_only'),
                  style: const TextStyle(fontSize: 13, color: Colors.grey)),
            ),
          ],
        ],
        ],
        // ৭. আপডেট
        const Divider(height: 32),
        _sectionTitle(Lang.t('update_section')),
        Text(
          _appVersion.isEmpty
              ? Lang.t('current_version').replaceAll('{version}', '—')
              : Lang.t('current_version').replaceAll('{version}', 'v$_appVersion'),
          style: const TextStyle(fontSize: 15),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _checkingUpdate ? null : _checkUpdate,
          child: _checkingUpdate
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white))
              : Text(Lang.t('check_update'), style: const TextStyle(fontSize: 16)),
        ),
        // সাহায্য গাইড — ভিডিও + ধাপে ধাপে লেখা।
        ListTile(
          leading: const Icon(Icons.help_outline),
          title: Text(Lang.t('help_guide')),
          subtitle: Text(Lang.t('help_sub')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const HelpScreen()),
          ),
        ),
        // পারমিশন — ফোনের সেটিংস থেকে অ্যাপের অনুমতি বদলান।
        ListTile(
          leading: const Icon(Icons.admin_panel_settings),
          title: Text(Lang.t('permissions_title')),
          subtitle: Text(Lang.t('permissions_sub')),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => AppPermissions.openAppSettings(),
        ),
        // JSON এক্সপোর্ট/ইমপোর্ট — কর্মচারীর জন্য নয়।
        if (!widget.me.isEmployee) ...[
          const Divider(height: 32),
          _sectionTitle(Lang.t('json_export_import')),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _exportJsonFile, child: Text(Lang.t('export_json')))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: _importJsonFile, child: Text(Lang.t('import_json')))),
          ]),
        ],
        const SizedBox(height: 16),
        Text(
          Lang.t('settings_footer_note'),
          style: const TextStyle(fontSize: 13, color: Colors.grey)),
        // ৯. একদম নিচে — ডেভেলপার ক্রেডিট (শুধু এখানেই দেখা যাবে)।
        const SizedBox(height: 28),
        Center(
          child: Text(Lang.t('developer_credit'),
              style: const TextStyle(fontSize: 13, color: Colors.grey)),
        ),
        const SizedBox(height: 8),
        ]),
      ),
    );
  }

  /// সেকশনের শিরোনাম — এক রকম দেখতে।
  static Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
      );
}
