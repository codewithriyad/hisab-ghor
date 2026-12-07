import 'package:flutter/material.dart';
import 'package:workmanager/workmanager.dart';
import 'api.dart';
import 'backup_scheduler.dart';
import 'local_db.dart';
import 'models.dart';
import 'screens.dart';
import 'settings_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalDb.seedDemo();
  // দৈনিক রাত ১২টার অটো-ব্যাকআপ (WorkManager)। ব্যর্থ হলেও অ্যাপ চলে।
  try {
    await Workmanager().initialize(backupCallbackDispatcher);
    await BackupScheduler.scheduleDaily(enabled: true);
  } catch (_) {}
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

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await api.load();
    setState(() => _loading = false);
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
      home: _loading
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : me == null
              ? LoginScreen(api: api, onLoggedIn: _onLoggedIn)
              : HomeScreen(api: api, me: me!, syncMsg: _syncMsg, onLogout: _logout, onSynced: (m) => setState(() => _syncMsg = m)),
    );
  }
}

/// সুপার অ্যাডমিন অ্যাপে লগইন করলে এই নোটিশ দেখবে — অ্যাডমিন প্যানেল
/// শুধু ওয়েবসাইটে। অ্যাপে কোনো ইউজার ম্যানেজমেন্ট বা সবার ডাটা নেই।
class AdminWebNotice extends StatelessWidget {
  final AppUser me;
  final VoidCallback onLogout;
  const AdminWebNotice({super.key, required this.me, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.admin_panel_settings, size: 64, color: Color(0xFFC9A227)),
          const SizedBox(height: 16),
          const Text('সুপার অ্যাডমিন প্যানেল অ্যাপে নেই',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text('${me.name} — আপনি সুপার অ্যাডমিন। সবার ডাটা দেখতে, এডিট/ডিলিট করতে ও পিন রিসেট করতে ওয়েবসাইটের অ্যাডমিন প্যানেল ব্যবহার করুন।',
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

class HomeScreen extends StatelessWidget {
  final ApiClient api;
  final AppUser me;
  final String syncMsg;
  final VoidCallback onLogout;
  final ValueChanged<String> onSynced;
  const HomeScreen({super.key, required this.api, required this.me, required this.syncMsg, required this.onLogout, required this.onSynced});

  @override
  Widget build(BuildContext context) {
    // সুপার অ্যাডমিন প্যানেল অ্যাপে নেই — ওয়েবসাইটে (hisabghor.swaptechbd.com)।
    final body = me.isAdmin
        ? AdminWebNotice(me: me, onLogout: onLogout)
        : me.isShopkeeper
            ? ShopkeeperHome(api: api, me: me)
            : CustomerHome(api: api, me: me);
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('হিসাব ঘর'),
          Text('${me.name} • ${me.roleBn}', style: const TextStyle(fontSize: 12)),
        ]),
        // অ্যাডমিনের জন্য সিঙ্ক/সেটিংস নেই — তার কাজ শুধু ওয়েবসাইটে।
        actions: [
          if (!me.isAdmin)
            IconButton(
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
          if (!me.isAdmin)
            IconButton(
              icon: const Icon(Icons.settings),
              tooltip: 'সেটিংস ও ব্যাকআপ',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SettingsScreen(api: api, me: me)),
              ),
            ),
          IconButton(icon: const Icon(Icons.logout), tooltip: 'লগআউট', onPressed: onLogout),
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
