import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'models.dart';

/// লোকাল SQLite — শুধু অফলাইন ক্যাশ ও সিঙ্ক কিউ। সত্যের উৎস সার্ভার।
/// অনলাইনে এলে সার্ভার থেকে টেনে এনে ক্যাশ বদলে দেওয়া হয় (সার্ভার জেতে)।
class LocalDb {
  static Database? _db;

  static Future<Database> get db async {
    if (_db != null) return _db!;
    // ডেস্কটপে (Windows/macOS/Linux) sqflite-এর FFI ড্রাইভার লাগে —
    // মোবাইলের method-channel ড্রাইভার ডেস্কটপে নেই।
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, 'hisab_ghor.db'),
      version: 8,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE users(id TEXT PRIMARY KEY, name TEXT, phone TEXT,
            role TEXT, shopkeeper_id TEXT, shop_name TEXT, shop_code TEXT, shop_address TEXT, address TEXT, pin_hash TEXT,
            is_verified INTEGER DEFAULT 0, verified_at TEXT, created_at TEXT, usage_streak_start TEXT, photo_url TEXT)''');
        await db.execute('''
          CREATE TABLE ledger(id TEXT PRIMARY KEY, customer_id TEXT,
            customer_name TEXT, type TEXT, amount REAL, date TEXT,
            note TEXT, created_by TEXT, payment_method TEXT, has_proof INTEGER DEFAULT 0,
            pending_sync INTEGER DEFAULT 0,
            updated_at TEXT)''');
        await db.execute('''
          CREATE TABLE queue(id INTEGER PRIMARY KEY AUTOINCREMENT,
            op TEXT, payload TEXT, created_at TEXT)''');
        await db.execute('''
          CREATE TABLE expenses(id TEXT PRIMARY KEY, amount REAL,
            note TEXT, category TEXT, date TEXT, created_at TEXT)''');
      },
      // v1 → v2: লেজারে জমার মাধ্যমের কলাম + খরচের খাতার টেবিল।
      // v2 → v3: users টেবিলে দোকানের ঠিকানার কলাম।
      // v3 → v4: users টেবিলে কাস্টমারের ঠিকানার কলাম।
      // v4 → v5: ledger টেবিলে পেমেন্টের ছবি আছে কি না (has_proof)।
      // v5 → v6: users টেবিলে দোকান কোডের কলাম।
      // v6 → v7: users টেবিলে ভেরিফাইড ব্যাজের কলাম।
      // v7 → v8: users টেবিলে প্রোফাইল ছবির URL-এর কলাম।
      onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE ledger ADD COLUMN payment_method TEXT');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS expenses(id TEXT PRIMARY KEY, amount REAL,
              note TEXT, category TEXT, date TEXT, created_at TEXT)''');
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE users ADD COLUMN shop_address TEXT');
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE users ADD COLUMN address TEXT');
        }
        if (oldVersion < 5) {
          await db.execute('ALTER TABLE ledger ADD COLUMN has_proof INTEGER DEFAULT 0');
        }
        if (oldVersion < 6) {
          await db.execute('ALTER TABLE users ADD COLUMN shop_code TEXT');
        }
        if (oldVersion < 7) {
          await db.execute('ALTER TABLE users ADD COLUMN is_verified INTEGER DEFAULT 0');
          await db.execute('ALTER TABLE users ADD COLUMN verified_at TEXT');
          await db.execute('ALTER TABLE users ADD COLUMN created_at TEXT');
          await db.execute('ALTER TABLE users ADD COLUMN usage_streak_start TEXT');
        }
        if (oldVersion < 8) {
          await db.execute('ALTER TABLE users ADD COLUMN photo_url TEXT');
        }
      },
    );
    return _db!;
  }

  static String pinHash(String phone, String pin) =>
      sha256.convert(utf8.encode('$phone:$pin:hisab-ghor')).toString();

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
    if (me.isOwner) {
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
          'created_by': e.createdBy, 'payment_method': e.paymentMethod,
          'has_proof': e.hasProof ? 1 : 0,
          'pending_sync': 0,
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
      'created_by': e.createdBy, 'payment_method': e.paymentMethod,
      'has_proof': e.hasProof ? 1 : 0,
      'pending_sync': e.pendingSync ? 1 : 0,
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// খরচের খাতা — শুধু দোকানদারের নিজের খরচের অফলাইন ক্যাশ।
  static Future<List<Expense>> expensesLocal() async {
    final d = await db;
    final rows = await d.query('expenses', orderBy: 'date DESC, rowid DESC');
    return rows.map((m) => Expense.fromJson({
          'id': m['id'], 'amount': m['amount'], 'note': m['note'],
          'category': m['category'], 'date': m['date'],
        })).toList();
  }

  static Future<void> replaceExpenses(List<Expense> items) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('expenses');
      for (final e in items) {
        await txn.insert('expenses', {
          'id': e.id, 'amount': e.amount, 'note': e.note,
          'category': e.category, 'date': e.date,
          'created_at': DateTime.now().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  static Future<void> deleteExpenseLocal(String id) async {
    final d = await db;
    await d.delete('expenses', where: 'id = ?', whereArgs: [id]);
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
