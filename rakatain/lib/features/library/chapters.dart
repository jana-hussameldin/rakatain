import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// One part of a longer story, with the verses it retells when there are any.
class StoryChapter {
  StoryChapter.fromJson(Map<String, dynamic> j)
    : title = j['t'] as String,
      body = j['b'] as String,
      verses = (j['q'] as List?)?.cast<int>();

  final String title;
  final String body;
  final List<int>? verses;
}

/// Chapters for prophet stories ("stories") and companions ("people").
final chaptersProvider = FutureProvider<Map<String, Map<String, List<StoryChapter>>>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/chapters.json');
  final json = jsonDecode(raw) as Map<String, dynamic>;
  return {
    for (final MapEntry(key: kind, value: entries) in json.entries)
      kind: {
        for (final MapEntry(:key, :value) in (entries as Map<String, dynamic>).entries)
          key: [for (final c in (value as List).cast<Map<String, dynamic>>()) StoryChapter.fromJson(c)],
      },
  };
});

const _readKey = 'read_stories';

/// Stories and lives the reader has marked as read, as "kind:key".
final readStoriesProvider = storeQuery((s, _) async {
  final raw = await s.setting(_readKey);
  return raw == null ? <String>{} : (jsonDecode(raw) as List).cast<String>().toSet();
});

Future<void> toggleRead(WidgetRef ref, String id) async {
  final current = {...ref.read(readStoriesProvider).valueOrNull ?? const <String>{}};
  if (!current.remove(id)) current.add(id);
  await ref.read(storeProvider).setSetting(_readKey, jsonEncode(current.toList()));
}

/// The chapters in order, each with its verses and a button to hear them.
class ChapterList extends ConsumerWidget {
  const ChapterList(this.chapters, {super.key});

  final List<StoryChapter> chapters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, c) in chapters.indexed)
          Padding(
            padding: EdgeInsets.only(bottom: 6.u),
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 20.u,
                        height: 20.u,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: context.tone.sage, shape: BoxShape.circle),
                        child: Text(
                          toArabicDigits(i + 1),
                          style: TextStyle(fontSize: 9.5.u, fontWeight: FontWeight.w700, color: context.tone.onSage),
                        ),
                      ),
                      SizedBox(width: 6.u),
                      Expanded(child: Heading(c.title, size: 11.5)),
                      if (c.verses case final v?)
                        IconButton(
                          tooltip: context.l.listen,
                          icon: Icon(Ic.volume2, size: 14.u, color: context.tone.pine),
                          onPressed: () async {
                            await ref.read(quranAudioProvider).playRange(context, v[0], v[1], v[2]);
                            if (context.mounted) await context.push('/player');
                          },
                        ),
                    ],
                  ),
                  SizedBox(height: 4.u),
                  Body(c.body, size: 10.4),
                  if (c.verses case final v?) ...[
                    SizedBox(height: 5.u),
                    AyahCard(
                      surah: v[0],
                      ayah: v[1],
                      to: v[1] == v[2] ? null : v[2],
                      size: 12,
                      boxed: false,
                      mark: true,
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A small switch at the end of a story: read, or not yet.
class ReadToggle extends ConsumerWidget {
  const ReadToggle(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(readStoriesProvider).valueOrNull?.contains(id) ?? false;
    return AppButton(
      read ? context.l.storyRead : context.l.storyMarkRead,
      icon: read ? Ic.check : null,
      tone: read ? ButtonTone.soft : ButtonTone.outline,
      onTap: () => toggleRead(ref, id),
    );
  }
}

/// The tick shown beside a story in a list once it is read.
class ReadTick extends ConsumerWidget {
  const ReadTick(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(readStoriesProvider).valueOrNull?.contains(id) ?? false;
    return read ? Icon(Ic.check, size: 13.u, color: context.tone.pine) : const SizedBox.shrink();
  }
}
