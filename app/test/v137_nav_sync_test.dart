// হিসাব ঘর — v1.3.7 টেস্ট: নিচের ভাসমান নেভিগেশন বার +
// সিঙ্ক বোতাম। ফেক ডাটা শুধু টেস্টের ভিতরে।
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_ghor/api.dart';
import 'package:hisab_ghor/lang.dart';
import 'package:hisab_ghor/local_db.dart';
import 'package:hisab_ghor/main.dart';
import 'package:hisab_ghor/models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _shopkeeper = AppUser(
  id: 'shop1',
  name: 'মোঃ রিয়াদ পারভেজ',
  phone: '01581292535',
  role: 'shopkeeper',
  shopName: 'Swap Tech',
  shopCode: 'HG-3432',
);
final _employee = AppUser(
  id: 'emp1',
  name: 'কর্মচারী',
  phone: '01711111111',
  role: 'employee',
  shopkeeperId: 'shop1',
  shopId: 's1',
);
final _customer = AppUser(
  id: 'cust1',
  name: 'সাকিব',
  phone: '01725478288',
  role: 'customer',
  shopkeeperId: 'shop1',
);

/// সার্ভার ছাড়া চলা ফেক API — হোম যেসব কল করে শুধু সেগুলো।
class _FakeApi extends ApiClient {
  @override
  Future<List<AppUser>> listCustomers({bool archived = false}) async => [_customer];
  @override
  Future<List<AppUser>> listUsers() async => [_customer];
  @override
  Future<List<LedgerEntry>> listLedger({String? customerId}) async => [];
  @override
  Future<List<Shop>> listShops() async => [];
  @override
  Future<List<AppUser>> listEmployees() async => [];
  @override
  Future<List<JomaRequest>> listJomaRequests({bool allShops = true}) async =>
      [];
  @override
  Future<List<Map<String, dynamic>>> listAnnouncements() async => [];
  @override
  Future<AppUser?> refreshMe() async => null;
  @override
  Future<({String name, bool verified})?> shopStatus() async =>
      (name: 'Swap Tech', verified: true);
}

