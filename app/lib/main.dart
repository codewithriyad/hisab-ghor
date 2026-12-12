import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'api.dart';
import 'biometric.dart';
import 'backup_scheduler.dart';
import 'drive_backup.dart';
import 'entry_search.dart';
import 'expense_screen.dart';
import 'lang.dart';
import 'models.dart';
import 'permission_setup.dart';
import 'privacy_screen.dart';
import 'report_screen.dart';
import 'screens.dart';
import 'local_db.dart';
import 'settings_screen.dart';
import 'update_check.dart';
import 'v138_screens.dart';
import 'v140_screens.dart';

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

class _HisabGhorAppState extends State<HisabGhorApp>
    with WidgetsBindingObserver {
  final ApiClient api = ApiClient();
  AppUser? me;
  bool _loading = true;
  String _syncMsg = '';
  // শুরুর পারমিশন স্ক্রিন একবার দেখানো হয়েছে কি না।
  bool _permissionsDone = false;
  // ডার্ক মোড — Settings থেকে বদলানো যায়, SharedPreferences-এ থাকে।
  bool _dark = false;
  // ফিঙ্গারপ্রিন্ট আনলক — চালু থাকলে অ্যাপ খুললে/ফিরে এলে লক।
  // লগইন করা না থাকলে লক চায় না; বায়োমেট্রিক না থাকলে আটকায় না।
  bool _locked = false;
  // সত্যিকারের ব্যাকগ্রাউন্ডে গিয়েছিল কি না + শেষ আনলকের সময়।
  // বায়োমেট্রিক প্রম্পট নিজেই অ্যাপকে pause/resume করায় — সেটাকে
  // ব্যাকগ্রাউন্ড ধরে আবার লক করলেই আনলকের পরপরই আবার
  // ফিঙ্গারপ্রিন্ট চায় (ঘুরে ফিরে একই পর্দা)। তাই: শুধু সত্যিকারের
  // ব্যাকগ্রাউন্ড (paused) থেকে ফিরলেই লক, আর আনলক/লগইনের
  // পরের কিছুক্ষণ resume এলেও লক নয়।
  bool _wasPaused = false;
  DateTime? _unlockedAt;
  // গোপনীয়তা পর্দা — অ্যাপ পেছনে গেলে হিসাবের স্ক্রিন ঢাকা
  // থাকে। শুধু দেখার ঢাকনা; লক/আনলকের যুক্তি আগের মতোই।
  bool _privacyCover = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _wasPaused = true;
    // গোপনীয়তা পর্দা: অ্যাপ সামনে না থাকলেই ঢাকনা, ফিরলেই
    // খুলে যায়। বায়োমেট্রিক প্রম্পটের সময়ও ঢাকনা পেছনে
    // থাকে — আনলকের যুক্তিতে কোনো বদল নেই।
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (PrivacyScreen.enabledNotifier.value && !_privacyCover) {
        setState(() => _privacyCover = true);
      }
    }
    if (state == AppLifecycleState.resumed && _privacyCover) {
      setState(() => _privacyCover = false);
    }
    // সত্যিকারের ব্যাকগ্রাউন্ড থেকে ফিরলেই আবার লক
    // (চালু থাকলে + লগইন থাকলে)।
    if (state == AppLifecycleState.resumed && _wasPaused) {
      _wasPaused = false;
      _maybeLock();
    }
  }

  Future<void> _maybeLock() async {
    if (me == null || _locked) return;
    // আনলক/লগইনের পরপরই আসা resume (বায়োমেট্রিক প্রম্পটের
    // নিজের pause/resume) — আবার লক নয়।
    final at = _unlockedAt ?? BiometricUnlock.lastAuthenticatedAt;
    if (at != null &&
        DateTime.now().difference(at) < const Duration(seconds: 15)) {
      return;
    }
    if (!await BiometricUnlock.enabled()) return;
    if (!await BiometricUnlock.available()) return;
    if (mounted && me != null) setState(() => _locked = true);
  }

  Future<void> _init() async {
    await api.load();
    await PrivacyScreen.load();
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
      // আগের লগইন থাকলে + ফিঙ্গারপ্রিন্ট চালু থাকলে লক পর্দা আগে।
      if (await BiometricUnlock.enabled() &&
          await BiometricUnlock.available()) {
        _locked = true;
      }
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
    // পিন দিয়ে ঢোকার পরপরই আবার ফিঙ্গারপ্রিন্ট চাইবে না।
    _unlockedAt = DateTime.now();
    _locked = false;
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
      _locked = false;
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
      builder: (context, child) => Stack(children: [
        if (child != null) child,
        if (_privacyCover)
          const Positioned.fill(child: PrivacyCover()),
      ]),
      home: _loading
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : (me != null && _locked)
              ? BiometricLockScreen(
                  onUnlocked: () => setState(() {
                    _locked = false;
                    _unlockedAt = DateTime.now();
                    _wasPaused = false;
                  }),
                  // পিন বিকল্প — লগআউট হয়ে লগইন পর্দায় পিন দিতে হবে।
                  onUsePin: _logout,
                )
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
  // নিচের ভাসমান বার — দোকানদার: হোম/গ্রাহক/খুঁজুন/রিপোর্ট/আরও
  // (সেটিংস "আরও" প্যানেল থেকে, _tab 2); কর্মচারী: হোম/খুঁজুন/আরও
  // (সেটিংস _tab 1); কাস্টমার: হোম/রিপোর্ট/সেটিংস (_tab 1)।
  int _tab = 0;
  // সিঙ্ক চলছে কিনা (বোতামে ঘূর্ণন দেখায়) + সিঙ্ক শেষে হোম
  // হালনাগাদের টিক।
  bool _syncing = false;
  int _refreshTick = 0;
  // অফলাইন অপেক্ষমাণ এন্ট্রির সংখ্যা — "আরও" প্যানেলের ব্যাজে।
  int _pendingCount = 0;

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

  /// উপরের সিঙ্ক বোতাম — চলার সময় ঘূর্ণন, শেষে বাংলায় ফল +
  /// হোমের হিসাব/তালিকা নতুন ডাটায় হালনাগাদ।
  Future<void> _loadPendingCount() async {
    try {
      final n = (await LocalDb.pendingQueue()).length;
      if (mounted) setState(() => _pendingCount = n);
    } catch (_) {}
  }

  Future<void> _doSync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    final m = await SyncService(widget.api).sync(widget.me);
    if (!mounted) return;
    setState(() {
      _syncing = false;
      _refreshTick++;
    });
    _loadPendingCount();
    widget.onSynced(m);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(m)));
  }

  /// "আরও" প্যানেল — বড় বড় বোতামে বাকি অপশন।
  /// দোকানদার: খরচের খাতা, মুছে ফেলা এন্ট্রি, অফলাইন অপেক্ষমাণ,
  /// আর্কাইভ কাস্টমার, সেটিংস। কর্মচারী: মুছে ফেলা এন্ট্রি,
  /// অফলাইন অপেক্ষমাণ, সেটিংস (খরচ/আর্কাইভ তার জন্য নয়)।
  /// অফলাইন অপেক্ষমাণে সংখ্যা ব্যাজ থাকে।
  void _showMore() {
    final me = widget.me;
    // ব্যাজের সংখ্যা প্যানেল খোলার পর হালনাগাদ হয় (প্যানেল
    // সাথে সাথে খোলে, DB-র জন্য অপেক্ষা করে না)।
    _loadPendingCount();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (me.isShopkeeper) ...[
                _moreButton(
                  icon: Icons.receipt_long,
                  label: Lang.t('expense_book'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              ExpenseScreen(api: widget.api, me: me)),
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
              _moreButton(
                icon: Icons.delete_outline,
                label: Lang.t('deleted_entries'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => DeletedEntriesScreen(
                            api: widget.api, me: me)),
                  ).then((_) {
                    if (mounted) setState(() => _refreshTick++);
                  });
                },
              ),
              const SizedBox(height: 12),
              _moreButton(
                icon: Icons.cloud_off,
                label: Lang.t('pending_sync_list'),
                badge: _pendingCount,
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const PendingSyncScreen()),
                  );
                },
              ),
              const SizedBox(height: 12),
              if (me.isShopkeeper) ...[
                _moreButton(
                  icon: Icons.archive_outlined,
                  label: Lang.t('archived_customers'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ArchivedCustomersScreen(
                              api: widget.api, me: me)),
                    ).then((_) {
                      if (mounted) setState(() => _refreshTick++);
                    });
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (me.isShopkeeper) ...[
                _moreButton(
                  icon: Icons.sticky_note_2,
                  label: Lang.t('my_notes'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              MyNotesScreen(api: widget.api, me: me)),
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
              _moreButton(
                icon: Icons.help_outline,
                label: Lang.t('help_guide'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const HelpScreen()),
                  );
                },
              ),
              const SizedBox(height: 12),
              _moreButton(
                icon: Icons.settings,
                label: Lang.t('tab_settings'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  setState(() => _tab = me.isShopkeeper ? 2 : 1);
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _moreButton(
      {required IconData icon,
      required String label,
      int badge = 0,
      required VoidCallback onTap}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: dark ? const Color(0xFF1B2A25) : const Color(0xFFFFFDF7),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: const Color(0xFF12211D),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: const Color(0xFFF7F3EA), size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.bold)),
            ),
            if (badge > 0)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text('$badge',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold)),
              ),
          ]),
        ),
      ),
    );
  }

  /// নিচের ভাসমান গোল বার — গাঢ় সবুজ, সিলেক্ট করা সোনালি।
  Widget _floatingBar(List<({IconData icon, String label, bool selected, VoidCallback onTap})> items) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF12211D),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: const Color(0xFFC9A227), width: 0.6),
            boxShadow: const [
              BoxShadow(
                  color: Colors.black38, blurRadius: 16, offset: Offset(0, 6)),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              for (final item in items)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: item.onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(item.icon,
                            size: 26,
                            color: item.selected
                                ? const Color(0xFFC9A227)
                                : const Color(0xFFF7F3EA)),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(item.label,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: item.selected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: item.selected
                                    ? const Color(0xFFC9A227)
                                    : const Color(0xFFF7F3EA),
                              )),
                        ),
                      ]),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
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
                    : ShopkeeperHome(api: api, me: me, tab: _tab, refreshTick: _refreshTick)
                : me.isEmployee
                    // কর্মচারী: শুধু নিজের দোকানের গ্রাহক তালিকা + সেটিংস।
                    ? _tab == 1
                        ? settingsTab
                        : ShopkeeperHome(api: api, me: me, tab: 0, refreshTick: _refreshTick)
                    : _tab == 1
                        ? settingsTab
                        : CustomerHome(api: api, me: me, refreshTick: _refreshTick);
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
        // উপরে শুধু সিঙ্ক আর লগআউট (ব্যবহারকারীর নির্দেশ) —
        // খোঁজা/রিপোর্ট নিচের ভাসমান বারে, খরচের খাতা "আরও"
        // প্যানেলে, সেটিংসও প্যানেল/বারে। মালিকের জন্য সিঙ্ক নেই।
        actions: [
          if (!me.isOwner)
            IconButton(
              iconSize: 30,
              icon: _syncing
                  ? const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                          strokeWidth: 3, color: Color(0xFFC9A227)),
                    )
                  : const Icon(Icons.sync),
              tooltip: _syncing ? Lang.t('syncing') : Lang.t('tooltip_sync'),
              onPressed: _syncing ? null : _doSync,
            ),
          IconButton(iconSize: 30, icon: const Icon(Icons.logout), tooltip: Lang.t('logout'), onPressed: onLogout),
        ],
      ),
      // নিচের ভাসমান গোল বার — নামসহ, সিলেক্ট করা সোনালি।
      bottomNavigationBar: (_forceUpdate != null || me.isOwner)
          ? null
          : _floatingBar(me.isShopkeeper
              ? [
                  (
                    icon: Icons.home,
                    label: Lang.t('tab_home'),
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                  (
                    icon: Icons.people,
                    label: Lang.t('tab_customers'),
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                  (
                    icon: Icons.search,
                    label: Lang.t('tab_search'),
                    selected: false,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => EntrySearchScreen(api: api, me: me)),
                    ),
                  ),
                  (
                    icon: Icons.bar_chart,
                    label: Lang.t('tab_report'),
                    selected: false,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ReportScreen(api: api, me: me)),
                    ),
                  ),
                  (
                    icon: Icons.more_horiz,
                    label: Lang.t('tab_more'),
                    selected: _tab == 2,
                    onTap: _showMore,
                  ),
                ]
              : me.isEmployee
                  ? [
                      (
                        icon: Icons.home,
                        label: Lang.t('tab_home'),
                        selected: _tab == 0,
                        onTap: () => setState(() => _tab = 0),
                      ),
                      (
                        icon: Icons.search,
                        label: Lang.t('tab_search'),
                        selected: false,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  EntrySearchScreen(api: api, me: me)),
                        ),
                      ),
                      (
                        icon: Icons.more_horiz,
                        label: Lang.t('tab_more'),
                        selected: _tab == 1,
                        onTap: _showMore,
                      ),
                    ]
                  : [
                      (
                        icon: Icons.home,
                        label: Lang.t('tab_home'),
                        selected: _tab == 0,
                        onTap: () => setState(() => _tab = 0),
                      ),
                      // কাস্টমারের রিপোর্ট আগে উপরে ছিল — বাদ না দিয়ে বারে।
                      (
                        icon: Icons.bar_chart,
                        label: Lang.t('tab_report'),
                        selected: false,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => ReportScreen(api: api, me: me)),
                        ),
                      ),
                      (
                        icon: Icons.more_horiz,
                        label: Lang.t('tab_more'),
                        selected: _tab == 1,
                        onTap: _showMore,
                      ),
                    ]),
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
