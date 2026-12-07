import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'api.dart';
import 'backup_scheduler.dart';
import 'expense_screen.dart';
import 'models.dart';
import 'report_screen.dart';
import 'screens.dart';
import 'settings_screen.dart';
import 'update_check.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // দৈনিক রাত ১২টার অটো-ব্যাকআপ (WorkManager) — শুধু Android/iOS-এ;
  // ডেস্কটপে WorkManager নেই, সেখানে Settings থেকে হাতে ব্যাকআপ।
  if (Platform.isAndroid || Platform.isIOS) {
    try {
      await Workmanager().initialize(backupCallbackDispatcher);
      await BackupScheduler.scheduleDaily(enabled: true);
      // নতুন এন্ট্রির নোটিফিকেশন চেক (প্রতি ১৫ মিনিট)।
      await BackupScheduler.scheduleNotify(enabled: true);
    } catch (_) {}
  }
  runApp(const HisabGhorApp());
}

class HisabGhorApp extends StatefulWidget {
  const HisabGhorApp({super.key});
  @override
  State<HisabGhorApp> createState() => _HisabGhorAppState();
}

class _HisabGhorAppState extends State<HisabGhorApp> {
  final ApiClient api = ApiClient();
  AppUser? me;
  bool _loading = true;
  String _syncMsg = '';
  // ডার্ক মোড — Settings থেকে বদলানো যায়, SharedPreferences-এ থাকে।
  bool _dark = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await api.load();
    final p = await SharedPreferences.getInstance();
    _dark = p.getBool('dark_mode') ?? false;
    setState(() => _loading = false);
  }

  Future<void> _setDark(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('dark_mode', v);
    setState(() => _dark = v);
  }

  Future<void> _onLoggedIn(AppUser user) async {
    setState(() => me = user);
    final msg = await SyncService(api).sync(user);
    if (mounted) setState(() => _syncMsg = msg);
  }

  Future<void> _logout() async {
    await api.clearSession();
    setState(() {
      me = null;
      _syncMsg = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'হিসাব ঘর',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF7F3EA),
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF12211D),
          secondary: Color(0xFFC9A227),
          tertiary: Color(0xFF0F766E),
          surface: Color(0xFFFFFDF7),
          onPrimary: Color(0xFFF7F3EA),
          onSurface: Color(0xFF12211D),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF12211D),
          foregroundColor: Color(0xFFF7F3EA),
          centerTitle: false,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF12211D),
            foregroundColor: const Color(0xFFF7F3EA),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          ),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFFFFFDF7),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          elevation: 2,
        ),
      ),
      // ডার্ক মোড — একই প্যালেটের গাঢ় সংস্করণ (Settings থেকে চালু করা যায়)।
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F1B17),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFC9A227),
          secondary: Color(0xFFC9A227),
          tertiary: Color(0xFF2DD4BF),
          surface: Color(0xFF1B2A25),
          onPrimary: Color(0xFF12211D),
          onSurface: Color(0xFFF7F3EA),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0B1512),
          foregroundColor: Color(0xFFF7F3EA),
          centerTitle: false,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFC9A227),
            foregroundColor: const Color(0xFF12211D),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          ),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF1B2A25),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          elevation: 2,
        ),
      ),
      themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
      home: _loading
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : me == null
              ? LoginScreen(api: api, onLoggedIn: _onLoggedIn)
              : HomeScreen(api: api, me: me!, syncMsg: _syncMsg, onLogout: _logout, onSynced: (m) => setState(() => _syncMsg = m), darkMode: _dark, onDarkModeChanged: _setDark),
    );
  }
}