Widget _home(AppUser me) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF7F3EA),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF12211D),
          foregroundColor: Color(0xFFF7F3EA),
        ),
      ),
      home: HomeScreen(
        api: _FakeApi(),
        me: me,
        syncMsg: '',
        onLogout: () {},
        onSynced: (_) {},
        darkMode: false,
        onDarkModeChanged: (_) {},
      ),
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'app_language': 'bn'});
    Lang.code.value = 'bn';
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // আলাদা DB ফোল্ডার — অন্য টেস্ট ফাইলের সাথে একই DB ভাগ
    // করলে সমান্তরালে চালানোর সময় ডাটা মুছে যাওয়ার দৌড় হয়।
    final dir = await Directory.systemTemp.createTemp('hisab_v137_');
    await databaseFactory.setDatabasesPath(dir.path);
  });

  setUp(() async {
    final d = await LocalDb.db;
    await d.delete('users');
    await d.delete('ledger');
    await d.delete('queue');
  });

  testWidgets('দোকানদার: ভাসমান বারে ৫টা লেবেল, উপরে সিঙ্ক+লগআউট',
      (tester) async {
    await tester.pumpWidget(_home(_shopkeeper));
    await tester.pump(const Duration(milliseconds: 400));
    // বারের ৫টা অপশন নামসহ।
    for (final label in ['হোম', 'গ্রাহক', 'খুঁজুন', 'রিপোর্ট', 'আরও']) {
      expect(find.text(label), findsOneWidget, reason: 'বারে $label থাকবে');
    }
    // উপরে সিঙ্ক + লগআউট; খোঁজা/রিপোর্ট/খরচের আইকন উপরে নেই।
    expect(find.byIcon(Icons.sync), findsOneWidget);
    expect(find.byIcon(Icons.logout), findsOneWidget);
    final appBar = find.byType(AppBar);
    expect(
        find.descendant(of: appBar, matching: find.byIcon(Icons.search)),
        findsNothing);
    expect(
        find.descendant(of: appBar, matching: find.byIcon(Icons.bar_chart)),
        findsNothing);
    expect(
        find.descendant(
            of: appBar, matching: find.byIcon(Icons.receipt_long)),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('দোকানদার: আরও প্যানেলে খরচের খাতা + সেটিংস', (tester) async {
    await tester.pumpWidget(_home(_shopkeeper));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('আরও'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('খরচের খাতা'), findsOneWidget);
    expect(find.text('সেটিংস'), findsOneWidget);
    // সিঙ্ক/লগআউট প্যানেলে নয়।
    expect(find.text('লগআউট'), findsNothing);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('কর্মচারী: রিপোর্ট/খরচ নেই, হোম/খুঁজুন/আরও আছে',
      (tester) async {
    await tester.pumpWidget(_home(_employee));
    await tester.pump(const Duration(milliseconds: 400));
    for (final label in ['হোম', 'খুঁজুন', 'আরও']) {
      expect(find.text(label), findsOneWidget, reason: 'বারে $label থাকবে');
    }
    expect(find.text('রিপোর্ট'), findsNothing);
    expect(find.byIcon(Icons.sync), findsOneWidget);
    expect(find.byIcon(Icons.logout), findsOneWidget);
    await tester.tap(find.text('আরও'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('সেটিংস'), findsOneWidget);
    expect(find.text('খরচের খাতা'), findsNothing);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('কাস্টমার: হোম/রিপোর্ট/আরও বারে, উপরে সিঙ্ক+লগআউট',
      (tester) async {
    await tester.pumpWidget(_home(_customer));
    await tester.pump(const Duration(milliseconds: 400));
    // v1.3.8: সেটিংস "আরও" প্যানেলে গেছে (নতুন অপশনগুলোর সাথে)।
    for (final label in ['হোম', 'রিপোর্ট', 'আরও']) {
      expect(find.text(label), findsOneWidget, reason: 'বারে $label থাকবে');
    }
    expect(find.byIcon(Icons.sync), findsOneWidget);
    expect(find.byIcon(Icons.logout), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('সিঙ্ক বোতাম: চাপলে ঘূর্ণন, শেষে বাংলায় ফল জানায়',
      (tester) async {
    await tester.pumpWidget(_home(_shopkeeper));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byIcon(Icons.sync));
    await tester.pump();
    // চলার সময় ঘূর্ণন দেখাবে।
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    // ফেক সার্ভারে সিঙ্ক সফল — ফলাফল বাংলায় জানাবে।
    // লোকাল DB-র আসল async কাজ শেষ হতে runAsync+pump পালাক্রমে লাগে।
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('সিঙ্ক সম্পন্ন').evaluate().isNotEmpty) break;
    }
    expect(find.text('সিঙ্ক সম্পন্ন'), findsWidgets);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  test('সিঙ্ক: ইন্টারনেট না থাকলে বাংলায় জানায়', () async {
    final msg = await SyncService(_OfflineApi()).sync(_shopkeeper);
    expect(msg, 'ইন্টারনেট নেই — পরে আবার চেষ্টা করুন');
  });

  test('সিঙ্ক: অফলাইনের এন্ট্রি পাঠানো না গেলে সংখ্যাসহ জানায়', () async {
    await LocalDb.enqueue('ledger.create', {
      'customer_id': 'cust1',
      'type': 'baki',
      'amount': 500,
      'date': '2026-12-09',
      'note': '',
      'local_id': 'local-1',
      'id': 'local-1',
    });
    // ডাউনলোড চলবে (ফেক), আপলোড ব্যর্থ — এন্ট্রি কিউয়েই থাকবে।
    final msg = await SyncService(_UploadFailApi()).sync(_shopkeeper);
    expect(msg, contains('1টি'));
    expect((await LocalDb.pendingQueue()).length, 1);
  });

  test('সিঙ্ক: অফলাইনের এন্ট্রি সার্ভারে যায়, কিউ খালি হয়', () async {
    await LocalDb.enqueue('ledger.create', {
      'customer_id': 'cust1',
      'type': 'baki',
      'amount': 500,
      'date': '2026-12-09',
      'note': '',
      'local_id': 'local-2',
      'id': 'local-2',
    });
    final api = _UploadOkApi();
    final msg = await SyncService(api).sync(_shopkeeper);
    expect(msg, 'সিঙ্ক সম্পন্ন');
    expect(api.created.length, 1);
    expect((await LocalDb.pendingQueue()).length, 0);
  });
}

/// সব কল ব্যর্থ — ইন্টারনেট নেই অবস্থা।
class _OfflineApi extends _FakeApi {
  @override
  Future<List<Shop>> listShops() async => throw Exception('offline');
}

/// ডাউনলোড ঠিক, আপলোড ব্যর্থ।
class _UploadFailApi extends _FakeApi {
  @override
  Future<LedgerEntry> createLedger(Map<String, dynamic> body) async =>
      throw Exception('offline');
}

/// আপলোডও ঠিক — কী পাঠানো হলো ধরে রাখে।
class _UploadOkApi extends _FakeApi {
  final List<Map<String, dynamic>> created = [];
  @override
  Future<LedgerEntry> createLedger(Map<String, dynamic> body) async {
    created.add(body);
    return LedgerEntry(
      id: 'srv1',
      customerId: body['customer_id'] as String,
      customerName: 'সাকিব',
      type: body['type'] as String,
      amount: (body['amount'] as num).toDouble(),
      date: body['date'] as String,
      note: '',
    );
  }
}
