import 'package:flutter/material.dart';
import 'lang.dart';
import 'models.dart';
import 'pdf_share.dart';
import 'responsive.dart';
import 'utils.dart';

/// ভেরিফাইড সার্টিফিকেট — অনুমোদিত ডিজাইন (ক্রিম কাগজ, সোনালি বর্ডার,
/// নীল টিক, সোনালি-সবুজ সীল)।
///
/// A4 শর্ত: সার্টিফিকেটের উইজেট A4 অনুপাতে (1 : 1.414) — 560×792।
/// `shareWidgetAsPdf` ছবি তোলে 560 প্রস্থে, আর PDF পাতা A4-তে কাটে
/// 560×792 হিসেবে — তাই পুরো সার্টিফিকেট এক পাতায়, কোনো বাড়তি
/// সাদা জায়গা বা বিকৃতি ছাড়া, প্রিন্টে A4 কাগজে ঠিকমতো বসে।
/// স্ক্রিনেও একই অনুপাত (FittedBox-এ ছোট করে দেখানো হয়)।
///
/// বাংলা লেখায় কোনো letter-spacing নেই — স্পেস শুধু শব্দের পরে।
/// (শুধু লাতিন "CERTIFICATE OF VERIFICATION" লাইনে letter-spacing চলে।)
/// সব তথ্য অ্যাপ থেকে অটোমেটিক বসে — কিছু হাতে লিখতে হয় না।

const _certCream = Color(0xFFF7F3EA);
const _certInk = Color(0xFF12211D);
const _certGold = Color(0xFFC9A227);
const _certGoldBrown = Color(0xFF8A7A3A);
const _certBody = Color(0xFF3D3A2E);
const _certBlue = Color(0xFF1D7BF5);
const _certSerif = 'Noto Serif Bengali';
const _certSans = 'Hind Siliguri';

/// সার্টিফিকেটের নকশা-প্রস্থ (PDF ক্যাপচারও এই প্রস্থে হয়)।
const double certWidth = 560;
const double certHeight = certWidth * 1.4142;

/// সার্টিফিকেট নং: "HG-" + ভেরিফাইডের বছর + "-" + দোকান কোডের শেষ ৪ ডিজিট
/// (যেমন HG-2026-4821) — প্রত্যেক দোকানে আলাদা হয়।
String certificateNumber({required String? shopCode, required DateTime verifiedDate}) {
  final digits = (shopCode ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  final last4 = digits.length >= 4
      ? digits.substring(digits.length - 4)
      : digits.padLeft(4, '0');
  return 'HG-${verifiedDate.year}-$last4';
}

/// বাড়ির ছাদের লোগো (অ্যাপের আইকনের মতো — গাঢ় সবুজ ভরাট + সোনালি আউটলাইন)।
class _HouseLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(23, 2)
      ..lineTo(44, 16)
      ..lineTo(38, 16)
      ..lineTo(38, 30)
      ..lineTo(28, 30)
      ..lineTo(28, 21)
      ..lineTo(18, 21)
      ..lineTo(18, 30)
      ..lineTo(8, 30)
      ..lineTo(8, 16)
      ..lineTo(2, 16)
      ..close();
    canvas.drawPath(path, Paint()..color = _certInk..style = PaintingStyle.fill);
    canvas.drawPath(
        path, Paint()..color = _certGold..style = PaintingStyle.stroke..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// সার্টিফিকেটের ভেতরের লেআউট (স্থির A4 মাপ — স্ক্রিন ও PDF দুই জায়গাতেই একই)।
class CertificateView extends StatelessWidget {
  final String shopName;
  final String ownerName;
  final String shopCode;
  final DateTime verifiedDate;
  const CertificateView({
    super.key,
    required this.shopName,
    required this.ownerName,
    required this.shopCode,
    required this.verifiedDate,
  });

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Text(label, style: const TextStyle(fontFamily: _certSans, fontSize: 14, color: _certGoldBrown)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: const TextStyle(fontFamily: _certSans, fontSize: 14, fontWeight: FontWeight.bold, color: _certInk)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final certNo = certificateNumber(shopCode: shopCode, verifiedDate: verifiedDate);
    // সার্টিফিকেট ছাপার কাগজের মতো স্থির মাপের (560×792) — ফোনের
    // বড় ফন্ট সেটিংয়ে লেখা বড় হয়ে গেলে ভেতরের লেআউট ভেঙে যেত,
    // তাই এখানে ফন্টের মাপ সবসময় নকশার মাপেই থাকে (স্ক্রিন ও
    // PDF দুই জায়গাতেই একই দেখায়)।
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 1,
      maxScaleFactor: 1,
      child: SizedBox(
      width: certWidth,
      height: certHeight,
      child: Container(
        color: _certCream,
        padding: const EdgeInsets.all(10),
        child: Container(
          decoration: BoxDecoration(border: Border.all(color: _certGold, width: 3)),
          padding: const EdgeInsets.all(10),
          child: Container(
            decoration: BoxDecoration(border: Border.all(color: _certGold, width: 1)),
            padding: const EdgeInsets.fromLTRB(26, 22, 26, 20),
            child: Column(children: [
              // উপরে: লোগো + নাম + ট্যাগলাইন।
              SizedBox(
                width: 46,
                height: 34,
                child: CustomPaint(painter: _HouseLogoPainter()),
              ),
              const SizedBox(height: 2),
              const Text('হিসাব ঘর',
                  style: TextStyle(fontFamily: _certSerif, fontSize: 26, fontWeight: FontWeight.bold, color: _certInk)),
              const SizedBox(height: 2),
              const Text('ডিজিটাল বাকির খাতা',
                  style: TextStyle(fontFamily: _certSans, fontSize: 12, color: _certGoldBrown)),
              const SizedBox(height: 16),
              // নীল টিক + শিরোনাম।
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(color: _certBlue, shape: BoxShape.circle),
                child: const Icon(Icons.check, color: Colors.white, size: 26),
              ),
              const SizedBox(height: 8),
              Text(Lang.t('certificate_title'),
                  style: const TextStyle(fontFamily: _certSerif, fontSize: 30, fontWeight: FontWeight.bold, color: _certInk)),
              const Text('CERTIFICATE OF VERIFICATION',
                  style: TextStyle(fontFamily: _certSans, fontSize: 11, letterSpacing: 4, color: _certGoldBrown)),
              const SizedBox(height: 18),
              // মূল লেখা।
              Text(Lang.t('certificate_proves'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: _certSans, fontSize: 15, color: _certBody)),
              const SizedBox(height: 6),
              Text(shopName,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: _certSerif, fontSize: 32, fontWeight: FontWeight.bold, color: _certInk)),
              const SizedBox(height: 2),
              Text(Lang.t('certificate_body'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: _certSans, fontSize: 15, color: _certBody)),
              const SizedBox(height: 20),
              // তথ্যের বাক্স।
              Container(
                width: 420,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: _certGold), bottom: BorderSide(color: _certGold)),
                ),
                child: Column(children: [
                  _infoRow(Lang.t('certificate_owner'), ownerName),
                  _infoRow(Lang.t('shop_code'), shopCode),
                  _infoRow(Lang.t('certificate_verified_date'), bnLongDate(verifiedDate)),
                  _infoRow(Lang.t('certificate_no'), certNo),
                ]),
              ),
              const Spacer(),
              // নিচে মাঝখানে ভেরিফাইড সীল।
              Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _certGold, width: 2),
                ),
                child: ClipOval(
                  child: Image.asset('assets/brand/verified-seal.png',
                      width: 150, height: 150, fit: BoxFit.cover),
                ),
              ),
            ]),
          ),
        ),
      ),
      ),
    );
  }
}

