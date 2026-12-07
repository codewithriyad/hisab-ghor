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
}
