import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/app/router.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/offline/offline_screen.dart';

const double _columnWidth = 430;

class RakatainApp extends ConsumerWidget {
  const RakatainApp({required this.startLocation, super.key});

  final String startLocation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(displayPrefsProvider).valueOrNull ?? const DisplayPrefs();
    final router = ref.watch(routerProvider(startLocation));
    Future.microtask(() {
      if (ref.read(startLocationProvider) != startLocation)
        ref.read(startLocationProvider.notifier).state = startLocation;
      ref.read(keepAppOfflineProvider);
    });
    return MaterialApp.router(
      onGenerateTitle: (context) => context.l.appName,
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _TouchLikeScroll(),
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: prefs.themeMode,
      routerConfig: router,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        // On a laptop or tablet browser the app keeps a phone-width column
        // instead of stretching every card across the screen.
        final wide = media.size.width > _columnWidth + 40;
        final size = wide ? Size(_columnWidth, media.size.height) : media.size;
        UiScale.update(size);
        final system = media.textScaler.scale(1).clamp(1.0, 1.3);
        final app = MediaQuery(
          data: media.copyWith(
            size: size,
            textScaler: TextScaler.linear(system * prefs.fontScale),
            // The light mode rides on the system's reduce-motion signal, which
            // every animation in the app already listens to.
            disableAnimations: media.disableAnimations || prefs.lite,
          ),
          child: ColoredBox(
            color: context.tone.background,
            child: _WarmUp(child: child!),
          ),
        );
        if (!wide) return app;
        return ColoredBox(
          color: Theme.of(context).brightness == Brightness.dark ? AppColors.night : context.tone.sand,
          child: Center(
            child: Container(
              width: _columnWidth,
              decoration: const BoxDecoration(
                border: Border.symmetric(vertical: BorderSide(color: AppColors.phoneShadow)),
              ),
              child: ClipRect(child: app),
            ),
          ),
        );
      },
    );
  }
}

class DisplayPrefs {
  const DisplayPrefs({this.themeMode = ThemeMode.light, this.fontScale = 1, this.lite = false});
  final ThemeMode themeMode;
  final double fontScale;
  final bool lite;
}

final displayPrefsProvider = storeQuery<DisplayPrefs>((store, _) async {
  final theme = await store.setting('theme');
  final scale = double.tryParse(await store.setting('font_scale') ?? '');
  return DisplayPrefs(
    themeMode: switch (theme) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    },
    fontScale: scale ?? 1,
    lite: await store.setting('lite') == '1',
  );
});

/// The web build is shown as a phone, so a mouse or trackpad drag scrolls the
/// same way a finger does, on top of the wheel.
class _TouchLikeScroll extends MaterialScrollBehavior {
  const _TouchLikeScroll();

  @override
  Set<PointerDeviceKind> get dragDevices => {...super.dragDevices, PointerDeviceKind.mouse, PointerDeviceKind.trackpad};
}

/// Decodes the bundled pictures once, right after the first frame, so screens
/// that show them never wait on a blank tile.
class _WarmUp extends StatefulWidget {
  const _WarmUp({required this.child});

  final Widget child;

  @override
  State<_WarmUp> createState() => _WarmUpState();
}

class _WarmUpState extends State<_WarmUp> {
  static bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_done) return;
    _done = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Sky.warmUp(context).ignore();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
