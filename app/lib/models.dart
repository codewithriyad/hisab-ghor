/// হিসাব ঘর — ডাটা মডেল। সার্ভারই সত্যের উৎস; ফোনের SQLite শুধু ক্যাশ।
import 'lang.dart';

class AppUser {
  final String id; // সার্ভার id (UUID)
  final String name;
  final String phone;
  final String role; // root | shopkeeper | customer | employee
  final String? shopkeeperId; // কাস্টমার/কর্মচারীর ক্ষেত্রে: কোন দোকানদারের অধীনে
  final String? shopId; // কাস্টমার/কর্মচারী কোন দোকানের (shops.id)
  final bool isApproved; // কর্মচারীর অনুমোদন (বাকি রোলে সবসময় true)
  final bool isArchived; // কাস্টমার আর্কাইভ — তালিকা থেকে সরে থাকে, হিসাব থাকে
  final bool isBlocked; // অ্যাকাউন্ট বন্ধ করা আছে কি না
  final String? shopName; // দোকানদারের প্রথম দোকানের নাম (আয়না)
  final String? shopCode; // দোকান কোড (HG-XXXX) — দোকানদারের প্রথম দোকানের, কাস্টমার/কর্মচারীর নিজের দোকানের
  final String? shopAddress; // প্রথম দোকানের ঠিকানা (আয়না)
  final String? address; // কাস্টমারের ঠিকানা (কাস্টমার প্রোফাইল থেকে)
  final bool isVerified; // প্রথম দোকানের ভেরিফাইড ব্যাজ (আয়না) — আসল অবস্থা দোকান-ভিত্তিক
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
    this.shopId,
    this.isApproved = true,
    this.isArchived = false,
    this.isBlocked = false,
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
  bool get isEmployee => role == 'employee';

  /// রোল ভাষা অনুযায়ী: মালিক/Owner, দোকানদার/Shopkeeper,
  /// কাস্টমার/Customer, কর্মচারী/Employee।
  String get roleBn => switch (role) {
        'root' => Lang.t('role_owner'),
        'shopkeeper' => Lang.t('role_shopkeeper'),
        'employee' => Lang.t('role_employee'),
        _ => Lang.t('role_customer'),
      };

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        phone: '${j['phone'] ?? ''}',
        role: '${j['role'] ?? 'customer'}',
        shopkeeperId: j['shopkeeper_id']?.toString(),
        shopId: j['shop_id']?.toString(),
        isApproved: j['is_approved'] != false && j['is_approved'] != 0,
        isArchived: j['is_archived'] == true || j['is_archived'] == 1,
        isBlocked: j['is_blocked'] == true || j['is_blocked'] == 1,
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
        shopId: shopId,
        isApproved: isApproved,
        isArchived: isArchived,
        isBlocked: isBlocked,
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

