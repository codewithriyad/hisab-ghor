// হিসাব ঘর — v1.3.9 টেস্ট: ফিঙ্গারপ্রিন্ট আনলকের ঘূর্ণি বাগ।
// আনলক/পিনের পরপরই আবার ফিঙ্গারপ্রিন্ট চাইত (প্রম্পটের নিজের
// pause/resume-কে ব্যাকগ্রাউন্ড ধরে আবার লক হতো)। ফিক্সের
// চিহ্নগুলো সোর্সে আছে কি না যাচাই।
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('আনলকের পর আবার লক হবে না — গার্ডগুলো আছে', () {
    final main = File('lib/main.dart').readAsStringSync();
    final bio = File('lib/biometric.dart').readAsStringSync();
    // শুধু সত্যিকারের ব্যাকগ্রাউন্ড (paused) থেকে ফিরলেই লক।
    expect(main.contains('_wasPaused'), isTrue);
    expect(main.contains('AppLifecycleState.paused'), isTrue);
    // আনলক/লগইনের পরের কিছুক্ষণ resume এলেও লক নয়।
    expect(main.contains('_unlockedAt'), isTrue);
    expect(main.contains('Duration(seconds: 15)'), isTrue);
    // সফল যাচাইয়ের সময় রেকর্ড হয়।
    expect(bio.contains('lastAuthenticatedAt'), isTrue);
  });
}
