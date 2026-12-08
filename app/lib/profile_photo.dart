import 'package:flutter/material.dart';
import 'api.dart';
import 'models.dart';

/// ব্যবহারকারীর অবতার — প্রোফাইল ছবি থাকলে ছবি, নাহলে নামের
/// প্রথম অক্ষরের গোল অবতার। ছবি লোড না হলে বা অফলাইনে থাকলে
/// অক্ষরের অবতারই দেখায় (অ্যাপ থেমে থাকে না)।
class UserAvatar extends StatelessWidget {
  final ApiClient api;
  final AppUser user;
  final double radius;
  final double fontSize;
  const UserAvatar({
    super.key,
    required this.api,
    required this.user,
    this.radius = 28,
    this.fontSize = 20,
  });

  @override
  Widget build(BuildContext context) {
    final initial = user.name.isEmpty ? '?' : user.name.characters.first;
    final fallback = CircleAvatar(
      radius: radius,
      child: Text(initial, style: TextStyle(fontSize: fontSize)),
    );
    if (user.photoUrl == null || user.photoUrl!.isEmpty) return fallback;
    return ClipOval(
      child: Image.network(
        api.profilePhotoUrl(user.id),
        headers: api.imageHeaders,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}
