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

/// ছাপার পাতার কালির রঙ — ডার্ক মোডেও লেখা গাঢ়ই থাকবে।
/// (রঙ না দিলে ডার্ক থিমের ক্রিম লেখা ক্রিম পাতায় অদৃশ্য হয়ে
/// যেত — PDF ফাঁকা যাওয়ার আসল কারণ ছিল এটাই।)
const _pdfInk = Color(0xFF12211D);

TextStyle _t(double size, {FontWeight? weight, Color? color}) => TextStyle(
    fontFamily: _pdfFont,
    fontSize: size,
    fontWeight: weight,
    color: color ?? _pdfInk);

Widget _pdfHeader(String shopName, String title, List<String> lines, {bool verified = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Flexible(child: Text(shopName, style: _t(26, weight: FontWeight.bold))),
          if (verified) ...[
            const SizedBox(width: 8),
            const Icon(Icons.verified, color: Color(0xFF1D7BF5), size: 26),
            const SizedBox(width: 4),
            Text(Lang.t('verified'), style: _t(15, weight: FontWeight.bold, color: const Color(0xFF1D7BF5))),
          ],
        ]),
        Text(title, style: _t(15, color: Colors.grey.shade700)),
        const SizedBox(height: 6),
        for (final l in lines) Text(l, style: _t(14)),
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
                      style: _t(15, weight: FontWeight.bold)),
                ))
            .toList(),
      ),
    );

TableRow _pdfTableHeader(List<String> headers) => TableRow(
      decoration: const BoxDecoration(color: Color(0xFF0F766E)),
      children: headers
          .map((h) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                child: Text(h, style: _t(14, weight: FontWeight.bold, color: Colors.white)),
              ))
          .toList(),
    );

TableRow _pdfTableRow(List<String> cells) => TableRow(
      children: cells
          .map((c) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                child: Text(c, style: _t(14)),
              ))
          .toList(),
    );

/// দোকানের ফোন/ঠিকানার লাইন — খালি থাকলে বাদ যায়।
List<String> shopInfoLines(String phone, String address) => [
      if (phone.isNotEmpty) Lang.t('pdf_phone').replaceAll('{phone}', bn(phone)),
      if (address.isNotEmpty) Lang.t('pdf_address').replaceAll('{address}', address),
    ];

/// এক কাস্টমারের পুরো হিসাবের ছাপার পাতা।
class LedgerPdfView extends StatelessWidget {
  final AppUser customer;
  final List<LedgerEntry> entries;
  final String shopName;
  final String shopPhone;
  final String shopAddress;
  final bool shopVerified;
  const LedgerPdfView({super.key, required this.customer, required this.entries, required this.shopName, this.shopPhone = '', this.shopAddress = '', this.shopVerified = false});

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
          ...shopInfoLines(shopPhone, shopAddress),
          if (customer.address != null && customer.address!.isNotEmpty)
            Lang.t('pdf_customer_address').replaceAll('{address}', customer.address!),
          Lang.t('pdf_date').replaceAll('{date}', bnDate(DateTime.now())),
        ], verified: shopVerified),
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
          // অগ্রিম থাকলে "অগ্রিম আছে: ৳X" প্লাস অঙ্কে — মাইনাস নয়।
          () {
            final b = balanceLabel(totals.balance,
                dueLabel: Lang.t('balance_due'),
                advanceLabel: Lang.t('advance_due'));
            return (b.label, b.amount);
          }(),
        ]),
        const SizedBox(height: 8),
        Text(
            Lang.t('amount_in_words').replaceAll(
                '{words}',
                takaInWords(
                    totals.balance < 0 ? -totals.balance : totals.balance)),
            style: _t(14)),
      ]),
    );
  }
}

/// মাসিক রিপোর্টের ছাপার পাতা।
/// সাপ্তাহিক মোডে [title] দিলে মাসের নামের বদলে সপ্তাহের শিরোনাম ছাপা হয়।
class MonthlyPdfView extends StatelessWidget {
  final DateTime month;
  final List<LedgerEntry> entries;
  final String shopName;
  final String ownerName;
  final String shopPhone;
  final String shopAddress;
  final String? title;
  final bool shopVerified;
  const MonthlyPdfView({super.key, required this.month, required this.entries, required this.shopName, required this.ownerName, this.shopPhone = '', this.shopAddress = '', this.title, this.shopVerified = false});

  @override
  Widget build(BuildContext context) {
    final totals = Totals.fromEntries(entries);
    final sorted = [...entries]..sort((a, b) => a.date.compareTo(b.date));
    return Container(
      color: const Color(0xFFF7F3EA),
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _pdfHeader(shopName, title ?? Lang.t('pdf_monthly_title').replaceAll('{month}', bnMonthYear(month)), [
          ownerName,
          ...shopInfoLines(shopPhone, shopAddress),
          Lang.t('total_transactions').replaceAll('{count}', bn('${sorted.length}')),
        ], verified: shopVerified),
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
          // নিট ঋণাত্মক হলে (জমা বেশি) "অগ্রিম: ৳X" প্লাস অঙ্কে।
          () {
            final b = balanceLabel(totals.balance,
                dueLabel: Lang.t('net'), advanceLabel: Lang.t('advance'));
            return (b.label, b.amount);
          }(),
        ]),
      ]),
    );
  }
}

