import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/battery_card.dart';
import 'package:rakatain/core/ui/ui.dart';

class City {
  const City(this.name, this.point);
  final String name;
  final GeoPoint point;
}

/// Pickable cities for anyone who declines location access.
List<City> cities(BuildContext context) => [
  City(context.l.cityCairo, const GeoPoint(30.0444, 31.2357)),
  City(context.l.cityAlex, const GeoPoint(31.2001, 29.9187)),
  City(context.l.cityGiza, const GeoPoint(30.0131, 31.2089)),
  City(context.l.cityMansoura, const GeoPoint(31.0409, 31.3785)),
  City(context.l.cityTanta, const GeoPoint(30.7865, 31.0004)),
  City(context.l.cityAsyut, const GeoPoint(27.1809, 31.1837)),
  City(context.l.cityLuxor, const GeoPoint(25.6872, 32.6396)),
  City(context.l.cityAswan, const GeoPoint(24.0889, 32.8998)),
  City(context.l.cityMakkah, const GeoPoint(21.4225, 39.8262)),
  City(context.l.cityMadinah, const GeoPoint(24.4672, 39.6112)),
  City(context.l.cityRiyadh, const GeoPoint(24.7136, 46.6753)),
  City(context.l.cityDubai, const GeoPoint(25.2048, 55.2708)),
  City(context.l.cityDoha, const GeoPoint(25.2854, 51.5310)),
  City(context.l.cityKuwait, const GeoPoint(29.3759, 47.9774)),
  City(context.l.cityAmman, const GeoPoint(31.9539, 35.9106)),
];

Future<void> savePlace(WidgetRef ref, GeoPoint point, String? city) async {
  // Stored on this device only. Coordinates are never synced.
  await ref
      .read(storeProvider)
      .setSetting('place', jsonEncode({'lat': point.latitude, 'lng': point.longitude, 'city': city}));
}

/// Returns whether a city was chosen.
Future<bool> pickCity(BuildContext context, WidgetRef ref) async {
  final list = cities(context);
  final chosen = await showAppSheet<City>(
    context,
    (context) => ListView(
      shrinkWrap: true,
      children: [
        for (final c in list)
          Padding(
            padding: EdgeInsets.only(bottom: 4.u),
            child: Reveal(
              child: OptionTile(c.name, trailing: const SizedBox.shrink(), onTap: () => Navigator.pop(context, c)),
            ),
          ),
      ],
    ),
  );
  if (chosen == null) return false;
  await savePlace(ref, chosen.point, chosen.name);
  return true;
}

/// Screen 9.
class PermissionsScreen extends ConsumerStatefulWidget {
  const PermissionsScreen({super.key});

  @override
  ConsumerState<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends ConsumerState<PermissionsScreen> {
  bool _location = false;
  bool _locating = false;
  bool _notifications = false;
  bool _asking = false;
  int _level = 3;

  Future<void> _askLocation() async {
    setState(() => _locating = true);
    // Done stays tappable (soft, not greyed out) so the place can be refreshed.
    final point = await ref.read(locationServiceProvider).current();
    if (!mounted) return;
    setState(() => _locating = false);
    if (point != null) {
      await savePlace(ref, point, null);
      if (mounted) setState(() => _location = true);
      return;
    }
    showNote(context, context.l.permLocationDenied);
    await _chooseCity();
  }

  Future<void> _chooseCity() async {
    final chosen = await pickCity(context, ref);
    if (chosen && mounted) setState(() => _location = true);
  }

  Future<void> _askNotifications() async {
    setState(() => _asking = true);
    final result = await ref.read(notificationServiceProvider).requestPermission();
    if (!mounted) return;
    setState(() {
      _asking = false;
      _notifications = result == PermissionResult.granted;
    });
    await ref.read(storeProvider).setSetting('native_notices', _notifications ? '1' : null);
    if (!mounted) return;
    if (!_notifications) showNote(context, context.l.permNotificationsDenied);
  }

  Future<void> _finish() async {
    final store = ref.read(storeProvider);
    await store.setSetting('followup_level', '$_level');
    await store.setFlag('onboarded', true);
    if (!mounted) return;
    final l = context.l;
    await ref.read(remindersProvider).replanAll(ref.read(scheduleProvider), l);
    final profiles = await store.profiles();
    if (mounted) context.go(profiles.any((p) => p.isChild) ? '/who' : '/home');
  }

  @override
  Widget build(BuildContext context) {
    return AppScreen(
      rafiq: false,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(context.l.keepGoing, onTap: _finish),
          AppButton(context.l.later, tone: ButtonTone.text, onTap: _finish),
        ],
      ),
      children: [
        Heading(context.l.permTitle, size: 15),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Ic.mapPin, size: 13.u, color: context.tone.pine),
                  SizedBox(width: 5.u),
                  Expanded(child: Heading(context.l.permLocation)),
                ],
              ),
              Muted(context.l.permLocationBody),
              SizedBox(height: 5.u),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      _location ? context.l.permDone : context.l.permAllow,
                      icon: _location ? Ic.check : null,
                      busy: _locating,
                      tone: _location ? ButtonTone.soft : ButtonTone.primary,
                      onTap: _askLocation,
                    ),
                  ),
                  SizedBox(width: 5.u),
                  Expanded(
                    child: AppButton(
                      context.l.permPickCity,
                      tone: ButtonTone.outline,
                      onTap: _locating ? null : _chooseCity,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Ic.bell, size: 13.u, color: context.tone.pine),
                  SizedBox(width: 5.u),
                  Expanded(child: Heading(context.l.permNotifications)),
                ],
              ),
              Muted(context.l.permNotificationsBody),
              SizedBox(height: 5.u),
              if (ref.watch(isWebProvider))
                InfoCard(child: Muted(context.l.permNotificationsWeb))
              else
                AppButton(
                  _notifications ? context.l.permDone : context.l.permAllow,
                  icon: _notifications ? Ic.check : null,
                  busy: _asking,
                  tone: _notifications ? ButtonTone.soft : ButtonTone.primary,
                  onTap: _askNotifications,
                ),
            ],
          ),
        ),
        // Shown only once notifications are on: this is the moment a late
        // adhan becomes her problem, and the fix is on her phone, not here.
        if (_notifications) const BatteryCard(),
        SectionLabel(context.l.permFollowup),
        for (final (level, label, sub) in [
          (1, context.l.levelCalm, context.l.levelCalmSub),
          (3, context.l.levelMid, context.l.levelMidSub),
          (5, context.l.levelNear, context.l.levelNearSub),
        ])
          OptionTile(label, sub: sub, selected: _level == level, onTap: () => setState(() => _level = level)),
      ],
    );
  }
}
