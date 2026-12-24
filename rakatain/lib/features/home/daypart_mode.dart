import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// What the home screen offers for each part of the day. Night has its own
/// sleep mode; the rest open [DaypartModeScreen].
class DaypartMode {
  const DaypartMode(this.part);

  final String part;

  static DaypartMode? of(Daypart part) => switch (part) {
    Daypart.dawn => const DaypartMode('dawn'),
    Daypart.morning => const DaypartMode('morning'),
    Daypart.noon => const DaypartMode('noon'),
    Daypart.afternoon || Daypart.evening => const DaypartMode('evening'),
    Daypart.night => null,
  };

  static DaypartMode? named(String part) => switch (part) {
    'dawn' => of(Daypart.dawn),
    'morning' => of(Daypart.morning),
    'noon' => of(Daypart.noon),
    'evening' => of(Daypart.evening),
    _ => null,
  };

  String get image => switch (part) {
    'dawn' => Sky.dawn,
    'morning' => Sky.morning,
    'noon' => Sky.noon,
    _ => Sky.evening,
  };

  String title(BuildContext context) => switch (part) {
    'dawn' => context.l.modeDawnTitle,
    'morning' => context.l.modeMorningTitle,
    'noon' => context.l.modeNoonTitle,
    _ => context.l.modeEveningTitle,
  };

  String sub(BuildContext context) => switch (part) {
    'dawn' => context.l.modeDawnSub,
    'morning' => context.l.modeMorningSub,
    'noon' => context.l.modeNoonSub,
    _ => context.l.modeEveningSub,
  };
}

class DaypartModeScreen extends ConsumerWidget {
  const DaypartModeScreen({required this.part, super.key});

  final String part;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = DaypartMode.named(part) ?? DaypartMode.of(Daypart.morning)!;
    final (body, hadith, actions) = switch (mode.part) {
      'dawn' => (
        context.l.modeDawnBody,
        'fajr',
        [
          (Ic.sunrise, context.l.modeActFajrSunnah, () => context.push('/nawafil/fajr')),
          (Ic.sparkles, context.l.adhkarMorning, () => context.push('/adhkar/morning')),
          (Ic.bookOpen, context.l.modeActWird, () => openWird(context, ref)),
        ],
      ),
      'morning' => (
        context.l.modeMorningBody,
        'bukur',
        [
          (Ic.sparkles, context.l.adhkarMorning, () => context.push('/adhkar/morning')),
          (Ic.sun, context.l.modeActDuha, () => context.push('/nawafil/duha')),
          (Ic.bookOpen, context.l.modeActWird, () => openWird(context, ref)),
        ],
      ),
      'noon' => (
        context.l.modeNoonBody,
        'kalimatan',
        [
          (Ic.mapPinned, context.l.modeActPrayers, () => context.go('/worship')),
          (Ic.circleDot, context.l.modeActTasbih, () => context.push('/tasbih')),
          (Ic.bookOpen, context.l.modeActPage, () => context.push('/mushaf')),
        ],
      ),
      _ => (
        context.l.modeEveningBody,
        'baqaraEnd',
        [
          (Ic.sparkles, context.l.adhkarEvening, () => context.push('/adhkar/evening')),
          (
            Ic.headphones,
            context.l.modeActBaqaraEnd,
            () async {
              await ref.read(quranAudioProvider).playRange(context, 2, 285, 286);
              if (context.mounted) context.push('/player');
            },
          ),
          (Ic.bookOpen, context.l.modeActMulk, () => context.push('/mushaf?surah=67&visit=1')),
        ],
      ),
    };
    return AppScreen(
      title: mode.title(context),
      gap: 9,
      children: [
        _Hero(mode: mode, body: body),
        HadithCard(hadith, size: 11.5),
        for (final (icon, label, onTap) in actions)
          AppCard(
            onTap: onTap,
            child: Row(
              children: [
                FeatureArt(icon, size: 12),
                SizedBox(width: 8.u),
                Expanded(child: Heading(label, size: 11)),
                Icon(Ic.chevronLeft, size: 13.u, color: isNight(context) ? AppColors.nightMuted : context.tone.muted),
              ],
            ),
          ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.mode, required this.body});

  final DaypartMode mode;
  final String body;

  @override
  Widget build(BuildContext context) {
    return SkyBackdrop(
      image: mode.image,
      radius: 18,
      drift: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14.u, 70.u, 14.u, 14.u),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(mode.sub(context), style: onSky(16, weight: FontWeight.w700)),
            SizedBox(height: 4.u),
            Text(body, style: onSky(10.2, alpha: 0.92)),
          ],
        ),
      ),
    );
  }
}
