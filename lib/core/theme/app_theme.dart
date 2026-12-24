import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:rakatain/core/theme/app_colors.dart';
import 'package:rakatain/core/theme/ui_scale.dart';
import 'package:rakatain/core/ui/motion.dart';

abstract final class AppFonts {
  static const sans = 'IBMPlexSansArabic';
  static const quran = 'AmiriQuran';
  static const naskh = 'Amiri';
  static const kid = 'BalooBhaijaan2';
}

abstract final class AppTheme {
  static ThemeData light({double fontScale = 1}) => _build(
    brightness: Brightness.light,
    background: AppColors.background,
    surface: AppColors.card,
    ink: AppColors.ink,
    outline: AppColors.line,
    fontScale: fontScale,
  );

  static ThemeData dark({double fontScale = 1}) => _build(
    brightness: Brightness.dark,
    background: AppColors.night,
    surface: AppColors.nightSurface,
    ink: AppColors.nightInk,
    outline: AppColors.nightLine,
    fontScale: fontScale,
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color background,
    required Color surface,
    required Color ink,
    required Color outline,
    required double fontScale,
  }) {
    final colors = ColorScheme.fromSeed(
      seedColor: AppColors.pine,
      brightness: brightness,
    ).copyWith(primary: AppColors.pine, secondary: AppColors.amber, surface: surface, onSurface: ink, outline: outline);
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colors,
      scaffoldBackgroundColor: background,
      fontFamily: AppFonts.sans,
      splashFactory: InkSparkle.constantTurbulenceSeedSplashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _CalmPageTransitions(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: _CalmPageTransitions(),
          TargetPlatform.windows: _CalmPageTransitions(),
          TargetPlatform.macOS: _CalmPageTransitions(),
          TargetPlatform.fuchsia: _CalmPageTransitions(),
        },
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        isDense: true,
        hintStyle: TextStyle(color: AppColors.muted, fontSize: 10.5.u),
        contentPadding: EdgeInsets.symmetric(horizontal: 9.u, vertical: 7.u),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9.u),
          borderSide: const BorderSide(color: AppColors.inputLine),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9.u),
          borderSide: const BorderSide(color: AppColors.inputLine),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9.u),
          borderSide: const BorderSide(color: AppColors.pineLight, width: 1.4),
        ),
      ),
    );
  }
}

class _CalmPageTransitions extends PageTransitionsBuilder {
  const _CalmPageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    // Fade-through: the page underneath clears out first and the new one
    // settles in after it, so two pages never show through each other.
    final enter = CurvedAnimation(parent: animation, curve: Motion.swapIn, reverseCurve: Motion.swapOut);
    final leave = CurvedAnimation(
      parent: secondaryAnimation,
      curve: const Interval(0, 0.45, curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: enter,
      child: ScaleTransition(
        scale: Tween(begin: 0.985, end: 1.0).animate(curved),
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.02), end: Offset.zero).animate(curved),
          child: FadeTransition(opacity: Tween(begin: 1.0, end: 0.0).animate(leave), child: child),
        ),
      ),
    );
  }
}
