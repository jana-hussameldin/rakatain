import 'package:rakatain/core/db/local_db.dart';

/// Evaluates the small SQL subset the app uses against rows held in memory:
/// `col op ?` conditions joined by AND (op is =, <, <=, >, >= or LIKE),
/// ordering by one column, and a row limit. Anything else is rejected loudly
/// so a new query shape cannot silently return wrong data.
List<DbRow> runQuery(Iterable<DbRow> rows, {String? where, List<Object?>? args, String? orderBy, int? limit}) {
  final conditions = _parseWhere(where, args ?? const []);
  final result = [
    for (final row in rows)
      if (conditions.every((c) => c.matches(row))) Map<String, Object?>.of(row),
  ];
  if (orderBy != null) {
    final parts = orderBy.trim().split(RegExp(r'\s+'));
    if (parts.length > 2 || (parts.length == 2 && !{'ASC', 'DESC'}.contains(parts[1].toUpperCase()))) {
      throw UnsupportedError('orderBy "$orderBy"');
    }
    final column = parts.first;
    final descending = parts.length == 2 && parts[1].toUpperCase() == 'DESC';
    result.sort((a, b) {
      final order = _compare(a[column], b[column]);
      return descending ? -order : order;
    });
  }
  return limit == null || limit >= result.length ? result : result.sublist(0, limit);
}

class _Condition {
  _Condition(this.column, this.op, this.value);

  final String column;
  final String op;
  final Object? value;

  bool matches(DbRow row) {
    final cell = row[column];
    if (op == 'LIKE') {
      if (cell == null || value == null) return false;
      return _likePattern('$value').hasMatch('$cell');
    }
    if (cell == null || value == null) return op == '=' && cell == value;
    final order = _compare(cell, value);
    return switch (op) {
      '=' => order == 0,
      '<' => order < 0,
      '<=' => order <= 0,
      '>' => order > 0,
      '>=' => order >= 0,
      _ => throw UnsupportedError('operator $op'),
    };
  }
}

final _conditionPattern = RegExp(r'^([a-z_][a-z0-9_]*)\s*(=|<=|>=|<|>|LIKE)\s*\?$', caseSensitive: false);

List<_Condition> _parseWhere(String? where, List<Object?> args) {
  if (where == null || where.trim().isEmpty) return const [];
  final parts = where.split(RegExp(r'\s+AND\s+', caseSensitive: false));
  if (parts.length != args.length) throw ArgumentError('where "$where" expects ${parts.length} arguments');
  return [
    for (var i = 0; i < parts.length; i++)
      () {
        final m = _conditionPattern.firstMatch(parts[i].trim());
        if (m == null) throw UnsupportedError('condition "${parts[i]}"');
        return _Condition(m.group(1)!, m.group(2)!.toUpperCase(), args[i]);
      }(),
  ];
}

/// SQLite LIKE: % is any run, _ is one character, ASCII letters ignore case.
RegExp _likePattern(String pattern) {
  final buffer = StringBuffer('^');
  for (final ch in pattern.split('')) {
    buffer.write(switch (ch) {
      '%' => '.*',
      '_' => '.',
      _ => RegExp.escape(ch),
    });
  }
  buffer.write(r'$');
  return RegExp(buffer.toString(), caseSensitive: false, dotAll: true);
}

int _compare(Object? a, Object? b) {
  if (a == null && b == null) return 0;
  if (a == null) return -1;
  if (b == null) return 1;
  if (a is num && b is num) return a.compareTo(b);
  return '$a'.compareTo('$b');
}
