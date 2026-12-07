import 'package:flutter/material.dart';
import 'lang.dart';
import 'models.dart';
import 'utils.dart';

/// PDF-এ যাওয়া হিসাবের ছাপার লেআউট (Flutter উইজেট)।
/// PDF প্যাকেজের টেক্সটে বাংলা যুক্তাক্ষর/কার ভেঙে যায় বলে
/// হিসাবটা প্রথমে উইজেট হিসেবে আঁকা হয় (Flutter-এর টেক্সট
/// ইঞ্জিন বাংলা ঠিকভাবে সাজায়), তারপর ছবি তুলে PDF বানানো হয়।
/// ফন্ট: Hind Siliguri (pubspec-এ পরিবার হিসেবে নিবন্ধিত)।

const _pdfFont = 'Hind Siliguri';

TextStyle _t(double size, {FontWeight? weight, Color? color}) =>
    TextStyle(fontFamily: _pdfFont, fontSize: size, fontWeight: weight, color: color);

Widget _pdfHeader(String shopName, String title, List<String> lines) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(shopName, style: _t(24, weight: FontWeight.bold)),
        Text(title, style: _t(13, color: Colors.grey.shade700)),
        const SizedBox(height: 6),
        for (final l in lines) Text(l, style: _t(13)),
        const SizedBox(height: 8),
        const Divider(thickness: 2),
      ],
    );

Widget _pdfTotalsRow(List<(String, double)> items) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: items
            .map((it) => Expanded(
                  child: Text('${it.$1}: ${taka(it.$2)}',
                      style: _t(13, weight: FontWeight.bold)),
                ))
            .toList(),
      ),
    );

TableRow _pdfTableHeader(List<String> headers) => TableRow(
      decoration: const BoxDecoration(color: Color(0xFF0F766E)),
      children: headers
          .map((h) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                child: Text(h, style: _t(12, weight: FontWeight.bold, color: Colors.white)),
              ))
          .toList(),
    );

TableRow _pdfTableRow(List<String> cells) => TableRow(
      children: cells
          .map((c) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                child: Text(c, style: _t(12)),
              ))
          .toList(),
    );

/// এক কাস্টমারের পুরো হিসাবের ছাপার পাতা।
class LedgerPdfView extends StatelessWidget {
  final AppUser customer;
  final List<LedgerEntry> entries;
  final String shopName;
  const LedgerPdfView({super.key, required this.customer, required this.entries, required this.shopName});

  @override
  Widget build(BuildContext context) {
    final totals = Totals.fromEntries(entries);
    final sorted = [...entries]..sort((a, b) => a.date.compareTo(b.date));
    return Container(
      color: const Color(0xFFF7F3EA),
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _pdfHeader(shopName, Lang.t('pdf_ledger_title'), [
          Lang.t('pdf_name_mobile').replaceAll('{name}', customer.name).replaceAll('{phone}', bn(customer.phone)),
          Lang.t('pdf_date').replaceAll('{date}', bnDate(DateTime.now())),
        ]),
        Table(
          border: TableBorder.all(color: Colors.grey.shade400),
          columnWidths: const {
            0: FixedColumnWidth(90),
            1: FlexColumnWidth(),
            2: FixedColumnWidth(90),
            3: FixedColumnWidth(90),
          },
          children: [
            _pdfTableHeader([Lang.t('date'), Lang.t('description'), Lang.t('baki'), Lang.t('joma')]),
            for (final e in sorted)
              _pdfTableRow([
                bnDate(parseIso(e.date)),
                '${e.isBaki ? Lang.t('baki') : Lang.t('joma')}${e.note.isEmpty ? '' : ' — ${e.note}'}${e.paymentMethodBn.isEmpty ? '' : ' (${e.paymentMethodBn})'}',
                e.isBaki ? taka(e.amount) : '',
                e.isBaki ? '' : taka(e.amount),
              ]),
          ],
        ),
        _pdfTotalsRow([
          (Lang.t('total_baki'), totals.totalBaki),
          (Lang.t('total_joma'), totals.totalJoma),
          (Lang.t('balance_due'), totals.balance),
        ]),
      ]),
    );
  }
}

/// মাসিক রিপোর্টের ছাপার পাতা।
class MonthlyPdfView extends StatelessWidget {
  final DateTime month;
  final List<LedgerEntry> entries;
  final String shopName;
  final String ownerName;
  const MonthlyPdfView({super.key, required this.month, required this.entries, required this.shopName, required this.ownerName});

  @override
  Widget build(BuildContext context) {
    final totals = Totals.fromEntries(entries);
    final sorted = [...entries]..sort((a, b) => a.date.compareTo(b.date));
    return Container(
      color: const Color(0xFFF7F3EA),
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _pdfHeader(shopName, Lang.t('pdf_monthly_title').replaceAll('{month}', bnMonthYear(month)), [
          ownerName,
          Lang.t('total_transactions').replaceAll('{count}', bn('${sorted.length}')),
        ]),
        Table(
          border: TableBorder.all(color: Colors.grey.shade400),
          columnWidths: const {
            0: FixedColumnWidth(80),
            1: FixedColumnWidth(110),
            2: FlexColumnWidth(),
            3: FixedColumnWidth(80),
            4: FixedColumnWidth(80),
          },
          children: [
            _pdfTableHeader([Lang.t('date'), Lang.t('customer'), Lang.t('description'), Lang.t('baki'), Lang.t('joma')]),
            for (final e in sorted)
              _pdfTableRow([
                bnDate(parseIso(e.date)),
                e.customerName,
                '${e.isBaki ? Lang.t('baki') : Lang.t('joma')}${e.note.isEmpty ? '' : ' — ${e.note}'}${e.paymentMethodBn.isEmpty ? '' : ' (${e.paymentMethodBn})'}',
                e.isBaki ? taka(e.amount) : '',
                e.isBaki ? '' : taka(e.amount),
              ]),
          ],
        ),
        _pdfTotalsRow([
          (Lang.t('total_baki'), totals.totalBaki),
          (Lang.t('total_joma'), totals.totalJoma),
          (Lang.t('net'), totals.balance),
        ]),
      ]),
    );
  }
}
