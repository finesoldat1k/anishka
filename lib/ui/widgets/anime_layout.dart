import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Shared geometry for loaded cards and their loading placeholders.
class AnimeCardMetrics {
  AnimeCardMetrics(double width, {bool dense = false})
    : titleSize =
          (dense ? 11.5 : 12.5) +
          (dense ? 0 : 3 * ((width - 180) / 100).clamp(0.0, 1.0)),
      metaSize = 11 + (dense ? 0 : 2 * ((width - 180) / 100).clamp(0.0, 1.0)),
      gap = dense ? 7 : 9;

  final double titleSize;
  final double metaSize;
  final double gap;

  double titleHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(titleSize) * 2.5;

  double metaHeight(BuildContext context) =>
      math.max(12, MediaQuery.textScalerOf(context).scale(metaSize) * 1.55);

  double extent(BuildContext context, double width) =>
      width * 1.5 + gap + titleHeight(context) + 4 + metaHeight(context);
}

class AnimeListMetrics {
  AnimeListMetrics(double width)
    : scale = ((width - 480) / 960).clamp(0.0, 1.0);

  final double scale;
  double get posterWidth => 58 + 46 * scale;
  double get titleSize => 13.5 + 5.5 * scale;
  double get metaSize => 11 + 3 * scale;
  double get statusSize => 9.5 + 2 * scale;
  double get padding => 10 + 8 * scale;
  double get gap => 14 + 8 * scale;
  double get spacing => 10 + 4 * scale;
  double get iconSize => 20 + 4 * scale;

  double extent(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final textHeight =
        (scaler.scale(titleSize) * 1.2).ceilToDouble() * 2 +
        7 +
        (scaler.scale(metaSize) * 1.55).ceilToDouble() +
        8 +
        (scaler.scale(statusSize) * 1.3).ceilToDouble() +
        10;
    return math.max(posterWidth * 1.5, textHeight) + padding * 2 + 2;
  }
}
