/// হিসাব ঘর — শেয়ার্ড হেলপার: বাংলা সংখ্যা, টাকা ও তারিখ ফরম্যাট।
/// ভাষা অনুযায়ী: 'bn' হলে বাংলা অঙ্ক (০-৯), 'en' হলে লাতিন অঙ্ক।
import 'lang.dart';

const _bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];

String bn(String input) {
  if (Lang.isEn) return input;
  final buf = StringBuffer();
  for (final ch in input.split('')) {
    final d = int.tryParse(ch);
    buf.write(d == null ? ch : _bnDigits[d]);
  }
  return buf.toString();
}

String bnNum(num value) => bn(value.toStringAsFixed(value % 1 == 0 ? 0 : 2));

/// বাংলা অঙ্ক (০-৯) লাতিন অঙ্কে বদলাও — খোঁজা/নম্বর মেলাতে।
/// বাকি অক্ষর যেমন আছে তেমনই থাকে।
String normalizeDigits(String input) {
  final buf = StringBuffer();
  for (final ch in input.split('')) {
    final i = _bnDigits.indexOf(ch);
    buf.write(i >= 0 ? '$i' : ch);
  }
  return buf.toString();
}

/// ফোনের কন্টাক্টের নম্বর বাংলাদেশি মোবাইলের আকারে (01XXXXXXXXX)
/// পরিষ্কার করো: +880/880/00880 থাকলে 0 দিয়ে শুরু, ফাঁকা/ড্যাশ/
/// বন্ধনী বাদ, বাংলা অঙ্কও চলবে। নম্বর না থাকলে ফাঁকা।
/// বাংলাদেশি মোবাইলের আকারে না মিললে শুধু অঙ্কগুলো ফেরায়
/// (দোকানদার ফর্মে দেখে ঠিক করে নিতে পারবে)।
String normalizeBdPhone(String raw) {
  var digits = normalizeDigits(raw).replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return '';
  if (digits.startsWith('00880')) digits = digits.substring(5);
  if (digits.startsWith('880') && digits.length == 13) {
    digits = '0${digits.substring(3)}';
  }
  if (digits.length == 10 && digits.startsWith('1')) digits = '0$digits';
  return digits;
}

/// টাকা: ৳১,২৩,৪৫৬ — হাজার বিভাজক ইংরেজি কমা দিয়ে, সংখ্যা বাংলায়।
String taka(num amount) {
  final neg = amount < 0;
  final parts = amount.abs().toStringAsFixed(0).split('');
  final out = <String>[];
  for (var i = 0; i < parts.length; i++) {
    final fromEnd = parts.length - i;
    if (i > 0 && fromEnd % 3 == 0) out.add(',');
    out.add(parts[i]);
  }
  return '৳${bn('${neg ? '-' : ''}${out.join()}')}';
}

/// তারিখ DD/MM/YYYY (বাংলা সংখ্যায়)।
String bnDate(DateTime d) =>
    bn('${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}');

/// ব্যালেন্স দেখানোর লেবেল + অঙ্ক — ঋণাত্মক ব্যালেন্স মানে
/// কাস্টমারের অগ্রিম: লেবেল বদলে অগ্রিমেরটা, অঙ্ক প্লাসে।
/// ব্যালেন্স ০ বা ধনাত্মক হলে আগের মতোই বাকির লেবেল।
({String label, double amount, bool advance}) balanceLabel(
  double balance, {
  required String dueLabel,
  required String advanceLabel,
}) =>
    balance < 0
        ? (label: advanceLabel, amount: -balance, advance: true)
        : (label: dueLabel, amount: balance, advance: false);

/// দোকানের মোট বাকি — শুধু যাদের বাকি আছে তাদের যোগফল।
/// কারো অগ্রিম অন্যের বাকি থেকে বাদ যাবে না, আর মোট
/// কখনো ঋণাত্মক হবে না।
double totalDueOf(Iterable<double> balances) =>
    balances.where((b) => b > 0).fold(0.0, (s, b) => s + b);

String isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseIso(String s) => DateTime.tryParse(s) ?? DateTime.now();

const _bnMonths = [
  'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
  'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর',
];

const _enMonths = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// মাসের নাম ভাষা অনুযায়ী: "ডিসেম্বর ২০২৫" / "December 2025"।
String bnMonthYear(DateTime d) => Lang.isEn
    ? '${_enMonths[d.month - 1]} ${d.year}'
    : '${_bnMonths[d.month - 1]} ${bn('${d.year}')}';

/// লম্বা তারিখ: "৮ ডিসেম্বর ২০২৬" / "8 December 2026"।
String bnLongDate(DateTime d) => Lang.isEn
    ? '${d.day} ${_enMonths[d.month - 1]} ${d.year}'
    : '${bn('${d.day}')} ${_bnMonths[d.month - 1]} ${bn('${d.year}')}';

/// "yyyy-MM" আকারের মাস-চাবি।
String monthKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

/// ব্যাকআপের মালিকানা (Scope) — কে কী ব্যাকআপ করতে/রিস্টোর করতে পারবে।
/// এই নিয়ম সার্ভারেও (role check) আর অ্যাপেও (ফিল্টার) একইভাবে চলে।
/// - কাস্টমার: শুধু নিজের লেজার
/// - দোকানদার: নিজের দোকানের কাস্টমার + তাদের লেজার
/// - মালিক: সব ডাটা (সার্ভার থেকে, অন্যের Drive খুলে নয়)
enum BackupScope { ownLedger, shop, all }

String backupScopeBn(BackupScope s) => switch (s) {
      BackupScope.ownLedger => Lang.t('scope_own'),
      BackupScope.shop => Lang.t('scope_shop'),
      BackupScope.all => Lang.t('scope_all'),
    };
