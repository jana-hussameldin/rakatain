import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/arabic.dart';

/// One passage of the app's own reviewed content: a step of a fiqh lesson, a
/// paragraph of the seerah, a tajweed rule, a quiz answer. It is shown as it
/// was written, with the screen it lives on and its source.
class KnowledgeEntry {
  const KnowledgeEntry({required this.title, required this.text, required this.route, this.section, this.source});

  /// The lesson, event, companion or question the passage belongs to.
  final String title;

  /// The heading inside it, when there is one.
  final String? section;
  final String text;
  final String route;
  final String? source;
}

/// Every lesson in the app as passages a question can be matched against.
/// Nothing is generated: an answer is a passage that was reviewed with the
/// content, or nothing at all.
class AppKnowledge {
  AppKnowledge(
    this.entries, {
    Iterable<String> ignore = const [],
    Map<String, String> alias = const {},
    Iterable<String> how = const [],
    Iterable<String> howHeads = const [],
  }) : _ignore = {for (final w in ignore) _term(normalizeArabic(w))},
       _how = {for (final w in how) normalizeArabic(w)},
       _howHeads = [for (final w in howHeads) normalizeArabic(w)],
       _alias = {for (final MapEntry(:key, :value) in alias.entries) normalizeArabic(key): normalizeArabic(value)} {
    for (final e in entries) {
      _heads.add(_terms(e.title));
      _sections.add(e.section == null ? const {} : _terms(e.section!));
      _bodies.add(_terms(e.text));
    }
  }

  factory AppKnowledge.fromContent({
    required List<Json> fiqh,
    required List<Json> seerah,
    required List<Json> tajweed,
    required List<Json> quiz,
    required List<Json> understand,
    required List<Json> sahaba,
    Iterable<String> ignore = const [],
    Map<String, String> alias = const {},
    Iterable<String> how = const [],
    Iterable<String> howHeads = const [],
    Iterable<String> quizSkip = const [],
  }) {
    final entries = <KnowledgeEntry>[];

    for (final (i, lesson) in fiqh.indexed) {
      final route = '/fiqh/$i';
      final title = '${lesson['lesson'] ?? lesson['title']}';
      if (lesson['list'] case final List list when list.isNotEmpty) {
        entries.add(
          KnowledgeEntry(
            title: title,
            section: lesson['listTitle'] as String?,
            text: list.cast<String>().join('، '),
            route: route,
          ),
        );
      }
      for (final part in (lesson['parts'] as List? ?? const []).cast<Json>()) {
        entries.add(
          KnowledgeEntry(
            title: title,
            section: part['h'] as String?,
            text: (part['items'] as List).cast<String>().join('\n'),
            route: route,
          ),
        );
      }
      if (lesson['note'] case final String note) {
        entries.add(KnowledgeEntry(title: title, text: note, route: route));
      }
    }

    for (final (i, event) in seerah.indexed) {
      final title = '${event['title']}';
      final route = '/seerah/$i';
      final sources = (event['srcs'] as List? ?? const []).cast<String>();
      entries.add(
        KnowledgeEntry(title: title, section: event['sub'] as String?, text: '${event['text']}', route: route),
      );
      for (final detail in (event['details'] as List? ?? const []).cast<String>()) {
        entries.add(
          KnowledgeEntry(
            title: title,
            section: event['sub'] as String?,
            text: detail,
            route: route,
            source: sources.isEmpty ? null : sources.join('، '),
          ),
        );
      }
    }

    for (final (i, lesson) in tajweed.indexed) {
      final title = '${lesson['title']}';
      final route = '/tajweed/$i';
      entries.add(KnowledgeEntry(title: title, text: '${lesson['rule']}', route: route));
      for (final point in (lesson['points'] as List? ?? const []).cast<String>()) {
        entries.add(KnowledgeEntry(title: title, text: point, route: route));
      }
    }

    for (final section in understand) {
      final title = '${section['title']}';
      for (final item in (section['items'] as List).cast<Json>()) {
        final why = item['why'] as String?;
        entries.add(
          KnowledgeEntry(
            title: title,
            section: item['t'] as String?,
            text: [item['meaning'], why].whereType<String>().join('\n'),
            route: '/prayer/understand',
            source: item['src'] as String?,
          ),
        );
      }
    }

    for (final person in sahaba) {
      final title = '${person['name']}';
      final route = '/sahaba/${person['key']}';
      entries.add(KnowledgeEntry(title: title, text: '${person['line']}', route: route));
      for (final station in (person['stations'] as List? ?? const []).cast<Json>()) {
        entries.add(
          KnowledgeEntry(
            title: title,
            section: station['t'] as String?,
            text: '${station['text']}',
            route: route,
            source: station['src'] as String?,
          ),
        );
      }
    }

    final choosing = {for (final w in quizSkip) normalizeArabic(w)};
    for (final q in quiz) {
      // "Which of these ..." is answered by its options, not by the right one alone.
      if (normalizeArabic('${q['q']}').split(' ').any(choosing.contains)) continue;
      final options = (q['options'] as List).cast<String>();
      final right = options[q['answer'] as int];
      final explain = q['explain'] as String?;
      entries.add(
        KnowledgeEntry(
          title: '${q['topic'] ?? ''}',
          section: '${q['q']}',
          text: explain == null || explain.isEmpty ? right : '$right\n$explain',
          route: '/test/quiz?topic=${Uri.encodeQueryComponent('${q['topic'] ?? ''}')}',
        ),
      );
    }

    return AppKnowledge(entries, ignore: ignore, alias: alias, how: how, howHeads: howHeads);
  }

