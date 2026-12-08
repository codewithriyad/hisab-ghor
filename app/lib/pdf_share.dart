
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'lang.dart';
import 'models.dart';
import 'printable_views.dart';

/// হিসাব PDF — উইজেটের ছবি তুলে PDF বানানো হয়।
/// (PDF প্যাকেজের টেক্সটে বাংলা যুক্তাক্ষর ভেঙে যায় বলে সরাসরি
/// টেক্সট দিয়ে PDF বানানো হয় না — Flutter-এর টেক্সট ইঞ্জিন
/// বাংলা ঠিকভাবে সাজায়, তাই ছবি তোলাই সঠিক পথ।)

/// উইজেটটিকে পর্দার বাইরে (অফ-স্ক্রিন) এঁকে পুরো ছবি তোলো।
/// স্ক্রল ভিউয়ের ভেতরের দৃশ্যমান অংশ নয় — পুরো লম্বা হিসাবটাই আসে।
Future<Uint8List> captureWidgetPng(BuildContext context, Widget content,
    {double width = 560}) async {
  final key = GlobalKey();
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -10000,
      top: 0,
      width: width,
      child: RepaintBoundary(
        key: key,
        // ছাপার পাতা সবসময় হালকা থিমে আঁকা হবে — অ্যাপ ডার্ক
        // মোডে থাকলেও লেখা গাঢ় থাকবে, ক্রিম পাতায় হারাবে না।
        // ফন্টের মাপও নকশার মাপেই থাকবে — ফোনে বড় ফন্ট সেটিং
        // থাকলেও ছাপার পাতার লেআউট ভাঙবে না।
        child: MediaQuery.withClampedTextScaling(
          minScaleFactor: 1,
          maxScaleFactor: 1,
          child: Theme(
            data: ThemeData.light(useMaterial3: true),
            child: DefaultTextStyle(
              style: const TextStyle(color: Color(0xFF12211D)),
              child: Material(color: Colors.white, child: content),
            ),
          ),
        ),
      ),
    ),
  );
  Overlay.of(context).insert(entry);
  // এক ফ্রেম আঁকা হতে দাও, তারপর ছবি তোলো।
  await Future.delayed(const Duration(milliseconds: 200));
  try {
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    entry.remove();
  }
}

/// লম্বা PNG-কে A4 অনুপাতের পাতায় কেটে PDF বানাও।
Future<File> pngToPdf(Uint8List png, String fileName) async {
  final decoded = img.decodePng(png)!;
  final pageH = (decoded.width * 1.4142).round(); // A4 অনুপাত
  final doc = pw.Document();
  var y = 0;
  while (y < decoded.height) {
    final h = min(pageH, decoded.height - y);
    final slice =
        img.copyCrop(decoded, x: 0, y: y, width: decoded.width, height: h);
    final sliceBytes = Uint8List.fromList(img.encodePng(slice));
    final isShortLast = y + h >= decoded.height && h < pageH;
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (ctx) => isShortLast
          ? pw.Align(
              alignment: pw.Alignment.topCenter,
              child: pw.Image(pw.MemoryImage(sliceBytes), fit: pw.BoxFit.fitWidth))
          : pw.Image(pw.MemoryImage(sliceBytes), fit: pw.BoxFit.fill),
    ));
    y += h;
  }
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$fileName');
  await file.writeAsBytes(await doc.save());
  return file;
}

/// উইজেটের ছবি তুলে PDF বানিয়ে শেয়ার করো।
Future<void> shareWidgetAsPdf({
  required BuildContext context,
  required Widget content,
  required String fileName,
  required String shareText,
  required String subject,
}) async {
  final png = await captureWidgetPng(context, content);
  final file = await pngToPdf(png, fileName);
  await SharePlus.instance.share(ShareParams(
    files: [XFile(file.path)],
    text: shareText,
    subject: subject,
  ));
}

/// PDF প্রিভিউর পাতা — নকশার প্রস্থে (560) আঁকা পাতাটা পর্দার
/// প্রস্থে মাপমতো ছোট করে দেখানো হয়, তাই ছোট ফোনেও টেবিলের
/// কলাম চেপে যায় না, কিছু কেটেও যায় না; বড় ডিসপ্লেতে মাঝখানে
/// নকশার প্রস্থেই থাকে। ফন্টের মাপ ছাপার নকশার মাপেই থাকে।
Widget _pdfPreviewBody(Widget view) => SingleChildScrollView(
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 560,
            child: MediaQuery.withClampedTextScaling(
              minScaleFactor: 1,
              maxScaleFactor: 1,
              child: view,
            ),
          ),
        ),
      ),
    );

