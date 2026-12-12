/// v1.4.0 পরীক্ষা — অঙ্ক কথায়, ওজন, ভাংতি, একসাথে কাস্টমার
/// তালিকা পড়া, অফলাইন কাস্টমার/নোট মডেল, গোপনীয়তা পর্দা,
/// সাহায্য গাইড।
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_ghor/lang.dart';
import 'package:hisab_ghor/models.dart';
import 'package:hisab_ghor/privacy_screen.dart';
import 'package:hisab_ghor/utils.dart';
import 'package:hisab_ghor/v140_screens.dart';

void main() {
  setUp(() => Lang.code.value = 'bn');
  tearDown(() => Lang.code.value = 'bn');

  group('বাংলা অঙ্ক কথায়', () {
    test('একক ও দশক', () {
      expect(bnNumberWords(0), 'শূন্য');
      expect(bnNumberWords(1), 'এক');
      expect(bnNumberWords(9), 'নয়');
      expect(bnNumberWords(10), 'দশ');
      expect(bnNumberWords(19), 'ঊনিশ');
      expect(bnNumberWords(21), 'একুশ');
      expect(bnNumberWords(50), 'পঞ্চাশ');
      expect(bnNumberWords(99), 'নিরানব্বই');
    });
    test('শত', () {
      expect(bnNumberWords(100), 'একশত');
      expect(bnNumberWords(500), 'পাঁচশত');
      expect(bnNumberWords(250), 'দুইশত পঞ্চাশ');
      expect(bnNumberWords(999), 'নয়শত নিরানব্বই');
    });
    test('হাজার ও লাখ', () {
      expect(bnNumberWords(1000), 'এক হাজার');
      expect(bnNumberWords(1250), 'এক হাজার দুইশত পঞ্চাশ');
      expect(bnNumberWords(10000), 'দশ হাজার');
      expect(bnNumberWords(100000), 'এক লাখ');
      expect(bnNumberWords(250000), 'দুই লাখ পঞ্চাশ হাজার');
    });
    test('কোটি', () {
      expect(bnNumberWords(10000000), 'এক কোটি');
      expect(bnNumberWords(12345678),
          'এক কোটি তেইশ লাখ পঁয়তাল্লিশ হাজার ছয়শত আটাত্তর');
    });
    test('টাকা কথায় — রসিদের আকার', () {
      expect(takaInWords(500), 'পাঁচশত টাকা মাত্র');
      expect(takaInWords(0), 'শূন্য টাকা মাত্র');
      expect(takaInWords(10.50), 'দশ টাকা পঞ্চাশ পয়সা মাত্র');
      expect(takaInWords(1250), 'এক হাজার দুইশত পঞ্চাশ টাকা মাত্র');
    });
  });

  group('English amount in words', () {
    setUp(() => Lang.code.value = 'en');
    test('hundreds and thousands', () {
      expect(enNumberWords(500), 'five hundred');
      expect(enNumberWords(1250), 'one thousand two hundred fifty');
      expect(enNumberWords(100000), 'one lakh');
      expect(takaInWords(500), 'five hundred taka only');
      expect(takaInWords(10.50), 'ten taka fifty paisa only');
    });
  });

  group('ওজনের হিসাব', () {
    test('কেজি ও লিটার', () {
      expect(weightAmount(2.5, 'kg', 80), 200);
      expect(weightAmount(3, 'l', 60), 180);
    });
    test('গ্রাম ও মিলিলিটার', () {
      expect(weightAmount(500, 'g', 80), 40);
      expect(weightAmount(250, 'ml', 60), 15);
    });
    test('নোটের বিবরণ', () {
      expect(weightNote(2.5, 'kg', 80), '২.৫ কেজি × ৳৮০ = ৳২০০');
    });
  });

  group('ভাংতি হিসাব', () {
    test('ফেরত, কম, ঠিকঠাক', () {
      expect(changeDue(350, 500), 150);
      expect(changeDue(350, 200), -150);
      expect(changeDue(350, 350), 0);
    });
  });

  group('একসাথে কাস্টমারের তালিকা পড়া', () {
    test('নানা আকারের লাইন', () {
      final r = parseBulkCustomerLines(
          'রহিম 01712345678\nকরিম, 01812345678\n+8801912345678 সালাম\n'
          'ভুল লাইন\nরহিম আবার 01712345678\n');
      expect(r.people.length, 3);
      expect(r.people[0].name, 'রহিম');
      expect(r.people[0].phone, '01712345678');
      expect(r.people[2].phone, '01912345678');
      expect(r.invalid, 1);
      expect(r.duplicate, 1);
    });
    test('বাংলা অঙ্কের নম্বর', () {
      final r = parseBulkCustomerLines('রহিম ০১৭১২৩৪৫৬৭৮');
      expect(r.people.single.phone, '01712345678');
    });
    test('নাম না থাকলে নম্বরই নাম', () {
      final r = parseBulkCustomerLines('01712345678');
      expect(r.people.single.name, '01712345678');
    });
  });

  group('অফলাইন কাস্টমার ও নোট মডেল', () {
    test('অস্থায়ী আইডি চেনা যায়', () {
      const cust = AppUser(
          id: 'local-cust-123', name: 'রহিম', phone: '01712345678',
          role: 'customer');
      expect(cust.isLocalOnly, isTrue);
      const real = AppUser(
          id: 'abc-uuid', name: 'রহিম', phone: '01712345678',
          role: 'customer');
      expect(real.isLocalOnly, isFalse);
      expect(real.copyWithPhone('01812345678').phone, '01812345678');
      expect(real.copyWithPhone('01812345678').name, 'রহিম');
    });
    test('নোট মডেল', () {
      final n = UserNote.fromJson(
          {'id': 'local-note-1', 'body': 'কাল যেতে হবে'});
      expect(n.isLocalOnly, isTrue);
      expect(n.body, 'কাল যেতে হবে');
    });
    test('অপেক্ষমাণ তালিকায় কাস্টমার/নোটের লেবেল', () {
      final cust = PendingSyncEntry.fromQueueRow(
        {'id': 1, 'op': 'customer.create', 'created_at': ''},
        {'name': 'রহিম', 'phone': '01712345678'},
      );
      expect(cust.opLabel, 'নতুন কাস্টমার');
      expect(cust.customerName, 'রহিম');
      final note = PendingSyncEntry.fromQueueRow(
        {'id': 2, 'op': 'note.create', 'created_at': ''},
        {'body': 'কাল যেতে হবে'},
      );
      expect(note.opLabel, 'নতুন নোট');
      expect(note.customerName, 'কাল যেতে হবে');
    });
  });

  group('গোপনীয়তা পর্দা', () {
    testWidgets('ঢাকনায় শুধু অ্যাপের নাম, হিসাব নয়', (tester) async {
      await tester.pumpWidget(
          const MaterialApp(home: PrivacyCover()));
      expect(find.text('হিসাব ঘর'), findsOneWidget);
    });
    test('main.dart-এ ঢাকনা শুধু দেখার — লক যুক্তি আগের মতো', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src.contains('PrivacyCover'), isTrue);
      expect(src.contains('_maybeLock'), isTrue);
      expect(src.contains('_wasPaused'), isTrue);
      expect(src.contains('BiometricUnlock.lastAuthenticatedAt'), isTrue);
    });
  });

  group('সাহায্য গাইড', () {
    testWidgets('সব বিষয়, ভিডিও বোতাম আর ধাপ দেখায়', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: HelpScreen()));
      expect(find.text('কাস্টমার যোগ করা'), findsOneWidget);
      expect(find.text('অ্যাপ আপডেট'), findsOneWidget);
      await tester.tap(find.text('কাস্টমার যোগ করা'));
      await tester.pumpAndSettle();
      expect(find.text('ভিডিও দেখুন'), findsOneWidget);
      expect(find.textContaining('গ্রাহক'), findsWidgets);
    });
    test('ভিডিওর ঠিকানা ঠিক ফাইলের নামে', () {
      final src = File('lib/v140_screens.dart').readAsStringSync();
      for (final f in [
        'customer-add.mp4', 'entry.mp4', 'reminder.mp4',
        'backup.mp4', 'report.mp4', 'update.mp4',
      ]) {
        expect(src.contains(f), isTrue, reason: f);
      }
      expect(
          src.contains(
              'https://codewithriyad.github.io/hisab-ghor/help/'),
          isTrue);
    });
  });

  group('সার্ভারের নতুন অংশ (সোর্স যাচাই)', () {
    test('নোট, নম্বর বদল, অফলাইন সিঙ্ক', () {
      final src = File('../server/server.js').readAsStringSync();
      expect(src.contains('CREATE TABLE IF NOT EXISTS user_notes'), isTrue);
      expect(src.contains("app.get('/api/notes'"), isTrue);
      expect(src.contains("app.put('/api/customers/:id/phone'"), isTrue);
      expect(src.contains('offline_sync'), isTrue);
      // নোটের প্রতিটা রুটে নিজের user_id বাধ্যতামূলক
      expect(src.contains('WHERE id=\$2 AND user_id=\$3'), isTrue);
      expect(src.contains('WHERE id=\$1 AND user_id=\$2'), isTrue);
    });
  });
}