/// ভেরিফাইড সার্টিফিকেট দেখার পর্দা — শুধু ভেরিফাইড দোকানদার পায়।
/// তথ্য অ্যাপ থেকে অটোমেটিক বসে; নিচে PDF পাঠানোর বোতাম (A4 পূর্ণ পেজ)।
class CertificateScreen extends StatefulWidget {
  final AppUser me;
  /// কোন দোকানের সার্টিফিকেট — ব্যাজ দোকান-ভিত্তিক, তাই নাম/কোড/
  /// তারিখ এই দোকানেরই। shop না দিলে প্রথম দোকানের আয়না (me)।
  final Shop? shop;
  const CertificateScreen({super.key, required this.me, this.shop});
  @override
  State<CertificateScreen> createState() => _CertificateScreenState();
}

class _CertificateScreenState extends State<CertificateScreen> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // সীলটা আগেই লোড করে রাখো — PDF-এর ছবিতে ফাঁকা না থাকে।
    precacheImage(const AssetImage('assets/brand/verified-seal.png'), context);
  }

  CertificateView get _view {
    final shop = widget.shop;
    final verifiedAt =
        DateTime.tryParse(shop?.verifiedAt ?? widget.me.verifiedAt ?? '') ??
            DateTime.now();
    return CertificateView(
      shopName: shop?.name ?? widget.me.shopName ?? widget.me.name,
      ownerName: widget.me.name,
      shopCode: shop?.code ?? widget.me.shopCode ?? '',
      verifiedDate: verifiedAt,
    );
  }

  Future<void> _sharePdf() async {
    await shareWidgetAsPdf(
      context: context,
      content: _view,
      fileName: 'hisab-ghor-certificate.pdf',
      shareText: '${widget.shop?.name ?? widget.me.shopName ?? widget.me.name} — ${Lang.t('certificate_title')}',
      subject: Lang.t('certificate_title'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(Lang.t('certificate_title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 20))),
      // বড় ডিসপ্লেতে সার্টিফিকেট অস্বাভাবিক বড় হবে না — মাঝখানে
      // সর্বোচ্চ প্রস্থে থাকবে; ছোট ফোনে পুরো প্রস্থেই বসবে।
      body: ResponsiveBody(
        maxWidth: 620,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: LayoutBuilder(builder: (context, constraints) {
            final w = constraints.maxWidth;
            return Center(
              child: SizedBox(
                width: w,
                height: w * 1.4142,
                child: FittedBox(
                  fit: BoxFit.fill,
                  child: SizedBox(width: certWidth, height: certHeight, child: _view),
                ),
              ),
            );
          }),
        ),
      ),
      bottomNavigationBar: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: FilledButton.icon(
              onPressed: _sharePdf,
              icon: const Icon(Icons.picture_as_pdf, size: 24),
              label: Text(Lang.t('certificate_pdf'), style: const TextStyle(fontSize: 17)),
            ),
          ),
        ),
      ),
    );
  }
}
