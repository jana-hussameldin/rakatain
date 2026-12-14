import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';

/// Why, with every reason next to its evidence.
class QiyamWhyScreen extends StatelessWidget {
  const QiyamWhyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AppScreen(
      title: context.l.qiyamWhy,
      footer: AppButton(context.l.startTwoRakaat, onTap: () => context.push('/qiyam/plan')),
      children: [
        Heading(context.l.qiyamR1),
        const HadithCard('qiyam', size: 11.5),
        Heading(context.l.qiyamR2),
        const HadithCard('nuzul', size: 11.5),
        Heading(context.l.qiyamR3),
        const AyahCard(surah: 25, ayah: 64, size: 12.5),
      ],
    );
  }
}

class QiyamPlanScreen extends ConsumerStatefulWidget {
  const QiyamPlanScreen({super.key});

  @override
  ConsumerState<QiyamPlanScreen> createState() => _QiyamPlanScreenState();
}

class _QiyamPlanScreenState extends ConsumerState<QiyamPlanScreen> {
  String _plan = 'weekly';

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final third = ref.watch(scheduleProvider).lastThirdStart(now);
    return AppScreen(
      title: context.l.qiyamPlanTitle,
      footer: AppButton(
        context.l.setAlarm,
        onTap: () async {
          final store = ref.read(storeProvider);
          final l = context.l;
          await store.setSetting('qiyam_plan', _plan);
          await ref.read(remindersProvider).planQiyam(ref.read(scheduleProvider), l);
          if (context.mounted) {
            showNote(context, context.l.alarmSet);
            context.pop();
          }
        },
      ),
      children: [
        Muted(context.l.startSmallStay, size: 10),
        OptionTile(
          context.l.qiyamWeekly,
          selected: _plan == 'weekly',
          onTap: () => setState(() => _plan = 'weekly'),
        ),
        OptionTile(
          context.l.qiyamThuFri,
          selected: _plan == 'thu_fri',
          onTap: () => setState(() => _plan = 'thu_fri'),
        ),
        OptionTile(
          context.l.qiyamNightly,
          selected: _plan == 'nightly',
          onTap: () => setState(() => _plan = 'nightly'),
        ),
        const HadithCard('adwam', size: 11.5),
        AppCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Muted(context.l.lastThirdToday), Muted(context.l.computedFromYou)],
                ),
              ),
              SizedBox(width: 6.u),
              Flexible(child: Heading('${clock(third)} ${clockPeriod(context, third)}', size: 13)),
            ],
          ),
        ),
      ],
    );
  }
}

class QiyamRingScreen extends ConsumerWidget {
  const QiyamRingScreen({this.alarmId, super.key});

  final int? alarmId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(activeProfileProvider).valueOrNull?.name;
    final now = DateTime.now();
    Future<void> stop() async {
      if (alarmId != null) await ref.read(alarmServiceProvider).stop(alarmId!);
    }

    return AppScreen(
      night: true,
      showBar: false,
      rafiq: false,
      scroll: false,
      children: [
        const Spacer(),
        Text(
          clock(now),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 42.u, fontWeight: FontWeight.w700, color: AppColors.nightInk),
        ),
        Muted(context.l.lastThirdCity, size: 10, center: true),
        SizedBox(height: 12.u),
        Text(
          name == null ? context.l.qiyamCall : context.l.qiyamCallNamed(name),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 15.u, fontWeight: FontWeight.w600, color: AppColors.nightInk),
        ),
        SizedBox(height: 10.u),
        Muted(context.l.whyThisTime, center: true),
        const HadithCard('nuzul', size: 11.5),
        const Spacer(),
        AppButton(
          context.l.iRose,
          onTap: () async {
            await stop();
            await ref.read(storeProvider).logEvent('qiyam');
            if (context.mounted) context.go('/mushaf');
          },
        ),
        AppButton(
          context.l.notTonight,
          tone: ButtonTone.text,
          onTap: () async {
            await stop();
            if (context.mounted) context.go('/home');
          },
        ),
        SizedBox(height: 8.u),
      ],
    );
  }
}