/// প্রিভিউ পর্দার নিচের শেয়ার বোতাম — বড় ডিসপ্লেতে মাঝখানে
/// সর্বোচ্চ প্রস্থে থাকে, ছোট ফোনে পুরো প্রস্থ নেয়।
Widget _pdfShareBar(VoidCallback onPressed) => SafeArea(
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: onPressed,
              icon: const Icon(Icons.share),
              label: Text(Lang.t('share_pdf'), style: const TextStyle(fontSize: 17)),
            ),
          ),
        ),
      ),
    );

/// এক কাস্টমারের হিসাব — প্রিভিউ দেখে PDF শেয়ার করার পর্দা।
class CustomerPdfPreviewScreen extends StatelessWidget {
  final AppUser customer;
  final List<LedgerEntry> entries;
  final String shopName;
  final String shopPhone;
  final String shopAddress;
  final bool shopVerified;
  const CustomerPdfPreviewScreen(
      {super.key, required this.customer, required this.entries, required this.shopName, this.shopPhone = '', this.shopAddress = '', this.shopVerified = false});

  @override
  Widget build(BuildContext context) {
    final view = LedgerPdfView(customer: customer, entries: entries, shopName: shopName, shopPhone: shopPhone, shopAddress: shopAddress, shopVerified: shopVerified);
    return Scaffold(
      appBar: AppBar(title: Text(Lang.t('pdf_ledger_appbar'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
      body: _pdfPreviewBody(view),
      bottomNavigationBar: _pdfShareBar(() async {
        try {
          await shareWidgetAsPdf(
            context: context,
            content: view,
            fileName: 'hisab-${customer.phone}.pdf',
            shareText: Lang.t('share_ledger_text').replaceAll('{name}', customer.name).replaceAll('{shop}', shopName),
            subject: Lang.t('share_ledger_subject').replaceAll('{name}', customer.name),
          );
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(Lang.t('pdf_failed').replaceAll('{error}', '$e'))));
          }
        }
      }),
    );
  }
}

/// মাসিক রিপোর্ট — প্রিভিউ দেখে PDF শেয়ার করার পর্দা।
class MonthlyPdfPreviewScreen extends StatelessWidget {
  final DateTime month;
  final List<LedgerEntry> entries;
  final String shopName;
  final String ownerName;
  final String shopPhone;
  final String shopAddress;
  final String? title;
  final bool shopVerified;
  const MonthlyPdfPreviewScreen(
      {super.key, required this.month, required this.entries, required this.shopName, required this.ownerName, this.shopPhone = '', this.shopAddress = '', this.title, this.shopVerified = false});

  @override
  Widget build(BuildContext context) {
    final view = MonthlyPdfView(
        month: month, entries: entries, shopName: shopName, ownerName: ownerName, shopPhone: shopPhone, shopAddress: shopAddress, title: title, shopVerified: shopVerified);
    return Scaffold(
      appBar: AppBar(title: Text(Lang.t('pdf_monthly_appbar'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
      body: _pdfPreviewBody(view),
      bottomNavigationBar: _pdfShareBar(() async {
        try {
          await shareWidgetAsPdf(
            context: context,
            content: view,
            fileName:
                'hisab-report-${month.year}-${month.month.toString().padLeft(2, '0')}.pdf',
            shareText: Lang.t('share_monthly_text').replaceAll('{shop}', shopName),
            subject: Lang.t('share_monthly_subject'),
          );
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(Lang.t('pdf_failed').replaceAll('{error}', '$e'))));
          }
        }
      }),
    );
  }
}

/// পুরো দোকানের বাকির তালিকা — প্রিভিউ দেখে PDF শেয়ার করার পর্দা।
class ShopDueListPdfPreviewScreen extends StatelessWidget {
  final List<({AppUser customer, double balance})> due;
  final String shopName;
  final String shopPhone;
  final String shopAddress;
  final bool shopVerified;
  const ShopDueListPdfPreviewScreen(
      {super.key, required this.due, required this.shopName, this.shopPhone = '', this.shopAddress = '', this.shopVerified = false});

  @override
  Widget build(BuildContext context) {
    final view = ShopDueListPdfView(due: due, shopName: shopName, shopPhone: shopPhone, shopAddress: shopAddress, shopVerified: shopVerified);
    return Scaffold(
      appBar: AppBar(title: Text(Lang.t('all_due_pdf'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
      body: _pdfPreviewBody(view),
      bottomNavigationBar: _pdfShareBar(() async {
        try {
          await shareWidgetAsPdf(
            context: context,
            content: view,
            fileName: 'hisab-due-list.pdf',
            shareText: Lang.t('share_due_text').replaceAll('{shop}', shopName),
            subject: Lang.t('share_due_subject'),
          );
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(Lang.t('pdf_failed').replaceAll('{error}', '$e'))));
          }
        }
      }),
    );
  }
}
