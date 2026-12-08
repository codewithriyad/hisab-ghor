// হিসাব ঘর — ছোট ইউনিট টেস্ট (বাংলা সংখ্যা/টাকা ফরম্যাট, ফোর্স আপডেটের সংস্করণ তুলনা)।
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_ghor/api.dart';
import 'package:hisab_ghor/app_installer.dart';
import 'package:hisab_ghor/certificate_screen.dart';
import 'package:hisab_ghor/lang.dart';
import 'package:hisab_ghor/models.dart';
import 'package:hisab_ghor/score.dart';
import 'package:hisab_ghor/sms_payment.dart';
import 'package:hisab_ghor/sms_service.dart';
import 'package:hisab_ghor/update_check.dart';
import 'package:hisab_ghor/utils.dart';

LedgerEntry _e(String type, double amount, String date) => LedgerEntry(
      id: '${type}_${date}_$amount',
      customerId: 'c1',
      customerName: 'সাকিব',
      type: type,
      amount: amount,
      date: date,
      note: '',
    );

// SMS Ref-মেলানোর টেস্টের কাস্টমার (নাম বাংলা+ইংরেজি মেশানো)।
final _smsCustomers = [
  AppUser(id: 'c1', name: 'সাকিব আল হাসান', phone: '01725478288', role: 'customer'),
  AppUser(id: 'c2', name: 'Sakib Ahmed', phone: '01711111111', role: 'customer'),
  AppUser(id: 'c3', name: 'মোঃ রহিম উদ্দিন', phone: '01722222222', role: 'customer'),
  AppUser(id: 'c4', name: 'Karim Uddin', phone: '01733333333', role: 'customer'),
  AppUser(id: 'c5', name: 'Sakib Rahman', phone: '01744444444', role: 'customer'),
  AppUser(id: 'c6', name: 'সাকিব হোসেন', phone: '01755555555', role: 'customer'),
];

