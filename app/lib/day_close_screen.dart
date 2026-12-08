import 'package:flutter/material.dart';
import 'api.dart';
import 'lang.dart';
import 'local_db.dart';
import 'models.dart';
import 'responsive.dart';
import 'utils.dart';

/// দিন শেষে ক্যাশ মেলানো — শুধু দোকানদারের জন্য।
/// তারিখ বাছা যায় (ডিফল্ট আজ)। দেখায়: ওই দিনের মোট বাকি, মোট জমা
/// (ক্যাশ/বিকাশ/নগদ আলাদা), ওই দিনের খরচ, আর "ক্যাশে পাওয়ার কথা"
/// (ক্যাশ জমা − খরচ)। নিচে "গুনে কত ক্যাশ আছে" লিখলে পার্থক্য
/// দেখায় — মিলেছে / কম / বেশি। হিসাব বিদ্যমান এন্ডপয়েন্টের ডাটা
/// থেকে ক্লায়েন্ট-সাইডে হয়; গুনে-পাওয়া ক্যাশ সার্ভারে যায় না।
class DayCloseScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const DayCloseScreen({super.key, required this.api, required this.me});
  @override
  State<DayCloseScreen> createState() => _DayCloseScreenState();
}

class _DayCloseScreenState extends State<DayCloseScreen> {
  DateTime _day = DateTime.now();
  bool _loading = true;
  double _baki = 0, _jomaCash = 0, _jomaBkash = 0, _jomaNagad = 0, _expense = 0;
  final _countedCtrl = TextEditingController();
  double? _counted;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _countedCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final key = isoDate(_day);
    List<LedgerEntry> entries;
    try {
      entries = await widget.api.listLedger();
    } catch (_) {
      entries = await LocalDb.ledgerFor(widget.me, shopId: widget.api.currentShopId);
    }
    List<Expense> expenses;
    try {
      expenses = await widget.api.listExpenses();
      await LocalDb.replaceExpenses(expenses, shopId: widget.api.currentShopId);
    } catch (_) {
      expenses = await LocalDb.expensesLocal(shopId: widget.api.currentShopId);
    }
    var b = 0.0, jc = 0.0, jb = 0.0, jn = 0.0, ex = 0.0;
    for (final e in entries) {
      if (e.date != key) continue;
      if (e.isBaki) {
        b += e.amount;
      } else {
        switch (e.paymentMethod) {
          case 'bkash':
            jb += e.amount;
            break;
          case 'nagad':
            jn += e.amount;
            break;
          default:
            jc += e.amount;
        }
      }
    }
    for (final e in expenses) {
      if (e.date == key) ex += e.amount;
    }
    if (mounted) {
      setState(() {
        _baki = b;
        _jomaCash = jc;
        _jomaBkash = jb;
        _jomaNagad = jn;
        _expense = ex;
        _loading = false;
      });
    }
  }

  double get _jomaTotal => _jomaCash + _jomaBkash + _jomaNagad;
  // আজ ক্যাশে পাওয়ার কথা: ক্যাশ জমা − খরচ (খরচ ক্যাশেই হয়)।
  double get _cashExpected => _jomaCash - _expense;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isToday = isoDate(_day) == isoDate(now);
    final diff = _counted == null ? null : _counted! - _cashExpected;
    // খরচ ক্যাশ জমার চেয়ে বেশি হলে ঘাটতি — মাইনাস নয়, প্লাস
    // অঙ্কে "আজ ক্যাশে ঘাটতি" লাল রঙে।
    final cashShort = _cashExpected < 0;
    final cashColor = cashShort ? Colors.red : Colors.teal;
    return Scaffold(
      appBar: AppBar(
        title: Text(Lang.t('day_close_title'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      ),
      // বড় ডিসপ্লেতে মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
      body: ResponsiveBody(
        child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
            icon: const Icon(Icons.chevron_left, size: 28),
            onPressed: () => setState(() {
              _day = _day.subtract(const Duration(days: 1));
              _loading = true;
              _load();
            }),
          ),
          Flexible(
            child: TextButton.icon(
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _day,
                firstDate: DateTime(2020),
                lastDate: now,
              );
              if (picked != null) {
                setState(() {
                  _day = picked;
                  _loading = true;
                  _load();
                });
              }
            },
            icon: const Icon(Icons.calendar_today),
            label: Text(
                isToday ? Lang.t('today') : bnDate(_day),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right, size: 28),
            onPressed: isToday
                ? null
                : () => setState(() {
                      _day = _day.add(const Duration(days: 1));
                      _loading = true;
                      _load();
                    }),
          ),
        ]),
        const SizedBox(height: 8),
        if (_loading) const LinearProgressIndicator(),
        _rowCard(Lang.t('day_baki'), taka(_baki), Colors.red),
        const SizedBox(height: 10),
        _rowCard(Lang.t('day_joma'), taka(_jomaTotal), Colors.green),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(children: [
            _methodRow(Lang.t('pay_cash'), _jomaCash),
            _methodRow(Lang.t('pay_bkash'), _jomaBkash),
            _methodRow(Lang.t('pay_nagad'), _jomaNagad),
          ]),
        ),
        const SizedBox(height: 10),
        _rowCard(Lang.t('day_expense'), taka(_expense), Colors.orange),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
          decoration: BoxDecoration(
              color: cashColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(16)),
          // বড় অঙ্ক/বড় ফন্টে লেখা যেন কেটে না যায়।
          child: Column(children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                  Lang.t(cashShort ? 'day_cash_short' : 'day_cash_expected'),
                  maxLines: 1,
                  style: TextStyle(
                      color: cashColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(taka(cashShort ? -_cashExpected : _cashExpected),
                  maxLines: 1,
                  style: TextStyle(
                      color: cashColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 30)),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _countedCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
              labelText: Lang.t('day_counted_cash'),
              border: const OutlineInputBorder(),
              prefixText: '৳ '),
          onChanged: (v) => setState(
              () => _counted = double.tryParse(v.trim())),
        ),
        const SizedBox(height: 12),
        if (diff != null)
          Container(
            width: double.infinity,
            padding:
                const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
            decoration: BoxDecoration(
              color: diff == 0
                  ? Colors.green.withOpacity(0.12)
                  : Colors.red.withOpacity(0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              diff == 0
                  ? Lang.t('day_matched')
                  : diff < 0
                      ? Lang.t('day_short').replaceAll('{amount}', taka(-diff))
                      : Lang.t('day_extra').replaceAll('{amount}', taka(diff)),
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: diff == 0 ? Colors.green.shade800 : Colors.red,
                  fontSize: 20,
                  fontWeight: FontWeight.bold),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _rowCard(String label, String value, Color color) => Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Expanded(
              child: Text(label,
                  style: TextStyle(
                      color: color,
                      fontSize: 17,
                      fontWeight: FontWeight.w600))),
          const SizedBox(width: 8),
          // বড় অঙ্ক মাপমতো ছোট হয়ে বসবে, লেবেলের উপরে উঠবে না।
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(value,
                    maxLines: 1,
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.bold,
                        fontSize: 24)),
              ),
            ),
          ),
        ]),
      );

  Widget _methodRow(String label, double amount) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(
              child: Text(label, style: const TextStyle(fontSize: 16))),
          const SizedBox(width: 8),
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(taka(amount),
                    maxLines: 1,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ]),
      );
}
