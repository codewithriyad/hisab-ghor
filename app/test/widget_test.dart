// হিসাব ঘর — ছোট ইউনিট টেস্ট (বাংলা সংখ্যা/টাকা ফরম্যাট, ফোর্স আপডেটের সংস্করণ তুলনা)।
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_ghor/update_check.dart';
import 'package:hisab_ghor/utils.dart';

void main() {
  test('বাংলা সংখ্যা ও টাকা', () {
    expect(bn('123'), '১২৩');
    expect(bn('08/12/2026'), '০৮/১২/২০২৬');
    expect(taka(500), '৳৫০০');
    expect(taka(123456), '৳১২৩,৪৫৬');
  });

  test('ফোর্স আপডেটের সংস্করণ তুলনা', () {
    expect(UpdateChecker.isNewer('v1.2.0', '1.1.0'), true);
    expect(UpdateChecker.isNewer('v1.1.1', '1.1.0'), true);
    expect(UpdateChecker.isNewer('v2.0.0', '1.9.9'), true);
    expect(UpdateChecker.isNewer('v1.1.0', '1.1.0'), false);
    expect(UpdateChecker.isNewer('1.0.0', '1.1.0'), false);
    expect(UpdateChecker.isNewer('v1.10.0', '1.9.0'), true);
  });

  test('সার্ভার ভার্সন জবাব পার্স (/api/version)', () {
    final upd = UpdateChecker.fromServerJson(
        {'version': '1.3.1', 'apk_url': 'https://example.com/x.apk'}, '1.3.0');
    expect(upd?['version'], 'v1.3.1');
    expect(upd?['url'], 'https://example.com/x.apk');
    // নতুন না থাকলে null
    expect(
        UpdateChecker.fromServerJson(
            {'version': '1.3.0', 'apk_url': 'https://example.com/x.apk'},
            '1.3.0'),
        null);
    // apk লিংক না থাকলে null (GitHub ফলব্যাক নেবে)
    expect(UpdateChecker.fromServerJson({'version': '1.3.1'}, '1.3.0'), null);
    // সার্ভার origin: /api বাদ যায়
    expect(UpdateChecker.serverOrigin('https://hisabghor.swaptechbd.com/api'),
        'https://hisabghor.swaptechbd.com');
    expect(UpdateChecker.serverOrigin('https://hisabghor.swaptechbd.com/api/'),
        'https://hisabghor.swaptechbd.com');
  });
}
