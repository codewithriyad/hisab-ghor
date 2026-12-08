/// SMS পড়ে জমা ধরা — bKash/Nagad-এর "টাকা পেয়েছেন" SMS পার্স করা।
/// শুধু শুদ্ধ Dart (কোনো প্ল্যাটফর্ম কোড নেই) — ইউনিট টেস্ট করা যায়।
///
/// bKash-এর SMS আসে "bKash" নামে, যেমন:
///   "You have received Tk 500.00 from 01725478288. Ref ... TrxID ... Balance Tk ..."
///   "Cash In Tk 500.00 from 01725478288 successful. Fee Tk 0.00. Balance Tk ..."
/// Nagad-এর SMS আসে "Nagad" নামে, যেমন:
///   "You have received Tk 500.00 from 01725478288. Txn ID ..."
/// পার্স করে: পরিমাণ + মাধ্যম (bkash/nagad) + পাঠানো নম্বর (১১ অঙ্কে)।
/// "টাকা পেয়েছেন" ছাড়া অন্য SMS (যেমন টাকা পাঠানো, ব্যালান্স) ধরা হয় না।
class SmsPayment {
  final double amount;
  final String method; // bkash | nagad
  final String senderPhone; // 01XXXXXXXXX (১১ অঙ্ক)
  final String smsId; // ডিডুপের চাবি — নেটিভ SMS id
  final int dateMs;

  const SmsPayment({
    required this.amount,
    required this.method,
    required this.senderPhone,
    required this.smsId,
    required this.dateMs,
  });

  static const _bnDigits = {
    '০': '0', '১': '1', '২': '2', '৩': '3', '৪': '4',
    '৫': '5', '৬': '6', '৭': '7', '৮': '8', '৯': '9',
  };

  static String _latinDigits(String s) =>
      s.split('').map((c) => _bnDigits[c] ?? c).join();

  /// ফোন নম্বর স্বাভাবিক করা: +880/880/01 যেভাবেই থাকুক 01XXXXXXXXX বানাও।
  /// ১১ অঙ্কের 01[3-9]XXXXXXXX না হলে null।
  static String? normalizePhone(String raw) {
    var d = _latinDigits(raw).replaceAll(RegExp(r'[^0-9]'), '');
    if (d.startsWith('880')) d = d.substring(2);
    if (d.length == 10 && d.startsWith('1')) d = '0$d';
    if (d.length == 11 && d.startsWith('01') && '3456789'.contains(d[2])) {
      return d;
    }
    return null;
  }

  /// টাকা পাওয়ার SMS পার্স করো; না মিললে null।
  static SmsPayment? parse({
    required String address,
    required String body,
    required int dateMs,
    required String smsId,
  }) {
    final text = _latinDigits(body);
    final addr = address.toLowerCase();
    // মাধ্যম — ঠিকানা (bKash/Nagad নামে আসে) আগে, তারপর লেখা।
    String? method;
    if (addr.contains('bkash') || text.contains('bKash')) {
      method = 'bkash';
    } else if (addr.contains('nagad') || text.contains('Nagad')) {
      method = 'nagad';
    }
    if (method == null) return null;
    // শুধু টাকা পাওয়ার SMS: "received" বা "cash in" থাকতে হবে।
    final lower = text.toLowerCase();
    if (!lower.contains('received') && !lower.contains('cash in')) {
      return null;
    }
    // পরিমাণ — "received Tk X" বা "cash in Tk X" আগে, না পেলে প্রথম Tk X।
    final amountRe = RegExp(
        r'(?:received|cash in)\s+Tk\.?\s*([\d,]+(?:\.\d+)?)',
        caseSensitive: false);
    var m = amountRe.firstMatch(text);
    m ??= RegExp(r'Tk\.?\s*([\d,]+(?:\.\d+)?)').firstMatch(text);
    if (m == null) return null;
    final amount = double.tryParse(m.group(1)!.replaceAll(',', ''));
    if (amount == null || amount <= 0) return null;
    // পাঠানো নম্বর — লেখার প্রথম 01[3-9]XXXXXXXX নম্বরটাই পাঠানো লোক।
    final phoneRe = RegExp(r'(?:\+?880|0)?1[3-9]\d{8}');
    final pm = phoneRe.firstMatch(text);
    if (pm == null) return null;
    final phone = normalizePhone(pm.group(0)!);
    if (phone == null) return null;
    return SmsPayment(
      amount: amount,
      method: method,
      senderPhone: phone,
      smsId: smsId,
      dateMs: dateMs,
    );
  }
}
