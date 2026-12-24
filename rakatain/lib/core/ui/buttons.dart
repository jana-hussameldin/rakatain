import 'dart:async';

import 'package:flutter/material.dart';
import 'package:rakatain/core/theme/app_colors.dart';
import 'package:rakatain/core/theme/app_theme.dart';
import 'package:rakatain/core/theme/tone.dart';
import 'package:rakatain/core/theme/ui_scale.dart';
import 'package:rakatain/core/ui/motion.dart';

enum ButtonTone { primary, soft, outline, text }

/// A button that answers the first tap. When its action takes a while, the
/// spinner shows straight away and further taps wait until it is done, so
/// nothing runs twice and nobody taps again wondering whether it worked.
class AppButton extends StatefulWidget {
  const AppButton(this.label, {this.onTap, this.icon, this.tone = ButtonTone.primary, this.busy = false, super.key});

  final String label;
  final FutureOr<void> Function()? onTap;
  final IconData? icon;
  final ButtonTone tone;
  final bool busy;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _working = false;

  Future<void> _run() async {
    final onTap = widget.onTap;
    if (onTap == null || _working) return;
    final result = onTap();
    if (result is! Future) return;
    setState(() => _working = true);
    try {
      await result;
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    final icon = widget.icon;
    final tone = widget.tone;
    final busy = widget.busy || _working;
    final onTap = widget.onTap == null ? null : _run;
    final night = Theme.of(context).brightness == Brightness.dark;
    final (bg, fg, border) = switch (tone) {
      ButtonTone.primary => (context.tone.pine, Colors.white, null),
      ButtonTone.soft => (context.tone.sage, context.tone.onSage, null),
      ButtonTone.outline => (
        Colors.transparent,
        night ? AppColors.nightInk : context.tone.pine,
        night ? AppColors.nightLine : context.tone.outline,
      ),
      ButtonTone.text => (Colors.transparent, night ? AppColors.nightMuted : context.tone.muted, null),
    };
    final isText = tone == ButtonTone.text;
    final enabled = onTap != null && !busy;
    return Pressable(
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        duration: Motion.fast,
        opacity: enabled ? 1 : 0.55,
        child: Container(
          constraints: BoxConstraints(minHeight: isText ? 26.u : 32.u),
          padding: EdgeInsets.symmetric(horizontal: 8.u, vertical: isText ? 4.u : 7.u),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10.u),
            border: border == null ? null : Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                SizedBox.square(
                  dimension: 10.u,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                )
              else if (icon != null)
                Icon(icon, size: 11.u, color: fg),
              if (busy || icon != null) SizedBox(width: 4.u),
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: fg,
                    fontSize: (isText ? 10 : 11).u,
                    fontWeight: isText ? FontWeight.w500 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum KidTone { sun, sky, leaf, coral, pink }

class KidButton extends StatelessWidget {
  const KidButton(this.label, {this.onTap, this.icon, this.tone = KidTone.sun, this.quran = false, super.key});

  final String label;

  /// The label is mushaf text and must be set in the Quran face.
  final bool quran;
  final VoidCallback? onTap;
  final IconData? icon;
  final KidTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, shade) = switch (tone) {
      KidTone.sun => (AppColors.kidSun, AppColors.kidSunShade),
      KidTone.sky => (AppColors.kidSky, AppColors.kidSkyShade),
      KidTone.leaf => (AppColors.kidLeaf, AppColors.kidLeafShade),
      KidTone.coral => (AppColors.kidCoral, AppColors.kidCoralShade),
      KidTone.pink => (AppColors.kidPink, AppColors.kidPinkShade),
    };
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(9.u),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16.u),
          boxShadow: [BoxShadow(color: shade, offset: Offset(0, 3.u))],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[Icon(icon, size: 13.u, color: AppColors.kidPlum), SizedBox(width: 5.u)],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                textDirection: quran ? TextDirection.rtl : null,
                style: quran
                    ? TextStyle(fontFamily: AppFonts.quran, color: AppColors.kidPlum, fontSize: 15.u, height: 1.8)
                    : TextStyle(
                        fontFamily: AppFonts.kid,
                        color: AppColors.kidPlum,
                        fontSize: 13.u,
                        fontWeight: FontWeight.w800,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
