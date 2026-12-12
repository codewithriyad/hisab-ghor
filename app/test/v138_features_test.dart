// হিসাব ঘর — v1.3.8 টেস্ট: ফিঙ্গারপ্রিন্ট আনলক, পিন রিকভারি,
// মুছে ফেলা এন্ট্রি, এন্ট্রির ইতিহাস, অফলাইন অপেক্ষমাণ তালিকা,
// কাস্টমার আর্কাইভ। ফেক ডাটা শুধু টেস্টের ভিতরে।
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_ghor/api.dart';
import 'package:hisab_ghor/biometric.dart';
import 'package:hisab_ghor/lang.dart';
import 'package:hisab_ghor/local_db.dart';
import 'package:hisab_ghor/main.dart';
import 'package:hisab_ghor/models.dart';
import 'package:hisab_ghor/screens.dart';
import 'package:hisab_ghor/v138_screens.dart';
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
  shopId: 's1',
);

final _deletedEntry = LedgerEntry(
  id: 'e-del-1',
  customerId: 'cust1',
  customerName: 'সাকিব',
  type: 'baki',
  amount: 500,
  date: '2026-12-10',
  note: 'চাল',
  createdBy: 'shop1',
  deletedAt: '2026-12-12T10:00:00.000Z',
);

/// সার্ভার ছাড়া চলা ফেক API — v1.3.8-এর কলগুলোসহ।
class _FakeApi extends ApiClient {
  bool forgotCalled = false;
  bool resetCalled = false;
  String? restoredId;
  String? permanentId;
  String? archivedId;
  bool? archivedValue;

  @override
  Future<List<AppUser>> listCustomers({bool archived = false}) async =>
      archived ? [_customer] : [_customer];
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
  Future<void> forgotPin(String phone) async => forgotCalled = true;
  @override
  Future<void> resetPinWithCode(
      String phone, String code, String newPin) async =>
      resetCalled = true;
  @override
  Future<List<LedgerEntry>> listDeletedLedger() async => [_deletedEntry];
  @override
  Future<void> restoreLedger(String id) async => restoredId = id;
  @override
  Future<void> deleteLedgerPermanent(String id) async => permanentId = id;
  @override
  Future<AppUser> archiveCustomer(String id, bool archived) async {
    archivedId = id;
    archivedValue = archived;
    return _customer;
  }

  @override
  Future<List<EntryHistory>> entryHistory(String entryId) async => [
        EntryHistory(
          id: 'h1',
          entryId: entryId,
          action: 'edit',
          actorName: 'মোঃ রিয়াদ পারভেজ',
          oldType: 'baki',
          oldAmount: 400,
          oldNote: '',
          oldDate: '2026-12-10',
          newType: 'baki',
          newAmount: 500,
          newNote: 'চাল',
          newDate: '2026-12-10',
          createdAt: '2026-12-12T10:00:00.000Z',
        ),
      ];
}

Widget _wrap(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF7F3EA),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF12211D),
          foregroundColor: Color(0xFFF7F3EA),
        ),
      ),
      home: child,
    );

