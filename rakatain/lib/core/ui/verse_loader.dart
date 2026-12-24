import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/theme/app_colors.dart';
import 'package:rakatain/core/theme/tone.dart';
import 'package:rakatain/core/theme/ui_scale.dart';
import 'package:rakatain/core/ui/cards.dart';
import 'package:rakatain/core/ui/islamic_text.dart';

/// The shared pool of short verses and authenticated hadiths, shuffled once
/// at build time so verses and hadiths alternate.
final dailyLinesProvider = FutureProvider<List<Json>>((ref) async {
  final raw = await rootBundle.loadString('assets/content/daily.json');
  return (jsonDecode(raw) as List).cast<Json>();
});

/// Shown while a slow screen fetches from the network: one short verse or
/// authenticated hadith that stays for the whole wait. Each loader takes the
/// next line in the pool, so the same one does not come back for a long time.
class VerseLoader extends ConsumerStatefulWidget {
  const VerseLoader({this.height, super.key});

  final double? height;

  @override
  ConsumerState<VerseLoader> createState() => _VerseLoaderState();
}

class _VerseLoaderState extends ConsumerState<VerseLoader> {
  static int? _next;
  int? _pick;

  @override
  Widget build(BuildContext context) {
    final quran = ref.watch(contentProvider).quran;
    final lines = ref.watch(dailyLinesProvider).valueOrNull;
    final night = isNight(context);
    Widget text = const SizedBox.shrink();
    if (lines != null && lines.isNotEmpty) {
      _pick ??= () {
        final at = (_next ?? Random().nextInt(lines.length)) % lines.length;
        _next = at + 1;
        return at;
      }();
      final line = lines[_pick!];
      final q = (line['q'] as List?)?.cast<int?>();
      text = q == null
          ? HadithCard(line['h']! as String, size: 11, boxed: false)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                QuranText(
                  quran.ayah(q[0]!, q[1]!).split(' ').sublist(q[2]!, q.length > 3 ? q[3] : null).join(' '),
                  size: 13,
                ),
                RefLine(context.ayahLabel(q[0]!, q[1]!)),
              ],
            );
    }
    return SizedBox(
      height: widget.height ?? 140.u,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: AnimatedOpacity(
              opacity: lines == null ? 0 : 1,
              duration: const Duration(milliseconds: 500),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 8.u),
                child: text,
              ),
            ),
          ),
          SizedBox(height: 10.u),
          SizedBox(
            width: 60.u,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                minHeight: 3,
                color: night ? AppColors.nightInk : context.tone.pine,
                backgroundColor: night ? AppColors.nightLine : context.tone.line,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
