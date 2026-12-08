import 'package:flutter/material.dart';
import 'api.dart';
import 'lang.dart';
import 'local_db.dart';
import 'models.dart';
import 'responsive.dart';
import 'screens.dart';
import 'utils.dart';

/// দোকানের খরচের খাতা — দোকানদারের নিজের দৈনিক খরচ
/// (ভাড়া, বিদ্যুৎ, মালামাল, যাতায়াত, অন্যান্য)।
/// শুধু দোকানদার/মালিকের জন্য; কাস্টমারের জন্য নয়।
const List<String> expenseCategories = ['ভাড়া', 'বিদ্যুৎ', 'মালামাল', 'যাতায়াত', 'অন্যান্য'];

/// খরচের ধরন দেখানোর লেবেল — সার্ভারে/DB-তে বাংলা মানই থাকে,
/// শুধু পর্দায় ভাষা অনুযায়ী দেখায়।
String expenseCategoryLabel(String stored) => switch (stored) {
      'ভাড়া' => Lang.t('cat_rent'),
      'বিদ্যুৎ' => Lang.t('cat_electricity'),
      'মালামাল' => Lang.t('cat_goods'),
      'যাতায়াত' => Lang.t('cat_transport'),
      _ => Lang.t('cat_other'),
    };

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
    final local = await LocalDb.expensesLocal(shopId: widget.api.currentShopId);
    if (mounted) setState(() { _items = local; _loading = false; });
    try {
      final fromServer = await widget.api.listExpenses();
      await LocalDb.replaceExpenses(fromServer, shopId: widget.api.currentShopId);
      final fresh = await LocalDb.expensesLocal(shopId: widget.api.currentShopId);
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
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            title: Text(Lang.t('new_expense'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: Lang.t('amount'), border: const OutlineInputBorder(), prefixText: '৳ '),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: category,
                  decoration: InputDecoration(
                      labelText: Lang.t('expense_type'), border: const OutlineInputBorder()),
                  items: expenseCategories
                      .map((x) => DropdownMenuItem(value: x, child: Text(expenseCategoryLabel(x))))
                      .toList(),
                  onChanged: (v) => setS(() => category = v ?? category),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(Lang.t('date')),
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
                  decoration: InputDecoration(labelText: Lang.t('note_short'), border: const OutlineInputBorder()),
                ),
              ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(Lang.t('cancel'), style: const TextStyle(fontSize: 16))),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(Lang.t('save'), style: const TextStyle(fontSize: 16))),
            ],
          )),
    );
    if (ok != true) return;
    final amount = double.tryParse(amountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      snack(context, Lang.t('enter_amount'));
      return;
    }
    try {
      await widget.api.createExpense({
        'amount': amount,
        'category': category,
        'date': isoDate(date),
        'note': noteCtrl.text.trim(),
      });
      snack(context, Lang.t('expense_saved'));
    } catch (e) {
      snack(context, Lang.t('expense_save_failed').replaceAll('{error}', '$e'));
    }
    _load();
  }

  Future<void> _delete(Expense e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(Lang.t('delete_expense_title'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text('${expenseCategoryLabel(e.category)} — ${taka(e.amount)} (${bnDate(parseIso(e.date))})',
              style: const TextStyle(fontSize: 16)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(Lang.t('no'), style: const TextStyle(fontSize: 16))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(Lang.t('yes_delete'), style: const TextStyle(fontSize: 16))),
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
      appBar: AppBar(
          title: Text(Lang.t('expense_book'),
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addExpense,
        icon: const Icon(Icons.add),
        label: Text(Lang.t('add_expense')),
      ),
      // পুরো পর্দা একসাথে স্ক্রল হয় — ছোট ডিসপ্লে/বড় ফন্টে কিছু
      // কেটে যাবে না; বড় ডিসপ্লেতে মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
      body: ResponsiveBody(
        child: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
            ),
            Flexible(
              child: Text(bnMonthYear(_month),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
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
        ),
        SliverToBoxAdapter(
          child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.12),
              borderRadius: BorderRadius.circular(16)),
          // বড় অঙ্ক/বড় ফন্টে লেখা যেন কেটে না যায়।
          child: Column(children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(Lang.t('month_total_expense'),
                  maxLines: 1,
                  style: const TextStyle(color: Colors.orange, fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(taka(_monthTotal),
                  maxLines: 1,
                  style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold, fontSize: 30)),
            ),
          ]),
          ),
        ),
        if (_loading)
          const SliverToBoxAdapter(child: LinearProgressIndicator()),
        if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: Text(Lang.t('no_expenses_month'), style: const TextStyle(fontSize: 16))),
          )
        else
          SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (c, i) {
                    final e = items[i];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      leading: CircleAvatar(
                        backgroundColor: Colors.orange.shade100,
                        child: const Icon(Icons.receipt_long, color: Colors.orange),
                      ),
                      title: Text('${expenseCategoryLabel(e.category)}  ${taka(e.amount)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                          '${bnDate(parseIso(e.date))}${e.note.isEmpty ? '' : ' — ${e.note}'}',
                          style: const TextStyle(fontSize: 15)),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                        onPressed: () => _delete(e),
                      ),
                    );
                  },
                ),
        // যোগ করার বোতামের নিচে শেষ খরচ যেন ঢাকা না পড়ে।
        const SliverToBoxAdapter(child: SizedBox(height: 88)),
        ]),
      ),
    );
  }
}
