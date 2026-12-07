/// হিসাব ঘর — শেয়ার্ড হেলপার: বাংলা সংখ্যা, টাকা ও তারিখ ফরম্যাট।
const _bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];

String bn(String input) {
  final buf = StringBuffer();
  for (final ch in input.split('')) {
    final d = int.tryParse(ch);
    buf.write(d == null ? ch : _bnDigits[d]);
  }
  return buf.toString();
}

String bnNum(num value) => bn(value.toStringAsFixed(value % 1 == 0 ? 0 : 2));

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

String isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseIso(String s) => DateTime.tryParse(s) ?? DateTime.now();

/// ব্যাকআপের মালিকানা (Scope) — কে কী ব্যাকআপ করতে/রিস্টোর করতে পারবে।
/// এই নিয়ম সার্ভারেও (role check) আর অ্যাপেও (ফিল্টার) একইভাবে চলে।
/// - কাস্টমার: শুধু নিজের লেজার
/// - দোকানদার: নিজের দোকানের কাস্টমার + তাদের লেজার
/// - সুপার অ্যাডমিন: সব ডাটা (সার্ভার থেকে, অন্যের Drive খুলে নয়)
enum BackupScope { ownLedger, shop, all }

String backupScopeBn(BackupScope s) => switch (s) {
      BackupScope.ownLedger => 'শুধু আমার নিজের হিসাব',
      BackupScope.shop => 'আমার দোকানের সব কাস্টমারের হিসাব',
      BackupScope.all => 'সব দোকান ও সব কাস্টমারের হিসাব',
    };
