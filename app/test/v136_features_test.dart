import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_ghor/entry_search.dart';
import 'package:hisab_ghor/models.dart';
import 'package:hisab_ghor/utils.dart';

LedgerEntry entry({
  String type = 'baki',
  double amount = 500,
  String date = '2026-12-08',
  String note = 'চালের বস্তা',
  String? paymentMethod,
  String customerName = 'Sakib Al Hasan',
  String? customerPhone = '01725478288',
}) =>
    LedgerEntry(
      id: 'e1',
      customerId: 'c1',
      customerName: customerName,
      customerPhone: customerPhone,
      type: type,
      amount: amount,
      date: date,
      note: note,
      paymentMethod: paymentMethod,
    );

void main() {
  group('normalizeBdPhone — কন্টাক্টের নম্বর পরিষ্কার', () {
    test('+880 থাকলে 01 আকারে আসে', () {
      expect(normalizeBdPhone('+8801725478288'), '01725478288');
      expect(normalizeBdPhone('+880 1725-478288'), '01725478288');
    });
    test('880 / 00880 থাকলেও ঠিক হয়', () {
      expect(normalizeBdPhone('8801725478288'), '01725478288');
      expect(normalizeBdPhone('008801725478288'), '01725478288');
    });
    test('সাধারণ নম্বর যেমন আছে তেমনই', () {
      expect(normalizeBdPhone('01725478288'), '01725478288');
      expect(normalizeBdPhone('01725 478 288'), '01725478288');
    });
    test('শুরুতে 0 না থাকলে 0 বসে', () {
      expect(normalizeBdPhone('1725478288'), '01725478288');
    });
    test('বাংলা অঙ্কের নম্বরও চলবে', () {
      expect(normalizeBdPhone('০১৭২৫৪৭৮২৮৮'), '01725478288');
    });
    test('নম্বর না থাকলে ফাঁকা', () {
      expect(normalizeBdPhone(''), '');
      expect(normalizeBdPhone('নম্বর নেই'), '');
    });
  });

  group('entryMatchesQuery — এন্ট্রি খোঁজা', () {
    test('ইংরেজি অঙ্কে অঙ্ক মেলে', () {
      expect(entryMatchesQuery(entry(), '500'), isTrue);
      expect(entryMatchesQuery(entry(), '600'), isFalse);
    });
    test('বাংলা অঙ্কে লিখলেও মেলে', () {
      expect(entryMatchesQuery(entry(), '৫০০'), isTrue);
      expect(entryMatchesQuery(entry(amount: 1250), '১২৫০'), isTrue);
      expect(entryMatchesQuery(entry(amount: 1250), '1,250'), isTrue);
    });
    test('নোট দিয়ে মেলে', () {
      expect(entryMatchesQuery(entry(), 'চালের'), isTrue);
      expect(entryMatchesQuery(entry(), 'তেল'), isFalse);
    });
    test('তারিখ দিয়ে মেলে (দুই আকারেই)', () {
      expect(entryMatchesQuery(entry(), '08/12/2026'), isTrue);
      expect(entryMatchesQuery(entry(), '০৮/১২'), isTrue);
      expect(entryMatchesQuery(entry(), '2026-12'), isTrue);
      expect(entryMatchesQuery(entry(), '09/12'), isFalse);
    });
    test('নাম ও নম্বর দিয়ে মেলে', () {
      expect(entryMatchesQuery(entry(), 'sakib'), isTrue);
      expect(entryMatchesQuery(entry(), 'Sakib'), isTrue);
      expect(entryMatchesQuery(entry(), '0172547'), isTrue);
      expect(entryMatchesQuery(entry(), '০১৭২৫'), isTrue);
    });
    test('বাকি/জমা শব্দে মেলে', () {
      expect(entryMatchesQuery(entry(type: 'baki'), 'বাকি'), isTrue);
      expect(entryMatchesQuery(entry(type: 'baki'), 'জমা'), isFalse);
      expect(
          entryMatchesQuery(entry(type: 'joma', paymentMethod: 'bkash'),
              'বিকাশ'),
          isTrue);
    });
    test('একাধিক শব্দ — সবগুলোই মিলতে হবে', () {
      expect(entryMatchesQuery(entry(), 'sakib ৫০০'), isTrue);
      expect(entryMatchesQuery(entry(), 'sakib 600'), isFalse);
    });
    test('ফাঁকা খোঁজায় সব আসে', () {
      expect(entryMatchesQuery(entry(), ''), isTrue);
      expect(entryMatchesQuery(entry(), '  '), isTrue);
    });
  });

  group('normalizeDigits', () {
    test('বাংলা অঙ্ক লাতিন হয়, বাকিটা থাকে', () {
      expect(normalizeDigits('০৮/১২/২০২৬'), '08/12/2026');
      expect(normalizeDigits('টাকা ৫০০'), 'টাকা 500');
    });
  });
}
