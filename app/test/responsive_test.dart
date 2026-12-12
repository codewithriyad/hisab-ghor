// হিসাব ঘর — responsive লেআউট টেস্ট।
// আলাদা ফাইলে রাখা হয়েছে: testWidgets চালু হলে TestWidgetsFlutterBinding
// সব HTTP অনুরোধ আটকে দেয় (400), তাতে widget_test.dart-এর আসল
// লোকাল-সার্ভার ডাউনলোড টেস্ট ভেঙে যেত।
//
// উদ্দেশ্য: অ্যাপ যে ফোনেই খুলুক — ডিসপ্লে ছোট (320×640), স্বাভাবিক
// (390×844) বা বড় (800×1280) — আর ফোনের ফন্ট সেটিং বড় (textScaler
// 1.3) হলেও কোনো পর্দায় overflow (কোনোটা কোনোটার উপরে ওঠা / কেটে
// যাওয়া) হবে না। ফেক ডাটা শুধু টেস্টের ভিতরে — অ্যাপে কোনো ডেমো
// ডাটা নেই। লম্বা নাম আর বড় অঙ্ক দিয়ে চাপ দেওয়া হয়েছে, যাতে আসল
// ব্যবহারের সবচেয়ে কঠিন অবস্থাটাই ধরা পড়ে।
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_ghor/api.dart';
import 'package:hisab_ghor/certificate_screen.dart';
import 'package:hisab_ghor/day_close_screen.dart';
import 'package:hisab_ghor/expense_screen.dart';
import 'package:hisab_ghor/lang.dart';
import 'package:hisab_ghor/local_db.dart';
import 'package:hisab_ghor/models.dart';
import 'package:hisab_ghor/pdf_share.dart';
import 'package:hisab_ghor/permission_setup.dart';
import 'package:hisab_ghor/qr_card.dart';
import 'package:hisab_ghor/report_screen.dart';
import 'package:hisab_ghor/screens.dart';
import 'package:hisab_ghor/settings_screen.dart';
import 'package:hisab_ghor/update_check.dart';
import 'package:hisab_ghor/utils.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ---------- ফেক ডাটা (শুধু টেস্টের জন্য) ----------

final _now = DateTime.now();
String _daysAgo(int d) => isoDate(_now.subtract(Duration(days: d)));

final _shopkeeper = AppUser(
  id: 'shop1',
  name: 'মোঃ রিয়াদ পারভেজ',
  phone: '01581292535',
  role: 'shopkeeper',
  shopName: 'স্বপ্নের মোবাইল এন্ড ইলেকট্রনিক্স সেন্টার',
  shopCode: 'HG-4821',
  shopAddress: 'ডাঃ নুরুজ্জামান প্লাজা, কানাগলি, সাঁথিয়া বাজার, পাবনা',
  isVerified: true,
  verifiedAt: _now.toIso8601String(),
);

final _cust1 = AppUser(
  id: 'cust1',
  name: 'মোঃ আব্দুল করিম উদ্দিন চৌধুরী',
  phone: '01725478288',
  role: 'customer',
  shopkeeperId: 'shop1',
  shopCode: 'HG-4821',
  address: 'গ্রাম: চরপাড়া, ডাকঘর: সাঁথিয়া, উপজেলা: সাঁথিয়া, জেলা: পাবনা',
);
final _cust2 = AppUser(
  id: 'cust2',
  name: 'Sakib Al Hasan Chowdhury',
  phone: '01711111111',
  role: 'customer',
  shopkeeperId: 'shop1',
  shopCode: 'HG-4821',
);
final _cust3 = AppUser(
  id: 'cust3',
  name: 'রহিম',
  phone: '01722222222',
  role: 'customer',
  shopkeeperId: 'shop1',
  shopCode: 'HG-4821',
);

LedgerEntry _e(String id, String custId, String custName, String type,
        double amount, int daysAgo,
        {String note = '',
        String? method,
        String createdBy = 'shop1',
        bool hasProof = false}) =>
    LedgerEntry(
      id: id,
      customerId: custId,
      customerName: custName,
      type: type,
      amount: amount,
      date: _daysAgo(daysAgo),
      note: note,
      createdBy: createdBy,
      paymentMethod: method,
      hasProof: hasProof,
    );

