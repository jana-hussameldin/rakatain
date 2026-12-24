import 'package:flutter/widgets.dart';

/// Layout metrics are authored against a 204pt wide artboard and scaled to the
/// device so every screen keeps its proportions from phones to small tablets.
abstract final class UiScale {
  static double factor = 1.7;

  static void update(Size size) {
    factor = (size.shortestSide / 204 * 0.9).clamp(1.45, 2.2);
  }
}

extension ScaledNum on num {
  double get u => this * UiScale.factor;
}
