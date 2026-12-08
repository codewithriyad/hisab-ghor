/// হিসাব ঘর — ডাটা মডেল। সার্ভারই সত্যের উৎস; ফোনের SQLite শুধু ক্যাশ।
import 'lang.dart';

class AppUser {
  final String id; // সার্ভার id (UUID)
  final String name;
  final String phone;
  final String role; // root | shopkeeper | customer
  final String? shopkeeperId; // কাস্টমারের ক্ষেত্রে: কোন দোকানদারের কাস্টমার
  final String? shopName;
  final String? shopCode; // দোকান কোড (HG-XXXX) — দোকানদারের নিজের, কাস্টমারের দোকানের
  final String? shopAddress; // দোকানের ঠিকানা (দোকানদার প্রোফাইল থেকে)
  final String? address; // কাস্টমারের ঠিকানা (কাস্টমার প্রোফাইল থেকে)
  final bool isVerified; // ভেরিফাইড ব্যাজ (নীল টিক) — শুধু দোকানদার পায়
  final String? verifiedAt; // ভেরিফাইড হওয়ার তারিখ (ISO)
  final String? createdAt; // অ্যাকাউন্ট খোলার তারিখ (ISO)
  final String? usageStreakStart; // টানা ব্যবহার শুরুর তারিখ (ISO)
  final String? photoUrl; // প্রোফাইল ছবি থাকলে '/api/users/<id>/photo', নাহলে null

  const AppUser({
    required this.id,
    required this.name,
    required this.phone,
    required this.role,
    this.shopkeeperId,
    this.shopName,
    this.shopCode,
    this.shopAddress,
    this.address,
    this.isVerified = false,
    this.verifiedAt,
    this.createdAt,
    this.usageStreakStart,
    this.photoUrl,
  });

  /// ভেরিফাইড হতে আর কত মাস — টানা ব্যবহার শুরুর দিন থেকে
  /// (৬ মাসের নিয়ম; ৩০ দিনের বেশি না এলে streak আবার শুরু হয়)।
  /// ৬ মাস পূর্ণ হলে 0।
  int get monthsToVerified {
    final start = usageStreakStart ?? createdAt;
    if (start == null) return 6;
    final c = DateTime.tryParse(start);
    if (c == null) return 6;
    final now = DateTime.now();
    var months = (now.year - c.year) * 12 + (now.month - c.month);
    if (now.day < c.day) months -= 1;
    final left = 6 - months;
    return left < 0 ? 0 : left;
  }

  bool get isOwner => role == 'root';
  bool get isShopkeeper => role == 'shopkeeper';
  bool get isCustomer => role == 'customer';

  /// রোল ভাষা অনুযায়ী: মালিক/Owner, দোকানদার/Shopkeeper, কাস্টমার/Customer।
  String get roleBn => switch (role) {
        'root' => Lang.t('role_owner'),
        'shopkeeper' => Lang.t('role_shopkeeper'),
        _ => Lang.t('role_customer'),
      };

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        phone: '${j['phone'] ?? ''}',
        role: '${j['role'] ?? 'customer'}',
        shopkeeperId: j['shopkeeper_id']?.toString(),
        shopName: j['shop_name']?.toString(),
        shopCode: j['shop_code']?.toString(),
        shopAddress: j['shop_address']?.toString(),
        address: j['address']?.toString(),
        isVerified: j['is_verified'] == true || j['is_verified'] == 1,
        verifiedAt: j['verified_at']?.toString(),
        createdAt: j['created_at']?.toString(),
        usageStreakStart: j['usage_streak_start']?.toString(),
        photoUrl: j['photo_url']?.toString(),
      );

  /// শুধু প্রোফাইল ছবি বদলে নতুন কপি (আপলোড/সরানোর পর me তাজা রাখতে)।
  AppUser copyWithPhoto(String? photoUrl) => AppUser(
        id: id,
        name: name,
        phone: phone,
        role: role,
        shopkeeperId: shopkeeperId,
        shopName: shopName,
        shopCode: shopCode,
        shopAddress: shopAddress,
        address: address,
        isVerified: isVerified,
        verifiedAt: verifiedAt,
        createdAt: createdAt,
        usageStreakStart: usageStreakStart,
        photoUrl: photoUrl,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'role': role,
        'shopkeeper_id': shopkeeperId,
        'shop_name': shopName,
        'shop_code': shopCode,
        'shop_address': shopAddress,
        'address': address,
        'is_verified': isVerified,
        'verified_at': verifiedAt,
        'created_at': createdAt,
        'usage_streak_start': usageStreakStart,
        'photo_url': photoUrl,
      };

  Map<String, dynamic> toDb() => toJson();
  factory AppUser.fromDb(Map<String, dynamic> m) => AppUser.fromJson(m);
}

