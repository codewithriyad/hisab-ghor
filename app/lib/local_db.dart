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
      version: 11,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE users(id TEXT PRIMARY KEY, name TEXT, phone TEXT,
            role TEXT, shopkeeper_id TEXT, shop_id TEXT, is_approved INTEGER DEFAULT 1, is_blocked INTEGER DEFAULT 0,
            shop_name TEXT, shop_code TEXT, shop_address TEXT, address TEXT, pin_hash TEXT, is_archived INTEGER DEFAULT 0,
            is_verified INTEGER DEFAULT 0, verified_at TEXT, created_at TEXT, usage_streak_start TEXT, photo_url TEXT)''');
        await db.execute('''
          CREATE TABLE ledger(id TEXT PRIMARY KEY, customer_id TEXT,
            customer_name TEXT, shop_id TEXT, type TEXT, amount REAL, date TEXT,
            note TEXT, created_by TEXT, created_by_name TEXT,
            payment_method TEXT, trx_id TEXT, has_proof INTEGER DEFAULT 0,
            pending_sync INTEGER DEFAULT 0,
            updated_at TEXT)''');
        await db.execute('''
          CREATE TABLE queue(id INTEGER PRIMARY KEY AUTOINCREMENT,
            op TEXT, payload TEXT, created_at TEXT)''');
        await db.execute('''
          CREATE TABLE expenses(id TEXT PRIMARY KEY, shop_id TEXT, amount REAL,
            note TEXT, category TEXT, date TEXT, created_at TEXT)''');
        await db.execute('''
          CREATE TABLE shops(id TEXT PRIMARY KEY, owner_id TEXT, name TEXT,
            address TEXT, code TEXT, is_verified INTEGER DEFAULT 0,
            verified_at TEXT, usage_streak_start TEXT, created_at TEXT)''');
        await db.execute('''
          CREATE TABLE notes(id TEXT PRIMARY KEY, user_id TEXT, body TEXT,
            updated_at TEXT, pending_sync INTEGER DEFAULT 0)''');
      },
      // v1 → v2: লেজারে জমার মাধ্যমের কলাম + খরচের খাতার টেবিল।
      // v2 → v3: users টেবিলে দোকানের ঠিকানার কলাম।
      // v3 → v4: users টেবিলে কাস্টমারের ঠিকানার কলাম।
      // v4 → v5: ledger টেবিলে পেমেন্টের ছবি আছে কি না (has_proof)।
      // v5 → v6: users টেবিলে দোকান কোডের কলাম।
      // v6 → v7: users টেবিলে ভেরিফাইড ব্যাজের কলাম।
      // v7 → v8: users টেবিলে প্রোফাইল ছবির URL-এর কলাম।
      // v8 → v9: একাধিক দোকান + কর্মচারী — users-এ shop_id/অনুমোদন,
      // ledger/expenses-এ shop_id, shops টেবিল, এন্ট্রি-দাতার নাম, TrxID।
      // v9 → v10: কাস্টমার আর্কাইভ — users-এ is_archived।
      // v10 → v11: আমার নোট — notes টেবিল (অফলাইন ক্যাশ)।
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
        if (oldVersion < 10) {
          await db.execute('ALTER TABLE users ADD COLUMN is_archived INTEGER DEFAULT 0');
        }
        if (oldVersion < 11) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS notes(id TEXT PRIMARY KEY, user_id TEXT,
              body TEXT, updated_at TEXT, pending_sync INTEGER DEFAULT 0)''');
        }
        if (oldVersion < 9) {
          await db.execute('ALTER TABLE users ADD COLUMN shop_id TEXT');
          await db.execute('ALTER TABLE users ADD COLUMN is_approved INTEGER DEFAULT 1');
          await db.execute('ALTER TABLE users ADD COLUMN is_blocked INTEGER DEFAULT 0');
          await db.execute('ALTER TABLE ledger ADD COLUMN shop_id TEXT');
          await db.execute('ALTER TABLE ledger ADD COLUMN created_by_name TEXT');
          await db.execute('ALTER TABLE ledger ADD COLUMN trx_id TEXT');
          await db.execute('ALTER TABLE expenses ADD COLUMN shop_id TEXT');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS shops(id TEXT PRIMARY KEY, owner_id TEXT, name TEXT,
              address TEXT, code TEXT, is_verified INTEGER DEFAULT 0,
              verified_at TEXT, usage_streak_start TEXT, created_at TEXT)''');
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

  /// চলতি দোকানের কাস্টমার (অফলাইন ক্যাশ) — দোকান বদলালে আগের
  /// দোকানের কাস্টমার মিশবে না। পুরনো ক্যাশে shop_id না থাকলে
  /// (আপডেটের পর প্রথম সিঙ্কের আগে) চলতি দোকানেরই ধরা হয়।
  static Future<List<AppUser>> customersFor(AppUser me, {String? shopId}) async {
    final d = await db;
    if (me.isOwner) {
      final rows = await d.query('users', where: 'role = ?', whereArgs: ['customer'], orderBy: 'name');
      return rows.map(AppUser.fromDb).toList();
    }
    if (me.isShopkeeper) {
      final rows = shopId == null
          ? await d.query('users',
              where: 'role = ? AND shopkeeper_id = ?', whereArgs: ['customer', me.id], orderBy: 'name')
          : await d.query('users',
              where: 'role = ? AND shopkeeper_id = ? AND (shop_id = ? OR shop_id IS NULL)',
              whereArgs: ['customer', me.id, shopId], orderBy: 'name');
      return rows.map(AppUser.fromDb).toList();
    }
    if (me.isEmployee) {
      final rows = me.shopId == null
          ? await d.query('users',
              where: 'role = ? AND shopkeeper_id = ?', whereArgs: ['customer', me.shopkeeperId], orderBy: 'name')
          : await d.query('users',
              where: 'role = ? AND (shop_id = ? OR shop_id IS NULL)',
              whereArgs: ['customer', me.shopId], orderBy: 'name');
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
  /// কোনো পথ নেই। দোকানদার চলতি দোকানের, কর্মচারী নিজের দোকানের
  /// কাস্টমারের এন্ট্রি দেখে (ক্যাশ দোকান অনুযায়ী আলাদা)।
  static Future<List<LedgerEntry>> ledgerFor(AppUser me,
      {String? customerId, String? shopId}) async {
    final d = await db;
    String? cid = customerId;
    if (me.isCustomer) cid = me.id; // জোর করে নিজের id
    List<Map<String, dynamic>> rows;
    if (cid != null) {
      rows = await d.query('ledger', where: 'customer_id = ?', whereArgs: [cid], orderBy: 'date DESC, rowid DESC');
    } else if (me.isShopkeeper || me.isEmployee) {
      final custs = await customersFor(me, shopId: shopId);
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

  static Map<String, dynamic> _ledgerRow(LedgerEntry e) => {
        'id': e.id, 'customer_id': e.customerId, 'customer_name': e.customerName,
        'shop_id': e.shopId,
        'type': e.type, 'amount': e.amount, 'date': e.date, 'note': e.note,
        'created_by': e.createdBy, 'created_by_name': e.createdByName,
        'payment_method': e.paymentMethod, 'trx_id': e.trxId,
        'has_proof': e.hasProof ? 1 : 0,
        'pending_sync': e.pendingSync ? 1 : 0,
        'updated_at': DateTime.now().toIso8601String(),
      };

  /// লেজার ক্যাশ বদলে দাও — shopId দিলে শুধু ওই দোকানের ক্যাশ
  /// বদলায় (অন্য দোকানের ক্যাশ/পেন্ডিং এন্ট্রি ছোঁয়া হয় না);
  /// না দিলে পুরোটা (মালিক/কাস্টমার/রিস্টোর)।
  static Future<void> replaceLedger(List<LedgerEntry> entries,
      {String? shopId}) async {
    final d = await db;
    await d.transaction((txn) async {
      if (shopId == null) {
        await txn.delete('ledger', where: 'pending_sync = 0');
      } else {
        await txn.delete('ledger',
            where: 'pending_sync = 0 AND (shop_id = ? OR shop_id IS NULL)',
            whereArgs: [shopId]);
      }
      for (final e in entries) {
        await txn.insert('ledger', _ledgerRow(e),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  /// এক কাস্টমারের এন্ট্রি ক্যাশে বসাও — অন্য কাস্টমারের ক্যাশ
  /// ছোঁয়া হবে না। (আগে বিস্তারিতে ঢুকলেই replaceLedger সবার
  /// ক্যাশ মুছে দিত, তালিকায় বাকি থাকলেও "পরিশোধ" ব্যাজ আসত।)
  static Future<void> replaceLedgerForCustomer(
      String customerId, List<LedgerEntry> entries) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('ledger',
          where: 'customer_id = ? AND pending_sync = 0',
          whereArgs: [customerId]);
      for (final e in entries) {
        await txn.insert('ledger', _ledgerRow(e),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  static Future<void> insertLedgerLocal(LedgerEntry e) async {
    final d = await db;
    await d.insert('ledger', _ledgerRow(e),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// খরচের খাতা — চলতি দোকানের খরচের অফলাইন ক্যাশ।
  static Future<List<Expense>> expensesLocal({String? shopId}) async {
    final d = await db;
    final rows = shopId == null
        ? await d.query('expenses', orderBy: 'date DESC, rowid DESC')
        : await d.query('expenses',
            where: 'shop_id = ? OR shop_id IS NULL',
            whereArgs: [shopId],
            orderBy: 'date DESC, rowid DESC');
    return rows.map((m) => Expense.fromJson({
          'id': m['id'], 'shop_id': m['shop_id'], 'amount': m['amount'],
          'note': m['note'], 'category': m['category'], 'date': m['date'],
        })).toList();
  }

  static Future<void> replaceExpenses(List<Expense> items,
      {String? shopId}) async {
    final d = await db;
    await d.transaction((txn) async {
      if (shopId == null) {
        await txn.delete('expenses');
      } else {
        await txn.delete('expenses',
            where: 'shop_id = ? OR shop_id IS NULL', whereArgs: [shopId]);
      }
      for (final e in items) {
        await txn.insert('expenses', {
          'id': e.id, 'shop_id': e.shopId ?? shopId, 'amount': e.amount,
          'note': e.note, 'category': e.category, 'date': e.date,
          'created_at': DateTime.now().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  /// দোকানসমূহের ক্যাশ — অফলাইনে দোকান বদলানো/নাম-কোড দেখাতে।
  static Future<void> saveShops(List<Shop> shops) async {
    final d = await db;
    final batch = d.batch();
    for (final s in shops) {
      batch.insert('shops', s.toDb(),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  static Future<List<Shop>> shopsLocal() async {
    final d = await db;
    final rows = await d.query('shops', orderBy: 'created_at, id');
    return rows.map(Shop.fromDb).toList();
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

  /// সিঙ্কের অপেক্ষায় থাকা এন্ট্রিগুলো — কোন কাস্টমার, কত
  /// টাকা, বাকি/জমা, কখন দেওয়া। নাম ক্যাশের users থেকে মেলানো
  /// হয় (payload-এ নাম না থাকলে)।
  static Future<List<PendingSyncEntry>> pendingEntries() async {
    final queue = await pendingQueue();
    final users = await allUsers();
    final names = {for (final u in users) u.id: u.name};
    final out = <PendingSyncEntry>[];
    for (final row in queue) {
      Map<String, dynamic> payload = {};
      try {
        payload = jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      } catch (_) {}
      // মোছার কিউতে শুধু এন্ট্রি id থাকে — ক্যাশ থেকে কাস্টমার/
      // টাকা/ধরন মেলানো যায় কি না দেখো।
      if ((payload['customer_id'] == null ||
              '${payload['customer_id']}'.isEmpty) &&
          payload['id'] != null) {
        final d = await db;
        final rows = await d.query('ledger',
            where: 'id = ?', whereArgs: ['${payload['id']}'], limit: 1);
        if (rows.isNotEmpty) {
          payload = {
            ...payload,
            'customer_id': rows.first['customer_id'],
            'customer_name': rows.first['customer_name'],
            'type': rows.first['type'],
            'amount': rows.first['amount'],
            'date': rows.first['date'],
            'note': rows.first['note'],
          };
        }
      }
      out.add(PendingSyncEntry.fromQueueRow(row, payload,
          nameOf: (id) => names[id] ?? ''));
    }
    return out;
  }

  /// একজন ইউজার ক্যাশে বসাও (অফলাইনে যোগ করা কাস্টমার)।
  static Future<void> insertUserLocal(AppUser u) async {
    final d = await db;
    await d.insert('users', {...u.toDb(), 'pin_hash': ''},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> deleteUserLocal(String id) async {
    final d = await db;
    await d.delete('users', where: 'id = ?', whereArgs: [id]);
  }

  /// অফলাইন কাস্টমার সার্ভারে উঠলে অস্থায়ী আইডি বদলে আসল
  /// আইডি বসাও — ক্যাশের ইউজার, তার সব এন্ট্রি, আর কিউয়ে
  /// থাকা বাকি কাজের payload-এও। ডাটা একটাও হারাবে না।
  static Future<void> remapCustomerId(String localId, AppUser real) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('users', where: 'id = ?', whereArgs: [localId]);
      await txn.insert('users', {...real.toDb(), 'pin_hash': ''},
          conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.update('ledger', {'customer_id': real.id},
          where: 'customer_id = ?', whereArgs: [localId]);
      final rows = await txn.query('queue');
      for (final row in rows) {
        final payload = row['payload'] as String;
        if (!payload.contains(localId)) continue;
        await txn.update(
            'queue', {'payload': payload.replaceAll(localId, real.id)},
            where: 'id = ?', whereArgs: [row['id']]);
      }
    });
  }

  // ----- আমার নোট (অফলাইন ক্যাশ) -----

  static Future<List<UserNote>> notesLocal(String userId) async {
    final d = await db;
    final rows = await d.query('notes',
        where: 'user_id = ?', whereArgs: [userId],
        orderBy: 'updated_at DESC, rowid DESC');
    return rows.map((m) => UserNote.fromJson({
          'id': m['id'], 'body': m['body'],
          'updated_at': m['updated_at'],
          'pending_sync': m['pending_sync'],
        })).toList();
  }

  /// সার্ভারের নোট দিয়ে ক্যাশ বদলাও — সিঙ্ক বাকি (pending)
  /// নোট ছোঁয়া হয় না, ওগুলো কিউ দিয়ে যাবে।
  static Future<void> replaceNotes(String userId, List<UserNote> notes) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('notes',
          where: 'user_id = ? AND pending_sync = 0', whereArgs: [userId]);
      for (final n in notes) {
        await txn.insert('notes', {
          'id': n.id, 'user_id': userId, 'body': n.body,
          'updated_at': n.updatedAt, 'pending_sync': 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  static Future<void> insertNoteLocal(String userId, UserNote n) async {
    final d = await db;
    await d.insert('notes', {
      'id': n.id, 'user_id': userId, 'body': n.body,
      'updated_at': n.updatedAt ?? DateTime.now().toIso8601String(),
      'pending_sync': n.pendingSync ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> deleteNoteLocal(String id) async {
    final d = await db;
    await d.delete('notes', where: 'id = ?', whereArgs: [id]);
  }

  /// অফলাইন নোট সার্ভারে উঠলে অস্থায়ী আইডি বদলে আসল আইডি।
  static Future<void> remapNoteId(
      String userId, String localId, UserNote real) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('notes', where: 'id = ?', whereArgs: [localId]);
      await txn.insert('notes', {
        'id': real.id, 'user_id': userId, 'body': real.body,
        'updated_at': real.updatedAt, 'pending_sync': 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      final rows = await txn.query('queue');
      for (final row in rows) {
        final payload = row['payload'] as String;
        if (!payload.contains(localId)) continue;
        await txn.update(
            'queue', {'payload': payload.replaceAll(localId, real.id)},
            where: 'id = ?', whereArgs: [row['id']]);
      }
    });
  }

  static Future<void> clearQueue() async {
    final d = await db;
    await d.delete('queue');
  }
}
