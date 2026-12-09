import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'api.dart';
import 'backup_scheduler.dart';
import 'drive_backup.dart';
import 'entry_search.dart';
import 'expense_screen.dart';
import 'lang.dart';
import 'models.dart';
import 'permission_setup.dart';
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
      // অটো রিমাইন্ডারের দিন-চেক (প্রতিদিন) — সুইচ বন্ধ থাকলে ভিতরে চুপ থাকে।
      await BackupScheduler.scheduleAutoRemind();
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
  // শুরুর পারমিশন স্ক্রিন একবার দেখানো হয়েছে কি না।
  bool _permissionsDone = false;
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
    // শুরুর পারমিশন স্ক্রিন একবার দেখানো হয়েছে কি না।
    _permissionsDone = p.getBool('permissions_onboarded') ?? false;
    // ভাষা — Settings থেকে সেভ করা, না থাকলে বাংলা (ডিফল্ট)।
    Lang.code.value = p.getString('app_language') ?? 'bn';
    // ফোর্স অটো-আপডেট — অ্যাপ চালু হলেই চেক শুরু (লগইন স্ক্রিনেও
    // চলে); resume/টাইমার/ম্যানুয়াল চেক সার্ভিস নিজে সামলায়।
    UpdateService.instance.start();
    // আগের লগইন থাকলে সাথে সাথে লগইন অবস্থায় খোলো (অফলাইনেও) —
    // নিজে লগআউট না দিলে লগইন থাকবেই। পেছনে সার্ভার থেকে যাচাই
    // + সিঙ্ক হবে; সার্ভার সেশন বাতিল বললেই শুধু লগআউট হবে।
    if (api.token != null && api.me != null) {
      me = api.me;
      _restoreSession();
    }
    setState(() => _loading = false);
  }

  /// রিস্টোর করা সেশনের পেছনের যাচাই — তাজা তথ্য আনা + সিঙ্ক।
  /// নেটওয়ার্ক এররে কিছুই হয় না (লগইন থাকে); সার্ভার স্পষ্টভাবে
  /// 401/অ্যাকাউন্ট বন্ধ বললেই সেশন মুছে লগইন স্ক্রিনে যায়।
  Future<void> _restoreSession() async {
    final r = await api.checkSession();
    if (!mounted) return;
    if (r.dead) {
      await api.clearSession();
      if (mounted) {
        setState(() {
          me = null;
          _syncMsg = '';
        });
      }
      return;
    }
    if (r.user != null) setState(() => me = r.user);
    final user = me;
    if (user != null) {
      final msg = await SyncService(api).sync(user);
      if (mounted && me != null) setState(() => _syncMsg = msg);
    }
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

  /// শুরুর পারমিশন স্ক্রিনের "চালিয়ে যান" — একবারই দেখাবে।
  Future<void> _markPermissionsDone() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('permissions_onboarded', true);
    setState(() => _permissionsDone = true);
  }

  /// প্রোফাইল বদলালে (Settings থেকে) AppBar-এর নাম সাথে সাথে বদলায়।
  void _onProfileChanged(AppUser user) => setState(() => me = user);

  Future<void> _logout() async {
    await api.clearSession();
    setState(() {
      me = null;
      _syncMsg = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    // ভাষা বদলালে পুরো অ্যাপ সাথে সাথে রি-বিল্ড হয় (রিস্টার্ট লাগে না)।
    return ValueListenableBuilder<String>(
      valueListenable: Lang.code,
      builder: (context, langCode, _) => MaterialApp(
      title: Lang.t('app_name'),
      locale: Locale(langCode == 'en' ? 'en' : 'bn'),
      supportedLocales: const [Locale('bn'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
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
              : (!me!.isOwner && !_permissionsDone)
                  // প্রথমবার লগইনের পর, হোমের আগে — সব পারমিশন
                  // এক জায়গায় (একবারই দেখাবে)।
                  ? PermissionSetupScreen(onDone: _markPermissionsDone)
                  : HomeScreen(api: api, me: me!, syncMsg: _syncMsg, onLogout: _logout, onSynced: (m) => setState(() => _syncMsg = m), darkMode: _dark, onDarkModeChanged: _setDark, onProfileChanged: _onProfileChanged),
      ),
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
    // বড় ডিসপ্লেতে মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.store, size: 64, color: Color(0xFFC9A227)),
          const SizedBox(height: 16),
          Text(Lang.t('owner_panel_title'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text(Lang.t('owner_panel_body').replaceAll('{name}', me.name),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF12211D),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('hisabghor.swaptechbd.com',
                  maxLines: 1,
                  style: TextStyle(color: Color(0xFFC9A227), fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 16),
          Text(Lang.t('owner_panel_note'),
              style: const TextStyle(color: Colors.grey, fontSize: 14)),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: onLogout,
            icon: const Icon(Icons.logout),
            label: Text(Lang.t('logout_btn'), style: const TextStyle(fontSize: 16)),
          ),
        ]),
        ),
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
  final ValueChanged<AppUser>? onProfileChanged;
  const HomeScreen({super.key, required this.api, required this.me, required this.syncMsg, required this.onLogout, required this.onSynced, required this.darkMode, required this.onDarkModeChanged, this.onProfileChanged});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, String>? _forceUpdate;
  // মালিকের ঘোষণা — হোমের উপরে বন্ধ করা যায় এমন ব্যানার।
  Map<String, dynamic>? _announcement;
  // নিচের ট্যাব — দোকানদার: 0 হোম / 1 গ্রাহক / 2 সেটিংস;
  // কাস্টমার: 0 হোম / 1 সেটিংস।
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    // ফোর্স আপডেট — শেয়ার্ড সার্ভিস শুনে প্রম্পট দেখাও (একবারের
    // চেক নয়: চালু/resume/টাইমার সব সার্ভিস সামলায়)।
    _forceUpdate = UpdateService.instance.update.value;
    UpdateService.instance.update.addListener(_onUpdate);
    UpdateService.instance.checkNow();
    _loadAnnouncement();
    // ক্যাশ করা me-তে নতুন ফিল্ড (দোকান কোড, ভেরিফাইড ব্যাজ) নাও
    // থাকতে পারে — সার্ভার থেকে তাজা তথ্য নিয়ে আপডেট করো।
    widget.api.refreshMe().then((u) {
      if (u != null && mounted) widget.onProfileChanged?.call(u);
    });
    // গুগল কানেক্ট থাকলে সার্ভারে আবার জানাও (প্যানেলে দেখাতে)।
    DriveBackupService.reportGoogleStatus(widget.api);
  }

  @override
  void dispose() {
    UpdateService.instance.update.removeListener(_onUpdate);
    super.dispose();
  }

  void _onUpdate() {
    if (mounted) setState(() => _forceUpdate = UpdateService.instance.update.value);
  }

  /// সবচেয়ে নতুন ঘোষণাটা ব্যানারে দেখাও — বন্ধ করা থাকলে দেখাবে না।
  Future<void> _loadAnnouncement() async {
    try {
      final list = await widget.api.listAnnouncements();
      if (list.isEmpty) return;
      final p = await SharedPreferences.getInstance();
      final dismissed = (p.getStringList('dismissed_announcements') ?? []).toSet();
      final latest = list.first;
      if (dismissed.contains('${latest['id']}')) return;
      if (mounted) setState(() => _announcement = latest);
    } catch (_) {}
  }

  Future<void> _dismissAnnouncement() async {
    final id = '${_announcement?['id'] ?? ''}';
    if (id.isEmpty) return;
    final p = await SharedPreferences.getInstance();
    final dismissed = (p.getStringList('dismissed_announcements') ?? []);
    if (!dismissed.contains(id)) dismissed.add(id);
    await p.setStringList('dismissed_announcements', dismissed);
    if (mounted) setState(() => _announcement = null);
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final api = widget.api;
    final syncMsg = widget.syncMsg;
    final onLogout = widget.onLogout;
    final onSynced = widget.onSynced;
    // প্যানেল অ্যাপে নেই — ওয়েবসাইটে (hisabghor.swaptechbd.com)।
    // নিচের ট্যাব: দোকানদার হোম/গ্রাহক/সেটিংস, কাস্টমার হোম/সেটিংস।
    final settingsTab = SettingsScreen(api: api, me: me, darkMode: widget.darkMode, onDarkModeChanged: widget.onDarkModeChanged, onProfileChanged: widget.onProfileChanged);
    final body = _forceUpdate != null
        ? ForceUpdateScreen(
            version: _forceUpdate!['version']!, url: _forceUpdate!['url']!)
        : me.isOwner
            ? OwnerWebNotice(me: me, onLogout: onLogout)
            : me.isShopkeeper
                ? _tab == 2
                    ? settingsTab
                    : ShopkeeperHome(api: api, me: me, tab: _tab)
                : me.isEmployee
                    // কর্মচারী: শুধু নিজের দোকানের গ্রাহক তালিকা + সেটিংস।
                    ? _tab == 1
                        ? settingsTab
                        : ShopkeeperHome(api: api, me: me, tab: 0)
                    : _tab == 1
                        ? settingsTab
                        : CustomerHome(api: api, me: me);
    return Scaffold(
      appBar: AppBar(
        // গাঢ় সবুজ হেডার — সোনালি "হিসাব ঘর" + দোকানের নাম/নিজের নাম।
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(Lang.t('app_name'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Color(0xFFC9A227), fontWeight: FontWeight.bold)),
          Text(
              me.isShopkeeper
                  ? (me.shopName ?? me.name)
                  : '${me.name} • ${me.roleBn}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14)),
        ]),
        // মালিকের জন্য সিঙ্ক/সেটিংস নেই — তার কাজ শুধু ওয়েবসাইটে।
        // দিনের হিসাব হোমের ৩ বোতামের সারিতে, সেটিংস নিচের ট্যাবে —
        // AppBar-এ তাই আর নেই।
        actions: [
          // সব কাস্টমারের এন্ট্রি একসাথে খোঁজা — দোকানদার/কর্মচারী।
          if (me.isShopkeeper || me.isEmployee)
            IconButton(
              iconSize: 30,
              icon: const Icon(Icons.search),
              tooltip: Lang.t('entry_search_title'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => EntrySearchScreen(api: api, me: me)),
              ),
            ),
          // রিপোর্ট কর্মচারী দেখবে না।
          if (!me.isOwner && !me.isEmployee)
            IconButton(
              iconSize: 30,
              icon: const Icon(Icons.bar_chart),
              tooltip: Lang.t('monthly_report'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ReportScreen(api: api, me: me)),
              ),
            ),
          if (me.isShopkeeper)
            IconButton(
              iconSize: 30,
              icon: const Icon(Icons.receipt_long),
              tooltip: Lang.t('expense_book'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ExpenseScreen(api: api, me: me)),
              ),
            ),
          if (!me.isOwner)
            IconButton(
              iconSize: 30,
              icon: const Icon(Icons.sync),
              tooltip: Lang.t('tooltip_sync'),
              onPressed: () async {
                final m = await SyncService(api).sync(me);
                onSynced(m);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
                }
              },
            ),
          IconButton(iconSize: 30, icon: const Icon(Icons.logout), tooltip: Lang.t('logout'), onPressed: onLogout),
        ],
      ),
      // নিচের ট্যাব — নামসহ (সক্রিয় ট্যাব থিমের মূল রঙে)।
      bottomNavigationBar: (_forceUpdate != null || me.isOwner)
          ? null
          : BottomNavigationBar(
              currentIndex: _tab,
              onTap: (i) => setState(() => _tab = i),
              type: BottomNavigationBarType.fixed,
              selectedItemColor: Theme.of(context).colorScheme.primary,
              showUnselectedLabels: true,
              selectedFontSize: 14,
              unselectedFontSize: 13,
              items: me.isShopkeeper
                  ? [
                      BottomNavigationBarItem(
                          icon: const Icon(Icons.home),
                          label: Lang.t('tab_home')),
                      BottomNavigationBarItem(
                          icon: const Icon(Icons.people),
                          label: Lang.t('tab_customers')),
                      BottomNavigationBarItem(
                          icon: const Icon(Icons.settings),
                          label: Lang.t('tab_settings')),
                    ]
                  : [
                      BottomNavigationBarItem(
                          icon: const Icon(Icons.home),
                          label: Lang.t('tab_home')),
                      BottomNavigationBarItem(
                          icon: const Icon(Icons.settings),
                          label: Lang.t('tab_settings')),
                    ],
            ),
      body: Column(children: [
        if (syncMsg.isNotEmpty)
          Container(
            width: double.infinity,
            color: Colors.amber.shade100,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(syncMsg, style: const TextStyle(fontSize: 14)),
          ),
        // মালিকের ঘোষণা — আপডেট স্ক্রিন চললে ব্যানার দেখাবে না।
        if (_announcement != null && _forceUpdate == null)
          Container(
            width: double.infinity,
            color: const Color(0xFFFFF3CD),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: [
              const Icon(Icons.campaign, color: Color(0xFFB45309), size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${_announcement!['title'] ?? ''}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  if (('${_announcement!['body'] ?? ''}').isNotEmpty)
                    Text('${_announcement!['body']}',
                        style: const TextStyle(fontSize: 15)),
                ]),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: Lang.t('close'),
                onPressed: _dismissAnnouncement,
              ),
            ]),
          ),
        Expanded(child: body),
      ]),
    );
  }
}
