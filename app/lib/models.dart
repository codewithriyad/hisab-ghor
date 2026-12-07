/// হিসাব ঘর — ডাটা মডেল। সার্ভারই সত্যের উৎস; ফোনের SQLite শুধু ক্যাশ।

class AppUser {
  final String id; // সার্ভার id (UUID)
  final String name;
  final String phone;
  final String role; // root | shopkeeper | customer
  final String? shopkeeperId; // কাস্টমারের ক্ষেত্রে: কোন দোকানদারের কাস্টমার
  final String? shopName;

  const AppUser({
    required this.id,
    required this.name,
    required this.phone,
    required this.role,
    this.shopkeeperId,
    this.shopName,
  });

  bool get isOwner => role == 'root';
  bool get isShopkeeper => role == 'shopkeeper';
  bool get isCustomer => role == 'customer';

  String get roleBn => switch (role) {
        'root' => 'মালিক',
        'shopkeeper' => 'দোকানদার',
        _ => 'কাস্টমার',
      };

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        phone: '${j['phone'] ?? ''}',
        role: '${j['role'] ?? 'customer'}',
        shopkeeperId: j['shopkeeper_id']?.toString(),
        shopName: j['shop_name']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'role': role,
        'shopkeeper_id': shopkeeperId,
        'shop_name': shopName,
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
  });

  bool get isBaki => type == 'baki';

  /// জমার মাধ্যম বাংলায়: ক্যাশ / বিকাশ / নগদ।
  String get paymentMethodBn => switch (paymentMethod) {
        'cash' => 'ক্যাশ',
        'bkash' => 'বিকাশ',
        'nagad' => 'নগদ',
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
      };

  LedgerEntry copyWith({bool? pendingSync, String? id, String? paymentMethod}) => LedgerEntry(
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
