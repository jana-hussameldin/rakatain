import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:rakatain/core/db/local_db.dart';
import 'package:rakatain/core/db/row_query.dart';
import 'package:web/web.dart' as web;

/// Browser store for the web build. Rows live in IndexedDB, which the browser
/// keeps per site and never shares with other sites, and are mirrored in
/// memory so reads stay synchronous with what was just written.
///
/// IndexedDB is not encrypted at rest the way the native SQLCipher file is;
/// anyone with access to the unlocked browser profile can read it.
class WebDb implements LocalDb {
  WebDb._(this._idb, this._tables);

  final web.IDBDatabase _idb;
  final Map<String, Map<String, DbRow>> _tables;

  static const _name = 'rakatain';
  static const _store = 'rows';

  static Future<WebDb> open() async {
    final request = web.window.indexedDB.open(_name, 1);
    request.onupgradeneeded = ((web.Event _) {
      final db = request.result! as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_store)) db.createObjectStore(_store);
    }).toJS;
    final idb = (await _done(request))! as web.IDBDatabase;
    final read = idb.transaction(_store.toJS, 'readonly').objectStore(_store).getAll();
    final values = (await _done(read))! as JSArray<JSString>;
    final tables = <String, Map<String, DbRow>>{};
    for (final value in values.toDart) {
      final entry = jsonDecode(value.toDart) as Map<String, dynamic>;
      final table = entry['t'] as String;
      final row = (entry['r'] as Map<String, dynamic>).cast<String, Object?>();
      (tables[table] ??= {})[row[_primary(table)]! as String] = row;
    }
    return WebDb._(idb, tables);
  }

  static Future<JSAny?> _done(web.IDBRequest request) {
    final completer = Completer<JSAny?>();
    request.onsuccess = ((web.Event _) => completer.complete(request.result)).toJS;
    request.onerror = ((web.Event _) => completer.completeError(StateError('IndexedDB request failed'))).toJS;
    return completer.future;
  }

  web.IDBObjectStore _write() => _idb.transaction(_store.toJS, 'readwrite').objectStore(_store);

  /// Writes reach IndexedDB in the order they were made, one after another,
  /// while the copy in memory, which every read uses, changes at once. The
  /// screen then never waits on the browser's storage to show a tap.
  Future<void> _saved = Future<void>.value();

  void _persist(web.IDBRequest Function() request) {
    _saved = _saved.then((_) => _done(request())).then((_) {}, onError: (Object _) {});
  }

  static String _key(String table, String id) => '$table/$id';

  /// Every table is keyed by `id` except settings, keyed by `key`.
  static String _primary(String table) => table == 'settings' ? 'key' : 'id';

  @override
  Future<List<DbRow>> query(String table, {String? where, List<Object?>? args, String? orderBy, int? limit}) async =>
      runQuery((_tables[table] ?? const {}).values, where: where, args: args, orderBy: orderBy, limit: limit);

  @override
  Future<void> upsert(String table, DbRow row) async {
    final id = row[_primary(table)];
    if (id is! String) throw ArgumentError('row without a string ${_primary(table)} in $table');
    final copy = Map<String, Object?>.of(row);
    (_tables[table] ??= {})[id] = copy;
    final value = jsonEncode({'t': table, 'r': copy});
    _persist(() => _write().put(value.toJS, _key(table, id).toJS));
  }

  @override
  Future<int> delete(String table, {String? where, List<Object?>? args}) async {
    final matches = runQuery((_tables[table] ?? const {}).values, where: where, args: args);
    for (final row in matches) {
      final id = row[_primary(table)]! as String;
      _tables[table]?.remove(id);
      _persist(() => _write().delete(_key(table, id).toJS));
    }
    return matches.length;
  }

  @override
  Future<void> wipe() async {
    _tables.clear();
    _persist(() => _write().clear());
    await _saved;
  }
}