  final List<KnowledgeEntry> entries;
  final Set<String> _ignore;

  /// Spoken verb forms mapped to the noun the lessons use: اتوضا is وضوء.
  final Map<String, String> _alias;

  /// Words that ask how something is done, and the headings of the passages
  /// that walk through it, which then come before the rest of the lesson.
  final Set<String> _how;
  final List<String> _howHeads;
  final _heads = <Set<String>>[];
  final _sections = <Set<String>>[];
  final _bodies = <Set<String>>[];

  /// The passage that answers [question], or null when none is a sure match.
  /// A passage must share most of the question's words, and at least one of
  /// them must be in its title or heading: a word that only appears somewhere
  /// in a long text is not an answer.
  KnowledgeEntry? best(String question) {
    final asked = {
      for (final raw in normalizeArabic(question).split(' '))
        if (_term(_alias[raw] ?? _alias[_term(raw)] ?? raw) case final t when t.length >= 2 && !_ignore.contains(t)) t,
    };
    if (asked.isEmpty) return null;
    final folded = normalizeArabic(question);
    final asksHow = folded.split(' ').any(_how.contains);

    KnowledgeEntry? found;
    var top = 0;
    for (var i = 0; i < entries.length; i++) {
      var matched = 0;
      var named = 0;
      var score = 0;
      for (final word in asked) {
        if (_has(_heads[i], word)) {
          matched++;
          named++;
          score += 3;
        } else if (_has(_sections[i], word)) {
          matched++;
          named++;
          score += 2;
        } else if (_has(_bodies[i], word)) {
          matched++;
          score += 1;
        }
      }
      if (named == 0) continue;
      final enough = asked.length == 1 ? matched == 1 : matched >= 2 && matched * 5 >= asked.length * 3;
      if (!enough) continue;
      final section = entries[i].section;
      if (asksHow && section != null && _howHeads.any(normalizeArabic(section).contains)) score += 2;
      if (score > top) {
        top = score;
        found = entries[i];
      }
    }
    return found;
  }

  static bool _has(Set<String> words, String word) {
    if (words.contains(word)) return true;
    if (word.length < 3) return false;
    return words.any((w) => _inflected(w, word) || _inflected(word, w));
  }

  /// Whether [long] is [short] with a plural or pronoun ending: صلوات is not
  /// matched this way, but غزوات and غزوه are. A longer word that merely
  /// starts the same (موسيقى and موسى) is a different word.
  static bool _inflected(String long, String short) {
    if (!long.startsWith(short)) return false;
    final rest = long.substring(short.length);
    if (rest.isEmpty) return true;
    return _endings.contains(rest) || (short.endsWith('\u0647') && _endings.contains(long.substring(short.length - 1)));
  }

  static const _endings = {
    '\u0647',
    '\u0627\u062A',
    '\u064A\u0646',
    '\u0648\u0646',
    '\u0647\u0627',
    '\u0647\u0645',
    '\u064A',
  };

  Set<String> _terms(String text) => {
    for (final raw in normalizeArabic(text).split(' '))
      if (_term(raw) case final t when t.length >= 3 && !_ignore.contains(t)) t,
  };

  /// A word without its leading conjunction or preposition and its article:
  /// "والوضوء" and "وضوء" are the same word here.
  static String _term(String word) {
    final bare = word.replaceFirst(RegExp('^[\u0648\u0641\u0628\u0644\u0643]?\u0627\u0644'), '');
    return bare.length >= 3 ? bare : word;
  }
}
