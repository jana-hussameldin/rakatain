import 'dart:convert';
import 'dart:io';

/// Repository root, whether tests run from it or from `test/`.
final Directory repoRoot = () {
  var dir = Directory.current;
  while (!File('${dir.path}/pubspec.yaml').existsSync()) {
    dir = dir.parent;
  }
  return dir;
}();

Object? readJson(String relative) => jsonDecode(File('${repoRoot.path}/$relative').readAsStringSync());

String readText(String relative) => File('${repoRoot.path}/$relative').readAsStringSync();
