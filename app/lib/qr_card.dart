import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'api.dart';
import 'lang.dart';
import 'local_db.dart';
import 'models.dart';
import 'responsive.dart';
import 'screens.dart';
import 'utils.dart';

/// কাস্টমারের QR হিসাব কার্ড — QR-এর ভেতরে শুধু কাস্টমারের id
/// (সংবেদনশীল কিছু নয়)। দোকানে এসে QR দেখালেই হিসাব খুলবে।
class QrCardScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  final AppUser customer;
  const QrCardScreen(
      {super.key, required this.api, required this.me, required this.customer});
  @override
  State<QrCardScreen> createState() => _QrCardScreenState();
}

class _QrCardScreenState extends State<QrCardScreen> {
  final _qrKey = GlobalKey();
  bool _sharing = false;

  /// QR কার্ডের ছবি বানিয়ে শেয়ার করো (WhatsApp/গ্যালারি/যেকোনো অ্যাপ)।
  Future<void> _shareCard() async {
    setState(() => _sharing = true);
    try {
      final boundary =
          _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/qr-${widget.customer.phone}.png');
      await file.writeAsBytes(bytes.buffer.asUint8List());
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        text: Lang.t('qr_share_text')
            .replaceAll('{name}', widget.customer.name)
            .replaceAll('{shop}', widget.me.shopName ?? widget.me.name),
      ));
    } catch (_) {
      if (mounted) snack(context, Lang.t('qr_share_failed'));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shopName = widget.me.shopName ?? widget.me.name;
    return Scaffold(
      appBar: AppBar(
        title: Text(Lang.t('qr_card_title'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      ),
      // বড় ডিসপ্লেতে কার্ড মাঝখানে সর্বোচ্চ প্রস্থে থাকবে।
      body: ResponsiveBody(
        maxWidth: 480,
        child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          RepaintBoundary(
            key: _qrKey,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFC9A227), width: 2),
              ),
              child: Column(children: [
                Text(Lang.t('app_name'),
                    style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF12211D))),
                Text(shopName,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 16, color: Color(0xFF12211D))),
                const SizedBox(height: 20),
                // খুব ছোট ডিসপ্লেতে QR কার্ডের ভেতরে মাপমতো
                // ছোট হবে, বাইরে বেরিয়ে কেটে যাবে না।
                LayoutBuilder(builder: (context, constraints) {
                  final qrSize = constraints.maxWidth.clamp(160.0, 240.0);
                  return QrImageView(
                    data: widget.customer.id,
                    version: QrVersions.auto,
                    size: qrSize,
                    backgroundColor: Colors.white,
                  );
                }),
                const SizedBox(height: 20),
                Text(widget.customer.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF12211D))),
                const SizedBox(height: 4),
                Text(bn(widget.customer.phone),
                    style: const TextStyle(
                        fontSize: 16, color: Color(0xFF12211D))),
              ]),
            ),
          ),
          const SizedBox(height: 20),
          Text(Lang.t('qr_card_hint'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, color: Colors.grey)),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _sharing ? null : _shareCard,
            icon: const Icon(Icons.share),
            label: Text(Lang.t('qr_share'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16)),
          ),
        ]),
        ),
      ),
    );
  }
}

/// QR স্ক্যান — দোকানদারের হোম থেকে ক্যামেরা খুলে কাস্টমারের
/// QR স্ক্যান করলে ওই কাস্টমারের লেজার খুলবে। স্ক্যান করা id
/// নিজের দোকানের কাস্টমার না হলে জানিয়ে দেবে।
class QrScanScreen extends StatefulWidget {
  final ApiClient api;
  final AppUser me;
  const QrScanScreen({super.key, required this.api, required this.me});
  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  List<AppUser> _customers = [];
  bool _handled = false;

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  Future<void> _loadCustomers() async {
    try {
      _customers = await widget.api.listCustomers();
    } catch (_) {
      _customers = await LocalDb.customersFor(widget.me);
    }
    if (mounted) setState(() {});
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    final value = capture.barcodes.firstOrNull?.rawValue;
    if (value == null || value.isEmpty) return;
    AppUser? match;
    for (final c in _customers) {
      if (c.id == value) {
        match = c;
        break;
      }
    }
    if (match == null) {
      // নিজের দোকানের কাস্টমার নয় — জানিয়ে আবার স্ক্যান করতে দাও।
      setState(() => _handled = true);
      snack(context, Lang.t('qr_not_my_customer'));
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _handled = false);
      });
      return;
    }
    setState(() => _handled = true);
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CustomerDetailScreen(api: widget.api, me: widget.me, customer: match!),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(Lang.t('qr_scan_title'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      ),
      body: Stack(children: [
        MobileScanner(
          onDetect: _onDetect,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                Lang.t('qr_camera_failed'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: double.infinity,
            color: Colors.black54,
            padding:
                const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            child: Text(Lang.t('qr_scan_hint'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 16)),
          ),
        ),
      ]),
    );
  }
}
