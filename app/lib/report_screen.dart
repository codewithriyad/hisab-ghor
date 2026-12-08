import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'lang.dart';
import 'local_db.dart';
import 'models.dart';
import 'pdf_share.dart';
import 'responsive.dart';
import 'utils.dart';

/// মাসিক/সাপ্তাহিক রিপোর্ট — ওই সময়ে কত বাকি দিল, কত জমা পেল, নিট কত,
/// কোন কাস্টমারের কত — মাস/সপ্তাহ বদলে আগেরটাও দেখা যায়।
/// সপ্তাহ = শনিবার–শুক্রবার (বাংলাদেশের সপ্তাহ)।
class ReportScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const ReportScreen({super.key, required this.api, required this.me});
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  // সাপ্তাহিক মোড: সপ্তাহের শুরুর শনিবার।
  bool _weekly = false;
  late DateTime _weekStart = _saturdayOf(DateTime.now());
  List<LedgerEntry> _all = [];
  bool _loading = true;

  /// ওই তারিখের সপ্তাহের শনিবার (weekday 6 = শনিবার)।
  static DateTime _saturdayOf(DateTime d) {
    final date = DateTime(d.year, d.month, d.day);
    return date.subtract(Duration(days: (date.weekday + 1) % 7));
  }

  /// সপ্তাহের লেবেল: "৩–৯ জানুয়ারি ২০২৬" (মাস বদলালে দুই মাসের নাম)।
  String _weekLabel(DateTime start) {
    final end = start.add(const Duration(days: 6));
    if (start.month == end.month) {
      return '${bn('${start.day}')}–${bn('${end.day}')} ${bnMonthYear(end)}';
    }
    return '${bn('${start.day}')} ${bnMonthYear(start)} – ${bn('${end.day}')} ${bnMonthYear(end)}';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final local = await LocalDb.ledgerFor(widget.me, shopId: widget.api.currentShopId);
    if (mounted) setState(() { _all = local; _loading = false; });
    try {
      final fromServer = await widget.api.listLedger();
      await LocalDb.replaceLedger(fromServer, shopId: widget.api.currentShopId);
      final fresh = await LocalDb.ledgerFor(widget.me, shopId: widget.api.currentShopId);
      if (mounted) setState(() => _all = fresh);
    } catch (_) {/* অফলাইন — ক্যাশই দেখাও */}
  }

  List<LedgerEntry> get _monthEntries => _all
      .where((e) => monthKey(parseIso(e.date)) == monthKey(_month))
      .toList();

  /// চলতি মোডের (মাস/সপ্তাহ) এন্ট্রি।
  List<LedgerEntry> get _periodEntries {
    if (!_weekly) return _monthEntries;
    final end = _weekStart.add(const Duration(days: 7));
    return _all.where((e) {
      final d = parseIso(e.date);
      return !d.isBefore(_weekStart) && d.isBefore(end);
    }).toList();
  }

  String get _periodLabel => _weekly ? _weekLabel(_weekStart) : bnMonthYear(_month);

  /// সারাংশের লেখা — WhatsApp-এ পাঠানোর জন্য (ভাষা অনুযায়ী)।
  String _summaryText(List<LedgerEntry> entries, Totals totals, Map<String, List<LedgerEntry>> byCustomer) {
    final buf = StringBuffer();
    buf.writeln(_weekly ? Lang.t('summary_title_week') : Lang.t('summary_title_month'));
    buf.writeln(_periodLabel);
    buf.writeln('${Lang.t('total_baki')}: ${taka(totals.totalBaki)}');
    buf.writeln('${Lang.t('total_joma')}: ${taka(totals.totalJoma)}');
    // নিট ঋণাত্মক হলে (জমা বেশি) "অগ্রিম: ৳X" প্লাস অঙ্কে।
    final net = balanceLabel(totals.balance,
        dueLabel: Lang.t('net'), advanceLabel: Lang.t('advance'));
    buf.writeln('${net.label}: ${taka(net.amount)}');
    buf.writeln(Lang.t('total_transactions').replaceAll('{count}', bn('${entries.length}')));
    if (!widget.me.isCustomer) {
      final names = byCustomer.keys.toList()..sort();
      for (final n in names) {
        final t = Totals.fromEntries(byCustomer[n]!);
        buf.writeln('$n: ${Lang.t('baki_amount').replaceAll('{amount}', taka(t.totalBaki))}, ${Lang.t('joma_amount').replaceAll('{amount}', taka(t.totalJoma))}');
      }
    }
    buf.writeln('— ${widget.me.shopName ?? widget.me.name}');
    return buf.toString();
  }

  /// সারাংশ WhatsApp-এ খুলে দেয় (নম্বর ছাড়া — যাকে পাঠাতে চায় সে বেছে নেবে)।
  Future<void> _shareSummaryWhatsApp(List<LedgerEntry> entries, Totals totals, Map<String, List<LedgerEntry>> byCustomer) async {
    final text = _summaryText(entries, totals, byCustomer);
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(Lang.t('msg_app_failed'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = _periodEntries;
    final totals = Totals.fromEntries(entries);
    // নিট ঋণাত্মক হলে (জমা বেশি) কার্ডে "অগ্রিম" প্লাস অঙ্কে সবুজ।
    final net = balanceLabel(totals.balance,
        dueLabel: Lang.t('net'), advanceLabel: Lang.t('advance'));
    // কাস্টমার অনুযায়ী ভাগ (দোকানদারের জন্য)।
    final byCustomer = <String, List<LedgerEntry>>{};
    for (final e in entries) {
      byCustomer.putIfAbsent(e.customerName, () => []).add(e);
    }
    final names = byCustomer.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(
        title: Text(Lang.t('monthly_report'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        actions: [
          if (entries.isNotEmpty)
            IconButton(
              iconSize: 28,
              icon: const Icon(Icons.chat, color: Colors.green),
              tooltip: Lang.t('share_summary_whatsapp'),
              onPressed: () => _shareSummaryWhatsApp(entries, totals, byCustomer),
            ),
          if (entries.isNotEmpty)
            IconButton(
              iconSize: 28,
              icon: const Icon(Icons.picture_as_pdf),
              tooltip: Lang.t('send_report_pdf'),
              onPressed: () async {
                final shop = await widget.api.shopHeader(widget.me);
                if (!context.mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MonthlyPdfPreviewScreen(
                      month: _month,
                      entries: entries,
                      shopName: shop.name,
                      ownerName: widget.me.name,
                      shopPhone: shop.phone,
                      shopAddress: shop.address,
                      shopVerified: shop.verified,
                      title: _weekly
                          ? '${Lang.t('summary_title_week')} — ${_periodLabel}'
                          : null,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      // পুরো পর্দা একসাথে স্ক্রল হয় — ছোট ডিসপ্লে/বড় ফন্টে কিছু
      // কেটে যাবে না; বড় ডিসপ্লেতে মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
      body: ResponsiveBody(
        child: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(Lang.t('monthly'), style: const TextStyle(fontSize: 16))),
              ButtonSegment(value: true, label: Text(Lang.t('weekly'), style: const TextStyle(fontSize: 16))),
            ],
            selected: {_weekly},
            onSelectionChanged: (s) => setState(() => _weekly = s.first),
          ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(() {
                if (_weekly) {
                  _weekStart = _weekStart.subtract(const Duration(days: 7));
                } else {
                  _month = DateTime(_month.year, _month.month - 1);
                }
              }),
            ),
            Flexible(
              child: Text(_periodLabel,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () {
                if (_weekly) {
                  final current = _saturdayOf(DateTime.now());
                  if (_weekStart.isBefore(current)) {
                    setState(() => _weekStart = _weekStart.add(const Duration(days: 7)));
                  }
                } else {
                  final now = DateTime.now();
                  if (_month.year < now.year ||
                      (_month.year == now.year && _month.month < now.month)) {
                    setState(() => _month = DateTime(_month.year, _month.month + 1));
                  }
                }
              },
            ),
          ]),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Expanded(child: _card(Lang.t('total_baki'), totals.totalBaki, Colors.red)),
            const SizedBox(width: 10),
            Expanded(child: _card(Lang.t('total_joma'), totals.totalJoma, Colors.green)),
            const SizedBox(width: 10),
            Expanded(
                child: _card(net.label, net.amount,
                    net.advance ? Colors.green : Colors.orange)),
          ]),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(Lang.t('total_transactions').replaceAll('{count}', bn('${entries.length}')),
                style: const TextStyle(fontSize: 16)),
          ),
          ),
        ),
        if (_loading)
          const SliverToBoxAdapter(child: LinearProgressIndicator()),
        if (entries.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: Text(_weekly ? Lang.t('no_transactions_week') : Lang.t('no_transactions_month'), style: const TextStyle(fontSize: 16))),
          )
        else if (widget.me.isCustomer)
          _entrySliver(entries)
        else
          SliverList.builder(
                      itemCount: names.length,
                      itemBuilder: (c, i) {
                        final n = names[i];
                        final t = Totals.fromEntries(byCustomer[n]!);
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          leading: CircleAvatar(child: Text(n.isEmpty ? '?' : n.characters.first, style: const TextStyle(fontSize: 18))),
                          title: Text(n,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                          subtitle: Text(Lang.t('transactions_count').replaceAll('{count}', bn('${byCustomer[n]!.length}')),
                              style: const TextStyle(fontSize: 15)),
                          // বড় অঙ্ক মাপমতো ছোট হয়ে বসবে, নামের
                          // জায়গা পুরোটা খেয়ে ফেলবে না।
                          trailing: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 140),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(Lang.t('baki_amount').replaceAll('{amount}', taka(t.totalBaki)),
                                      maxLines: 1,
                                      style: const TextStyle(color: Colors.red, fontSize: 18, fontWeight: FontWeight.bold)),
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(Lang.t('joma_amount').replaceAll('{amount}', taka(t.totalJoma)),
                                      maxLines: 1,
                                      style: const TextStyle(color: Colors.green, fontSize: 18, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ]),
      ),
    );
  }

  Widget _card(String label, double amount, Color color) => Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
            color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(16)),
        // বড় অঙ্ক/বড় ফন্টে লেখা যেন কার্ডের বাইরে কেটে না যায়।
        child: Column(children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(taka(amount), maxLines: 1,
                style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 28)),
          ),
        ]),
      );

  Widget _entrySliver(List<LedgerEntry> entries) => SliverList.builder(
        itemCount: entries.length,
        itemBuilder: (c, i) {
          final e = entries[i];
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            leading: CircleAvatar(
              backgroundColor: e.isBaki ? Colors.red.shade100 : Colors.green.shade100,
              child: Icon(e.isBaki ? Icons.shopping_bag : Icons.payments,
                  color: e.isBaki ? Colors.red : Colors.green),
            ),
            title: Text('${e.isBaki ? Lang.t('baki') : Lang.t('joma')}  ${taka(e.amount)}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            subtitle: Text('${bnDate(parseIso(e.date))}'
                '${e.paymentMethodBn.isEmpty ? '' : ' • ${e.paymentMethodBn}'}'
                '${e.note.isEmpty ? '' : ' — ${e.note}'}',
                style: const TextStyle(fontSize: 15)),
          );
        },
      );
}
