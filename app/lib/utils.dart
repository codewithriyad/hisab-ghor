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

// ---------------- v1.4.0: অঙ্ক কথায় ----------------

const _bnWords = [
  'শূন্য', 'এক', 'দুই', 'তিন', 'চার', 'পাঁচ', 'ছয়', 'সাত', 'আট', 'নয়',
  'দশ', 'এগারো', 'বারো', 'তেরো', 'চৌদ্দ', 'পনেরো', 'ষোলো', 'সতেরো',
  'আঠারো', 'ঊনিশ', 'বিশ', 'একুশ', 'বাইশ', 'তেইশ', 'চব্বিশ', 'পঁচিশ',
  'ছাব্বিশ', 'সাতাশ', 'আঠাশ', 'ঊনত্রিশ', 'ত্রিশ', 'একত্রিশ', 'বত্রিশ',
  'তেত্রিশ', 'চৌত্রিশ', 'পঁয়ত্রিশ', 'ছত্রিশ', 'সাঁইত্রিশ', 'আটত্রিশ',
  'ঊনচল্লিশ', 'চল্লিশ', 'একচল্লিশ', 'বিয়াল্লিশ', 'তেতাল্লিশ',
  'চুয়াল্লিশ', 'পঁয়তাল্লিশ', 'ছেচল্লিশ', 'সাতচল্লিশ', 'আটচল্লিশ',
  'ঊনপঞ্চাশ', 'পঞ্চাশ', 'একান্ন', 'বাহান্ন', 'তিপ্পান্ন', 'চুয়ান্ন',
  'পঞ্চান্ন', 'ছাপ্পান্ন', 'সাতান্ন', 'আটান্ন', 'ঊনষাট', 'ষাট',
  'একষট্টি', 'বাষট্টি', 'তেষট্টি', 'চৌষট্টি', 'পঁয়ষট্টি', 'ছেষট্টি',
  'সাতষট্টি', 'আটষট্টি', 'ঊনসত্তর', 'সত্তর', 'একাত্তর', 'বাহাত্তর',
  'তিয়াত্তর', 'চুয়াত্তর', 'পঁচাত্তর', 'ছিয়াত্তর', 'সাতাত্তর',
  'আটাত্তর', 'ঊনআশি', 'আশি', 'একাশি', 'বিরাশি', 'তিরাশি', 'চুরাশি',
  'পঁচাশি', 'ছিয়াশি', 'সাতাশি', 'আটাশি', 'ঊননব্বই', 'নব্বই',
  'একানব্বই', 'বিরানব্বই', 'তিরানব্বই', 'চুরানব্বই', 'পঁচানব্বই',
  'ছিয়ানব্বই', 'সাতানব্বই', 'আটানব্বই', 'নিরানব্বই',
];

/// বাংলা সংখ্যা কথায় (ভারতীয় পদ্ধতি: শত, হাজার, লাখ, কোটি)।
/// যেমন 500 → "পাঁচশত", 1250 → "এক হাজার দুইশত পঞ্চাশ",
/// 100000 → "এক লাখ", 12345678 → "এক কোটি তেইশ লাখ পঁয়তাল্লিশ
/// হাজার ছয়শত আটাত্তর"।
String bnNumberWords(int n) {
  if (n < 0) return 'ঋণাত্মক ${bnNumberWords(-n)}';
  if (n < 100) return _bnWords[n];
  if (n < 1000) {
    final rest = n % 100;
    return '${_bnWords[n ~/ 100]}শত${rest == 0 ? '' : ' ${_bnWords[rest]}'}';
  }
  if (n < 100000) {
    final rest = n % 1000;
    return '${_bnWords[n ~/ 1000]} হাজার${rest == 0 ? '' : ' ${bnNumberWords(rest)}'}';
  }
  if (n < 10000000) {
    final rest = n % 100000;
    return '${_bnWords[n ~/ 100000]} লাখ${rest == 0 ? '' : ' ${bnNumberWords(rest)}'}';
  }
  final rest = n % 10000000;
  return '${bnNumberWords(n ~/ 10000000)} কোটি${rest == 0 ? '' : ' ${bnNumberWords(rest)}'}';
}

const _enSmall = [
  'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven',
  'eight', 'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen',
  'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen',
];
const _enTens = [
  '', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy',
  'eighty', 'ninety',
];

String _enBelow100(int n) {
  if (n < 20) return _enSmall[n];
  final rest = n % 10;
  return '${_enTens[n ~/ 10]}${rest == 0 ? '' : '-${_enSmall[rest]}'}';
}

/// English number in words (lakh/crore system, as used on
/// Bangladeshi receipts). 500 → "five hundred",
/// 1250 → "one thousand two hundred fifty".
String enNumberWords(int n) {
  if (n < 0) return 'minus ${enNumberWords(-n)}';
  if (n < 100) return _enBelow100(n);
  if (n < 1000) {
    final rest = n % 100;
    return '${_enSmall[n ~/ 100]} hundred${rest == 0 ? '' : ' ${_enBelow100(rest)}'}';
  }
  if (n < 100000) {
    final rest = n % 1000;
    return '${_enBelow100(n ~/ 1000)} thousand${rest == 0 ? '' : ' ${enNumberWords(rest)}'}';
  }
  if (n < 10000000) {
    final rest = n % 100000;
    return '${_enBelow100(n ~/ 100000)} lakh${rest == 0 ? '' : ' ${enNumberWords(rest)}'}';
  }
  final rest = n % 10000000;
  return '${enNumberWords(n ~/ 10000000)} crore${rest == 0 ? '' : ' ${enNumberWords(rest)}'}';
}

