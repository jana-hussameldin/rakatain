import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:rakatain/core/db/local_db.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

/// Encrypted on-device store. The key is generated on first launch and lives in
/// the Keychain or Keystore, so a copied database file is unreadable without it.
class SqlDb implements LocalDb {
  SqlDb._(this._db);

  final Database _db;

  static const _keyName = 'rakatain.db.key.v1';

  static Future<SqlDb> open() async {
    final directory = await getApplicationSupportDirectory();
    final key = await _databaseKey();
    final db = await openDatabase(
      p.join(directory.path, 'rakatain.db'),
      password: key,
      version: schemaVersion,
      onCreate: (db, version) async {
        for (final batch in migrations.take(version)) {
          for (final sql in batch) {
            await db.execute(sql);
          }
        }
      },
      onUpgrade: (db, from, to) async {
        for (final batch in migrations.sublist(from, to)) {
          for (final sql in batch) {
            await db.execute(sql);
          }
        }
      },
    );
    return SqlDb._(db);
  }

  static Future<String> _databaseKey() async {
    const storage = FlutterSecureStorage();
    final existing = await storage.read(key: _keyName);
    if (existing != null) return existing;
    final random = Random.secure();
    final key = base64Url.encode(List.generate(32, (_) => random.nextInt(256)));
    await storage.write(key: _keyName, value: key);
    return key;
  }

  @override
  Future<List<DbRow>> query(String table, {String? where, List<Object?>? args, String? orderBy, int? limit}) =>
      _db.query(table, where: where, whereArgs: args, orderBy: orderBy, limit: limit);

  @override
  Future<void> upsert(String table, DbRow row) async {
    await _db.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<int> delete(String table, {String? where, List<Object?>? args}) =>
      _db.delete(table, where: where, whereArgs: args);

  @override
  Future<void> wipe() async {
    await _db.transaction((txn) async {
      final tables = await txn.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%'",
      );
      for (final t in tables) {
        await txn.delete(t['name']! as String);
      }
    });
  }
}
