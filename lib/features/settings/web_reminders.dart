import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/platform/reminders.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/ui.dart';

const _onKey = 'web_push';
const _offerHiddenKey = 'push_offer_hidden';
const _autoAskedKey = 'push_auto_asked';

/// Web push needs the browser's support and a build that carries the
/// delivery service's app id; the bridge reports both.
final webRemindersAvailableProvider = Provider<bool>(
  (ref) => ref.watch(isWebProvider) && ref.watch(pushServiceProvider).supported,
);

final webRemindersOnProvider = storeQuery((s, _) async => await s.setting(_onKey) == '1');
final _offerHiddenProvider = storeQuery((s, _) async => await s.setting(_offerHiddenKey) == '1');

/// Turns the reminders on by itself the first time the app opens where they
/// can work. The browser still asks the reader once; on iPhone that question
/// waits for their first touch, since iOS shows it only inside a gesture.
Future<void> autoEnableWebReminders(BuildContext context, WidgetRef ref) async {
  if (!ref.read(webRemindersAvailableProvider)) return;
  final store = ref.read(storeProvider);
  if (await store.setting(_autoAskedKey) == '1' || await store.setting(_onKey) == '1') return;
  await store.setSetting(_autoAskedKey, '1');
  if (context.mounted) await setWebReminders(context, ref, on: true, quiet: true);
}

Future<void> setWebReminders(BuildContext context, WidgetRef ref, {required bool on, bool quiet = false}) async {
  final l = context.l;
  final push = ref.read(pushServiceProvider);
  final store = ref.read(storeProvider);
  try {
    if (on) {
      if (await push.subscribe('') == null) {
        if (context.mounted && !quiet) showNote(context, l.pushRefused);
        return;
      }
      await store.setSetting(_onKey, '1');
      final user = ref.read(accountServiceProvider).userId;
      if (user != null) unawaited(push.identify(user));
      unawaited(registerBackupPush(push, ref.read(accountServiceProvider), store));
      // Hands the reminder plan to the newly subscribed browser.
      unawaited(ref.read(remindersProvider).replanAll(ref.read(scheduleProvider), l));
      if (context.mounted && !quiet) showNote(context, l.pushOn);
    } else {
      await push.unsubscribe();
      await store.setSetting(_onKey, null);
    }
  } on Object {
    if (context.mounted && !quiet) showNote(context, l.networkError);
  }
}

const _vapidPublicKey = String.fromEnvironment('VAPID_PUBLIC_KEY');

/// Keeps a second subscription with our own server, which sends in OneSignal's
/// place whenever OneSignal fails. Quietly does nothing without a key.
/// The backup server only sends the kinds of reminder the reader turned on.
Future<List<String>> backupKinds(AppStore store) async => [
  if (await store.flag('dhikr_2h', fallback: NoticePrefs.defaults['dhikr_2h']!)) 'dhikr',
  if (await store.flag('companion', fallback: NoticePrefs.defaults['companion']!)) ...[
    'qiyam',
    'morning',
    'surah',
    'evening',
    'hadith',
    'mulk',
    'sleep',
  ],
];

Future<void> registerBackupPush(PushService push, AccountService account, AppStore store) async {
  if (_vapidPublicKey.isEmpty || !push.supported) return;
  try {
    final subscription = await push.backup(_vapidPublicKey);
    if (subscription == null) return;
    await account.callFunction('push-subscribe', {
      'subscription': jsonDecode(subscription),
      'timeZone': push.timeZone,
      'kinds': await backupKinds(store),
    }, public: true);
  } on Object {
    // The OneSignal subscription still works; the backup is tried next launch.
  }
}

/// A one-time offer on the home screen to turn the reminders on.
class WebRemindersCard extends ConsumerStatefulWidget {
  const WebRemindersCard({super.key});

  @override
  ConsumerState<WebRemindersCard> createState() => _WebRemindersCardState();
}

class _WebRemindersCardState extends ConsumerState<WebRemindersCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(autoEnableWebReminders(context, ref));
    });
  }

  @override
  Widget build(BuildContext context) {
    final show =
        ref.watch(webRemindersAvailableProvider) &&
        !(ref.watch(webRemindersOnProvider).valueOrNull ?? true) &&
        !(ref.watch(_offerHiddenProvider).valueOrNull ?? true);
    if (!show) return const SizedBox.shrink();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FeatureArt(Ic.bellRing, size: 12),
              SizedBox(width: 8.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(context.l.pushTitle, size: 11), Muted(context.l.pushBody, size: 9.5)],
                ),
              ),
            ],
          ),
          SizedBox(height: 6.u),
          AppButton(context.l.pushAction, onTap: () => setWebReminders(context, ref, on: true)),
          AppButton(
            context.l.installLater,
            tone: ButtonTone.text,
            onTap: () => unawaited(ref.read(storeProvider).setSetting(_offerHiddenKey, '1')),
          ),
        ],
      ),
    );
  }
}
