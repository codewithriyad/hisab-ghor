import 'package:flutter/material.dart';
import 'api.dart';
import 'lang.dart';
import 'local_db.dart';
import 'models.dart';
import 'pdf_share.dart';
import 'utils.dart';

/// মাসিক রিপোর্ট — এই মাসে কত বাকি দিল, কত জমা পেল, নিট কত,
/// কোন কাস্টমারের কত — মাস বদলে আগের মাসও দেখা যায়।
class ReportScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const ReportScreen({super.key, required this.api, required this.me});
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  List<LedgerEntry> _all = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final local = await LocalDb.ledgerFor(widget.me);
    if (mounted) setState(() { _all = local; _loading = false; });
    try {
      final fromServer = await widget.api.listLedger();
      await LocalDb.replaceLedger(fromServer);
      final fresh = await LocalDb.ledgerFor(widget.me);
      if (mounted) setState(() => _all = fresh);
    } catch (_) {/* অফলাইন — ক্যাশই দেখাও */}
  }

  List<LedgerEntry> get _monthEntries => _all
      .where((e) => monthKey(parseIso(e.date)) == monthKey(_month))
      .toList();

  @override
  Widget build(BuildContext context) {
    final entries = _monthEntries;
    final totals = Totals.fromEntries(entries);
    // কাস্টমার অনুযায়ী ভাগ (দোকানদারের জন্য)।
    final byCustomer = <String, List<LedgerEntry>>{};
    for (final e in entries) {
      byCustomer.putIfAbsent(e.customerName, () => []).add(e);
    }
    final names = byCustomer.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(
        title: Text(Lang.t('monthly_report')),
        actions: [
          if (entries.isNotEmpty)
            IconButton(
              iconSize: 28,
              icon: const Icon(Icons.picture_as_pdf),
              tooltip: Lang.t('send_report_pdf'),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MonthlyPdfPreviewScreen(
                      month: _month,
                      entries: entries,
                      shopName: widget.me.shopName ?? widget.me.name,
                      ownerName: widget.me.name,
                    ),
                  ),
                );
              },
            ),
        ],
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
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Expanded(child: _card(Lang.t('total_baki'), totals.totalBaki, Colors.red)),
            const SizedBox(width: 10),
            Expanded(child: _card(Lang.t('total_joma'), totals.totalJoma, Colors.green)),
            const SizedBox(width: 10),
            Expanded(child: _card(Lang.t('net'), totals.balance, Colors.orange)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(Lang.t('total_transactions').replaceAll('{count}', bn('${entries.length}')),
                style: const TextStyle(fontSize: 15)),
          ),
        ),
        if (_loading) const LinearProgressIndicator(),
        Expanded(
          child: entries.isEmpty
              ? Center(child: Text(Lang.t('no_transactions_month')))
              : widget.me.isCustomer
                  ? _entryList(entries)
                  : ListView.builder(
                      itemCount: names.length,
                      itemBuilder: (c, i) {
                        final n = names[i];
                        final t = Totals.fromEntries(byCustomer[n]!);
                        return ListTile(
                          leading: CircleAvatar(child: Text(n.isEmpty ? '?' : n.characters.first)),
                          title: Text(n),
                          subtitle: Text(Lang.t('transactions_count').replaceAll('{count}', bn('${byCustomer[n]!.length}'))),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(Lang.t('baki_amount').replaceAll('{amount}', taka(t.totalBaki)),
                                  style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                              Text(Lang.t('joma_amount').replaceAll('{amount}', taka(t.totalJoma)),
                                  style: const TextStyle(color: Colors.green)),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ]),
    );
  }

  Widget _card(String label, double amount, Color color) => Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
            color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Text(label, style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(taka(amount),
              style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 24)),
        ]),
      );

  Widget _entryList(List<LedgerEntry> entries) => ListView.builder(
        itemCount: entries.length,
        itemBuilder: (c, i) {
          final e = entries[i];
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: e.isBaki ? Colors.red.shade100 : Colors.green.shade100,
              child: Icon(e.isBaki ? Icons.shopping_bag : Icons.payments,
                  color: e.isBaki ? Colors.red : Colors.green),
            ),
            title: Text('${e.isBaki ? Lang.t('baki') : Lang.t('joma')}  ${taka(e.amount)}'),
            subtitle: Text('${bnDate(parseIso(e.date))}'
                '${e.paymentMethodBn.isEmpty ? '' : ' • ${e.paymentMethodBn}'}'
                '${e.note.isEmpty ? '' : ' — ${e.note}'}'),
          );
        },
      );
}