/// পুরো দোকানের বাকির তালিকার ছাপার পাতা — যাদের বাকি আছে
/// শুধু তারাই, বাকি বেশি যাদের তারা উপরে, শেষে মোট বাকি।
class ShopDueListPdfView extends StatelessWidget {
  final List<({AppUser customer, double balance})> due;
  final String shopName;
  final String shopPhone;
  final String shopAddress;
  final bool shopVerified;
  const ShopDueListPdfView({super.key, required this.due, required this.shopName, this.shopPhone = '', this.shopAddress = '', this.shopVerified = false});

  @override
  Widget build(BuildContext context) {
    // শুধু যাদের বাকি আছে তারাই — অগ্রিম/পরিশোধ করা কাস্টমার
    // এই তালিকায় আসবে না, মোটও ঋণাত্মক হবে না।
    final sorted = due.where((e) => e.balance > 0).toList()
      ..sort((a, b) => b.balance.compareTo(a.balance));
    final total = sorted.fold(0.0, (s, e) => s + e.balance);
    return Container(
      color: const Color(0xFFF7F3EA),
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _pdfHeader(shopName, Lang.t('pdf_due_list_title'), [
          ...shopInfoLines(shopPhone, shopAddress),
          Lang.t('pdf_date').replaceAll('{date}', bnDate(DateTime.now())),
          Lang.t('remind_all_header')
              .replaceAll('{count}', bn('${sorted.length}'))
              .replaceAll('{amount}', taka(total)),
        ], verified: shopVerified),
        Table(
          border: TableBorder.all(color: Colors.grey.shade400),
          columnWidths: const {
            0: FixedColumnWidth(36),
            1: FlexColumnWidth(),
            2: FixedColumnWidth(120),
            3: FixedColumnWidth(100),
          },
          children: [
            _pdfTableHeader(['#', Lang.t('customer'), Lang.t('mobile_number'), Lang.t('baki')]),
            for (var i = 0; i < sorted.length; i++)
              _pdfTableRow([
                bn('${i + 1}'),
                sorted[i].customer.name,
                bn(sorted[i].customer.phone),
                taka(sorted[i].balance),
              ]),
          ],
        ),
        _pdfTotalsRow([(Lang.t('total_baki'), total)]),
      ]),
    );
  }
}

/// জমার রসিদের ছাপার পাতা।
class ReceiptPdfView extends StatelessWidget {
  final String shopName;
  final String shopPhone;
  final String shopAddress;
  final AppUser customer;
  final double amount;
  final String method; // cash | bkash | nagad
  final DateTime date;
  final double balanceAfter;
  final bool shopVerified;
  const ReceiptPdfView({
    super.key,
    required this.shopName,
    required this.customer,
    required this.amount,
    required this.method,
    required this.date,
    required this.balanceAfter,
    this.shopPhone = '',
    this.shopAddress = '',
    this.shopVerified = false,
  });

  String get _methodLabel => switch (method) {
        'bkash' => Lang.t('pay_bkash'),
        'nagad' => Lang.t('pay_nagad'),
        _ => Lang.t('pay_cash'),
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF7F3EA),
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _pdfHeader(shopName, Lang.t('receipt_title'), [
          ...shopInfoLines(shopPhone, shopAddress),
        ], verified: shopVerified),
        const SizedBox(height: 8),
        Text(Lang.t('receipt_customer').replaceAll('{name}', customer.name),
            style: _t(16)),
        const SizedBox(height: 6),
        Text(Lang.t('receipt_amount').replaceAll('{amount}', taka(amount)),
            style: _t(22, weight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(
            Lang.t('amount_in_words')
                .replaceAll('{words}', takaInWords(amount)),
            style: _t(15)),
        const SizedBox(height: 6),
        Text(Lang.t('receipt_method').replaceAll('{method}', _methodLabel),
            style: _t(16)),
        const SizedBox(height: 6),
        Text(Lang.t('receipt_date').replaceAll('{date}', bnDate(date)),
            style: _t(16)),
        const SizedBox(height: 12),
        const Divider(thickness: 2),
        const SizedBox(height: 8),
        // জমার পর অগ্রিম থাকলে "জমার পরের অগ্রিম" প্লাস অঙ্কে।
        Text(
            Lang.t(balanceAfter < 0 ? 'receipt_advance' : 'receipt_balance')
                .replaceAll('{amount}',
                    taka(balanceAfter < 0 ? -balanceAfter : balanceAfter)),
            style: _t(18, weight: FontWeight.bold)),
      ]),
    );
  }
}
