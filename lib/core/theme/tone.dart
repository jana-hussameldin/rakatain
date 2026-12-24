import 'package:flutter/material.dart';
import 'package:rakatain/core/theme/app_colors.dart';

/// The palette as the current theme sees it. Light mode is the printed page:
/// ivory paper, pine ink, gold leaf. Night mode is the same mushaf by lamp:
/// deep green-black, ivory text, the same gold, so nothing changes meaning
/// when the theme does.
@immutable
class Tone {
  const Tone._({
    required this.background,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.line,
    required this.pine,
    required this.pineLight,
    required this.pineText,
    required this.sage,
    required this.onSage,
    required this.amber,
    required this.amberLight,
    required this.goldSoft,
    required this.sand,
    required this.sandText,
    required this.clay,
    required this.clayLight,
    required this.outline,
    required this.inputLine,
  });

  static const light = Tone._(
    background: AppColors.background,
    surface: AppColors.card,
    ink: AppColors.ink,
    muted: AppColors.muted,
    line: AppColors.line,
    pine: AppColors.pine,
    pineLight: AppColors.pineLight,
    pineText: AppColors.pine,
    sage: AppColors.sage,
    onSage: AppColors.pine,
    amber: AppColors.amber,
    amberLight: AppColors.amberLight,
    goldSoft: AppColors.goldSoft,
    sand: AppColors.sand,
    sandText: AppColors.sandText,
    clay: AppColors.clay,
    clayLight: AppColors.clayLight,
    outline: AppColors.outline,
    inputLine: AppColors.inputLine,
  );

  static const dark = Tone._(
    background: AppColors.night,
    surface: AppColors.nightSurface,
    ink: AppColors.nightInk,
    muted: AppColors.nightMuted,
    line: AppColors.nightLine,
    pine: Color(0xFF3A8F7B),
    pineLight: Color(0xFF5FB09A),
    pineText: Color(0xFF8FCFBB),
    sage: Color(0xFF1D3531),
    onSage: Color(0xFF9AD8C5),
    amber: Color(0xFFD9B27A),
    amberLight: Color(0xFF2C2619),
    goldSoft: Color(0xFF2A2518),
    sand: Color(0xFF25221A),
    sandText: Color(0xFFE6D3AA),
    clay: Color(0xFFE39A80),
    clayLight: Color(0xFF35231F),
    outline: Color(0xFF3B524C),
    inputLine: Color(0xFF34443F),
  );

  final Color background;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color line;

  /// Fills and links; bright enough in night mode to read as text too.
  final Color pine;
  final Color pineLight;

  /// Green for body-size text: pine on paper, a lighter mint by lamp.
  final Color pineText;
  final Color sage;

  /// Text and icons set on [sage], kept well above contrast in both themes.
  final Color onSage;
  final Color amber;
  final Color amberLight;
  final Color goldSoft;
  final Color sand;
  final Color sandText;
  final Color clay;
  final Color clayLight;
  final Color outline;
  final Color inputLine;
}

extension ToneOf on BuildContext {
  Tone get tone => Theme.of(this).brightness == Brightness.dark ? Tone.dark : Tone.light;
}