/// মালিক অ্যাপে লগইন করলে এই নোটিশ দেখবে — প্যানেল
/// শুধু ওয়েবসাইটে। অ্যাপে কোনো ইউজার ম্যানেজমেন্ট বা সবার ডাটা নেই।
class OwnerWebNotice extends StatelessWidget {
  final AppUser me;
  final VoidCallback onLogout;
  const OwnerWebNotice({super.key, required this.me, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.store, size: 64, color: Color(0xFFC9A227)),
          const SizedBox(height: 16),
          const Text('প্যানেল অ্যাপে নেই',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text('${me.name} — আপনি মালিক। সবার ডাটা দেখতে, এডিট/ডিলিট করতে ও পিন রিসেট করতে ওয়েবসাইটের প্যানেল ব্যবহার করুন।',
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF12211D),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text('hisabghor.swaptechbd.com',
                style: TextStyle(color: Color(0xFFC9A227), fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 16),
          const Text('অ্যাপটি শুধু কাস্টমার ও দোকানদারের জন্য।',
              style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: onLogout,
            icon: const Icon(Icons.logout),
            label: const Text('লগআউট করুন'),
          ),
        ]),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  final String syncMsg;
  final VoidCallback onLogout;
  final ValueChanged<String> onSynced;
  final bool darkMode;
  final ValueChanged<bool> onDarkModeChanged;
  const HomeScreen({super.key, required this.api, required this.me, required this.syncMsg, required this.onLogout, required this.onSynced, required this.darkMode, required this.onDarkModeChanged});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, String>? _forceUpdate;

  @override
  void initState() {
    super.initState();
    // হোম খুললেই একবার নতুন সংস্করণ আছে কি না দেখো (ফোর্স অটো-আপডেট)।
    // নতুন থাকলে আপডেট স্ক্রিন দেখায় — আপডেট না করলে অ্যাপ চলবে না।
    UpdateChecker.check().then((upd) {
      if (mounted && upd != null) setState(() => _forceUpdate = upd);
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final api = widget.api;
    final syncMsg = widget.syncMsg;
    final onLogout = widget.onLogout;
    final onSynced = widget.onSynced;
    // প্যানেল অ্যাপে নেই — ওয়েবসাইটে (hisabghor.swaptechbd.com)।
    final body = _forceUpdate != null
        ? ForceUpdateScreen(
            version: _forceUpdate!['version']!, url: _forceUpdate!['url']!)
        : me.isOwner
            ? OwnerWebNotice(me: me, onLogout: onLogout)
            : me.isShopkeeper
                ? ShopkeeperHome(api: api, me: me)
                : CustomerHome(api: api, me: me);
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('হিসাব ঘর'),
          Text('${me.name} • ${me.roleBn}', style: const TextStyle(fontSize: 12)),
        ]),
        // মালিকের জন্য সিঙ্ক/সেটিংস নেই — তার কাজ শুধু ওয়েবসাইটে।
        actions: [
          if (!me.isOwner)
            IconButton(
              iconSize: 30,
              icon: const Icon(Icons.bar_chart),
              tooltip: 'মাসিক রিপোর্ট',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ReportScreen(api: api, me: me)),
              ),
            ),
          if (me.isShopkeeper)
            IconButton(
              iconSize: 30,
              icon: const Icon(Icons.receipt_long),
              tooltip: 'খরচের খাতা',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ExpenseScreen(api: api, me: me)),
              ),
            ),
          if (!me.isOwner)
            IconButton(
              iconSize: 30,
              icon: const Icon(Icons.sync),
              tooltip: 'সার্ভার থেকে সিঙ্ক',
              onPressed: () async {
                final m = await SyncService(api).sync(me);
                onSynced(m);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
                }
              },
            ),
          if (!me.isOwner)
            IconButton(
              iconSize: 30,
              icon: const Icon(Icons.settings),
              tooltip: 'সেটিংস ও ব্যাকআপ',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SettingsScreen(api: api, me: me, darkMode: widget.darkMode, onDarkModeChanged: widget.onDarkModeChanged)),
              ),
            ),
          IconButton(iconSize: 30, icon: const Icon(Icons.logout), tooltip: 'লগআউট', onPressed: onLogout),
        ],
      ),
      body: Column(children: [
        if (syncMsg.isNotEmpty)
          Container(
            width: double.infinity,
            color: Colors.amber.shade100,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(syncMsg, style: const TextStyle(fontSize: 12)),
          ),
        Expanded(child: body),
      ]),
    );
  }
}
