const _femaleSuffix = '\u064A';
const _vocative = '\u064A\u0627 ';

/// Fills `{f}` with the feminine ending and `{n}` with the name, dropping the
/// vocative cleanly when no name was given.
String fillAddress(String template, {String? name, bool female = false}) {
  var text = template.replaceAll('{f}', female ? _femaleSuffix : '');
  text = name == null
      ? text
            .replaceAll('$_vocative{n}\u060C ', '')
            .replaceAll('\u060C $_vocative{n}', '')
            .replaceAll('$_vocative{n}', '')
      : text.replaceAll('{n}', name);
  return text.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
}