void main() {
  test('বাংলা সংখ্যা ও টাকা', () {
    expect(bn('123'), '১২৩');
    expect(bn('08/12/2026'), '০৮/১২/২০২৬');
    expect(taka(500), '৳৫০০');
    expect(taka(123456), '৳১২৩,৪৫৬');
  });

  test('ফোর্স আপডেটের সংস্করণ তুলনা', () {
    expect(UpdateChecker.isNewer('v1.2.0', '1.1.0'), true);
    expect(UpdateChecker.isNewer('v1.1.1', '1.1.0'), true);
    expect(UpdateChecker.isNewer('v2.0.0', '1.9.9'), true);
    expect(UpdateChecker.isNewer('v1.1.0', '1.1.0'), false);
    expect(UpdateChecker.isNewer('1.0.0', '1.1.0'), false);
    expect(UpdateChecker.isNewer('v1.10.0', '1.9.0'), true);
  });

  test('সার্ভার ভার্সন জবাব পার্স (/api/version)', () {
    final upd = UpdateChecker.fromServerJson(
        {'version': '1.3.1', 'apk_url': 'https://example.com/x.apk'}, '1.3.0');
    expect(upd?['version'], 'v1.3.1');
    expect(upd?['url'], 'https://example.com/x.apk');
    // নতুন না থাকলে null
    expect(
        UpdateChecker.fromServerJson(
            {'version': '1.3.0', 'apk_url': 'https://example.com/x.apk'},
            '1.3.0'),
        null);
    // apk লিংক না থাকলে null (GitHub ফলব্যাক নেবে)
    expect(UpdateChecker.fromServerJson({'version': '1.3.1'}, '1.3.0'), null);
    // সার্ভার origin: /api বাদ যায়
    expect(UpdateChecker.serverOrigin('https://hisabghor.swaptechbd.com/api'),
        'https://hisabghor.swaptechbd.com');
    expect(UpdateChecker.serverOrigin('https://hisabghor.swaptechbd.com/api/'),
        'https://hisabghor.swaptechbd.com');
  });

  test('SMS পার্সার — বিকাশে টাকা পাওয়া', () {
    final p = SmsPayment.parse(
      address: 'bKash',
      body:
          'You have received Tk 500.00 from 01725478288. Ref: 9HX123ABC. Balance Tk 1,250.00. TrxID 9HX123ABC',
      dateMs: 1765200000000,
      smsId: '1',
    );
    expect(p, isNotNull);
    expect(p!.amount, 500);
    expect(p.method, 'bkash');
    expect(p.senderPhone, '01725478288');
  });

  test('SMS পার্সার — নগদে ক্যাশ ইন (+880 নম্বর)', () {
    final p = SmsPayment.parse(
      address: 'Nagad',
      body:
          'Cash In Tk 1,000.00 from +8801712345678 successful. Your Nagad balance is Tk 5,000.',
      dateMs: 1765200000000,
      smsId: '2',
    );
    expect(p, isNotNull);
    expect(p!.amount, 1000);
    expect(p.method, 'nagad');
    expect(p.senderPhone, '01712345678');
  });

  test('SMS পার্সার — বাংলা অঙ্কের পরিমাণ', () {
    final p = SmsPayment.parse(
      address: 'bKash',
      body: 'You have received Tk ৫০০.০০ from 01725478288. Ref: ABC.',
      dateMs: 1765200000000,
      smsId: '3',
    );
    expect(p, isNotNull);
    expect(p!.amount, 500);
  });

  test('SMS পার্সার — টাকা পাঠানোর SMS বাদ', () {
    // "Sent" — টাকা পাওয়া নয়, পার্স হবে না।
    final p = SmsPayment.parse(
      address: 'bKash',
      body:
          'Send Money Tk 200.00 to 01725478288 successful. TrxID ABC123. Fee Tk 0.00.',
      dateMs: 1765200000000,
      smsId: '4',
    );
    expect(p, isNull);
  });

  test('SMS পার্সার — অন্য SMS বাদ (ব্যাংক/OTP)', () {
    final p = SmsPayment.parse(
      address: 'bKash',
      body: 'Your bKash OTP is 123456. Do not share it with anyone.',
      dateMs: 1765200000000,
      smsId: '5',
    );
    expect(p, isNull);
    final q = SmsPayment.parse(
      address: '16247',
      body: 'Your AB Bank account has been credited with Tk 5,000.',
      dateMs: 1765200000000,
      smsId: '6',
    );
    expect(q, isNull);
  });

  test('SMS পার্সার — ফোন নম্বর স্বাভাবিক করা', () {
    expect(SmsPayment.normalizePhone('+8801712345678'), '01712345678');
    expect(SmsPayment.normalizePhone('8801712345678'), '01712345678');
    expect(SmsPayment.normalizePhone('01712345678'), '01712345678');
    expect(SmsPayment.normalizePhone('1712345678'), '01712345678');
    expect(SmsPayment.normalizePhone('০১৭১২৩৪৫৬৭৮'), '01712345678');
    expect(SmsPayment.normalizePhone('01234567890'), isNull);
    expect(SmsPayment.normalizePhone('abc'), isNull);
  });

  test('SMS পার্সার — Ref-এ নাম (বিকাশ)', () {
    final p = SmsPayment.parse(
      address: 'bKash',
      body:
          'You have received Tk 500.00 from 01725478288. Ref: Sakib. TrxID 9HX123ABC. Balance Tk 1,250.00.',
      dateMs: 1765200000000,
      smsId: '10',
    );
    expect(p, isNotNull);
    expect(p!.reference, 'Sakib');
    expect(p.amount, 500);
  });

  test('SMS পার্সার — Ref-এ বাংলা পুরো নাম (নগদ)', () {
    final p = SmsPayment.parse(
      address: 'Nagad',
      body:
          'You have received Tk 1,000.00 from 01712345678. Ref: সাকিব আল হাসান. Txn ID 12345.',
      dateMs: 1765200000000,
      smsId: '11',
    );
    expect(p, isNotNull);
    expect(p!.reference, 'সাকিব আল হাসান');
    expect(p.method, 'nagad');
  });

  test('SMS পার্সার — Ref-এ নাম, দাঁড়ি ছাড়া TrxID-এর আগে', () {
    final p = SmsPayment.parse(
      address: 'bKash',
      body:
          'You have received Tk 200.00 from 01725478288 Ref Sakib Al Hasan TrxID 9HX999. Balance Tk 300.00.',
      dateMs: 1765200000000,
      smsId: '12',
    );
    expect(p, isNotNull);
    expect(p!.reference, 'Sakib Al Hasan');
  });

  test('SMS পার্সার — Ref নম্বর/কোড হলে নাম নয়', () {
    final p = SmsPayment.parse(
      address: 'bKash',
      body:
          'You have received Tk 500.00 from 01725478288. Ref: 9HX123ABC. Balance Tk 1,250.00.',
      dateMs: 1765200000000,
      smsId: '13',
    );
    expect(p, isNotNull);
    expect(p!.reference, '9HX123ABC');
    // কোড কোনো কাস্টমারের নামের সাথে মেলে না।
    expect(SmsPayments.matchCustomersByRef(p.reference, _smsCustomers),
        isEmpty);
  });

  test('SMS পার্সার — Ref না থাকলে null', () {
    final p = SmsPayment.parse(
      address: 'bKash',
      body:
          'You have received Tk 500.00 from 01725478288. TrxID 9HX123ABC. Balance Tk 1,250.00.',
      dateMs: 1765200000000,
      smsId: '14',
    );
    expect(p, isNotNull);
    expect(p!.reference, isNull);
  });

  test('SMS পার্সার — বিকাশ/নগদ ছাড়া SMS বাদ', () {
    // ব্যাংকের SMS — ঠিকানাও ব্যাংক, লেখায় ব্র্যান্ড নেই।
    expect(
        SmsPayment.parse(
          address: '16247',
          body: 'Your AB Bank account has been credited with Tk 5,000.',
          dateMs: 1765200000000,
          smsId: '15',
        ),
        isNull);
    // OTP — received নেই, OTP আছে।
    expect(
        SmsPayment.parse(
          address: 'bKash',
          body: 'Your bKash OTP is 123456. Do not share it with anyone.',
          dateMs: 1765200000000,
          smsId: '16',
        ),
        isNull);
    // ব্যাংকের SMS-এ ব্র্যান্ডের নাম থাকলেও পাঠানো নম্বর নেই → বাদ।
    expect(
        SmsPayment.parse(
          address: '16247',
          body: 'You have received Tk 5,000.00 via bKash to your bank account.',
          dateMs: 1765200000000,
          smsId: '17',
        ),
        isNull);
    // ঠিকানার ছোট-বড় হাতের পার্থক্য ধরা হয় না।
    final p = SmsPayment.parse(
      address: 'BKASH',
      body: 'You have received Tk 100.00 from 01725478288. TrxID X.',
      dateMs: 1765200000000,
      smsId: '18',
    );
    expect(p, isNotNull);
    expect(p!.method, 'bkash');
  });

  test('Ref মেলানো — পুরো নাম হুবহু মিল', () {
    final m =
        SmsPayments.matchCustomersByRef('সাকিব আল হাসান', _smsCustomers);
    expect(m.map((c) => c.id), ['c1']);
    final n = SmsPayments.matchCustomersByRef('Sakib Ahmed', _smsCustomers);
    expect(n.map((c) => c.id), ['c2']);
  });

  test('Ref মেলানো — প্রথম নামে একাধিক মিল', () {
    // ইংরেজি "Sakib" — দুই ইংরেজি সাকিব মিলবে, বাংলা সাকিব মিলবে না।
    final m = SmsPayments.matchCustomersByRef('Sakib', _smsCustomers);
    expect(m.map((c) => c.id).toSet(), {'c2', 'c5'});
    // বাংলা "সাকিব" — দুই বাংলা সাকিব মিলবে।
    final n = SmsPayments.matchCustomersByRef('সাকিব', _smsCustomers);
    expect(n.map((c) => c.id).toSet(), {'c1', 'c6'});
    // ছোট হাতেও মিলবে।
    final o = SmsPayments.matchCustomersByRef('SAKIB', _smsCustomers);
    expect(o.map((c) => c.id).toSet(), {'c2', 'c5'});
  });

  test('Ref মেলানো — একক মিল (প্রথম নাম/দ্বিতীয় শব্দ)', () {
    expect(
        SmsPayments.matchCustomersByRef('Karim', _smsCustomers)
            .map((c) => c.id),
        ['c4']);
    // "মোঃ রহিম উদ্দিন"-এর চেনা শব্দ রহিম — মোঃ দিয়ে মিলবে না।
    // (Ref-ও বাংলায় হতে হবে — নাম বাংলায় সেভ করা।)
    expect(
        SmsPayments.matchCustomersByRef('রহিম', _smsCustomers)
            .map((c) => c.id),
        ['c3']);
    expect(SmsPayments.matchCustomersByRef('Md', _smsCustomers), isEmpty);
    expect(SmsPayments.matchCustomersByRef('মোঃ', _smsCustomers), isEmpty);
  });

  test('Ref মেলানো — কোনো মিল নেই', () {
    expect(SmsPayments.matchCustomersByRef('Jamal', _smsCustomers), isEmpty);
    expect(SmsPayments.matchCustomersByRef('baki', _smsCustomers), isEmpty);
    expect(SmsPayments.matchCustomersByRef(null, _smsCustomers), isEmpty);
    expect(SmsPayments.matchCustomersByRef('', _smsCustomers), isEmpty);
  });

  test('পেমেন্ট মেলানো — নম্বর মিললে Ref দেখা হয় না', () {
    final p = SmsPayment.parse(
      address: 'bKash',
      body:
          'You have received Tk 500.00 from 01725478288. Ref: Karim. TrxID X.',
      dateMs: 1765200000000,
      smsId: '20',
    )!;
    final d = SmsPayments.matchPayment(p, _smsCustomers);
    expect(d, isNotNull);
    expect(d!.customer!.id, 'c1'); // নম্বর c1-এর, Ref-এর Karim নয়
    expect(d.matchSource, 'phone');
  });

  test('পেমেন্ট মেলানো — নম্বর না মিললে Ref-এর নামে', () {
    final p = SmsPayment.parse(
      address: 'bKash',
      body:
          'You have received Tk 500.00 from 01999999999. Ref: Karim. TrxID X.',
      dateMs: 1765200000000,
      smsId: '21',
    )!;
    final d = SmsPayments.matchPayment(p, _smsCustomers);
    expect(d, isNotNull);
    expect(d!.customer!.id, 'c4');
    expect(d.matchSource, 'ref');
    expect(d.payment.reference, 'Karim');
  });

  test('পেমেন্ট মেলানো — একাধিক মিললে প্রার্থী তালিকা', () {
    final p = SmsPayment.parse(
      address: 'Nagad',
      body:
          'You have received Tk 500.00 from 01999999999. Ref: Sakib. Txn ID X.',
      dateMs: 1765200000000,
      smsId: '22',
    )!;
    final d = SmsPayments.matchPayment(p, _smsCustomers);
    expect(d, isNotNull);
    expect(d!.customer, isNull);
    expect(d.candidates.map((c) => c.id).toSet(), {'c2', 'c5'});
    expect(d.matchSource, 'ref');
  });

  test('পেমেন্ট মেলানো — কিছু না মিললে null (সম্পূর্ণ উপেক্ষা)', () {
    final p = SmsPayment.parse(
      address: 'bKash',
      body:
          'You have received Tk 500.00 from 01999999999. Ref: Jamal. TrxID X.',
      dateMs: 1765200000000,
      smsId: '23',
    )!;
    expect(SmsPayments.matchPayment(p, _smsCustomers), isNull);
    // Ref কোড হলেও কোনো মিল নেই → null।
    final q = SmsPayment.parse(
      address: 'bKash',
      body:
          'You have received Tk 500.00 from 01999999999. Ref: 9HX123ABC. TrxID X.',
      dateMs: 1765200000000,
      smsId: '24',
    )!;
    expect(SmsPayments.matchPayment(q, _smsCustomers), isNull);
  });

  test('আচরণ স্কোর — এন্ট্রি নেই তো null', () {
    expect(CustomerScore.compute([]), isNull);
  });

  test('আচরণ স্কোর — সব শোধ করলে বেশি', () {
    final s = CustomerScore.compute([
      _e('baki', 500, '2026-11-01'),
      _e('joma', 500, '2026-11-05'),
    ], now: DateTime(2026, 12, 8));
    expect(s, isNotNull);
    expect(s!.score, greaterThanOrEqualTo(80));
    expect(s.labelKey, 'score_good');
    expect(s.avgPayDays, closeTo(4, 0.01));
    expect(s.totalPaid, 500);
    expect(s.totalBaki, 500);
  });

  test('আচরণ স্কোর — কিছুই শোধ না করলে কম', () {
    final s = CustomerScore.compute([
      _e('baki', 1000, '2026-10-01'),
    ], now: DateTime(2026, 12, 8));
    expect(s, isNotNull);
    expect(s!.score, lessThan(50));
    expect(s.labelKey, 'score_late');
    expect(s.avgPayDays, -1);
    expect(s.overdueDays, 68);
  });

  test('আচরণ স্কোর — অর্ধেক শোধ, সাম্প্রতিক জমা', () {
    final s = CustomerScore.compute([
      _e('baki', 1000, '2026-11-01'),
      _e('joma', 500, '2026-12-01'),
    ], now: DateTime(2026, 12, 8));
    expect(s, isNotNull);
    // শোধের ভাগ ৫০% (২৫ পয়েন্ট) + সাম্প্রতিক জমা ২০ = অন্তত ৪৫।
    expect(s!.score, greaterThanOrEqualTo(45));
    expect(s.totalPaid, 500);
    expect(s.overdueDays, 37);
  });

  test('দোকান কোড normalize — ড্যাশ/ছোট হাত/ফাঁকা সব এক', () {
    expect(normalizeShopCode('HG-4821'), 'HG-4821');
    expect(normalizeShopCode('hg4821'), 'HG-4821');
    expect(normalizeShopCode('HG 4821'), 'HG-4821');
    expect(normalizeShopCode('  hg-4821  '), 'HG-4821');
    expect(normalizeShopCode('HG-482'), isNull);
    expect(normalizeShopCode('HG-48212'), isNull);
    expect(normalizeShopCode(''), isNull);
    expect(normalizeShopCode('HG-ABCD'), isNull);
  });

  test('ভেরিফাইড হতে বাকি মাস — টানা ব্যবহার (streak) শুরু থেকে', () {
    final now = DateTime.now();
    // ২০০ দিনের বেশি টানা ব্যবহার — ৬ মাস পূর্ণ।
    final old = AppUser(
        id: 's1',
        name: 'দোকান',
        phone: '01700000000',
        role: 'shopkeeper',
        usageStreakStart:
            now.subtract(const Duration(days: 200)).toIso8601String());
    expect(old.monthsToVerified, 0);
    // প্রায় ১ মাস টানা ব্যবহার — আর ৫ মাস।
    final recent = AppUser(
        id: 's2',
        name: 'দোকান',
        phone: '01700000001',
        role: 'shopkeeper',
        usageStreakStart:
            now.subtract(const Duration(days: 40)).toIso8601String());
    expect(recent.monthsToVerified, 5);
    // streak না থাকলে অ্যাকাউন্ট খোলার দিন থেকে।
    final noStreak = AppUser(
        id: 's3',
        name: 'দোকান',
        phone: '01700000002',
        role: 'shopkeeper',
        createdAt: now.subtract(const Duration(days: 40)).toIso8601String());
    expect(noStreak.monthsToVerified, 5);
    // কিছুই না থাকলে ৬ মাস।
    const fresh = AppUser(
        id: 's4', name: 'দোকান', phone: '01700000003', role: 'shopkeeper');
    expect(fresh.monthsToVerified, 6);
  });

  test('AppUser দোকান কোড / ভেরিফাইড JSON রাউন্ড-ট্রিপ', () {
    const u = AppUser(
        id: 's1',
        name: 'দোকান',
        phone: '01700000000',
        role: 'shopkeeper',
        shopCode: 'HG-4821',
        isVerified: true,
        verifiedAt: '2026-12-08T00:00:00.000Z',
        usageStreakStart: '2026-06-01T00:00:00.000Z');
    final back = AppUser.fromJson(u.toJson());
    expect(back.shopCode, 'HG-4821');
    expect(back.isVerified, true);
    expect(back.verifiedAt, '2026-12-08T00:00:00.000Z');
    expect(back.usageStreakStart, '2026-06-01T00:00:00.000Z');
  });

  test('AppUser প্রোফাইল ছবির URL রাউন্ড-ট্রিপ', () {
    // সার্ভার userJson-এ photo_url দেয় (ছবি থাকলে), নাহলে null।
    final u = AppUser.fromJson({
      'id': 'c1',
      'name': 'সাকিব',
      'phone': '01725478288',
      'role': 'customer',
      'photo_url': '/api/users/c1/photo',
      'has_photo': true,
    });
    expect(u.photoUrl, '/api/users/c1/photo');
    expect(AppUser.fromJson(u.toJson()).photoUrl, '/api/users/c1/photo');
    // ছবি না থাকলে null — অবতারে প্রথম অক্ষর দেখাবে।
    const noPhoto = AppUser(
        id: 'c2', name: 'রহিম', phone: '01700000000', role: 'customer');
    expect(noPhoto.photoUrl, isNull);
    expect(AppUser.fromJson(noPhoto.toJson()).photoUrl, isNull);
    // copyWithPhoto শুধু ছবি বদলায়, বাকি সব একই থাকে।
    final changed = noPhoto.copyWithPhoto('/api/users/c2/photo');
    expect(changed.photoUrl, '/api/users/c2/photo');
    expect(changed.name, 'রহিম');
    expect(changed.copyWithPhoto(null).photoUrl, isNull);
  });

  test('প্রোফাইল ছবির URL বানানো (ApiClient)', () {
    final api = ApiClient();
    expect(api.profilePhotoUrl('c1'),
        'https://hisabghor.swaptechbd.com/api/users/c1/photo');
    expect(api.proofImageUrl('e1'),
        'https://hisabghor.swaptechbd.com/api/entries/e1/proof');
  });

  test('সার্টিফিকেট নং', () {
    expect(certificateNumber(shopCode: 'HG-4821', verifiedDate: DateTime(2026, 12, 8)), 'HG-2026-4821');
    expect(certificateNumber(shopCode: 'hg-4821', verifiedDate: DateTime(2027, 1, 5)), 'HG-2027-4821');
    expect(certificateNumber(shopCode: null, verifiedDate: DateTime(2026, 6, 1)), 'HG-2026-0000');
  });

  test('বাংলা লম্বা তারিখ', () {
    expect(bnLongDate(DateTime(2026, 12, 8)), '৮ ডিসেম্বর ২০২৬');
  });

  // ইন-অ্যাপ আপডেটের ডাউনলোড — লোকাল সার্ভার থেকে APK নামিয়ে
  // ফাইলে লেখে, প্রোগ্রেস ১০০-তে পৌঁছায়; HTTP এররে ব্যতিক্রম।
  test('AppInstaller.downloadApk লোকাল সার্ভার থেকে নামায়', () async {
    final bytes = Uint8List.fromList(List.generate(100000, (i) => i % 256));
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) {
      req.response.headers.contentLength = bytes.length;
      req.response.add(bytes);
      req.response.close();
    });
    addTearDown(() => server.close(force: true));
    final progress = <int>[];
    final path = await AppInstaller.downloadApk(
      'http://127.0.0.1:${server.port}/hisab-ghor.apk',
      onProgress: progress.add,
    );
    final file = File(path);
    expect(await file.exists(), true);
    expect(await file.readAsBytes(), bytes);
    expect(progress.last, 100);
    expect(progress.first, greaterThan(0));
    await file.delete();
  });

  test('AppInstaller.downloadApk HTTP 404-এ ব্যতিক্রম ছোড়ে', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) {
      req.response.statusCode = 404;
      req.response.close();
    });
    addTearDown(() => server.close(force: true));
    await expectLater(
      AppInstaller.downloadApk(
        'http://127.0.0.1:${server.port}/missing.apk',
        onProgress: (_) {},
      ),
      throwsA(isA<HttpException>()),
    );
  });

  test('AppInstaller ডেস্কটপে ইনস্টল করতে পারে না (নেটিভ নেই)', () async {
    expect(await AppInstaller.canInstall(), false);
    expect(await AppInstaller.installApk('/tmp/নেই.apk'), false);
  });

  // ----- v1.3.4 বাগ ফিক্সের টেস্ট -----

  test('কাস্টমারের প্রথম পুরুষের ভাষা (বাকি নিলাম/জমা দিলাম)', () {
    final prev = Lang.code.value;
    Lang.code.value = 'bn';
    expect(Lang.t('baki_took_me'), 'বাকি নিলাম');
    expect(Lang.t('joma_gave_me'), 'জমা দিলাম');
    expect(Lang.t('how_paid_me'), 'কীভাবে জমা দিলাম?');
    // দোকানদারের ভাষা আগের মতোই।
    expect(Lang.t('baki_took'), 'বাকি নিলো');
    expect(Lang.t('joma_gave'), 'জমা দিলো');
    Lang.code.value = prev;
  });

  test('ApiException.sessionDead — শুধু 401/অ্যাকাউন্ট বন্ধেই লগআউট', () {
    expect(const ApiException(401, 'সেশন শেষ — আবার লগইন করুন').sessionDead, true);
    expect(const ApiException(403, 'অ্যাকাউন্ট বন্ধ আছে').sessionDead, true);
    expect(const ApiException(403, 'এই কাজের অধিকার নেই').sessionDead, false);
    expect(const ApiException(500, 'সার্ভার এরর').sessionDead, false);
    // পুরনো কলাররা '$e' দেখায় — মেসেজটাই আসতে হবে।
    expect('${const ApiException(401, 'লগইন প্রয়োজন')}', 'লগইন প্রয়োজন');
  });

  // ----- অগ্রিম (বেশি জমা) ফিক্সের টেস্ট -----

  test('অগ্রিম — বেশি জমা দিলে অগ্রিম প্লাসে, পরে বাকি নিলে আগে কাটে', () {
    // ব্যবহারকারীর স্ক্রিনশটের হিসাব: মোট বাকি ৫,৬৫৬, মোট জমা ৬,৬৫৫।
    final t = Totals.fromEntries([
      _e('baki', 5656, '2026-12-01'),
      _e('joma', 6655, '2026-12-08'),
    ]);
    expect(t.balance, -999);
    expect(t.hasAdvance, true);
    expect(t.advance, 999);
    // পরে ৫০০ বাকি নিলে অগ্রিম থেকে আগে কাটবে — বাকি ৪৯৯ অগ্রিম।
    final t2 = Totals.fromEntries([
      _e('baki', 5656, '2026-12-01'),
      _e('joma', 6655, '2026-12-08'),
      _e('baki', 500, '2026-12-09'),
    ]);
    expect(t2.balance, -499);
    expect(t2.advance, 499);
    // বাকি থাকলে অগ্রিম নেই; ঠিক শোধ হলেও অগ্রিম নেই।
    expect(const Totals(3580, 2000).hasAdvance, false);
    expect(const Totals(3580, 2000).advance, 0);
    expect(const Totals(2000, 2000).hasAdvance, false);
    expect(const Totals(2000, 2000).balance, 0);
  });

  test('balanceLabel — অগ্রিমে লেবেল বদলায়, অঙ্ক প্লাসে; ০-তে আগের মতো', () {
    final adv =
        balanceLabel(-999, dueLabel: 'বাকি আছে', advanceLabel: 'অগ্রিম আছে');
    expect(adv.label, 'অগ্রিম আছে');
    expect(adv.amount, 999);
    expect(adv.advance, true);
    final due =
        balanceLabel(1580, dueLabel: 'বাকি আছে', advanceLabel: 'অগ্রিম আছে');
    expect(due.label, 'বাকি আছে');
    expect(due.amount, 1580);
    expect(due.advance, false);
    final zero =
        balanceLabel(0, dueLabel: 'বাকি আছে', advanceLabel: 'অগ্রিম আছে');
    expect(zero.label, 'বাকি আছে');
    expect(zero.amount, 0);
    expect(zero.advance, false);
  });

  test('totalDueOf — শুধু বাকি যাদের যোগফল, অগ্রিম বাদ, ঋণাত্মক নয়', () {
    expect(totalDueOf([1580, -999, 500]), 2080);
    // একমাত্র কাস্টমার অগ্রিম দিলে হোমের মোট বাকি ০ — মাইনাস নয়।
    expect(totalDueOf([-999]), 0);
    expect(totalDueOf([0, -44]), 0);
    expect(totalDueOf(const <double>[]), 0);
  });

  test('অগ্রিমের lang লেবেল (বাংলা+ইংরেজি)', () {
    final prev = Lang.code.value;
    Lang.code.value = 'bn';
    expect(Lang.t('advance_due'), 'অগ্রিম আছে');
    expect(Lang.t('your_advance'), 'আপনার অগ্রিম');
    expect(Lang.t('advance_amount').replaceAll('{amount}', '৳৯৯৯'),
        'অগ্রিম ৳৯৯৯');
    expect(Lang.t('receipt_advance').replaceAll('{amount}', '৳৪৪'),
        'জমার পরের অগ্রিম: ৳৪৪');
    Lang.code.value = 'en';
    expect(Lang.t('advance_due'), 'Advance');
    expect(Lang.t('your_advance'), 'Your advance');
    Lang.code.value = prev;
  });

  test('তালিকার হিসাব সার্ভার থেকে — ক্যাশ ফাঁকা হলেও বাকি থাকলে পরিশোধ ব্যাজ নয়',
      () {
    LedgerEntry ce(String cid, String type, double amount,
            {bool pending = false}) =>
        LedgerEntry(
          id: '$cid-$type-$amount',
          customerId: cid,
          customerName: cid,
          type: type,
          amount: amount,
          date: '2026-12-08',
          note: '',
          pendingSync: pending,
        );
    // ব্যবহারকারীর স্ক্রিনশট: onik — মোট বাকি ২৮৮, মোট জমা ১৫৭,
    // বাকি আছে ১৩১। লোকাল ক্যাশ ফাঁকা (বিস্তারিতে ঢুকে মুছে
    // গিয়েছিল / নতুন লগইন) — তবু তালিকায় বাকিই দেখাবে।
    final server = [ce('onik', 'baki', 288), ce('onik', 'joma', 157)];
    final byCustomer = entriesByCustomer(server, const []);
    final t = Totals.fromEntries(byCustomer['onik']!);
    expect(t.balance, 131);
    expect(showPaidOffBadge(t, byCustomer.containsKey('onik')), false);
    // সত্যিই শোধ হলে ব্যাজ আসবে; লেনদেনই না থাকলে আসবে না।
    final paid =
        Totals.fromEntries([ce('x', 'baki', 100), ce('x', 'joma', 100)]);
    expect(showPaidOffBadge(paid, true), true);
    expect(showPaidOffBadge(const Totals(0, 0), false), false);
    // অগ্রিম থাকলে ব্যাজ নয় — অগ্রিমই দেখাবে।
    final adv =
        Totals.fromEntries([ce('y', 'baki', 100), ce('y', 'joma', 250)]);
    expect(adv.hasAdvance, true);
    expect(adv.advance, 150);
    expect(showPaidOffBadge(adv, true), false);
    // অফলাইনে বানানো পেন্ডিং এন্ট্রি হিসাবের মধ্যে থাকে;
    // সিঙ্ক হয়ে যাওয়া লোকাল এন্ট্রি দুইবার ধরা হয় না।
    final merged = Totals.fromEntries(entriesByCustomer(server, [
      ce('onik', 'joma', 31, pending: true),
      ce('onik', 'joma', 157),
    ])['onik']!);
    expect(merged.balance, 100);
  });
}
