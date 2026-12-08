import 'package:flutter/material.dart';

/// বড় ডিসপ্লেতে (ট্যাবলেট/ফোল্ড) কনটেন্ট যেন অস্বাভাবিকভাবে টেনে
/// না যায় — মাঝখানে সর্বোচ্চ প্রস্থে রাখে। ছোট/স্বাভাবিক ফোনে
/// আগের মতোই পুরো প্রস্থ নেয়, কোনো বদল হয় না।
///
/// শুধু Scaffold-এর body-র মতো নির্দিষ্ট উচ্চতার জায়গায় ব্যবহার
/// করো (Align সেখানে পুরো উচ্চতা নেয়, ভেতরের Expanded/তালিকা
/// ঠিকমতো কাজ করে)।
class ResponsiveBody extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const ResponsiveBody({super.key, required this.child, this.maxWidth = 600});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      );
}
