import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite_common/sqlite_api.dart';
import 'package:uuid/uuid.dart';

import 'db_open_mobile.dart' if (dart.library.js_interop) 'db_open_web.dart';

/// Phone ka offline database — app me SIRF yahi class local DB chhooti hai.
/// Har table: kuch columns (search/filter ke liye) + `json` (server ka poora object).
/// outbox = phone me bani entries jo server ko bhejni hain (sync hone tak yahin, kabhi nahi khoti).
class LocalDb {
  static const _name = 'rd_collection.db';
  static const _version = 2; // badla => _upgrade chalega
  static const _keyName = 'db_key';

  Database? _db;
  Database get db => _db!;

  Future<void> open({FlutterSecureStorage storage = const FlutterSecureStorage()}) async {
    var key = await storage.read(key: _keyName);
    if (key == null) {
      key = const Uuid().v4() + const Uuid().v4();
      await storage.write(key: _keyName, value: key);
    }
    _db = await openAppDb(_name, key, _version, _create, _upgrade);
  }

  /// Test ke liye: koi bhi Database (jaise in-memory ffi) de do.
  Future<void> useDatabase(Database db) async {
    _db = db;
    await _create(db, _version);
  }

  /// Naya version: server se aane wala data mita ke dobara pull (outbox kabhi nahi mitta).
  static Future<void> _upgrade(Database db, int oldVersion, int newVersion) async {
    for (final t in ['customers', 'rd_accounts', 'payments', 'visits']) {
      await db.execute('DROP TABLE IF EXISTS $t');
    }
    await db.delete('meta', where: 'key = ?', whereArgs: ['cursor']);
    await _create(db, newVersion);
  }

  static Future<void> _create(Database db, int version) async {
    final batch = db.batch();
    batch.execute('CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT)');
    batch.execute('''CREATE TABLE IF NOT EXISTS customers (
      id INTEGER PRIMARY KEY, name TEXT, mobile TEXT, village TEXT, collector_id INTEGER, active INTEGER, json TEXT)''');
    batch.execute('CREATE INDEX IF NOT EXISTS ix_customers_name ON customers(name)');
    batch.execute('CREATE INDEX IF NOT EXISTS ix_customers_mobile ON customers(mobile)');
    batch.execute('''CREATE TABLE IF NOT EXISTS rd_accounts (
      id INTEGER PRIMARY KEY, customer_id INTEGER, serial_no INTEGER, qr_code TEXT, status TEXT, active INTEGER,
      baaki_paise INTEGER DEFAULT 0, json TEXT)''');
    batch.execute('CREATE INDEX IF NOT EXISTS ix_accounts_customer ON rd_accounts(customer_id)');
    batch.execute('''CREATE TABLE IF NOT EXISTS payments (
      client_id TEXT PRIMARY KEY, id INTEGER, rd_account_id INTEGER, customer_id INTEGER, received_on TEXT,
      synced INTEGER, json TEXT)''');
    batch.execute('CREATE INDEX IF NOT EXISTS ix_payments_account ON payments(rd_account_id, received_on)');
    batch.execute('''CREATE TABLE IF NOT EXISTS visits (
      client_id TEXT PRIMARY KEY, id INTEGER, customer_id INTEGER, visit_on TEXT, synced INTEGER, json TEXT)''');
    batch.execute('''CREATE TABLE IF NOT EXISTS outbox (
      client_id TEXT PRIMARY KEY, type TEXT, json TEXT, created_at TEXT, tries INTEGER DEFAULT 0, last_error TEXT)''');
    await batch.commit(noResult: true);
  }

  // ---------------------------------------------------------------- common helpers

  Future<void> insert(String table, Map<String, Object?> row) =>
      db.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Bahut saari rows ek transaction me (sync pull) — tez.
  Future<void> upsertMany(String table, List<Map<String, Object?>> rows) async {
    if (rows.isEmpty) return;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final row in rows) {
        batch.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<Map<String, Object?>>> query(String table,
          {String? where, List<Object?>? args, String? orderBy, int? limit, int? offset}) =>
      db.query(table, where: where, whereArgs: args, orderBy: orderBy, limit: limit, offset: offset);

  /// Join/sum wali query (jaise customer list + accounts ka baaki).
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? args]) => db.rawQuery(sql, args);

  Future<int> delete(String table, {String? where, List<Object?>? args}) =>
      db.delete(table, where: where, whereArgs: args);

  /// Rows ka `json` column => Map list.
  static List<Map<String, dynamic>> jsonRows(List<Map<String, Object?>> rows) =>
      rows.map((r) => Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map)).toList();

  // ---------------------------------------------------------------- meta (cursor, receipt counter ...)

  Future<String?> getMeta(String key) async {
    final rows = await db.query('meta', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setMeta(String key, String? value) => value == null
      ? db.delete('meta', where: 'key = ?', whereArgs: [key])
      : insert('meta', {'key': key, 'value': value});

  // ---------------------------------------------------------------- outbox (server ko bhejna baaki)

  /// Same client_id dobara aaye => pehli wali hi rahe (kram aur tries na badlein).
  Future<void> outboxAdd(String clientId, String type, Map<String, dynamic> item) => db.insert('outbox', {
        'client_id': clientId,
        'type': type,
        'json': jsonEncode(item),
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'tries': 0,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);

  /// Purani pehle (jis kram me bani). limit null = saari.
  Future<List<Map<String, dynamic>>> outboxPending({int? limit}) async {
    final rows = await db.query('outbox', orderBy: 'created_at, client_id', limit: limit);
    return rows
        .map((r) => {
              'client_id': r['client_id'],
              'type': r['type'],
              'tries': r['tries'],
              'last_error': r['last_error'],
              'created_at': r['created_at'],
              'item': jsonDecode(r['json'] as String),
            })
        .toList();
  }

  Future<int> outboxCount() async =>
      (await db.rawQuery('SELECT COUNT(*) AS n FROM outbox')).first['n'] as int;

  /// Jo bhejne par server ne galti batayi (sync sheet me dikhti hain).
  Future<int> outboxErrorCount() async =>
      (await db.rawQuery('SELECT COUNT(*) AS n FROM outbox WHERE last_error IS NOT NULL')).first['n'] as int;

  /// Server ne "ok" bola => outbox se hatao (sirf tab!).
  Future<void> outboxMarkDone(List<String> clientIds) async {
    if (clientIds.isEmpty) return;
    await db.transaction((txn) async {
      for (final id in clientIds) {
        await txn.delete('outbox', where: 'client_id = ?', whereArgs: [id]);
      }
    });
  }

  /// Bhejne me galti => outbox me hi rahe (try count + galti likho).
  Future<void> outboxFailed(String clientId, String error) => db.rawUpdate(
      'UPDATE outbox SET tries = tries + 1, last_error = ? WHERE client_id = ?', [error, clientId]);

  /// Logout: is user ka saara data hatao (outbox khaali ho tabhi — AuthService check karta hai).
  Future<void> clearAll() async {
    final batch = db.batch();
    for (final t in ['customers', 'rd_accounts', 'payments', 'visits', 'outbox']) {
      batch.delete(t);
    }
    // raseed no. ka counter phone ka hai — dobara login par wahi number dobara na bane
    batch.delete('meta', where: 'key != ?', whereArgs: ['receipt_counter']);
    await batch.commit(noResult: true);
  }
}
