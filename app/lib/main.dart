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

class HomeScreen extends StatelessWidget {
  final ApiClient api;
  final AppUser me;
  final String syncMsg;
  final VoidCallback onLogout;
  final ValueChanged<String> onSynced;
  const HomeScreen({super.key, required this.api, required this.me, required this.syncMsg, required this.onLogout, required this.onSynced});

  @override
  Widget build(BuildContext context) {
    final body = me.isAdmin
        ? AdminHome(api: api, me: me)
        : me.isShopkeeper
            ? ShopkeeperHome(api: api, me: me)
            : CustomerHome(api: api, me: me);
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('হিসাব ঘর'),
          Text('${me.name} • ${me.roleBn}', style: const TextStyle(fontSize: 12)),
        ]),
        actions: [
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
