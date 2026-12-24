import 'package:rakatain/core/db/local_db.dart';
import 'package:rakatain/core/db/row_query.dart';

/// In-memory [LocalDb] with the same row semantics as the web store: rows keyed
/// by primary key per table and queried through [runQuery].
class MemoryDb implements LocalDb {
  final _tables = <String, Map<String, DbRow>>{};

  static String _primary(String table) => table == 'settings' ? 'key' : 'id';

  @override
  Future<List<DbRow>> query(String table, {String? where, List<Object?>? args, String? orderBy, int? limit}) async =>
      runQuery(
        (_tables[table] ?? const {}).values.map(Map.of),
        where: where,
        args: args,
        orderBy: orderBy,
        limit: limit,
      );

  @override
  Future<void> upsert(String table, DbRow row) async {
    final id = row[_primary(table)];
    if (id is! String) throw ArgumentError('row without a string ${_primary(table)} in $table');
    (_tables[table] ??= {})[id] = Map.of(row);
  }

  @override
  Future<int> delete(String table, {String? where, List<Object?>? args}) async {
    final rows = _tables[table];
    if (rows == null) return 0;
    final doomed = runQuery(rows.values, where: where, args: args).map((r) => r[_primary(table)]).toSet();
    rows.removeWhere((key, _) => doomed.contains(key));
    return doomed.length;
  }

  @override
  Future<void> wipe() async => _tables.clear();

  int count(String table) => _tables[table]?.length ?? 0;
}