class LedgerEntry {
  final String id; // সার্ভার id বা লোকাল temp id (local-...)
  final String customerId;
  final String customerName;
  final String type; // baki | joma
  final double amount;
  final String date; // yyyy-MM-dd
  final String note;
  final String? createdBy;
  final bool pendingSync; // সার্ভারে এখনো যায়নি
  final String? paymentMethod; // জমার মাধ্যম: cash | bkash | nagad (বাকিতে null)
  final bool hasProof; // জমার সাথে পেমেন্টের ছবি আছে কি না (শুধু বিকাশ/নগদ জমায়)

  const LedgerEntry({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.type,
    required this.amount,
    required this.date,
    required this.note,
    this.createdBy,
    this.pendingSync = false,
    this.paymentMethod,
    this.hasProof = false,
  });

  bool get isBaki => type == 'baki';

  /// জমার মাধ্যম ভাষা অনুযায়ী: ক্যাশ/Cash, বিকাশ/bKash, নগদ/Nagad।
  String get paymentMethodBn => switch (paymentMethod) {
        'cash' => Lang.t('pay_cash'),
        'bkash' => Lang.t('pay_bkash'),
        'nagad' => Lang.t('pay_nagad'),
        _ => '',
      };

  factory LedgerEntry.fromJson(Map<String, dynamic> j) => LedgerEntry(
        id: '${j['id']}',
        customerId: '${j['customer_id']}',
        customerName: '${j['customer_name'] ?? j['customerName'] ?? ''}',
        type: '${j['type']}',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        date: '${j['date']}',
        note: '${j['note'] ?? ''}',
        createdBy: j['created_by']?.toString(),
        pendingSync: j['pending_sync'] == 1 || j['pending_sync'] == true,
        paymentMethod: j['payment_method']?.toString(),
        hasProof: j['has_proof'] == true || j['has_proof'] == 1,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'customer_id': customerId,
        'customer_name': customerName,
        'type': type,
        'amount': amount,
        'date': date,
        'note': note,
        'created_by': createdBy,
        'payment_method': paymentMethod,
        'has_proof': hasProof,
      };

  LedgerEntry copyWith({bool? pendingSync, String? id, String? paymentMethod, bool? hasProof}) => LedgerEntry(
        id: id ?? this.id,
        customerId: customerId,
        customerName: customerName,
        type: type,
        amount: amount,
        date: date,
        note: note,
        createdBy: createdBy,
        pendingSync: pendingSync ?? this.pendingSync,
        paymentMethod: paymentMethod ?? this.paymentMethod,
        hasProof: hasProof ?? this.hasProof,
      );
}

/// দোকানের খরচের খাতার এন্ট্রি (দোকানদারের নিজের খরচ)।
class Expense {
  final String id;
  final double amount;
  final String note;
  final String category; // ভাড়া | বিদ্যুৎ | মালামাল | যাতায়াত | অন্যান্য
  final String date; // yyyy-MM-dd

  const Expense({
    required this.id,
    required this.amount,
    required this.note,
    required this.category,
    required this.date,
  });

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
        id: '${j['id']}',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        note: '${j['note'] ?? ''}',
        category: '${j['category'] ?? 'অন্যান্য'}',
        date: '${j['date']}',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'amount': amount,
        'note': note,
        'category': category,
        'date': date,
      };
}

class Totals {
  final double totalBaki;
  final double totalJoma;
  const Totals(this.totalBaki, this.totalJoma);
  double get balance => totalBaki - totalJoma;

  factory Totals.fromEntries(List<LedgerEntry> entries) {
    var b = 0.0, j = 0.0;
    for (final e in entries) {
      if (e.isBaki) {
        b += e.amount;
      } else {
        j += e.amount;
      }
    }
    return Totals(b, j);
  }

  factory Totals.fromJson(Map<String, dynamic> j) => Totals(
        (j['total_baki'] as num?)?.toDouble() ?? 0,
        (j['total_joma'] as num?)?.toDouble() ?? 0,
      );
}