final _entries = <LedgerEntry>[
  // cust1: বড় বাকি (পুরনো বকেয়া + স্কোর চিপ), বড় জমা, আজকের জমা।
  _e('e1', 'cust1', _cust1.name, 'baki', 1234567, 45,
      note: 'মোবাইল ফোন কিস্তিতে নেওয়া হয়েছে বাকিতে, সাথে কভার আর গ্লাস'),
  _e('e2', 'cust1', _cust1.name, 'joma', 234567, 5,
      method: 'bkash', hasProof: true),
  _e('e3', 'cust1', _cust1.name, 'baki', 15000, 2),
  _e('e4', 'cust1', _cust1.name, 'joma', 5000, 0,
      method: 'cash', createdBy: 'cust1'),
  // আগের মাসের এন্ট্রি — মাসের ফিল্টার চিপ আসার জন্য (নেট শূন্য)।
  _e('e5', 'cust1', _cust1.name, 'baki', 2000, 70),
  _e('e6', 'cust1', _cust1.name, 'joma', 2000, 65, method: 'nagad'),
  // cust2: পরিশোধ সম্পন্ন ব্যাজ।
  _e('e7', 'cust2', _cust2.name, 'baki', 5000, 10),
  _e('e8', 'cust2', _cust2.name, 'joma', 5000, 3, method: 'cash'),
  // cust3: ছোট বাকি।
  _e('e9', 'cust3', _cust3.name, 'baki', 750, 1),
];

final _expenses = <Expense>[
  Expense(
      id: 'x1',
      amount: 15000,
      note: 'দোকান ভাড়া',
      category: 'ভাড়া',
      date: _daysAgo(0)),
  Expense(
      id: 'x2',
      amount: 3456,
      note: '',
      category: 'বিদ্যুৎ',
      date: _daysAgo(1)),
  Expense(
      id: 'x3',
      amount: 123456,
      note: 'নতুন মোবাইল ও অ্যাকসেসরিজ কেনা হয়েছে পাইকারি বাজার থেকে',
      category: 'মালামাল',
      date: _daysAgo(2)),
];

/// সার্ভার ছাড়া চলা ফেক API — পর্দাগুলো যেসব কল করে শুধু সেগুলোই
/// ফেক ডাটা ফেরায়; বাকি সব আসল ক্লায়েন্টের মতোই (ডাকা হয় না)।
class _FakeApi extends ApiClient {
  @override
  Future<List<AppUser>> listCustomers({bool archived = false}) async => [_cust1, _cust2, _cust3];

  @override
  Future<List<LedgerEntry>> listLedger({String? customerId}) async =>
      customerId == null
          ? _entries
          : _entries.where((e) => e.customerId == customerId).toList();

  @override
  Future<List<Expense>> listExpenses() async => _expenses;

  @override
  Future<({String name, bool verified})?> shopStatus() async =>
      (name: _shopkeeper.shopName!, verified: true);

  @override
  Future<({String name, String phone, String address, bool verified})>
      shopHeader(AppUser me) async => (
            name: _shopkeeper.shopName!,
            phone: _shopkeeper.phone,
            address: _shopkeeper.shopAddress!,
            verified: true,
          );
}

final _api = _FakeApi();

/// লোকাল DB-তে ফেক ডাটা বসাও — প্রত্যেক টেস্টের আগে, যাতে এক
/// পর্দার replaceLedger অন্য পর্দার ডাটা মুছে না ফেলে।
Future<void> _seed() async {
  final d = await LocalDb.db;
  await d.delete('users');
  await d.delete('ledger');
  await d.delete('expenses');
  await LocalDb.saveUsers([_shopkeeper, _cust1, _cust2, _cust3]);
  for (final e in _entries) {
    await LocalDb.insertLedgerLocal(e);
  }
  await LocalDb.replaceExpenses(_expenses);
}

