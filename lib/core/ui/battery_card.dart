import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/core/platform/battery_guidance.dart';
import 'package:rakatain/core/ui/ui.dart';

/// Whether this phone's battery saver is likely to hold reminders back. Null
/// when the phone does not need it, or when the question cannot be asked here
/// at all, as in the browser build.
final batteryGuidanceProvider = FutureProvider<BatteryGuidance?>((ref) => readBatteryGuidance());

/// The card that says so, with a button to the maker's own battery screen.
/// Draws nothing when there is nothing to say.
class BatteryCard extends ConsumerWidget {
  const BatteryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guidance = ref.watch(batteryGuidanceProvider).valueOrNull;
    if (guidance == null) return const SizedBox.shrink();
    return InfoCard(
      color: context.tone.amberLight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Body(guidance.title, size: 10.4),
          SizedBox(height: 2.u),
          Muted(guidance.body, size: 9.6),
          SizedBox(height: 5.u),
          AppButton(
            context.l.batteryOpen,
            tone: ButtonTone.outline,
            onTap: () async {
              final opened = await openBatterySettings();
              // Some phones hide the screen behind a permission prompt; the
              // body above already names the path by hand.
              if (!opened && context.mounted) showNote(context, guidance.body);
            },
          ),
        ],
      ),
    );
  }
}
