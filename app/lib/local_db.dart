import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'models.dart';

/// লোকাল SQLite — শুধু অফলাইন ক্যাশ ও সিঙ্ক কিউ। সত্যের উৎস সার্ভার।
/// অনলাইনে এলে সার্ভার থেকে টেনে এনে ক্যাশ বদলে দেওয়া হয় (সার্ভার জেতে)।
class LocalDb {
  static Database? _db;

  static Future<Database> get db async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, 'hisab_ghor.db'),
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE users(id TEXT PRIMARY KEY, name TEXT, phone TEXT,
            role TEXT, shopkeeper_id TEXT, shop_name TEXT, pin_hash TEXT)''');
        await db.execute('''
          CREATE TABLE ledger(id TEXT PRIMARY KEY, customer_id TEXT,
            customer_name TEXT, type TEXT, amount REAL, date TEXT,
            note TEXT, created_by TEXT, pending_sync INTEGER DEFAULT 0,
            updated_at TEXT)''');
        await db.execute('''
          CREATE TABLE queue(id INTEGER PRIMARY KEY AUTOINCREMENT,
            op TEXT, payload TEXT, created_at TEXT)''');
      },
    );
    return _db!;
  }

  static String pinHash(String phone, String pin) =>
      sha256.convert(utf8.encode('$phone:$pin:hisab-ghor')).toString();

  /// ডেমো অ্যাকাউন্ট (সার্ভারের সিডের সঙ্গে একই ফোন/পিন) — সার্ভার না
  /// থাকলেও অ্যাপ অফলাইনে চালানো যায়। সার্ভার লগইন সফল হলে সার্ভারের
  /// ডাটাই ক্যাশে বসে।
  static Future<void> seedDemo() async {
    final d = await db;
    Future<void> upsert(AppUser u, String pin) async {
      await d.insert(
        'users',
        {...u.toDb(), 'pin_hash': pinHash(u.phone, pin)},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }

    await upsert(
        const AppUser(id: 'demo-admin', name: 'সুপার অ্যাডমিন', phone: '01700000000', role: 'super_admin'),
        '1234');
    await upsert(
        const AppUser(id: 'demo-shop', name: 'স্বপ্ন টেক দোকান', phone: '01711111111', role: 'shopkeeper', shopName: 'স্বপ্ন টেক'),
        '1234');
    await upsert(
        const AppUser(id: 'demo-cust', name: 'রহিম উদ্দিন', phone: '01722222222', role: 'customer', shopkeeperId: 'demo-shop'),
        '1234');
    final existing = await d.query('ledger', limit: 1);
    if (existing.isEmpty) {
      for (final e in [
        LedgerEntry(id: 'demo-l1', customerId: 'demo-cust', customerName: 'রহিম উদ্দিন', type: 'baki', amount: 1500, date: '2026-12-05', note: 'চাল-ডাল'),
        LedgerEntry(id: 'demo-l2', customerId: 'demo-cust', customerName: 'রহিম উদ্দিন', type: 'baki', amount: 800, date: '2026-12-06', note: 'তেল-সাবান'),
        LedgerEntry(id: 'demo-l3', customerId: 'demo-cust', customerName: 'রহিম উদ্দিন', type: 'joma', amount: 1000, date: '2026-12-07', note: 'নগদ জমা'),
      ]) {
        await d.insert('ledger', {
          'id': e.id, 'customer_id': e.customerId, 'customer_name': e.customerName,
          'type': e.type, 'amount': e.amount, 'date': e.date, 'note': e.note,
          'created_by': 'demo-shop', 'pending_sync': 0,
          'updated_at': DateTime.now().toIso8601String(),
        });
      }
    }
  }

  static Future<AppUser?> localLogin(String phone, String pin) async {
    final d = await db;
    final rows = await d.query('users', where: 'phone = ?', whereArgs: [phone], limit: 1);
    if (rows.isEmpty) return null;
    if (rows.first['pin_hash'] != pinHash(phone, pin)) return null;
    return AppUser.fromDb(rows.first);
  }

  static Future<void> saveUsers(List<AppUser> users) async {
    final d = await db;
    final batch = d.batch();
    for (final u in users) {
      batch.insert('users', {...u.toDb(), 'pin_hash': ''},
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  static Future<List<AppUser>> customersFor(AppUser me) async {
    final d = await db;
    if (me.isAdmin) {
      final rows = await d.query('users', where: 'role = ?', whereArgs: ['customer'], orderBy: 'name');
      return rows.map(AppUser.fromDb).toList();
    }
    if (me.isShopkeeper) {
      final rows = await d.query('users',
          where: 'role = ? AND shopkeeper_id = ?', whereArgs: ['customer', me.id], orderBy: 'name');
      return rows.map(AppUser.fromDb).toList();
    }
    return [me];
  }

  static Future<List<AppUser>> allUsers() async {
    final d = await db;
    final rows = await d.query('users', orderBy: 'role, name');
    return rows.map(AppUser.fromDb).toList();
  }

  /// কাস্টমার রোলে সবসময় নিজের id দিয়ে ফিল্টার — অন্যের ডাটা দেখার
  /// কোনো পথ নেই। দোকানদার শুধু নিজের দোকানের কাস্টমার দেখে।
  static Future<List<LedgerEntry>> ledgerFor(AppUser me, {String? customerId}) async {
    final d = await db;
    String? cid = customerId;
    if (me.isCustomer) cid = me.id; // জোর করে নিজের id
    List<Map<String, dynamic>> rows;
    if (cid != null) {
      rows = await d.query('ledger', where: 'customer_id = ?', whereArgs: [cid], orderBy: 'date DESC, rowid DESC');
    } else if (me.isShopkeeper) {
      final custs = await customersFor(me);
      if (custs.isEmpty) return [];
      final ids = custs.map((c) => c.id).toList();
      rows = await d.query('ledger',
          where: 'customer_id IN (${List.filled(ids.length, '?').join(',')})',
          whereArgs: ids, orderBy: 'date DESC');
    } else {
      rows = await d.query('ledger', orderBy: 'date DESC');
    }
    return rows.map((m) => LedgerEntry.fromJson({
          ...m, 'pending_sync': m['pending_sync'],
        })).toList();
  }

  static Future<void> replaceLedger(List<LedgerEntry> entries) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('ledger', where: 'pending_sync = 0');
      for (final e in entries) {
        await txn.insert('ledger', {
          'id': e.id, 'customer_id': e.customerId, 'customer_name': e.customerName,
          'type': e.type, 'amount': e.amount, 'date': e.date, 'note': e.note,
          'created_by': e.createdBy, 'pending_sync': 0,
          'updated_at': DateTime.now().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  static Future<void> insertLedgerLocal(LedgerEntry e) async {
    final d = await db;
    await d.insert('ledger', {
      'id': e.id, 'customer_id': e.customerId, 'customer_name': e.customerName,
      'type': e.type, 'amount': e.amount, 'date': e.date, 'note': e.note,
      'created_by': e.createdBy, 'pending_sync': e.pendingSync ? 1 : 0,
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> deleteLedgerLocal(String id) async {
    final d = await db;
    await d.delete('ledger', where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> enqueue(String op, Map<String, dynamic> payload) async {
    final d = await db;
    await d.insert('queue', {
      'op': op, 'payload': jsonEncode(payload),
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<List<Map<String, dynamic>>> pendingQueue() async {
    final d = await db;
    return d.query('queue', orderBy: 'id ASC');
  }

  static Future<void> dequeue(int id) async {
    final d = await db;
    await d.delete('queue', where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> clearQueue() async {
    final d = await db;
    await d.delete('queue');
  }
}