// অ্যাপের থিমের কাছাকাছি (main.dart-এর মতো) — বোতামের প্যাডিংসহ।
// ফন্ট: ডিভাইসের সিস্টেম বাংলা ফন্টের বদলে অ্যাপের নিজের Hind
// Siliguri লোড করে দেওয়া হয়, নাহলে টেস্ট ফন্টের বর্গাকার গ্লিফে
// সব লেখা অস্বাভাবিক চওড়া হয়ে ভুল overflow দেখায়।
Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Hind Siliguri',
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
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          ),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFFFFFDF7),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          elevation: 2,
        ),
      ),
      home: home,
    );

const _sizes = <(String, Size, double)>[
  ('ছোট 320×640', Size(320, 640), 1.0),
  ('ছোট 320×640 বড় ফন্ট', Size(320, 640), 1.3),
  ('স্বাভাবিক 390×844', Size(390, 844), 1.0),
  ('স্বাভাবিক 390×844 বড় ফন্ট', Size(390, 844), 1.3),
  ('বড় 800×1280 বড় ফন্ট', Size(800, 1280), 1.3),
];

Future<void> _pumpAt(
    WidgetTester tester, Widget home, Size size, double scaler) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = scaler;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await tester.pumpWidget(_app(home));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(tester.takeException(), isNull,
      reason: 'পর্দা খোলার সময় overflow/এরর');
}

