// হিসাব ঘর — ছাপার পাতা (PDF) উইজেট টেস্ট।
// আলাদা ফাইলে রাখা হয়েছে: testWidgets চালু হলে TestWidgetsFlutterBinding
// সব HTTP অনুরোধ আটকে দেয় (400), তাতে widget_test.dart-এর আসল
// লোকাল-সার্ভার ডাউনলোড টেস্ট ভেঙে যেত।
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_ghor/lang.dart';
import 'package:hisab_ghor/models.dart';
import 'package:hisab_ghor/printable_views.dart';
import 'package:hisab_ghor/screens.dart';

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
  testWidgets('ডার্ক মোডেও হিসাবের PDF পাতায় সব লেখা গাঢ় রঙে থাকে',
      (tester) async {
    final prev = Lang.code.value;
    Lang.code.value = 'bn';
    addTearDown(() => Lang.code.value = prev);
    final customer = AppUser(
        id: 'c1', name: 'সাকিব আল হাসান', phone: '01725478288', role: 'customer');
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: ThemeMode.dark, // ডার্ক মোডেই PDF ফাঁকা যেত
      home: Scaffold(
        body: SingleChildScrollView(
          child: LedgerPdfView(
            customer: customer,
            entries: [
              _e('baki', 3580, '2026-12-01'),
              _e('joma', 2000, '2026-12-08'),
            ],
            shopName: 'Swap Tech',
            shopVerified: true,
          ),
        ),
      ),
    ));
    // হেডার: দোকানের নাম + কাস্টমারের নাম।
    expect(find.text('Swap Tech'), findsOneWidget);
    expect(find.textContaining('সাকিব আল হাসান'), findsOneWidget);
    // এন্ট্রি সারি + মোট হিসাব (নেট বকেয়া ৩,৫৮০ − ২,০০০ = ১,৫৮০)।
    expect(find.textContaining('৩,৫৮০'), findsWidgets);
    expect(find.textContaining('২,০০০'), findsWidgets);
    expect(find.textContaining('১,৫৮০'), findsOneWidget);
    // আসল বাগ: লেখার রঙ ক্রিম (পাতার রঙ) হয়ে যেত — এখন গাঢ় কালি।
    final shopText = tester.widget<Text>(find.text('Swap Tech'));
    expect(shopText.style?.color, const Color(0xFF12211D));
    for (final w in tester.widgetList<Text>(find.byType(Text))) {
      final c = w.style?.color;
      if (c != null) {
        expect(c, isNot(const Color(0xFFF7F3EA)),
            reason: 'ছাপার পাতায় ক্রিম লেখা থাকা যাবে না: "${w.data}"');
      }
    }
  });

  testWidgets('ডার্ক মোডে বাকির তালিকা ও রসিদের পাতায়ও লেখা থাকে',
      (tester) async {
    final prev = Lang.code.value;
    Lang.code.value = 'bn';
    addTearDown(() => Lang.code.value = prev);
    final customer = AppUser(
        id: 'c1', name: 'সাকিব আল হাসান', phone: '01725478288', role: 'customer');
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: ThemeMode.dark,
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(children: [
            ShopDueListPdfView(
              due: [(customer: customer, balance: 1580)],
              shopName: 'Swap Tech',
              shopVerified: true,
            ),
            ReceiptPdfView(
              shopName: 'Swap Tech',
              customer: customer,
              amount: 2000,
              method: 'cash',
              date: DateTime(2026, 12, 8),
              balanceAfter: 1580,
              shopVerified: true,
            ),
          ]),
        ),
      ),
    ));
    expect(find.text('Swap Tech'), findsNWidgets(2));
    expect(find.textContaining('সাকিব আল হাসান'), findsWidgets);
    expect(find.textContaining('১,৫৮০'), findsWidgets);
    for (final w in tester.widgetList<Text>(find.byType(Text))) {
      final c = w.style?.color;
      if (c != null) {
        expect(c, isNot(const Color(0xFFF7F3EA)),
            reason: 'ছাপার পাতায় ক্রিম লেখা থাকা যাবে না: "${w.data}"');
      }
    }
    });

  // ----- অগ্রিম (বেশি জমা) — PDF/রসিদে মাইনাস নয়, প্লাস -----

  testWidgets('হিসাবের PDF-এ অগ্রিম প্লাস অঙ্কে, মাইনাস বাকি নয়',
      (tester) async {
    final prev = Lang.code.value;
    Lang.code.value = 'bn';
    addTearDown(() => Lang.code.value = prev);
    final customer = AppUser(
        id: 'c1', name: 'সাকিব আল হাসান', phone: '01725478288', role: 'customer');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: LedgerPdfView(
            customer: customer,
            entries: [
              _e('baki', 5656, '2026-12-01'),
              _e('joma', 6655, '2026-12-08'),
            ],
            shopName: 'Swap Tech',
            shopVerified: true,
          ),
        ),
      ),
    ));
    // মোট সারিতে "অগ্রিম আছে: ৳৯৯৯" — "বাকি আছে: ৳-৯৯৯" নয়।
    expect(find.textContaining('অগ্রিম আছে'), findsOneWidget);
    expect(find.textContaining('৯৯৯'), findsOneWidget);
    expect(find.textContaining('বাকি আছে'), findsNothing);
    expect(find.textContaining('৳-'), findsNothing);
  });

  testWidgets('মাসিক PDF-এ নিট ঋণাত্মক হলে অগ্রিম প্লাস অঙ্কে',
      (tester) async {
    final prev = Lang.code.value;
    Lang.code.value = 'bn';
    addTearDown(() => Lang.code.value = prev);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: MonthlyPdfView(
            month: DateTime(2026, 12),
            entries: [
              _e('baki', 100, '2026-12-01'),
              _e('joma', 300, '2026-12-08'),
            ],
            shopName: 'Swap Tech',
            ownerName: 'মালিক',
          ),
        ),
      ),
    ));
    expect(find.textContaining('অগ্রিম'), findsOneWidget);
    expect(find.textContaining('২০০'), findsOneWidget);
    expect(find.textContaining('৳-'), findsNothing);
  });

  testWidgets('রসিদ PDF-এ জমার পরের অগ্রিম প্লাস অঙ্কে', (tester) async {
    final prev = Lang.code.value;
    Lang.code.value = 'bn';
    addTearDown(() => Lang.code.value = prev);
    final customer = AppUser(
        id: 'c1', name: 'সাকিব আল হাসান', phone: '01725478288', role: 'customer');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ReceiptPdfView(
            shopName: 'Swap Tech',
            customer: customer,
            amount: 50,
            method: 'cash',
            date: DateTime(2026, 12, 8),
            balanceAfter: -44,
          ),
        ),
      ),
    ));
    expect(find.textContaining('জমার পরের অগ্রিম: ৳৪৪'), findsOneWidget);
    expect(find.textContaining('৳-'), findsNothing);
  });

  testWidgets('জমার রসিদ ডায়ালগে অগ্রিম প্লাস অঙ্কে, মাইনাস নয়',
      (tester) async {
    final prev = Lang.code.value;
    Lang.code.value = 'bn';
    addTearDown(() => Lang.code.value = prev);
    final shop = AppUser(
        id: 's1',
        name: 'মালিক',
        phone: '01700000000',
        role: 'shopkeeper',
        shopName: 'Swap Tech');
    final customer = AppUser(
        id: 'c1', name: 'সাকিব আল হাসান', phone: '01725478288', role: 'customer');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => showReceiptDialog(
              context,
              shop: shop,
              customer: customer,
              amount: 50,
              method: 'cash',
              date: DateTime(2026, 12, 8),
              balanceAfter: -44,
            ),
            child: const Text('রসিদ'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('রসিদ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('জমার পরের অগ্রিম: ৳৪৪'), findsOneWidget);
    expect(find.textContaining('৳-'), findsNothing);
  });
}
