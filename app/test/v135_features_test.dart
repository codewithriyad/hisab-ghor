import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_ghor/models.dart';

AppUser user(String id, String role, {String? shopId}) => AppUser(
      id: id,
      name: 'নাম $id',
      phone: '01700000000',
      role: role,
      shopId: shopId,
    );

LedgerEntry entry(String id, String customerId, String type, double amount,
        {String? shopId, String? createdBy}) =>
    LedgerEntry(
      id: id,
      customerId: customerId,
      customerName: 'কাস্টমার',
      shopId: shopId,
      type: type,
      amount: amount,
      date: '2026-12-08',
      note: '',
      createdBy: createdBy,
    );

void main() {
  group('জমা অনুরোধের অবস্থা', () {
    test('শুধু অপেক্ষমাণ অনুরোধেই সিদ্ধান্ত দেওয়া যায়', () {
      expect(jomaRequestCanDecide('pending'), isTrue);
      expect(jomaRequestCanDecide('approved'), isFalse);
      expect(jomaRequestCanDecide('rejected'), isFalse);
    });

    test('মডেলের অবস্থা-হেলপার', () {
      JomaRequest req(String status) => JomaRequest(
            id: 'r1',
            customerId: 'c1',
            shopId: 's1',
            amount: 500,
            method: 'bkash',
            status: status,
          );
      expect(req('pending').isPending, isTrue);
      expect(req('approved').isApproved, isTrue);
      expect(req('rejected').isRejected, isTrue);
      expect(req('approved').isPending, isFalse);
    });

    test('সার্ভারের JSON থেকে মডেল', () {
      final r = JomaRequest.fromJson({
        'id': 'r9',
        'customer_id': 'c1',
        'customer_name': 'সাকিব',
        'shop_id': 's1',
        'shop_name': 'Swap Tech',
        'amount': 999,
        'method': 'nagad',
        'trx_id': 'ABC123',
        'note': '',
        'status': 'pending',
        'has_proof': true,
      });
      expect(r.amount, 999);
      expect(r.method, 'nagad');
      expect(r.trxId, 'ABC123');
      expect(r.hasProof, isTrue);
      expect(r.shopName, 'Swap Tech');
    });
  });

  group('কর্মচারীর অনুমতি', () {
    final employee = user('e1', 'employee', shopId: 's1');
    final own = entry('1', 'c1', 'baki', 100, shopId: 's1', createdBy: 'e1');
    final others =
        entry('2', 'c1', 'baki', 100, shopId: 's1', createdBy: 'owner1');

    test('নিজের এন্ট্রি এডিট পারে, অন্যেরটা পারে না', () {
      expect(canEditEntry(employee, own), isTrue);
      expect(canEditEntry(employee, others), isFalse);
    });

    test('কোনো এন্ট্রিই মুছতে পারে না — নিজেরটাও নয়', () {
      expect(canDeleteEntry(employee, own), isFalse);
      expect(canDeleteEntry(employee, others), isFalse);
    });

    test('দোকানদার সব এডিট/মুছতে পারে', () {
      final shopkeeper = user('owner1', 'shopkeeper');
      expect(canEditEntry(shopkeeper, own), isTrue);
      expect(canEditEntry(shopkeeper, others), isTrue);
      expect(canDeleteEntry(shopkeeper, own), isTrue);
    });

    test('কাস্টমার শুধু নিজের দেওয়া এন্ট্রি এডিট/মুছতে পারে', () {
      final customer = user('c1', 'customer', shopId: 's1');
      final mine = entry('3', 'c1', 'joma', 50, createdBy: 'c1');
      expect(canEditEntry(customer, mine), isTrue);
      expect(canDeleteEntry(customer, mine), isTrue);
      expect(canEditEntry(customer, others), isFalse);
      expect(canDeleteEntry(customer, others), isFalse);
    });

    test('কর্মচারীর রোল চেনা যায়', () {
      expect(employee.isEmployee, isTrue);
      expect(employee.isShopkeeper, isFalse);
      expect(employee.isCustomer, isFalse);
    });
  });

  group('একাধিক দোকান — হিসাব আলাদা', () {
    final customers = [
      user('c1', 'customer', shopId: 'shopA'),
      user('c2', 'customer', shopId: 'shopA'),
      user('c3', 'customer', shopId: 'shopB'),
    ];
    final entries = [
      entry('1', 'c1', 'baki', 1000, shopId: 'shopA'),
      entry('2', 'c1', 'joma', 400, shopId: 'shopA'),
      entry('3', 'c3', 'baki', 700, shopId: 'shopB'),
    ];

    test('দোকান বদলালে কাস্টমার তালিকা আলাদা', () {
      expect(customersOfShop(customers, 'shopA').map((c) => c.id),
          ['c1', 'c2']);
      expect(customersOfShop(customers, 'shopB').map((c) => c.id), ['c3']);
    });

    test('দোকান বদলালে হিসাব মেশে না', () {
      final a = Totals.fromEntries(entriesOfShop(entries, 'shopA'));
      final b = Totals.fromEntries(entriesOfShop(entries, 'shopB'));
      expect(a.balance, 600);
      expect(b.balance, 700);
      // এক দোকানের জমা অন্য দোকানের বাকি কমায় না।
      expect(a.totalJoma, 400);
      expect(b.totalJoma, 0);
    });

    test('ভেরিফাইড ব্যাজ প্রতি দোকানে আলাদা', () {
      const verifiedShop = Shop(
        id: 'shopA',
        ownerId: 'o1',
        name: 'Swap Tech',
        code: 'HG-3432',
        isVerified: true,
        verifiedAt: '2026-12-08T00:00:00Z',
      );
      const newShop = Shop(
        id: 'shopB',
        ownerId: 'o1',
        name: 'নতুন ব্রাঞ্চ',
        code: 'HG-9001',
      );
      expect(verifiedShop.isVerified, isTrue);
      // নতুন দোকান ভেরিফাইড ছাড়াই শুরু — আগের দোকানের ব্যাজ ছড়ায় না।
      expect(newShop.isVerified, isFalse);
      expect(newShop.code, isNot(verifiedShop.code));
    });

    test('নতুন দোকানের ভেরিফাইড-সময় নিজের streak থেকে গোনে', () {
      final now = DateTime.now();
      final fresh = Shop(
        id: 'shopB',
        ownerId: 'o1',
        name: 'নতুন ব্রাঞ্চ',
        code: 'HG-9001',
        usageStreakStart: now.toIso8601String(),
      );
      expect(fresh.monthsToVerified, 6);
      final old = Shop(
        id: 'shopA',
        ownerId: 'o1',
        name: 'Swap Tech',
        code: 'HG-3432',
        usageStreakStart:
            DateTime(now.year, now.month - 7, now.day).toIso8601String(),
      );
      expect(old.monthsToVerified, 0);
    });
  });
}
