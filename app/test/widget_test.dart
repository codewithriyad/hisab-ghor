// হিসাব ঘর — ছোট ইউনিট টেস্ট (বাংলা সংখ্যা/টাকা ফরম্যাট)।
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_ghor/utils.dart';

void main() {
  test('বাংলা সংখ্যা ও টাকা', () {
    expect(bn('123'), '১২৩');
    expect(bn('08/12/2026'), '০৮/১২/২০২৬');
    expect(taka(500), '৳৫০০');
    expect(taka(123456), '৳১২৩,৪৫৬');
  });
}
