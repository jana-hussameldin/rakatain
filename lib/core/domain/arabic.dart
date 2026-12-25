const _zeroArabic = 0x0660;
final _marks = RegExp('[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640\u08F0-\u08F2]');

/// Arabic-Indic digits (٢٥٥) as Western ones (255), the rest unchanged.
String westernDigits(String text) => String.fromCharCodes(
  text.codeUnits.map((c) => c >= _zeroArabic && c <= _zeroArabic + 9 ? c - _zeroArabic + 0x30 : c),
);

String toArabicDigits(Object value) {
  final buffer = StringBuffer();
  for (final unit in value.toString().codeUnits) {
    buffer.writeCharCode(unit >= 48 && unit <= 57 ? _zeroArabic + unit - 48 : unit);
  }
  return buffer.toString();
}

/// Folds diacritics, hamza forms and the Uthmani letter variants so that plain
/// typed or spoken words can be matched against the mushaf text.
String normalizeArabic(String input) {
  return input
      .replaceAll(_marks, '')
      .replaceAll(RegExp('[\u0622\u0623\u0625\u0671\u0672\u0673]'), '\u0627')
      .replaceAll('\u0649', '\u064A')
      .replaceAll('\u06CC', '\u064A')
      .replaceAll('\u0629', '\u0647')
      .replaceAll('\u0624', '\u0648')
      .replaceAll('\u0626', '\u064A')
      .replaceAll('\u0621', '')
      .replaceAll(RegExp(r'[^\u0621-\u064A0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Uthmani spelling drops some alifs, so comparison also folds them away.
String skeleton(String input) => normalizeArabic(input).replaceAll('\u0627', '');

/// A count with its noun in the form Arabic gives it: [one] and [two] stand
/// alone ("ركعة واحدة", "ركعتان"), 3 to 10 take the plural ("٤ ركعات") and
/// from 11 the singular ("١١ ركعة").
String counted(int n, {required String one, required String two, required String few, required String many}) {
  if (n == 1) return one;
  if (n == 2) return two;
  final mod = n % 100;
  return '${toArabicDigits(n)} ${mod >= 3 && mod <= 10 ? few : many}';
}
