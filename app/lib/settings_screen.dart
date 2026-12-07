import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'backup_scheduler.dart';
import 'drive_backup.dart';
import 'local_db.dart';
import 'models.dart';
import 'notify_service.dart';
import 'utils.dart';

/// সেটিংস: সার্ভার URL, অটো-ব্যাকআপ (রাত ১২টা), Google Drive ব্যাকআপ,
/// এক্সপোর্ট/ইমপোর্ট। ব্যাকআপের মালিকানা এখানে বাংলায় পরিষ্কার করে লেখা।
class SettingsScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  final bool darkMode;
  final ValueChanged<bool> onDarkModeChanged;
  const SettingsScreen({super.key, required this.api, required this.me, required this.darkMode, required this.onDarkModeChanged});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _serverCtrl = TextEditingController();
  final _clientIdCtrl = TextEditingController();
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

  @override
  void initState() {
    super.initState();
    _serverCtrl.text = widget.api.baseUrl;
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final p = await SharedPreferences.getInstance();
    _clientIdCtrl.text = p.getString('google_client_id') ?? '';
    _driveEmail = await _drive.connectedEmail();
    _lastBackup = await _drive.lastBackupInfo();
    _queued = await _drive.isQueued();
    if (mounted) {
      setState(() {
        _backupTime = p.getString('backup_time') ?? '00:00';
        _autoBackup = p.getBool('auto_backup') ?? true;
        _notifyEnabled = p.getBool('notify_enabled') ?? true;
      });
    }
  }

  /// OAuth Client ID একবার বসালেই কানেক্ট বোতামে সরাসরি জিমেইল
  /// অ্যাকাউন্ট বাছাইয়ের তালিকা আসে — আলাদা সেটআপ লাগে না।
  Future<void> _saveClientId() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('google_client_id', _clientIdCtrl.text.trim());
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Client ID সংরক্ষিত হয়েছে — এখন জিমেইল বেছে কানেক্ট করুন')));
    }
  }

  Future<void> _saveServerUrl() async {
    await widget.api.setServerUrl(_serverCtrl.text.trim());
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('সার্ভার URL সংরক্ষিত হয়েছে')));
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
      setState(() => _driveMsg = 'ব্যাকআপ হয়নি: $e');
    } finally {
      await _loadPrefs();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connectDrive() async {
    setState(() { _busy = true; _driveMsg = ''; });
    try {
      // সার্ভারে মালিকের দেওয়া Client ID থাকলে সেটাই নাও — তাহলে
      // ফোনের জিমেইল তালিকা সরাসরি আসে, আলাদা কিছু লাগে না।
      final serverId = await widget.api.serverGoogleClientId();
      if (serverId != null) {
        final p = await SharedPreferences.getInstance();
        await p.setString('google_client_id', serverId);
        _clientIdCtrl.text = serverId;
      }
      final email = await _drive.connect();
      setState(() => _driveMsg = 'কানেক্ট হয়েছে: $email — ব্যাকআপ শুধু এই অ্যাকাউন্টের Drive-এ যাবে');
      // কিউয়ে থাকা ব্যাকআপ থাকলে এখনই আপলোড করো
      if (await _drive.isQueued()) await _backupNow();
    } catch (e) {
      setState(() => _driveMsg =
          'গুগল কানেক্ট হয়নি: $e\n\nমালিক প্যানেলে (ওয়েবসাইটে) Google OAuth Client ID দেওয়া আছে কি না দেখুন। না থাকলে উপরে Client ID দিন (একবার), তারপর আবার কানেক্ট করুন — তখন ফোনের জিমেইল তালিকা সরাসরি আসবে। সার্ভার সিঙ্ক ও লোকাল হিসাব এতে বন্ধ হবে না।');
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
        setState(() => _driveMsg = 'আপনার Drive-এ কোনো ব্যাকআপ পাওয়া যায়নি');
        return;
      }
      if (!mounted) return;
      final picked = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (c) => SimpleDialog(
          title: const Text('কোন ব্যাকআপ রিস্টোর করবেন?'),
          children: files.map((f) => SimpleDialogOption(
                onPressed: () => Navigator.pop(c, f),
                child: Text('${f['name']}  (${f['createdTime'] ?? ''})'),
              )).toList(),
        ),
      );
      if (picked == null) return;
      final data = await _drive.downloadBackup(picked['id'] as String);
      await _applyRestore(data);
      setState(() => _driveMsg = 'রিস্টোর সম্পন্ন — শুধু আপনার দেখার অধিকারের ডাটা ফেরানো হয়েছে');
    } catch (e) {
      setState(() => _driveMsg = 'রিস্টোর হয়নি: $e');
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ফাইল সংরক্ষিত: ${file.path}')));
    }
  }

  Future<void> _importJsonFile() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
    if (res == null || res.files.single.path == null) return;
    final data = jsonDecode(await File(res.files.single.path!).readAsString()) as Map<String, dynamic>;
    await _applyRestore(data);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('JSON থেকে রিস্টোর সম্পন্ন')));
  }

  @override
  Widget build(BuildContext context) {
    final scopeText = widget.me.isOwner
        ? 'আপনি মালিক — আপনার ব্যাকআপে সব ডাটা থাকবে।'
        : widget.me.isShopkeeper
            ? 'আপনি দোকানদার — আপনার ব্যাকআপে শুধু আপনার দোকানের কাস্টমার ও তাদের হিসাব থাকবে।'
            : 'আপনি কাস্টমার — আপনার ব্যাকআপে শুধু আপনার নিজের হিসাব থাকবে।';
    return Scaffold(
      appBar: AppBar(title: const Text('সেটিংস ও ব্যাকআপ')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('সার্ভার', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        TextField(
          controller: _serverCtrl,
          decoration: const InputDecoration(labelText: 'সার্ভার URL', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        FilledButton(onPressed: _saveServerUrl, child: const Text('সার্ভার URL সংরক্ষণ করুন')),
        const Text(
          'সার্ভারই আসল ডাটা রাখে। ফোনের ডাটা শুধু অফলাইন ক্যাশ। '
          'সার্ভার এখনো না বসালে ডিফল্ট URL কাজ করবে না — তখন অ্যাপ অফলাইন মোডে চলবে। '
          'সার্ভার বসানোর ধাপ server/README.md-তে আছে।',
          style: TextStyle(fontSize: 12, color: Colors.grey)),
        const Divider(height: 32),
        const Text('দেখতে কেমন', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        SwitchListTile(
          title: const Text('ডার্ক মোড'),
          subtitle: const Text('রাতে চোখে আরাম — গাঢ় পর্দা'),
          value: widget.darkMode,
          onChanged: (v) async {
            widget.onDarkModeChanged(v);
            setState(() {});
          },
        ),
        if (widget.me.isShopkeeper) ...[
          const Divider(height: 32),
          const Text('নোটিফিকেশন', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          SwitchListTile(
            title: const Text('নতুন এন্ট্রির জানান'),
            subtitle: const Text('কাস্টমার নতুন বাকি/জমা দিলে ফোনে জানান আসবে (প্রতি ১৫ মিনিটে যাচাই হয়)'),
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
        const Divider(height: 32),
        const Text('ব্যাকআপের মালিকানা — ভালো করে পড়ুন', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(12)),
          child: Text(
            '• প্রত্যেকের ব্যাকআপ যায় শুধু তার নিজের Google Drive-এ — অন্য কারো Drive-এ নয়, মালিকের Drive-এও নয়।\n'
            '• $scopeText\n'
            '• মালিক সবার ডাটা দেখেন সার্ভারের প্যানেল থেকে — অন্যের Google Drive খুলে নয়। তিনি কখনো আপনার Drive ফাইল দেখতে পান না।\n'
            '• রিস্টোরের সময়ও একই নিয়ম: আপনি শুধু নিজের দেখার অধিকারের ডাটাই ফেরত পাবেন।\n'
            '• প্রতিদিন রাত ১২টায় (০০:০০, Asia/Dhaka) অটো-ব্যাকআপ আপনার নিজের কানেক্ট করা Drive-এ যায়।',
            style: const TextStyle(fontSize: 13),
          ),
        ),
        const Divider(height: 32),
        const Text('Google Drive ব্যাকআপ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ListTile(
          title: Text(_driveEmail == null ? 'গুগল অ্যাকাউন্ট কানেক্ট করা নেই' : 'কানেক্টেড: $_driveEmail'),
          subtitle: Text(_lastBackup == null
              ? 'শেষ ব্যাকআপ: এখনো হয়নি'
              : 'শেষ ব্যাকআপ: $_lastBackup${_queued ? '  • একটি ব্যাকআপ কিউয়ে আছে' : ''}'),
        ),
        TextField(
          controller: _clientIdCtrl,
          decoration: const InputDecoration(
            labelText: 'Google OAuth Client ID (সার্ভারে না থাকলে এখানে দিন)',
            hintText: 'xxxxx.apps.googleusercontent.com',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(onPressed: _saveClientId, child: const Text('Client ID সংরক্ষণ করুন')),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: FilledButton(
              onPressed: _busy ? null : _connectDrive,
              child: Text(_driveEmail == null ? 'জিমেইল বেছে কানেক্ট করুন' : 'অন্য জিমেইলে বদলান'),
            ),
          ),
          const SizedBox(width: 8),
          if (_driveEmail != null)
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () async { await _drive.disconnect(); await _loadPrefs(); },
              child: const Text('বিচ্ছিন্ন করুন'),
            ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: _busy ? null : _backupNow, child: const Text('এখনই ব্যাকআপ করুন'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(onPressed: _busy ? null : _restoreFromDrive, child: const Text('Drive থেকে রিস্টোর'))),
        ]),
        if (_driveMsg.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_driveMsg, style: const TextStyle(fontSize: 13, color: Colors.red)),
          ),
        const SizedBox(height: 12),
        const ExpansionTile(
          title: Text('Google সেটআপের ধাপ (OAuth Client ID না থাকলে)'),
          children: [
            Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                '১. Google Cloud Console (console.cloud.google.com) খুলে নতুন প্রজেক্ট বানান।\n'
                '২. APIs & Services → OAuth consent screen: External, অ্যাপের নাম "হিসাব ঘর" দিন।\n'
                '৩. Credentials → Create Credentials → OAuth client ID → Android।\n'
                '৪. Package name: com.swaptech.hisabghor, SHA-1: রিলিজ কীস্টোরের SHA-1 দিন।\n'
                '৫. Google Drive API চালু করুন।\n'
                '৬. google-services.json ডাউনলোড করে app/android/app/ ফোল্ডারে রাখুন, আবার APK বানান।\n'
                'এই সেটআপ না হওয়া পর্যন্ত Drive ব্যাকআপ কাজ করবে না, তবে সার্ভার সিঙ্ক ও লোকাল হিসাব ঠিকই চলবে।',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
        const Divider(height: 32),
        const Text('দৈনিক অটো-ব্যাকআপ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        SwitchListTile(
          title: const Text('প্রতিদিন অটো-ব্যাকআপ'),
          subtitle: Text('সময়: ${bn(_backupTime)} (Asia/Dhaka) — শুধু ইন্টারনেট থাকলে'),
          value: _autoBackup,
          onChanged: (v) async {
            final p = await SharedPreferences.getInstance();
            await p.setBool('auto_backup', v);
            await BackupScheduler.scheduleDaily(enabled: v);
            setState(() => _autoBackup = v);
          },
        ),
        ListTile(
          title: const Text('ব্যাকআপের সময় বদলান'),
          subtitle: Text('বর্তমান: ${bn(_backupTime)}'),
          trailing: const Icon(Icons.access_time),
          onTap: _pickTime,
        ),
        const Divider(height: 32),
        const Text('JSON এক্সপোর্ট / ইমপোর্ট', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: _exportJsonFile, child: const Text('JSON ফাইলে এক্সপোর্ট'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(onPressed: _importJsonFile, child: const Text('JSON থেকে ইমপোর্ট'))),
        ]),
        const SizedBox(height: 16),
        const Text(
          'নোট: ভবিষ্যতে ক্লাউড সিঙ্ক সার্ভারেই থাকবে (VPS/Supabase)। '
          'Google Drive শুধু প্রত্যেকের নিজের ব্যক্তিগত ব্যাকআপের জায়গা।',
          style: TextStyle(fontSize: 12, color: Colors.grey)),
      ]),
    );
  }
}
