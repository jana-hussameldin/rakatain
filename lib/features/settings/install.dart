import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/ui.dart';

const _hiddenKey = 'install_hidden_until';
const _installedKey = 'app_installed';

/// Remembers that the app was added to the home screen, so the offer never
/// comes back, even when the site is later opened in a normal browser tab.
Future<void> _rememberInstalled(WidgetRef ref) => ref.read(storeProvider).setSetting(_installedKey, '1');

/// Offers the web app's own install where the browser allows it, and walks
/// iPhone users through Safari's share sheet, where it has to be done by hand.
Future<void> startInstall(BuildContext context, WidgetRef ref) async {
  final service = ref.read(installServiceProvider);
  switch (service.mode) {
    case InstallMode.prompt:
      final accepted = await service.install();
      if (!accepted) return;
      await _rememberInstalled(ref);
      if (context.mounted) showNote(context, context.l.installDone);
    case InstallMode.shareSheet:
      // Safari cannot tell whether the steps were followed; once shown, the
      // offer is not repeated.
      await _rememberInstalled(ref);
      if (context.mounted) await showAppSheet<void>(context, (context) => const _ShareSheetSteps());
    case InstallMode.installed:
      showNote(context, context.l.installAlready);
    case InstallMode.unavailable:
      showNote(context, context.l.installUnsupported);
  }
}

final _installHiddenProvider = storeQuery((s, _) async {
  if (await s.setting(_installedKey) == '1') return true;
  final until = DateTime.tryParse(await s.setting(_hiddenKey) ?? '');
  return until != null && s.now.isBefore(until);
});

/// Whether to offer installing anywhere in the app.
final installOfferedProvider = Provider<bool>((ref) {
  final mode = ref.watch(installModeProvider).valueOrNull ?? InstallMode.unavailable;
  if (mode == InstallMode.installed) return false;
  return !(ref.watch(_installHiddenProvider).valueOrNull ?? true) || mode == InstallMode.prompt;
});

Future<void> _rememberInstalledOnce(WidgetRef ref) async {
  if (await ref.read(storeProvider).setting(_installedKey) != '1') await _rememberInstalled(ref);
}

/// Home card shown in a browser that can install, until installed or put off.
class InstallCard extends ConsumerWidget {
  const InstallCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(installModeProvider).valueOrNull ?? InstallMode.unavailable;
    if (mode == InstallMode.installed) unawaited(_rememberInstalledOnce(ref));
    final hidden = ref.watch(_installHiddenProvider).valueOrNull ?? true;
    if (hidden || (mode != InstallMode.prompt && mode != InstallMode.shareSheet)) return const SizedBox.shrink();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FeatureArt(Ic.smartphone, size: 12),
              SizedBox(width: 8.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(context.l.installTitle, size: 11), Muted(context.l.installBody, size: 9.5)],
                ),
              ),
            ],
          ),
          SizedBox(height: 6.u),
          AppButton(context.l.installAction, onTap: () => startInstall(context, ref)),
          AppButton(
            context.l.installLater,
            tone: ButtonTone.text,
            onTap: () {
              final store = ref.read(storeProvider);
              store.setSetting(_hiddenKey, store.now.add(const Duration(days: 7)).toIso8601String());
            },
          ),
        ],
      ),
    );
  }
}

class _ShareSheetSteps extends StatelessWidget {
  const _ShareSheetSteps();

  @override
  Widget build(BuildContext context) {
    final steps = [
      (Ic.share2, context.l.installIosStep1),
      (Ic.plus, context.l.installIosStep2),
      (Ic.check, context.l.installIosStep3),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(context.l.installIosTitle, size: 14),
        SizedBox(height: 8.u),
        for (final (i, (icon, text)) in steps.indexed)
          Padding(
            padding: EdgeInsets.only(bottom: 7.u),
            child: Row(
              children: [
                Container(
                  width: 26.u,
                  height: 26.u,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: context.tone.sage, shape: BoxShape.circle),
                  child: Icon(icon, size: 13.u, color: context.tone.onSage),
                ),
                SizedBox(width: 8.u),
                Expanded(child: Body('${toArabicDigits(i + 1)}. $text', size: 11)),
              ],
            ),
          ),
        Muted(context.l.installIosNote, size: 9.5),
        SizedBox(height: 6.u),
        AppButton(context.l.installGotIt, onTap: () => Navigator.pop(context)),
      ],
    );
  }
}
