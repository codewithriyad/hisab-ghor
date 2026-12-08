/// SMS পড়ে জমা ধরা — bKash/Nagad-এর "টাকা পেয়েছেন" SMS পার্স করা।
/// শুধু শুদ্ধ Dart (কোনো প্ল্যাটফর্ম কোড নেই) — ইউনিট টেস্ট করা যায়।
///
/// bKash-এর SMS আসে "bKash" নামে, যেমন:
///   "You have received Tk 500.00 from 01725478288. Ref Sakib. TrxID ... Balance Tk ..."
///   "Cash In Tk 500.00 from 01725478288 successful. Fee Tk 0.00. Balance Tk ..."
/// Nagad-এর SMS আসে "Nagad" নামে, যেমন:
///   "You have received Tk 500.00 from 01725478288. Ref: সাকিব. Txn ID ..."
/// পার্স করে: পরিমাণ + মাধ্যম (bkash/nagad) + পাঠানো নম্বর (১১ অঙ্কে)
/// + Ref-এর লেখা (নাম থাকলে কাস্টমার মেলাতে কাজে লাগে)।
/// শুধু bKash/Nagad-এর টাকা পাওয়ার SMS-ই গ্রহণ করা হয় — ব্যাংক, OTP,
/// টাকা পাঠানোর SMS ধরা হয় না।
class SmsPayment {
  final double amount;
  final String method; // bkash | nagad
  final String senderPhone; // 01XXXXXXXXX (১১ অঙ্ক)
  final String? reference; // Ref-এর লেখা (যেমন "Sakib", "সাকিব") — না থাকলে null
  final String smsId; // ডিডুপের চাবি — নেটিভ SMS id
  final int dateMs;

  const SmsPayment({
    required this.amount,
    required this.method,
    required this.senderPhone,
    this.reference,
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

  /// মাধ্যম বের করো — ঠিকানা (sender id) আগে, তারপর লেখায় পুরো শব্দ।
  /// bKash/Nagad ছাড়া অন্য কিছু (ব্যাংক, OTP) হলে null। ছোট-বড় হাতের
  /// পার্থক্য ধরা হয় না।
  static String? _detectMethod(String address, String text) {
    final addr = address.trim().toLowerCase();
    if (addr.contains('bkash')) return 'bkash';
    if (addr.contains('nagad')) return 'nagad';
    // ঠিকানায় ব্র্যান্ড না থাকলে (সংখ্যার ঠিকানা) লেখায় পুরো শব্দ খুঁজি।
    if (RegExp(r'\bbkash\b', caseSensitive: false).hasMatch(text)) {
      return 'bkash';
    }
    if (RegExp(r'\bnagad\b', caseSensitive: false).hasMatch(text)) {
      return 'nagad';
    }
    return null;
  }

  /// Ref অংশ বের করো ("Ref: Sakib", "Ref Sakib Al Hasan", "Ref: সাকিব",
  /// "Reference: Karim")। TrxID/Txn ID/Balance/Fee-এর আগে থেমে যায়।
  /// নম্বর/কোড হলেও লেখাটাই ফেরায় — নাম কি না মেলানোর সময় ঠিক হয়।
  /// Ref না থাকলে null।
  static String? parseReference(String body) {
    final text = _latinDigits(body);
    final m = RegExp(
      r'Ref(?:erence)?\s*[:.]?\s*([^\n.]*?)(?=\s*\.?\s*(?:TrxID|Txn\s*ID|Balance|Fee|$))',
      caseSensitive: false,
    ).firstMatch(text);
    if (m == null) return null;
    var ref = m.group(1)!.trim().replaceAll(RegExp(r'\s+'), ' ');
    ref = ref.replaceAll(RegExp(r'[.,;:]+$'), '').trim();
    return ref.isEmpty ? null : ref;
  }

  /// টাকা পাওয়ার SMS পার্স করো; না মিললে null।
  static SmsPayment? parse({
    required String address,
    required String body,
    required int dateMs,
    required String smsId,
  }) {
    final text = _latinDigits(body);
    // মাধ্যম — ঠিকানা (bKash/Nagad নামে আসে) আগে, তারপর লেখায় পুরো শব্দ।
    final method = _detectMethod(address, text);
    if (method == null) return null;
    // শুধু টাকা পাওয়ার SMS: "received" বা "cash in" থাকতে হবে।
    // OTP/যাচাই কোডের SMS কখনো নয়।
    final lower = text.toLowerCase();
    if (lower.contains('otp') || lower.contains('verification code')) {
      return null;
    }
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
      reference: parseReference(body),
      smsId: smsId,
      dateMs: dateMs,
    );
  }
}
