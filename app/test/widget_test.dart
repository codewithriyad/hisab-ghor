// হিসাব ঘর — ছোট ইউনিট টেস্ট (বাংলা সংখ্যা/টাকা ফরম্যাট, ফোর্স আপডেটের সংস্করণ তুলনা)।
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_ghor/models.dart';
import 'package:hisab_ghor/score.dart';
import 'package:hisab_ghor/sms_payment.dart';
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
}
