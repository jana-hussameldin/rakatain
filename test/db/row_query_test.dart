import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/db/row_query.dart';

void main() {
  final rows = [
    {'id': 'a', 'date': '2026-12-01', 'prayer': 0, 'state': 'onTime', 'title': 'Morning adhkar'},
    {'id': 'b', 'date': '2026-12-02', 'prayer': 4, 'state': 'late', 'title': 'Evening adhkar'},
    {'id': 'c', 'date': '2026-12-03', 'prayer': 0, 'state': 'onTime', 'title': null},
  ];

  test('AND conditions and ranges on date keys', () {
    final r = runQuery(rows, where: 'date >= ? AND date <= ?', args: ['2026-12-02', '2026-12-03']);
    expect(r.map((e) => e['id']).toList(), ['b', 'c']);
  });

  test('numbers compare as numbers, not text', () {
    final r = runQuery(rows, where: 'prayer > ?', args: [3]);
    expect(r.map((e) => e['id']).toList(), ['b']);
  });

  test('LIKE follows SQLite: % and _ wildcards, case-insensitive, never matches null', () {
    expect(runQuery(rows, where: 'title LIKE ?', args: ['%ADHKAR']).length, 2);
    expect(runQuery(rows, where: 'title LIKE ?', args: ['_vening%']).single['id'], 'b');
  });

  test('null only equals null', () {
    expect(runQuery(rows, where: 'title = ?', args: [null]).single['id'], 'c');
    expect(runQuery(rows, where: 'title > ?', args: [null]), isEmpty);
  });

  test('ordering and limit', () {
    final r = runQuery(rows, orderBy: 'date DESC', limit: 2);
    expect(r.map((e) => e['id']).toList(), ['c', 'b']);
  });

  test('returned rows are copies, so callers cannot mutate storage', () {
    final r = runQuery(rows, where: 'id = ?', args: ['a']);
    r.single['state'] = 'changed';
    expect(rows.first['state'], 'onTime');
  });

  test('unsupported shapes fail loudly instead of returning wrong data', () {
    expect(() => runQuery(rows, where: 'state IN (?)', args: ['a']), throwsA(isA<UnsupportedError>()));
    expect(() => runQuery(rows, where: 'date = ?', args: []), throwsArgumentError);
    expect(() => runQuery(rows, orderBy: 'date, id'), throwsA(isA<UnsupportedError>()));
  });
}