/// লম্বা তালিকা স্ক্রল করে নিচের অংশও বানিয়ে যাচাই করো —
/// স্ক্রলের বাইরে থাকা সারিতে overflow লুকিয়ে থাকতে পারে।
Future<void> _scrollThrough(WidgetTester tester) async {
  final scrollables = find.byType(Scrollable);
  if (scrollables.evaluate().isEmpty) return;
  // সবচেয়ে বাইরের/বড় স্ক্রলটাই মূল তালিকা (চিপের আড়াআড়ি সারি নয়)।
  final target = scrollables.last;
  for (var i = 0; i < 8; i++) {
    await tester.drag(target, const Offset(0, -500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.takeException(), isNull,
        reason: 'স্ক্রল করার সময় overflow/এরর (ধাপ ${i + 1})');
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'app_language': 'bn'});
    Lang.code.value = 'bn';
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // অ্যাপের নিজের ফন্ট লোড — আসল ডিভাইসের লেখার মাপের কাছাকাছি।
    final hind = FontLoader('Hind Siliguri')
      ..addFont(rootBundle.load('assets/fonts/HindSiliguri-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/HindSiliguri-Bold.ttf'));
    await hind.load();
    final serif = FontLoader('Noto Serif Bengali')
      ..addFont(rootBundle.load('assets/fonts/NotoSerifBengali-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSerifBengali-Bold.ttf'));
    await serif.load();
  });

  setUp(() async {
    await _seed();
  });

  // পর্দা: নাম → উইজেট বানানোর ফাংশন।
  final screens = <String, Widget Function()>{
    'দোকানদার হোম': () =>
        ShopkeeperHome(api: _api, me: _shopkeeper, tab: 0),
    'গ্রাহক ট্যাব': () => ShopkeeperHome(api: _api, me: _shopkeeper, tab: 1),
    'কাস্টমার হোম': () => CustomerHome(api: _api, me: _cust1),
    'কাস্টমার বিস্তারি': () =>
        CustomerDetailScreen(api: _api, me: _shopkeeper, customer: _cust1),
    'সেটিংস (দোকানদার)': () => SettingsScreen(
        api: _api,
        me: _shopkeeper,
        darkMode: false,
        onDarkModeChanged: (_) {}),
    'সেটিংস (কাস্টমার)': () => SettingsScreen(
        api: _api, me: _cust1, darkMode: false, onDarkModeChanged: (_) {}),
    'লগইন': () => LoginScreen(api: _api, onLoggedIn: (_) {}),
    'রেজিস্ট্রেশন': () => RegisterScreen(api: _api, onLoggedIn: (_) {}),
    'রিপোর্ট': () => ReportScreen(api: _api, me: _shopkeeper),
    'দিনের হিসাব': () => DayCloseScreen(api: _api, me: _shopkeeper),
    'খরচের খাতা': () => ExpenseScreen(api: _api, me: _shopkeeper),
    'সার্টিফিকেট': () => CertificateScreen(me: _shopkeeper),
    'পারমিশন স্ক্রিন': () => PermissionSetupScreen(onDone: () {}),
    'ফোর্স আপডেট': () => const Scaffold(
        body: ForceUpdateScreen(
            version: 'v1.3.4', url: 'https://example.com/x.apk')),
    'QR কার্ড': () =>
        QrCardScreen(api: _api, me: _shopkeeper, customer: _cust1),
    'সবাইকে রিমাইন্ডার': () => BulkRemindScreen(me: _shopkeeper, due: [
          (customer: _cust1, balance: 1010000),
          (customer: _cust3, balance: 750),
        ]),
    // PDF প্রিভিউ — ছাপার পাতা ছোট ডিসপ্লেতেও মাপমতো বসবে।
    'কাস্টমার PDF প্রিভিউ': () => CustomerPdfPreviewScreen(
        customer: _cust1,
        entries: _entries.where((e) => e.customerId == _cust1.id).toList(),
        shopName: _shopkeeper.shopName!,
        shopPhone: _shopkeeper.phone,
        shopAddress: _shopkeeper.shopAddress ?? '',
        shopVerified: true),
    'মাসিক PDF প্রিভিউ': () => MonthlyPdfPreviewScreen(
        month: DateTime(_now.year, _now.month),
        entries: _entries,
        shopName: _shopkeeper.shopName!,
        ownerName: _shopkeeper.name,
        shopPhone: _shopkeeper.phone,
        shopAddress: _shopkeeper.shopAddress ?? '',
        shopVerified: true),
    'বাকির তালিকা PDF প্রিভিউ': () => ShopDueListPdfPreviewScreen(
        due: [
          (customer: _cust1, balance: 1010000),
          (customer: _cust3, balance: 750),
        ],
        shopName: _shopkeeper.shopName!,
        shopPhone: _shopkeeper.phone,
        shopAddress: _shopkeeper.shopAddress ?? '',
        shopVerified: true),
  };

  for (final entry in screens.entries) {
    for (final (label, size, scaler) in _sizes) {
      testWidgets('${entry.key} — $label', (tester) async {
        await _pumpAt(tester, entry.value(), size, scaler);
        await _scrollThrough(tester);
      });
    }
  }

  // ডায়ালগ: বোতাম চেপে খুলে যাচাই।
  Future<void> pumpDialog(
    WidgetTester tester,
    Size size,
    double scaler,
    Future<void> Function(BuildContext) open,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = scaler;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    await tester.pumpWidget(_app(Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: FilledButton(
            onPressed: () => open(context),
            child: const Text('খুলুন'),
          ),
        ),
      ),
    )));
    await tester.tap(find.text('খুলুন'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull,
        reason: 'ডায়ালগ খোলার সময় overflow/এরর');
  }

  for (final (label, size, scaler) in _sizes) {
    testWidgets('এন্ট্রি ডায়ালগ (দোকানদার) — $label', (tester) async {
      await pumpDialog(tester, size, scaler,
          (c) => showEntryDialog(c, _api, _shopkeeper, _cust1));
      // জমা সেগমেন্ট → মাধ্যমের সারি; বিকাশ → ছবির বোতাম।
      await tester.tap(find.text('জমা দিলো'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull, reason: 'জমা সেগমেন্টে overflow');
      await tester.tap(find.text('বিকাশ'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull, reason: 'বিকাশ সেগমেন্টে overflow');
    });

    testWidgets('এন্ট্রি ডায়ালগ (কাস্টমার) — $label', (tester) async {
      await pumpDialog(tester, size, scaler,
          (c) => showEntryDialog(c, _api, _cust1, _cust1));
      await tester.tap(find.text('জমা দিলাম'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull, reason: 'জমা সেগমেন্টে overflow');
    });

    testWidgets('রসিদ ডায়ালগ — $label', (tester) async {
      await pumpDialog(
        tester,
        size,
        scaler,
        (c) => showReceiptDialog(
          c,
          shop: _shopkeeper,
          customer: _cust1,
          amount: 123456,
          method: 'bkash',
          date: _now,
          balanceAfter: 1010000,
        ),
      );
    });
  }
}