  /// শুধু ফোন নম্বর বদলে নতুন কপি (নম্বর বদলানোর পর)।
  AppUser copyWithPhone(String phone) => AppUser(
        id: id,
        name: name,
        phone: phone,
        role: role,
        shopkeeperId: shopkeeperId,
        shopId: shopId,
        isApproved: isApproved,
        isArchived: isArchived,
        isBlocked: isBlocked,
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

  /// অফলাইনে যোগ করা কাস্টমার — এখনো সার্ভারে ওঠেনি।
  bool get isLocalOnly => id.startsWith('local-cust-');

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'role': role,
        'shopkeeper_id': shopkeeperId,
        'shop_id': shopId,
        'is_approved': isApproved,
        'is_archived': isArchived ? 1 : 0,
        'is_blocked': isBlocked,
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

/// একটা দোকান/ব্রাঞ্চ/ব্যবসা — হিসাব, কোড, ভেরিফাইড ব্যাজ সব
/// আলাদা। এক দোকানের ব্যাজ অন্য দোকানে ছড়ায় না; নতুন দোকান
/// ভেরিফাইড ছাড়াই শুরু হয়, নিজের streak নিজে গোনে।
class Shop {
  final String id;
  final String ownerId;
  final String name;
  final String? address;
  final String code; // HG-XXXX
  final bool isVerified;
  final String? verifiedAt;
  final String? usageStreakStart;
  final String? createdAt;
  final int? customers;
  final int? employees;

  const Shop({
    required this.id,
    required this.ownerId,
    required this.name,
    this.address,
    required this.code,
    this.isVerified = false,
    this.verifiedAt,
    this.usageStreakStart,
    this.createdAt,
    this.customers,
    this.employees,
  });

  /// ভেরিফাইড হতে আর কত মাস — এই দোকানের টানা ব্যবহার শুরুর
  /// দিন থেকে (৬ মাসের নিয়ম)। ৬ মাস পূর্ণ হলে 0।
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

  factory Shop.fromJson(Map<String, dynamic> j) => Shop(
        id: '${j['id']}',
        ownerId: '${j['owner_id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        address: j['address']?.toString(),
        code: '${j['code'] ?? ''}',
        isVerified: j['is_verified'] == true || j['is_verified'] == 1,
        verifiedAt: j['verified_at']?.toString(),
        usageStreakStart: j['usage_streak_start']?.toString(),
        createdAt: j['created_at']?.toString(),
        customers: (j['customers'] as num?)?.toInt(),
        employees: (j['employees'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'owner_id': ownerId,
        'name': name,
        'address': address,
        'code': code,
        'is_verified': isVerified,
        'verified_at': verifiedAt,
        'usage_streak_start': usageStreakStart,
        'created_at': createdAt,
        'customers': customers,
        'employees': employees,
      };

  Map<String, dynamic> toDb() => {
        'id': id,
        'owner_id': ownerId,
        'name': name,
        'address': address,
        'code': code,
        'is_verified': isVerified ? 1 : 0,
        'verified_at': verifiedAt,
        'usage_streak_start': usageStreakStart,
        'created_at': createdAt,
      };
  factory Shop.fromDb(Map<String, dynamic> m) => Shop.fromJson(m);
}

/// কাস্টমারের জমা অনুরোধ — কাস্টমার পাঠায়, দোকানদার অনুমোদন
/// করলেই জমা এন্ট্রি হয়; বাতিল করলে কোনো এন্ট্রি হয় না।
class JomaRequest {
  final String id;
  final String customerId;
  final String? customerName;
  final String? customerPhone;
  final String shopId;
  final String? shopName;
  final double amount;
  final String method; // cash | bkash | nagad
  final String? trxId;
  final String note;
  final String status; // pending | approved | rejected
  final bool hasProof;
  final String? createdAt;
  final String? decidedAt;

  const JomaRequest({
    required this.id,
    required this.customerId,
    this.customerName,
    this.customerPhone,
    required this.shopId,
    this.shopName,
    required this.amount,
    this.method = 'cash',
    this.trxId,
    this.note = '',
    this.status = 'pending',
    this.hasProof = false,
    this.createdAt,
    this.decidedAt,
  });

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';

  /// অবস্থার লেবেল ভাষা অনুযায়ী।
  String get statusLabel => Lang.t(switch (status) {
        'approved' => 'joma_req_approved',
        'rejected' => 'joma_req_rejected',
        _ => 'joma_req_pending',
      });

  String get methodLabel => switch (method) {
        'bkash' => Lang.t('pay_bkash'),
        'nagad' => Lang.t('pay_nagad'),
        _ => Lang.t('pay_cash'),
      };

  factory JomaRequest.fromJson(Map<String, dynamic> j) => JomaRequest(
        id: '${j['id']}',
        customerId: '${j['customer_id']}',
        customerName: j['customer_name']?.toString(),
        customerPhone: j['customer_phone']?.toString(),
        shopId: '${j['shop_id'] ?? ''}',
        shopName: j['shop_name']?.toString(),
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        method: '${j['method'] ?? 'cash'}',
        trxId: j['trx_id']?.toString(),
        note: '${j['note'] ?? ''}',
        status: '${j['status'] ?? 'pending'}',
        hasProof: j['has_proof'] == true || j['has_proof'] == 1,
        createdAt: j['created_at']?.toString(),
        decidedAt: j['decided_at']?.toString(),
      );
}

/// জমা অনুরোধে সিদ্ধান্ত দেওয়া যায় কি না — শুধু অপেক্ষমাণ
/// থাকলেই। অনুমোদিত/বাতিল হয়ে গেলে অবস্থা আর বদলায় না
/// (সার্ভারেও একই নিয়ম; দুবার অনুমোদনে দুটো এন্ট্রি হয় না)।
bool jomaRequestCanDecide(String status) => status == 'pending';

class LedgerEntry {
  final String id; // সার্ভার id বা লোকাল temp id (local-...)
  final String customerId;
  final String customerName;
  final String? customerPhone; // সার্চের ফলাফলে দেখাতে (সার্ভার থেকে)
  final String? shopId; // কাস্টমার কোন দোকানের — ক্যাশ আলাদা রাখতে
  final String type; // baki | joma
  final double amount;
  final String date; // yyyy-MM-dd
  final String note;
  final String? createdBy;
  final String? createdByName; // কে এন্ট্রি দিয়েছে (মালিক দেখতে পায়)
  final bool pendingSync; // সার্ভারে এখনো যায়নি
  final String? paymentMethod; // জমার মাধ্যম: cash | bkash | nagad (বাকিতে null)
  final String? trxId; // বিকাশ/নগদ জমার TrxID (থাকলে)
  final bool hasProof; // জমার সাথে পেমেন্টের ছবি আছে কি না (শুধু বিকাশ/নগদ জমায়)
  final String? deletedAt; // মুছে ফেলা থাকলে সময় (soft delete), নাহলে null

  const LedgerEntry({
    required this.id,
    required this.customerId,
    required this.customerName,
    this.customerPhone,
    this.shopId,
    required this.type,
    required this.amount,
    required this.date,
    required this.note,
    this.createdBy,
    this.createdByName,
    this.pendingSync = false,
    this.paymentMethod,
    this.trxId,
    this.hasProof = false,
    this.deletedAt,
  });

  bool get isDeleted => deletedAt != null && deletedAt!.isNotEmpty;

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
        customerPhone: j['customer_phone']?.toString(),
        shopId: j['shop_id']?.toString(),
        type: '${j['type']}',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        date: '${j['date']}',
        note: '${j['note'] ?? ''}',
        createdBy: j['created_by']?.toString(),
        createdByName: j['created_by_name']?.toString(),
        pendingSync: j['pending_sync'] == 1 || j['pending_sync'] == true,
        paymentMethod: j['payment_method']?.toString(),
        trxId: j['trx_id']?.toString(),
        hasProof: j['has_proof'] == true || j['has_proof'] == 1,
        deletedAt: j['deleted_at']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'customer_id': customerId,
        'customer_name': customerName,
        'customer_phone': customerPhone,
        'shop_id': shopId,
        'type': type,
        'amount': amount,
        'date': date,
        'note': note,
        'created_by': createdBy,
        'created_by_name': createdByName,
        'payment_method': paymentMethod,
        'trx_id': trxId,
        'has_proof': hasProof,
        'deleted_at': deletedAt,
      };

  LedgerEntry copyWith({bool? pendingSync, String? id, String? paymentMethod, bool? hasProof}) => LedgerEntry(
        id: id ?? this.id,
        customerId: customerId,
        customerName: customerName,
        customerPhone: customerPhone,
        shopId: shopId,
        type: type,
        amount: amount,
        date: date,
        note: note,
        createdBy: createdBy,
        createdByName: createdByName,
        pendingSync: pendingSync ?? this.pendingSync,
        paymentMethod: paymentMethod ?? this.paymentMethod,
        trxId: trxId,
        hasProof: hasProof ?? this.hasProof,
        deletedAt: deletedAt,
      );
}

/// দোকানের খরচের খাতার এন্ট্রি (দোকানদারের নিজের খরচ, দোকান-ভিত্তিক)।
class Expense {
  final String id;
  final String? shopId;
  final double amount;
  final String note;
  final String category; // ভাড়া | বিদ্যুৎ | মালামাল | যাতায়াত | অন্যান্য
  final String date; // yyyy-MM-dd

  const Expense({
    required this.id,
    this.shopId,
    required this.amount,
    required this.note,
    required this.category,
    required this.date,
  });

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
        id: '${j['id']}',
        shopId: j['shop_id']?.toString(),
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        note: '${j['note'] ?? ''}',
        category: '${j['category'] ?? 'অন্যান্য'}',
        date: '${j['date']}',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'shop_id': shopId,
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

  /// বাকির চেয়ে বেশি জমা হলে সেটা কাস্টমারের অগ্রিম —
  /// মাইনাস নয়, প্লাস হিসেবে দেখাতে হবে। পরে বাকি নিলে
  /// অগ্রিম থেকে আগে কাটে (balance-এর গণিতই সেটা করে)।
  bool get hasAdvance => balance < 0;
  double get advance => hasAdvance ? -balance : 0;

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

/// তালিকার প্রতি-কাস্টমার হিসাবের ভিত্তি — সার্ভারের এন্ট্রি, সাথে
/// অফলাইনে বানানো (এখনো সিঙ্ক হয়নি) লোকাল এন্ট্রি। লোকাল ক্যাশ
/// ফাঁকা/পুরনো হলেও ব্যালেন্স সার্ভারের সাথে মিলবে — বাকি থাকলে
/// ভুল করে "পরিশোধ" ব্যাজ আসবে না।
Map<String, List<LedgerEntry>> entriesByCustomer(
    List<LedgerEntry> server, List<LedgerEntry> localPending) {
  final byCustomer = <String, List<LedgerEntry>>{};
  for (final e in server) {
    byCustomer.putIfAbsent(e.customerId, () => []).add(e);
  }
  for (final e in localPending) {
    if (!e.pendingSync) continue;
    byCustomer.putIfAbsent(e.customerId, () => []).add(e);
  }
  return byCustomer;
}

/// পরিশোধ সম্পন্ন ব্যাজ — শুধু ব্যালেন্স সত্যিই ০ আর অন্তত একটা
/// লেনদেন থাকলে। বাকি বা অগ্রিম থাকলে কখনো নয়।
bool showPaidOffBadge(Totals t, bool hasTx) => t.balance == 0 && hasTx;

/// এন্ট্রি এডিটের অধিকার (সার্ভারেও একই নিয়ম যাচাই হয়):
/// দোকানদার/মালিক সব এন্ট্রি (কাস্টমারের ভুল এন্ট্রিও সঠিক করতে
/// পারে); কাস্টমার আর কর্মচারী শুধু নিজের দেওয়া এন্ট্রি।
bool canEditEntry(AppUser me, LedgerEntry e) =>
    me.isOwner || me.isShopkeeper || e.createdBy == me.id;

/// এন্ট্রি মোছার অধিকার: কর্মচারী কোনো এন্ট্রিই মুছতে পারে না;
/// কাস্টমার শুধু নিজের দেওয়া; দোকানদার/মালিক সব।
bool canDeleteEntry(AppUser me, LedgerEntry e) {
  if (me.isEmployee) return false;
  return me.isOwner || me.isShopkeeper || e.createdBy == me.id;
}

/// চলতি দোকানের কাস্টমার — দোকান বদলালে আগের দোকানের কাস্টমার
/// মিশবে না। shopId null হলে সবাই (মালিকের দৃশ্য)।
List<AppUser> customersOfShop(List<AppUser> customers, String? shopId) =>
    shopId == null
        ? customers
        : customers.where((c) => c.shopId == shopId).toList();

/// চলতি দোকানের এন্ট্রি — কাস্টমারের দোকান অনুযায়ী আলাদা।
List<LedgerEntry> entriesOfShop(List<LedgerEntry> entries, String? shopId) =>
    shopId == null
        ? entries
        : entries.where((e) => e.shopId == shopId).toList();

/// এন্ট্রি বদলানোর ইতিহাসের একটা রো — কে, কখন, আগের/নতুন মান।
class EntryHistory {
  final String id;
  final String entryId;
  final String action; // edit | delete | restore
  final String? actorName;
  final String? oldType;
  final double? oldAmount;
  final String? oldNote;
  final String? oldDate;
  final String? newType;
  final double? newAmount;
  final String? newNote;
  final String? newDate;
  final String? createdAt;

  const EntryHistory({
    required this.id,
    required this.entryId,
    required this.action,
    this.actorName,
    this.oldType,
    this.oldAmount,
    this.oldNote,
    this.oldDate,
    this.newType,
    this.newAmount,
    this.newNote,
    this.newDate,
    this.createdAt,
  });

  String get actionLabel => Lang.t(switch (action) {
        'delete' => 'history_delete',
        'restore' => 'history_restore',
        _ => 'history_edit',
      });

  factory EntryHistory.fromJson(Map<String, dynamic> j) => EntryHistory(
        id: '${j['id']}',
        entryId: '${j['entry_id']}',
        action: '${j['action'] ?? 'edit'}',
        actorName: j['actor_name']?.toString(),
        oldType: j['old_type']?.toString(),
        oldAmount: (j['old_amount'] as num?)?.toDouble(),
        oldNote: j['old_note']?.toString(),
        oldDate: j['old_date']?.toString(),
        newType: j['new_type']?.toString(),
        newAmount: (j['new_amount'] as num?)?.toDouble(),
        newNote: j['new_note']?.toString(),
        newDate: j['new_date']?.toString(),
        createdAt: j['created_at']?.toString(),
      );
}

/// অফলাইনে সিঙ্কের অপেক্ষায় থাকা একটা কাজ — কোন কাস্টমার,
/// কত টাকা, বাকি/জমা, কখন দেওয়া (local_db sync queue থেকে)।
class PendingSyncEntry {
  final int queueId;
  final String op; // ledger.create | ledger.update | ledger.delete
  final String customerId;
  final String customerName;
  final String type; // baki | joma (জানা না থাকলে '')
  final double? amount;
  final String date; // এন্ট্রির তারিখ yyyy-MM-dd (থাকলে)
  final String note;
  final String queuedAt; // কিউয়ে ঢোকার সময় (ISO)

  const PendingSyncEntry({
    required this.queueId,
    required this.op,
    required this.customerId,
    required this.customerName,
    required this.type,
    this.amount,
    this.date = '',
    this.note = '',
    this.queuedAt = '',
  });

  bool get isBaki => type == 'baki';

  String get opLabel => Lang.t(switch (op) {
        'ledger.update' => 'pending_op_update',
        'ledger.delete' => 'pending_op_delete',
        'customer.create' => 'pending_op_customer',
        'note.create' => 'pending_op_note_create',
        'note.update' => 'pending_op_note_update',
        'note.delete' => 'pending_op_note_delete',
        _ => 'pending_op_create',
      });

  /// queue-র একটা রো (op + payload JSON) থেকে বানানো।
  /// [nameOf] দিয়ে কাস্টমারের নাম মেলানো হয় (payload-এ নাম
  /// থাকলে সেটাই; না থাকলে ক্যাশের নাম; তাও না হলে ফাঁকা)।
  factory PendingSyncEntry.fromQueueRow(
    Map<String, dynamic> row,
    Map<String, dynamic> payload, {
    String Function(String customerId)? nameOf,
  }) {
    final customerId = '${payload['customer_id'] ?? ''}';
    var name = '${payload['customer_name'] ?? payload['name'] ?? ''}';
    // নোটের কিউতে নোটের লেখাটাই নামের জায়গায় দেখায়।
    if (name.isEmpty && payload['body'] != null) {
      name = '${payload['body']}';
    }
    if (name.isEmpty && nameOf != null && customerId.isNotEmpty) {
      name = nameOf(customerId);
    }
    return PendingSyncEntry(
      queueId: (row['id'] as num?)?.toInt() ?? 0,
      op: '${row['op'] ?? ''}',
      customerId: customerId,
      customerName: name,
      type: '${payload['type'] ?? ''}',
      amount: (payload['amount'] as num?)?.toDouble(),
      date: '${payload['date'] ?? ''}',
      note: '${payload['note'] ?? ''}',
      queuedAt: '${row['created_at'] ?? ''}',
    );
  }
}


/// দোকানদারের নিজের নোট (v1.4.0) — শুধু নিজের অ্যাকাউন্টে
/// থাকে, অন্য কেউ দেখতে পায় না। অফলাইনে ফোনের ক্যাশে থাকে,
/// ইন্টারনেট এলে সিঙ্ক হয়।
class UserNote {
  final String id; // সার্ভার id বা লোকাল temp id (local-note-...)
  final String body;
  final String? updatedAt;
  final bool pendingSync;

  const UserNote({
    required this.id,
    required this.body,
    this.updatedAt,
    this.pendingSync = false,
  });

  bool get isLocalOnly => id.startsWith('local-note-');

  factory UserNote.fromJson(Map<String, dynamic> j) => UserNote(
        id: '${j['id']}',
        body: '${j['body'] ?? ''}',
        updatedAt: j['updated_at']?.toString(),
        pendingSync: j['pending_sync'] == 1 || j['pending_sync'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'body': body,
        'updated_at': updatedAt,
      };
}