/// টাকার অঙ্ক কথায় — রসিদে ছাপা হয়। ভাষা অনুযায়ী বাংলা বা
/// ইংরেজি। যেমন 500 → "পাঁচশত টাকা মাত্র" /
/// "five hundred taka only"; 10.50 → "দশ টাকা পঞ্চাশ পয়সা মাত্র"।
String takaInWords(num amount) {
  final neg = amount < 0;
  final abs = amount.abs();
  final takaPart = abs.floor();
  final paisa = ((abs - takaPart) * 100).round();
  // পয়সা গোল করে ১০০ হয়ে গেলে টাকায় যোগ হয়।
  final t = paisa == 100 ? takaPart + 1 : takaPart;
  final p = paisa == 100 ? 0 : paisa;
  if (Lang.isEn) {
    final words = StringBuffer(enNumberWords(t));
    words.write(' taka');
    if (p > 0) words.write(' ${enNumberWords(p)} paisa');
    words.write(' only');
    return '${neg ? 'minus ' : ''}$words';
  }
  final words = StringBuffer(bnNumberWords(t));
  words.write(' টাকা');
  if (p > 0) words.write(' ${bnNumberWords(p)} পয়সা');
  words.write(' মাত্র');
  return '${neg ? 'ঋণাত্মক ' : ''}$words';
}

// ---------------- v1.4.0: ওজনের হিসাব ----------------

/// ওজনের একক: kg (কেজি), g (গ্রাম), l (লিটার), ml (মিলিলিটার)।
/// দর সবসময় প্রতি কেজি/লিটার হিসেবে দেওয়া হয়।
double weightAmount(double qty, String unit, double ratePerKgOrLitre) {
  final base = (unit == 'g' || unit == 'ml') ? qty / 1000 : qty;
  return base * ratePerKgOrLitre;
}

/// ওজনের বিবরণ নোটের জন্য — যেমন "২.৫ কেজি × ৳৮০ = ৳২০০"।
String weightNote(double qty, String unit, double rate) {
  final unitLabel = Lang.t(switch (unit) {
    'g' => 'unit_gram',
    'l' => 'unit_litre',
    'ml' => 'unit_ml',
    _ => 'unit_kg',
  });
  final qtyText = qty % 1 == 0 ? qty.toStringAsFixed(0) : '$qty';
  return '${bn(qtyText)} $unitLabel × ${taka(rate)} = ${taka(weightAmount(qty, unit, rate))}';
}

// ---------------- v1.4.0: ভাংতি হিসাব ----------------

/// কাস্টমার নোট দিলে কত ফেরত দিতে হবে। ঋণাত্মক মানে
/// কাস্টমার কম দিয়েছেন (আরো দিতে হবে)।
double changeDue(double amount, double given) => given - amount;

// ---------------- v1.4.0: একসাথে অনেক কাস্টমার ----------------

/// বসানো তালিকা পড়া — প্রতি লাইনে একজন: "নাম 01XXXXXXXXX"
/// বা "নাম, 01XXXXXXXXX" বা "01XXXXXXXXX নাম"। নম্বর
/// normalizeBdPhone দিয়ে পরিষ্কার হয়; ঠিকঠাক বাংলাদেশি
/// মোবাইল (01[3-9]...) না হলে লাইনটা বাদ (invalid গোনা হয়)।
/// একই নম্বর দুবার থাকলে দ্বিতীয়টা বাদ (duplicate গোনা হয়)।
({List<({String name, String phone})> people, int invalid, int duplicate})
    parseBulkCustomerLines(String text) {
  final people = <({String name, String phone})>[];
  final seen = <String>{};
  var invalid = 0;
  var duplicate = 0;
  for (final rawLine in text.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    // লাইনের ভেতরে ফোন নম্বরের মতো অংশ খোঁজো (+880/880/01...)।
    final m = RegExp(r'(\+?880|00880)?[\s\-]?0?1[3-9][\d\s\-]{8,}')
        .firstMatch(normalizeDigits(line));
    if (m == null) {
      invalid++;
      continue;
    }
    final phone = normalizeBdPhone(m.group(0)!);
    if (!RegExp(r'^01[3-9]\d{8}$').hasMatch(phone)) {
      invalid++;
      continue;
    }
    var name = (line.substring(0, m.start) + line.substring(m.end))
        .replaceAll(RegExp(r'[,;:\-–—\t]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (name.isEmpty) name = phone;
    if (!seen.add(phone)) {
      duplicate++;
      continue;
    }
    people.add((name: name, phone: phone));
  }
  return (people: people, invalid: invalid, duplicate: duplicate);
}
