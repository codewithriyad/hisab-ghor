import 'models.dart';

/// কাস্টমারের আচরণ স্কোর — লেজার ইতিহাস থেকে, ক্লায়েন্ট-সাইডে
/// হিসাব হয় (সার্ভার বদল লাগে না)। ফর্মুলা সহজ ও বোধগম্য:
///
/// ১. শোধের হার (৫০ পয়েন্ট): মোট জমা / মোট বাকি (১.০-এ ক্যাপ)।
///    যত ভাগ বাকি শোধ করেছে, তত পয়েন্ট।
/// ২. সময়মতো শোধ (৩০ পয়েন্ট): বাকি ০ হলে ৩০; নাহলে সবচেয়ে
///    পুরনো অশোধ বাকির বয়স — ৭ দিনের মধ্যে ২০, ৩০ দিনের মধ্যে
///    ১০, তার বেশি ০।
/// ৩. সাম্প্রতিক জমা (২০ পয়েন্ট): গত ৩০ দিনে জমা থাকলে ২০,
///    গত ৯০ দিনে থাকলে ১০, নাহলে ০।
///
/// লেবেল: ৮০+ ভালো, ৫০+ মোটামুটি, তার নিচে দেরি করে।
/// "গড়ে কত দিনে শোধ করে" — FIFO হিসাব: প্রত্যেক জমা সবচেয়ে
/// পুরনো অশোধ বাকি আগে শোধ করে ধরে, টাকার ওজনে গড় দিন বের হয়।
/// কোনো এন্ট্রি না থাকলে স্কোর হয় না (null)।
class CustomerScore {
  final int score; // 0–100
  final String labelKey; // score_good | score_ok | score_late
  final double avgPayDays; // -1 = এখনো কোনো জমা শোধ হয়নি
  final double totalPaid;
  final double totalBaki;
  final int overdueDays; // সবচেয়ে পুরনো অশোধ বাকির বয়স (দিন), 0 = বাকি নেই

  const CustomerScore({
    required this.score,
    required this.labelKey,
    required this.avgPayDays,
    required this.totalPaid,
    required this.totalBaki,
    required this.overdueDays,
  });

  static CustomerScore? compute(List<LedgerEntry> entries,
      {DateTime? now}) {
    if (entries.isEmpty) return null;
    final today = now ?? DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    var totalBaki = 0.0, totalJoma = 0.0;
    DateTime? oldestUnpaid;
    DateTime? lastJoma;
    // FIFO: তারিখ অনুযায়ী সাজাও (একই দিনে বাকি আগে, জমা পরে)।
    final sorted = List<LedgerEntry>.from(entries)
      ..sort((a, b) {
        final c = a.date.compareTo(b.date);
        if (c != 0) return c;
        return a.isBaki ? -1 : 1;
      });
    final queue = <({DateTime date, double amount})>[];
    var coveredDays = 0.0, coveredAmount = 0.0;
    for (final e in sorted) {
      final d = DateTime.parse(e.date);
      if (e.isBaki) {
        totalBaki += e.amount;
        queue.add((date: d, amount: e.amount));
      } else {
        totalJoma += e.amount;
        if (lastJoma == null || d.isAfter(lastJoma)) lastJoma = d;
        var left = e.amount;
        while (left > 0 && queue.isNotEmpty) {
          final first = queue.first;
          final take = left < first.amount ? left : first.amount;
          coveredDays += take * d.difference(first.date).inDays;
          coveredAmount += take;
          left -= take;
          if (take >= first.amount) {
            queue.removeAt(0);
          } else {
            queue[0] = (date: first.date, amount: first.amount - take);
          }
        }
      }
    }
    // বাকি থাকা সবচেয়ে পুরনো বাকির বয়স।
    if (queue.isNotEmpty) {
      oldestUnpaid = queue.first.date;
    }
    final overdueDays = oldestUnpaid == null
        ? 0
        : todayDate.difference(oldestUnpaid).inDays;
    // ১. শোধের হার (৫০)
    final ratio = totalBaki <= 0 ? 1.0 : (totalJoma / totalBaki).clamp(0.0, 1.0);
    var points = ratio * 50;
    // ২. সময়মতো শোধ (৩০)
    if (totalBaki - totalJoma <= 0) {
      points += 30;
    } else if (overdueDays <= 7) {
      points += 20;
    } else if (overdueDays <= 30) {
      points += 10;
    }
    // ৩. সাম্প্রতিক জমা (২০)
    if (lastJoma != null) {
      final daysSince = todayDate.difference(lastJoma).inDays;
      if (daysSince <= 30) {
        points += 20;
      } else if (daysSince <= 90) {
        points += 10;
      }
    }
    final score = points.round().clamp(0, 100);
    final labelKey = score >= 80
        ? 'score_good'
        : score >= 50
            ? 'score_ok'
            : 'score_late';
    return CustomerScore(
      score: score,
      labelKey: labelKey,
      avgPayDays: coveredAmount > 0 ? coveredDays / coveredAmount : -1,
      totalPaid: totalJoma,
      totalBaki: totalBaki,
      overdueDays: overdueDays,
    );
  }
}