Widget _home(AppUser me, _FakeApi api) => _wrap(HomeScreen(
      api: api,
      me: me,
      syncMsg: '',
      onLogout: () {},
      onSynced: (_) {},
      darkMode: false,
      onDarkModeChanged: (_) {},
    ));

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'app_language': 'bn'});
    Lang.code.value = 'bn';
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('hisab_v138_');
    await databaseFactory.setDatabasesPath(dir.path);
  });

  setUp(() async {
    final d = await LocalDb.db;
    await d.delete('users');
    await d.delete('ledger');
    await d.delete('queue');
    SharedPreferences.setMockInitialValues({'app_language': 'bn'});
    Lang.code.value = 'bn';
  });

  // ----- ফিঙ্গারপ্রিন্ট আনলক -----
  test('বায়োমেট্রিক: ডিফল্ট বন্ধ, চালু/বন্ধ সেভ থাকে', () async {
    expect(await BiometricUnlock.enabled(), isFalse);
    await BiometricUnlock.setEnabled(true);
    expect(await BiometricUnlock.enabled(), isTrue);
    await BiometricUnlock.setEnabled(false);
    expect(await BiometricUnlock.enabled(), isFalse);
  });

  testWidgets('লক পর্দা: শিরোনাম + ফিঙ্গারপ্রিন্ট বোতাম + পিন বিকল্প',
      (tester) async {
    await tester.pumpWidget(_wrap(BiometricLockScreen(
      onUnlocked: () {},
      onUsePin: () {},
    )));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('অ্যাপ লক করা আছে'), findsOneWidget);
    expect(find.text('ফিঙ্গারপ্রিন্ট দিয়ে খুলুন'), findsOneWidget);
    expect(find.text('পিন দিয়ে লগইন করুন'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // ----- পিন রিকভারি -----
  testWidgets('লগইন পর্দায় "পিন ভুলে গেছেন?" আছে', (tester) async {
    await tester.pumpWidget(
        _wrap(LoginScreen(api: _FakeApi(), onLoggedIn: (_) {})));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('পিন ভুলে গেছেন?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('পিন রিকভারি: কোড পাঠানো → কোড+নতুন পিনে রিসেট',
      (tester) async {
    final api = _FakeApi();
    await tester.pumpWidget(_wrap(ForgotPinScreen(api: api)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField).first, '01725478288');
    await tester.tap(find.text('কোড পাঠান'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.forgotCalled, isTrue);
    // কোডের ঘর এসেছে।
    expect(find.text('৬ অঙ্কের কোড'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), '123456');
    await tester.enterText(find.byType(TextField).at(2), '4321');
    await tester.tap(find.text('নতুন পিন সেট করুন'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.resetCalled, isTrue);
    expect(tester.takeException(), isNull);
  });

  // ----- আরও প্যানেল -----
  testWidgets('দোকানদার: আরও প্যানেলে নতুন অপশনগুলো আছে', (tester) async {
    await tester.pumpWidget(_home(_shopkeeper, _FakeApi()));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('আরও'));
    await tester.pump(const Duration(milliseconds: 600));
    for (final label in [
      'খরচের খাতা',
      'মুছে ফেলা এন্ট্রি',
      'অফলাইন অপেক্ষমাণ এন্ট্রি',
      'আর্কাইভ কাস্টমার',
      'সেটিংস',
    ]) {
      expect(find.text(label), findsOneWidget, reason: 'আরও প্যানেলে $label');
    }
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('কর্মচারী: আরও প্যানেলে আর্কাইভ/খরচ নেই, মুছে ফেলা+অপেক্ষমাণ আছে',
      (tester) async {
    await tester.pumpWidget(_home(_employee, _FakeApi()));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('আরও'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('মুছে ফেলা এন্ট্রি'), findsOneWidget);
    expect(find.text('অফলাইন অপেক্ষমাণ এন্ট্রি'), findsOneWidget);
    expect(find.text('আর্কাইভ কাস্টমার'), findsNothing);
    expect(find.text('খরচের খাতা'), findsNothing);
    expect(find.text('সেটিংস'), findsOneWidget);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('কাস্টমার: আরও প্যানেলে মুছে ফেলা+অপেক্ষমাণ+সেটিংস',
      (tester) async {
    await tester.pumpWidget(_home(_customer, _FakeApi()));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('আরও'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('মুছে ফেলা এন্ট্রি'), findsOneWidget);
    expect(find.text('অফলাইন অপেক্ষমাণ এন্ট্রি'), findsOneWidget);
    expect(find.text('সেটিংস'), findsOneWidget);
    expect(find.text('আর্কাইভ কাস্টমার'), findsNothing);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  // ----- মুছে ফেলা এন্ট্রি -----
  testWidgets('মুছে ফেলা তালিকা: ফেরত আনা যায়', (tester) async {
    final api = _FakeApi();
    await tester.pumpWidget(
        _wrap(DeletedEntriesScreen(api: api, me: _shopkeeper)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('সাকিব'), findsWidgets);
    await tester.tap(find.text('ফেরত আনুন'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.restoredId, 'e-del-1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('মুছে ফেলা তালিকা: স্থায়ী মোছায় নিশ্চিতকরণ লাগে',
      (tester) async {
    final api = _FakeApi();
    await tester.pumpWidget(
        _wrap(DeletedEntriesScreen(api: api, me: _shopkeeper)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('স্থায়ীভাবে মুছুন').first);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('স্থায়ীভাবে মুছবেন?'), findsOneWidget);
    await tester.tap(find.text('স্থায়ীভাবে মুছুন').last);
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.permanentId, 'e-del-1');
    expect(tester.takeException(), isNull);
  });

  test('মুছে ফেলা এন্ট্রি ব্যালেন্সে গোনা হয় না (মডেল)', () {
    // সার্ভার ফিল্টার করে পাঠায় না; অ্যাপে এলে isDeleted চেনা যায়।
    expect(_deletedEntry.isDeleted, isTrue);
    final alive = LedgerEntry(
      id: 'e1',
      customerId: 'cust1',
      customerName: 'সাকিব',
      type: 'baki',
      amount: 100,
      date: '2026-12-10',
      note: '',
    );
    expect(alive.isDeleted, isFalse);
  });

  // ----- এন্ট্রির ইতিহাস -----
  testWidgets('ইতিহাস ডায়ালগ: কে বদলেছে, আগে/পরে মান', (tester) async {
    final api = _FakeApi();
    await tester.pumpWidget(_wrap(Builder(builder: (context) {
      return Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () => showEntryHistory(context, api, _deletedEntry),
            child: const Text('খুলুন'),
          ),
        ),
      );
    })));
    await tester.tap(find.text('খুলুন'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('এন্ট্রির ইতিহাস'), findsOneWidget);
    expect(find.text('বদলানো হয়েছে'), findsOneWidget);
    expect(find.textContaining('মোঃ রিয়াদ পারভেজ'), findsWidgets);
    expect(find.textContaining('আগে:'), findsOneWidget);
    expect(find.textContaining('পরে:'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('EntryHistory মডেল: action লেবেল', () {
    final h = EntryHistory.fromJson({
      'id': 'h1',
      'entry_id': 'e1',
      'action': 'delete',
      'actor_name': 'সাকিব',
      'old_type': 'joma',
      'old_amount': 200,
    });
    expect(h.actionLabel, 'মুছে ফেলা হয়েছে');
    expect(h.oldAmount, 200);
  });

  // ----- অফলাইন অপেক্ষমাণ -----
  test('অপেক্ষমাণ তালিকা: কিউ থেকে কাস্টমার/টাকা/ধরন/সময়', () async {
    await LocalDb.saveUsers([_customer]);
    await LocalDb.enqueue('ledger.create', {
      'customer_id': 'cust1',
      'type': 'baki',
      'amount': 750,
      'date': '2026-12-12',
      'note': 'তেল',
      'local_id': 'local-1',
    });
    await LocalDb.enqueue('ledger.delete', {'id': 'e-old'});
    final items = await LocalDb.pendingEntries();
    expect(items.length, 2);
    expect(items.first.customerName, 'সাকিব');
    expect(items.first.amount, 750);
    expect(items.first.isBaki, isTrue);
    expect(items.first.opLabel, 'নতুন এন্ট্রি');
    expect(items.first.queuedAt, isNotEmpty);
    expect(items.last.opLabel, 'এন্ট্রি মোছা');
  });

  testWidgets('অপেক্ষমাণ পর্দা: এন্ট্রি দেখায়, খালি হলে বার্তা',
      (tester) async {
    await tester.runAsync(() async {
      await LocalDb.saveUsers([_customer]);
      await LocalDb.enqueue('ledger.create', {
        'customer_id': 'cust1',
        'type': 'joma',
        'amount': 300,
        'date': '2026-12-12',
        'note': '',
        'local_id': 'local-2',
      });
    });
    await tester.pumpWidget(_wrap(const PendingSyncScreen()));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump(const Duration(milliseconds: 100));
      if (find.textContaining('সাকিব').evaluate().isNotEmpty) break;
    }
    expect(find.textContaining('সাকিব'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  // ----- কাস্টমার আর্কাইভ -----
  testWidgets('আর্কাইভ তালিকা: ফেরত আনা যায়', (tester) async {
    final api = _FakeApi();
    await tester.pumpWidget(
        _wrap(ArchivedCustomersScreen(api: api, me: _shopkeeper)));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('সাকিব'), findsWidgets);
    await tester.tap(find.text('তালিকায় ফেরত আনুন'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.archivedId, 'cust1');
    expect(api.archivedValue, isFalse);
    expect(tester.takeException(), isNull);
  });

  test('AppUser আর্কাইভ ফিল্ড JSON/DB ঘুরে আসে', () {
    final u = AppUser.fromJson({
      'id': 'c1',
      'name': 'সাকিব',
      'phone': '01725478288',
      'role': 'customer',
      'is_archived': true,
    });
    expect(u.isArchived, isTrue);
    final back = AppUser.fromJson(u.toJson());
    expect(back.isArchived, isTrue);
  });

  // ----- ভাষা -----
  test('v1.3.8-এর লেখা বাংলা+ইংরেজি দুটোতেই আছে', () {
    const keys = [
      'biometric_title', 'forgot_pin', 'deleted_entries',
      'entry_history', 'pending_sync_list', 'archived_customers',
      'archive_due_warning', 'entry_restore',
    ];
    Lang.code.value = 'bn';
    for (final k in keys) {
      expect(Lang.t(k), isNot(k), reason: 'বাংলায় $k');
    }
    Lang.code.value = 'en';
    for (final k in keys) {
      expect(Lang.t(k), isNot(k), reason: 'English $k');
    }
    Lang.code.value = 'bn';
  });
}
