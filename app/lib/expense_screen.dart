import 'package:flutter/material.dart';
import 'api.dart';
import 'local_db.dart';
import 'models.dart';
import 'screens.dart';
import 'utils.dart';

/// দোকানের খরচের খাতা — দোকানদারের নিজের দৈনিক খরচ
/// (ভাড়া, বিদ্যুৎ, মালামাল, যাতায়াত, অন্যান্য)।
/// শুধু দোকানদার/মালিকের জন্য; কাস্টমারের জন্য নয়।
const List<String> expenseCategories = ['ভাড়া', 'বিদ্যুৎ', 'মালামাল', 'যাতায়াত', 'অন্যান্য'];

class ExpenseScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const ExpenseScreen({super.key, required this.api, required this.me});
  @override
  State<ExpenseScreen> createState() => _ExpenseScreenState();
}

class _ExpenseScreenState extends State<ExpenseScreen> {
  List<Expense> _items = [];
  bool _loading = true;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final local = await LocalDb.expensesLocal();
    if (mounted) setState(() { _items = local; _loading = false; });
    try {
      final fromServer = await widget.api.listExpenses();
      await LocalDb.replaceExpenses(fromServer);
      final fresh = await LocalDb.expensesLocal();
      if (mounted) setState(() => _items = fresh);
    } catch (_) {/* অফলাইন — ক্যাশই দেখাও */}
  }

  List<Expense> get _monthItems => _items
      .where((e) => monthKey(parseIso(e.date)) == monthKey(_month))
      .toList();

  double get _monthTotal =>
      _monthItems.fold(0.0, (sum, e) => sum + e.amount);

  Future<void> _addExpense() async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    var category = expenseCategories.last;
    var date = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, setS) => AlertDialog(
            title: const Text('নতুন খরচ'),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'টাকার পরিমাণ', border: OutlineInputBorder(), prefixText: '৳ '),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: category,
                  decoration: const InputDecoration(
                      labelText: 'খরচের ধরন', border: OutlineInputBorder()),
                  items: expenseCategories
                      .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                      .toList(),
                  onChanged: (v) => setS(() => category = v ?? category),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('তারিখ'),
                  subtitle: Text(bnDate(date)),
                  trailing: const Icon(Icons.calendar_today),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: c, initialDate: date,
                      firstDate: DateTime(2020), lastDate: DateTime.now(),
                    );
                    if (picked != null) setS(() => date = picked);
                  },
                ),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'নোট', border: OutlineInputBorder()),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('বাতিল')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('সংরক্ষণ করুন')),
            ],
          )),
    );
    if (ok != true) return;
    final amount = double.tryParse(amountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      snack(context, 'সঠিক টাকার পরিমাণ দিন');
      return;
    }
    try {
      await widget.api.createExpense({
        'amount': amount,
        'category': category,
        'date': isoDate(date),
        'note': noteCtrl.text.trim(),
      });
      snack(context, 'খরচ সংরক্ষিত হয়েছে');
    } catch (e) {
      snack(context, 'সার্ভারে সংরক্ষণ হয়নি: $e');
    }
    _load();
  }

  Future<void> _delete(Expense e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('খরচ মুছবেন?'),
        content: Text('${e.category} — ${taka(e.amount)} (${bnDate(parseIso(e.date))})'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('না')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('হ্যাঁ, মুছুন')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.deleteExpense(e.id);
    } catch (_) {/* অফলাইনে সার্ভার ডিলিট পরে হবে না — লোকাল থেকে মুছি না */}
    await LocalDb.deleteExpenseLocal(e.id);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _monthItems;
    return Scaffold(
      appBar: AppBar(title: const Text('খরচের খাতা')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addExpense,
        icon: const Icon(Icons.add),
        label: const Text('খরচ যোগ করুন'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
            ),
            Text(bnMonthYear(_month),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () {
                final now = DateTime.now();
                if (_month.year < now.year ||
                    (_month.year == now.year && _month.month < now.month)) {
                  setState(() => _month = DateTime(_month.year, _month.month + 1));
                }
              },
            ),
          ]),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.12),
              borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            const Text('এই মাসের মোট খরচ',
                style: TextStyle(color: Colors.orange, fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(taka(_monthTotal),
                style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold, fontSize: 28)),
          ]),
        ),
        if (_loading) const LinearProgressIndicator(),
        Expanded(
          child: items.isEmpty
              ? const Center(child: Text('এই মাসে কোনো খরচ নেই'))
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (c, i) {
                    final e = items[i];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Colors.orange.shade100,
                        child: const Icon(Icons.receipt_long, color: Colors.orange),
                      ),
                      title: Text('${e.category}  ${taka(e.amount)}'),
                      subtitle: Text(
                          '${bnDate(parseIso(e.date))}${e.note.isEmpty ? '' : ' — ${e.note}'}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () => _delete(e),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
